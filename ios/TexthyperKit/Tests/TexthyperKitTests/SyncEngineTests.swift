import Foundation
import SwiftData
import Testing
@testable import TexthyperKit

/// End-to-end against the in-memory fixture server: local edits go up, server
/// edits come down, and nothing is lost in between.
struct SyncEngineTests {
    @MainActor @Test func callsFromTheMainActorRunOffTheMainThread() async throws {
        let engine = try SyncEngine(modelContainer: Store.inMemoryContainer(), storage: .temporary()) { FixtureAPIClient() }
        #expect(await engine.isOnMainThread() == false)
    }

    @Test func firstSyncPullsTheAccountAndDownloadsContent() async throws {
        let (engine, container, _) = try await makeEngine()
        let outcome = await engine.sync(contentLimit: 2)
        #expect(outcome.error == nil)
        #expect(outcome.pulled > 0)
        #expect(outcome.downloaded == 2)

        let context = ModelContext(container)
        #expect(try context.fetchCount(FetchDescriptor<Article>()) == 9)
        #expect(try context.fetchCount(FetchDescriptor<Highlight>()) == 4)
        #expect(try context.fetchCount(FetchDescriptor<Folder>()) == 2)
        #expect(try context.syncState().cursor != nil)
    }

    @Test func secondSyncIsIncremental() async throws {
        let (engine, container, store) = try await makeEngine()
        _ = await engine.sync(contentLimit: 0)

        _ = await store.update(id: "102", ArticlePatch(title: "Changed on the web"))
        let outcome = await engine.sync(contentLimit: 0)
        #expect(outcome.pulled == 1)
        let context = ModelContext(container)
        #expect(try context.article(id: "102")?.title == "Changed on the web")
    }

    @Test func queuedChangesUploadAndTakeServerIDs() async throws {
        let (engine, container, store) = try await makeEngine()
        _ = await engine.sync(contentLimit: 0)

        let context = ModelContext(container)
        let placeholder = try LocalChanges.save(SaveArticleInput(url: "https://example.com/offline", title: "Saved offline"), in: context)
        let localArticleID = placeholder.id
        let highlight = try LocalChanges.createHighlight(articleID: localArticleID, Fixtures.highlightInput(comment: "note"), in: context)
        let localHighlightID = highlight.id
        let article = try #require(try context.article(id: "101"))
        try LocalChanges.patch(article, ArticlePatch(archived: true), in: context)

        let outcome = await engine.sync(contentLimit: 0)
        #expect(outcome.error == nil)
        #expect(outcome.pushed == 3)

        let fresh = ModelContext(container)
        #expect(try fresh.pendingChanges().isEmpty)
        #expect(try fresh.article(id: localArticleID) == nil)
        #expect(try fresh.highlight(id: localHighlightID) == nil)
        let saved = try #require(try fresh.fetch(FetchDescriptor<Article>()).first { $0.url == "https://example.com/offline" })
        #expect(!saved.id.hasPrefix(Highlight.localIDPrefix))
        let uploaded = try fresh.highlights(articleID: saved.id)
        #expect(uploaded.count == 1)
        #expect(uploaded.first?.comment == "note")
        #expect(await store.article(id: "101", includingContent: false)?.archived == true)
    }

    @Test func serverDeletionRemovesLocalCopy() async throws {
        let (engine, container, store) = try await makeEngine()
        _ = await engine.sync(contentLimit: 0)
        _ = await store.deleteArticle(id: "103")
        _ = await engine.sync(contentLimit: 0)
        let context = ModelContext(container)
        #expect(try context.article(id: "103") == nil)
        #expect(try context.highlights(articleID: "103").isEmpty)
    }

    @Test func localDeletionReachesServer() async throws {
        let (engine, container, store) = try await makeEngine()
        _ = await engine.sync(contentLimit: 0)
        let context = ModelContext(container)
        let article = try #require(try context.article(id: "104"))
        try LocalChanges.delete(article, storage: nil, in: context)
        _ = await engine.sync(contentLimit: 0)
        #expect(await store.article(id: "104", includingContent: false) == nil)
        #expect(try ModelContext(container).article(id: "104") == nil)
    }

    @Test func reportsProgressPerPageThenContent() async throws {
        let (engine, _, _) = try await makeEngine()
        let reports = ProgressReports()
        _ = await engine.sync(contentLimit: 0) { reports.all.append($0) }
        #expect(await reports.all == [.pulled(articles: 9, more: false), .downloadingContent])
    }

    @Test func shareExtensionSavesShowUpWithoutASync() async throws {
        let inbox = SavedInbox.temporary()
        let (engine, container, _) = try await makeEngine(inbox: inbox)
        try inbox.add(savedArticle(status: "pending"))

        try await engine.mergeInbox()
        #expect(try ModelContext(container).article(id: "900")?.title == "Just saved")
        #expect(inbox.drain().isEmpty)
    }

    @Test func inboxDoesNotUndoANewerPull() async throws {
        let inbox = SavedInbox.temporary()
        let (engine, container, store) = try await makeEngine(inbox: inbox)
        _ = await store.update(id: "102", ArticlePatch(title: "Changed on the web"))
        _ = await engine.sync(contentLimit: 0)
        var stale = try #require(await store.article(id: "102", includingContent: false))
        stale.title = "Stale"
        stale.updatedAt = stale.updatedAt.addingTimeInterval(-60)
        try inbox.add(stale)

        _ = await engine.sync(contentLimit: 0)
        #expect(try ModelContext(container).article(id: "102")?.title == "Changed on the web")
    }

    @Test func waitsForExtractionOfRecentSavesOnly() async throws {
        let inbox = SavedInbox.temporary()
        let (engine, _, _) = try await makeEngine(inbox: inbox)
        try inbox.add(savedArticle(status: "pending", savedAt: Date(timeIntervalSinceNow: -3600)))
        #expect(await engine.sync(contentLimit: 0).awaitsExtraction == false)
        try inbox.add(savedArticle(id: "901", status: "pending"))
        #expect(await engine.sync(contentLimit: 0).awaitsExtraction)
    }

    @Test func articleLinkRoundTrips() {
        #expect(ArticleLink.articleID(from: ArticleLink.url(articleID: "123")) == "123")
        #expect(ArticleLink.articleID(from: URL(string: "texthyper://elsewhere/123")!) == nil)
        #expect(ArticleLink.articleID(from: URL(string: "https://articles/123")!) == nil)
    }

    private func savedArticle(id: String = "900", status: String, savedAt: Date = Date()) -> ArticleDTO {
        ArticleDTO(id: id, url: "https://example.com/\(id)", title: "Just saved", status: status, savedAt: savedAt, createdAt: savedAt, updatedAt: savedAt)
    }

    @MainActor private final class ProgressReports {
        var all: [SyncProgress] = []
    }

    private func makeEngine(inbox: SavedInbox = .temporary()) async throws -> (SyncEngine, ModelContainer, FixtureStore) {
        let container = try Store.inMemoryContainer()
        let store = FixtureStore()
        let storage = ArticleStorage.temporary()
        let engine = SyncEngine(modelContainer: container, storage: storage, inbox: inbox) { FixtureAPIClient(store: store) }
        return (engine, container, store)
    }
}

private extension SyncEngine {
    func isOnMainThread() -> Bool { Thread.isMainThread }
}
