import Foundation
import SwiftData
import Testing
@testable import TexthyperKit

@MainActor
struct MergeTests {
    let container: ModelContainer
    let context: ModelContext

    init() throws {
        container = try Store.inMemoryContainer()
        context = ModelContext(container)
        context.autosaveEnabled = false
    }

    // MARK: Server changes

    @Test func insertsAndUpdatesArticlesFromServer() throws {
        let first = SyncResponse(cursor: "1", articles: [Fixtures.article(id: "1", title: "First")])
        try Merge.apply(first, storage: nil, in: context)
        #expect(try context.article(id: "1")?.title == "First")

        let second = SyncResponse(cursor: "2", articles: [Fixtures.article(id: "1", title: "Renamed", liked: true)])
        try Merge.apply(second, storage: nil, in: context)
        let article = try #require(try context.article(id: "1"))
        #expect(article.title == "Renamed")
        #expect(article.liked)
        #expect(try context.fetchCount(FetchDescriptor<Article>()) == 1)
    }

    @Test func serverContentVersionChangeMarksOfflineCopyStale() throws {
        try Merge.apply(SyncResponse(cursor: "1", articles: [Fixtures.article(id: "1", contentVersion: "a")]), storage: nil, in: context)
        let article = try #require(try context.article(id: "1"))
        article.downloadedContentVersion = "a"
        #expect(!article.needsContentDownload)

        try Merge.apply(SyncResponse(cursor: "2", articles: [Fixtures.article(id: "1", contentVersion: "b")]), storage: nil, in: context)
        #expect(article.needsContentDownload)
    }

    @Test func insertsHighlightsAndCountsThem() throws {
        try Merge.apply(SyncResponse(
            cursor: "1",
            articles: [Fixtures.article(id: "1")],
            highlights: [Fixtures.highlight(id: "h1", articleID: "1"), Fixtures.highlight(id: "h2", articleID: "1")]
        ), storage: nil, in: context)
        #expect(try context.highlights(articleID: "1").count == 2)
        #expect(try context.article(id: "1")?.highlightCount == 2)
    }

    // MARK: Deletions

    @Test func tombstoneRemovesArticleHighlightsAndQueuedChanges() throws {
        try Merge.apply(SyncResponse(
            cursor: "1",
            articles: [Fixtures.article(id: "1")],
            highlights: [Fixtures.highlight(id: "h1", articleID: "1")]
        ), storage: nil, in: context)
        let article = try #require(try context.article(id: "1"))
        try LocalChanges.patch(article, ArticlePatch(liked: true), in: context)
        #expect(try context.pendingChanges().count == 1)

        try Merge.apply(SyncResponse(cursor: "2", deletions: [Tombstone(type: .article, id: "1")]), storage: nil, in: context)
        #expect(try context.article(id: "1") == nil)
        #expect(try context.highlights(articleID: "1").isEmpty)
        #expect(try context.pendingChanges().isEmpty)
    }

    @Test func highlightTombstoneDecrementsCount() throws {
        try Merge.apply(SyncResponse(
            cursor: "1",
            articles: [Fixtures.article(id: "1")],
            highlights: [Fixtures.highlight(id: "h1", articleID: "1")]
        ), storage: nil, in: context)
        try Merge.apply(SyncResponse(cursor: "2", deletions: [Tombstone(type: .highlight, id: "h1")]), storage: nil, in: context)
        #expect(try context.highlight(id: "h1") == nil)
        #expect(try context.article(id: "1")?.highlightCount == 0)
    }

    @Test func folderTombstoneMovesArticlesHome() throws {
        try Merge.apply(SyncResponse(
            cursor: "1",
            articles: [Fixtures.article(id: "1", folderID: "f1")],
            folders: [FolderDTO(id: "f1", name: "Design")]
        ), storage: nil, in: context)
        try Merge.apply(SyncResponse(cursor: "2", deletions: [Tombstone(type: .folder, id: "f1")]), storage: nil, in: context)
        #expect(try context.folder(id: "f1") == nil)
        #expect(try context.article(id: "1")?.folderID == nil)
    }

    // MARK: Local queued changes vs. server

    @Test func queuedPatchWinsOverServerUntilUploaded() throws {
        try Merge.apply(SyncResponse(cursor: "1", articles: [Fixtures.article(id: "1", liked: false, archived: false)]), storage: nil, in: context)
        let article = try #require(try context.article(id: "1"))
        try LocalChanges.patch(article, ArticlePatch(archived: true), in: context)

        // The server sends an older view (liked changed elsewhere, still unarchived).
        try Merge.apply(SyncResponse(cursor: "2", articles: [Fixtures.article(id: "1", liked: true, archived: false)]), storage: nil, in: context)
        #expect(article.liked, "fields the local patch did not touch follow the server")
        #expect(article.archived, "fields the local patch touched keep the local value")
    }

    @Test func queuedPatchesCoalesceIntoOne() throws {
        try Merge.apply(SyncResponse(cursor: "1", articles: [Fixtures.article(id: "1")]), storage: nil, in: context)
        let article = try #require(try context.article(id: "1"))
        try LocalChanges.patch(article, ArticlePatch(liked: true), in: context)
        try LocalChanges.patch(article, ArticlePatch(progress: ProgressDTO(fraction: 0.5, position: 100)), in: context)
        try LocalChanges.patch(article, ArticlePatch(progress: ProgressDTO(fraction: 0.7, position: 140)), in: context)

        let pending = try context.pendingChanges()
        #expect(pending.count == 1)
        let patch = try #require(pending.first?.decodePayload(ArticlePatch.self))
        #expect(patch.liked == true)
        #expect(patch.progress?.fraction == 0.7)
    }

    @Test func locallyDeletedArticleIsNotResurrectedByServer() throws {
        try Merge.apply(SyncResponse(cursor: "1", articles: [Fixtures.article(id: "1")]), storage: nil, in: context)
        let article = try #require(try context.article(id: "1"))
        try LocalChanges.delete(article, storage: nil, in: context)
        #expect(try context.pendingChanges().map(\.kind) == [.deleteArticle])

        try Merge.apply(SyncResponse(cursor: "2", articles: [Fixtures.article(id: "1", title: "Updated elsewhere")]), storage: nil, in: context)
        #expect(try context.article(id: "1") == nil)
    }

    @Test func deletingNeverUploadedArticleQueuesNothing() throws {
        let article = try LocalChanges.save(SaveArticleInput(url: "https://example.com/a"), in: context)
        #expect(try context.pendingChanges().map(\.kind) == [.saveArticle])
        try LocalChanges.delete(article, storage: nil, in: context)
        #expect(try context.pendingChanges().isEmpty)
    }

    @Test func queuedHighlightEditWinsOverServer() throws {
        try Merge.apply(SyncResponse(
            cursor: "1",
            articles: [Fixtures.article(id: "1")],
            highlights: [Fixtures.highlight(id: "h1", articleID: "1", comment: nil)]
        ), storage: nil, in: context)
        let highlight = try #require(try context.highlight(id: "h1"))
        var input = highlight.input
        input.comment = "Mine"
        try LocalChanges.updateHighlight(highlight, input, in: context)

        try Merge.apply(SyncResponse(cursor: "2", highlights: [Fixtures.highlight(id: "h1", articleID: "1", comment: "Theirs")]), storage: nil, in: context)
        #expect(highlight.comment == "Mine")
    }

    @Test func editingUnsyncedHighlightUpdatesItsCreate() throws {
        try Merge.apply(SyncResponse(cursor: "1", articles: [Fixtures.article(id: "1")]), storage: nil, in: context)
        let highlight = try LocalChanges.createHighlight(articleID: "1", Fixtures.highlightInput(comment: nil), in: context)
        try LocalChanges.updateHighlight(highlight, Fixtures.highlightInput(comment: "Added later"), in: context)

        let pending = try context.pendingChanges()
        #expect(pending.map(\.kind) == [.createHighlight])
        #expect(pending.first?.decodePayload(HighlightInput.self)?.comment == "Added later")

        try LocalChanges.deleteHighlight(highlight, in: context)
        #expect(try context.pendingChanges().isEmpty, "deleting an unsynced highlight cancels its create")
    }

    // MARK: Upload results

    @Test func uploadedSaveReplacesPlaceholderAndRemapsDependents() throws {
        let placeholder = try LocalChanges.save(SaveArticleInput(url: "https://example.com/a"), in: context)
        let localID = placeholder.id
        let highlight = try LocalChanges.createHighlight(articleID: localID, Fixtures.highlightInput(), in: context)
        try LocalChanges.patch(placeholder, ArticlePatch(liked: true), in: context)

        try Merge.replaceLocalArticle(localID: localID, with: Fixtures.article(id: "42", url: "https://example.com/a"), in: context)

        #expect(try context.article(id: localID) == nil)
        #expect(try context.article(id: "42") != nil)
        #expect(highlight.articleID == "42")
        let pending = try context.pendingChanges()
        #expect(pending.first { $0.kind == .createHighlight }?.articleID == "42")
        #expect(pending.first { $0.kind == .patchArticle }?.targetID == "42")
    }

    @Test func uploadedHighlightTakesServerID() throws {
        try Merge.apply(SyncResponse(cursor: "1", articles: [Fixtures.article(id: "1")]), storage: nil, in: context)
        let highlight = try LocalChanges.createHighlight(articleID: "1", Fixtures.highlightInput(), in: context)
        let localID = highlight.id
        try Merge.replaceLocalHighlight(localID: localID, with: Fixtures.highlight(id: "h9", articleID: "1"), in: context)
        #expect(highlight.id == "h9")
        #expect(try context.highlight(id: localID) == nil)
    }
}

enum Fixtures {
    static let date = Date(timeIntervalSince1970: 1_760_000_000)

    static func article(id: String, url: String? = nil, title: String = "Title", liked: Bool = false, archived: Bool = false, folderID: String? = nil, contentVersion: String? = "v1") -> ArticleDTO {
        ArticleDTO(
            id: id, url: url ?? "https://example.com/\(id)", title: title, status: "ready",
            liked: liked, archived: archived, folderID: folderID, contentVersion: contentVersion,
            savedAt: date, createdAt: date, updatedAt: date
        )
    }

    static func highlight(id: String, articleID: String, comment: String? = nil) -> HighlightDTO {
        HighlightDTO(
            id: id, articleID: articleID,
            quote: QuoteSelector(exact: "exact", prefix: "pre", suffix: "suf"),
            position: PositionSelector(start: 10, end: 15),
            contentVersion: "v1", comment: comment, createdAt: date, updatedAt: date
        )
    }

    static func highlightInput(comment: String? = nil) -> HighlightInput {
        HighlightInput(
            quote: QuoteSelector(exact: "exact", prefix: "pre", suffix: "suf"),
            position: PositionSelector(start: 10, end: 15),
            contentVersion: "v1", comment: comment
        )
    }
}
