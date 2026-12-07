import Foundation
import SwiftData

/// Every edit the user makes goes through here: it is applied to the local
/// store at once and queued for the server. The queue is replayed by
/// `SyncEngine.push()`.
public enum LocalChanges {
    // MARK: Articles

    public static func save(_ input: SaveArticleInput, in context: ModelContext) throws -> Article {
        let localID = "\(Highlight.localIDPrefix)\(UUID().uuidString)"
        let article = Article(localSave: input, localID: localID)
        context.insert(article)
        for name in input.tags ?? [] where try context.tag(name: name) == nil {
            context.insert(Tag(dto: TagDTO(name: name, articleCount: 1)))
        }
        try context.insert(PendingChange(kind: .saveArticle, targetID: localID, payload: APIJSON.encoder.encode(input)))
        try context.save()
        return article
    }

    public static func patch(_ article: Article, _ patch: ArticlePatch, in context: ModelContext) throws {
        guard !patch.isEmpty else { return }
        article.apply(patch)
        article.updatedAt = Date()
        if let tags = patch.tags {
            for name in tags where try context.tag(name: name) == nil {
                context.insert(Tag(dto: TagDTO(name: name, articleCount: 1)))
            }
        }
        // One queued patch per article; later edits fold into it.
        let existing = try context.pendingChanges(targetID: article.id).first { $0.kind == .patchArticle }
        if let existing {
            let previous = existing.decodePayload(ArticlePatch.self) ?? ArticlePatch()
            existing.payload = try APIJSON.encoder.encode(previous.merging(patch))
        } else {
            try context.insert(PendingChange(kind: .patchArticle, targetID: article.id, payload: APIJSON.encoder.encode(patch)))
        }
        try context.save()
    }

    public static func delete(_ article: Article, storage: ArticleStorage?, in context: ModelContext) throws {
        let id = article.id
        let wasLocalOnly = id.hasPrefix(Highlight.localIDPrefix)
        for change in try context.pendingChanges(targetID: id) {
            context.delete(change)
        }
        for highlight in try context.highlights(articleID: id) {
            for change in try context.pendingChanges(targetID: highlight.id) {
                context.delete(change)
            }
            context.delete(highlight)
        }
        context.delete(article)
        storage?.delete(articleID: id)
        if !wasLocalOnly {
            context.insert(PendingChange(kind: .deleteArticle, targetID: id))
        }
        try context.save()
    }

    // MARK: Highlights

    @discardableResult
    public static func createHighlight(articleID: String, _ input: HighlightInput, in context: ModelContext) throws -> Highlight {
        let localID = "\(Highlight.localIDPrefix)\(UUID().uuidString)"
        let highlight = Highlight(localID: localID, articleID: articleID, input: input)
        context.insert(highlight)
        if let article = try context.article(id: articleID) {
            article.highlightCount += 1
        }
        try context.insert(PendingChange(kind: .createHighlight, targetID: localID, articleID: articleID, payload: APIJSON.encoder.encode(input)))
        try context.save()
        return highlight
    }

    public static func updateHighlight(_ highlight: Highlight, _ input: HighlightInput, in context: ModelContext) throws {
        highlight.apply(input)
        let payload = try APIJSON.encoder.encode(input)
        let pending = try context.pendingChanges(targetID: highlight.id)
        if let create = pending.first(where: { $0.kind == .createHighlight }) {
            // Not uploaded yet: the create carries the latest state.
            create.payload = payload
        } else if let update = pending.first(where: { $0.kind == .updateHighlight }) {
            update.payload = payload
        } else {
            context.insert(PendingChange(kind: .updateHighlight, targetID: highlight.id, articleID: highlight.articleID, payload: payload))
        }
        try context.save()
    }

    public static func deleteHighlight(_ highlight: Highlight, in context: ModelContext) throws {
        let id = highlight.id
        let pending = try context.pendingChanges(targetID: id)
        let neverUploaded = pending.contains { $0.kind == .createHighlight } || highlight.isLocalOnly
        for change in pending {
            context.delete(change)
        }
        if let article = try context.article(id: highlight.articleID) {
            article.highlightCount = max(0, article.highlightCount - 1)
        }
        context.delete(highlight)
        if !neverUploaded {
            context.insert(PendingChange(kind: .deleteHighlight, targetID: id))
        }
        try context.save()
    }
}
