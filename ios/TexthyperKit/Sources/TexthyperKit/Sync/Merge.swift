import Foundation
import SwiftData

/// Applies what the server sends to the local store without losing edits that
/// are still queued for upload. The server is the source of truth for every
/// field it owns; a queued local change wins for the fields it touched until
/// it has been uploaded, after which the next sync brings the server's view.
public enum Merge {
    public static func apply(_ response: SyncResponse, storage: ArticleStorage?, in context: ModelContext) throws {
        for folder in response.folders {
            try upsert(folder, in: context)
        }
        for tag in response.tags {
            try upsert(tag, in: context)
        }
        for article in response.articles {
            try upsert(article, in: context)
        }
        for highlight in response.highlights {
            try upsert(highlight, in: context)
        }
        for tombstone in response.deletions {
            try apply(tombstone, storage: storage, in: context)
        }
    }

    // MARK: Articles

    public static func upsert(_ dto: ArticleDTO, in context: ModelContext) throws {
        let pending = try context.pendingChanges(targetID: dto.id)
        // Deleted here, not yet on the server: do not bring it back.
        if pending.contains(where: { $0.kind == .deleteArticle }) {
            return
        }
        let article: Article
        if let existing = try context.article(id: dto.id) {
            existing.apply(dto)
            article = existing
        } else {
            article = Article(dto: dto)
            context.insert(article)
        }
        for change in pending where change.kind == .patchArticle {
            if let patch = change.decodePayload(ArticlePatch.self) {
                article.apply(patch)
            }
        }
        if let highlights = dto.highlights {
            for highlight in highlights {
                try upsert(highlight, in: context)
            }
        }
    }

    // MARK: Highlights

    public static func upsert(_ dto: HighlightDTO, in context: ModelContext) throws {
        let pending = try context.pendingChanges(targetID: dto.id)
        if pending.contains(where: { $0.kind == .deleteHighlight }) {
            return
        }
        let highlight: Highlight
        if let existing = try context.highlight(id: dto.id) {
            existing.apply(dto)
            highlight = existing
        } else {
            highlight = Highlight(dto: dto)
            context.insert(highlight)
            if let article = try context.article(id: dto.articleID) {
                article.highlightCount = try context.highlights(articleID: dto.articleID).count
            }
        }
        for change in pending where change.kind == .updateHighlight {
            if let input = change.decodePayload(HighlightInput.self) {
                highlight.apply(input)
            }
        }
    }

    // MARK: Folders and tags

    public static func upsert(_ dto: FolderDTO, in context: ModelContext) throws {
        if let existing = try context.folder(id: dto.id) {
            existing.apply(dto)
        } else {
            context.insert(Folder(dto: dto))
        }
    }

    public static func upsert(_ dto: TagDTO, in context: ModelContext) throws {
        if let existing = try context.tag(name: dto.name) {
            existing.articleCount = dto.articleCount ?? existing.articleCount
        } else {
            context.insert(Tag(dto: dto))
        }
    }

    // MARK: Deletions

    public static func apply(_ tombstone: Tombstone, storage: ArticleStorage?, in context: ModelContext) throws {
        switch tombstone.type {
        case .article:
            guard let article = try context.article(id: tombstone.id) else { return }
            for highlight in try context.highlights(articleID: article.id) {
                for change in try context.pendingChanges(targetID: highlight.id) {
                    context.delete(change)
                }
                context.delete(highlight)
            }
            for change in try context.pendingChanges(targetID: article.id) {
                context.delete(change)
            }
            storage?.delete(articleID: article.id)
            context.delete(article)
        case .highlight:
            guard let highlight = try context.highlight(id: tombstone.id) else { return }
            for change in try context.pendingChanges(targetID: highlight.id) {
                context.delete(change)
            }
            if let article = try context.article(id: highlight.articleID) {
                article.highlightCount = max(0, article.highlightCount - 1)
            }
            context.delete(highlight)
        case .folder:
            guard let folder = try context.folder(id: tombstone.id) else { return }
            let folderID = folder.id
            let orphans = try context.fetch(FetchDescriptor<Article>(predicate: #Predicate { $0.folderID == folderID }))
            for article in orphans {
                article.folderID = nil
            }
            context.delete(folder)
        case .tag:
            guard let tag = try context.tag(name: tombstone.id) else { return }
            context.delete(tag)
        }
    }

    // MARK: Upload results

    /// A local placeholder (saved offline) became a real server record.
    public static func replaceLocalArticle(localID: String, with dto: ArticleDTO, in context: ModelContext) throws {
        if let existing = try context.article(id: dto.id), existing.id != localID {
            // The server already knew this URL; drop the placeholder.
            if let placeholder = try context.article(id: localID) {
                context.delete(placeholder)
            }
            existing.apply(dto)
        } else if let placeholder = try context.article(id: localID) {
            placeholder.id = dto.id
            placeholder.apply(dto)
        } else {
            context.insert(Article(dto: dto))
        }
        for highlight in try context.highlights(articleID: localID) {
            highlight.articleID = dto.id
        }
        let dependents = try context.fetch(FetchDescriptor<PendingChange>(predicate: #Predicate { $0.articleID == localID }))
        for change in dependents {
            change.articleID = dto.id
        }
        for change in try context.pendingChanges(targetID: localID) {
            change.targetID = dto.id
        }
    }

    public static func replaceLocalHighlight(localID: String, with dto: HighlightDTO, in context: ModelContext) throws {
        if let highlight = try context.highlight(id: localID) {
            highlight.id = dto.id
            highlight.apply(dto)
        } else {
            context.insert(Highlight(dto: dto))
        }
        for change in try context.pendingChanges(targetID: localID) {
            change.targetID = dto.id
        }
    }
}
