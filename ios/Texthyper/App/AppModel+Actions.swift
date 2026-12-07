import Foundation
import SwiftData
import TexthyperKit

/// User actions on articles and highlights. Each one updates the local store
/// immediately (the UI follows through `@Query`) and queues the change; the
/// upload runs shortly after, batched.
extension AppModel {
    private var context: ModelContext { container.mainContext }

    // MARK: Articles

    func saveURL(_ url: URL, title: String? = nil) {
        perform { try LocalChanges.save(SaveArticleInput(url: url.absoluteString, title: title), in: $0) }
    }

    func toggleLike(_ article: Article) {
        patch(article, ArticlePatch(liked: !article.liked))
    }

    func setArchived(_ article: Article, _ archived: Bool) {
        patch(article, ArticlePatch(archived: archived))
    }

    func toggleArchived(_ article: Article) {
        setArchived(article, !article.archived)
    }

    func move(_ article: Article, toFolder folderID: String?) {
        patch(article, ArticlePatch(folderID: .some(folderID)))
    }

    func setTags(_ article: Article, _ tags: [String]) {
        let cleaned = tags.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        patch(article, ArticlePatch(tags: Array(NSOrderedSet(array: cleaned)) as? [String] ?? cleaned))
    }

    func rename(_ article: Article, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != article.title else { return }
        patch(article, ArticlePatch(title: trimmed))
    }

    func saveProgress(_ article: Article, fraction: Double, position: Int?) {
        let clamped = min(max(fraction, 0), 1)
        guard abs(clamped - article.progressFraction) > 0.005 || position != article.progressPosition else { return }
        patch(article, ArticlePatch(progress: ProgressDTO(fraction: clamped, position: position, updatedAt: Date())), syncDelay: 8)
    }

    func delete(_ article: Article) {
        perform { try LocalChanges.delete(article, storage: storage, in: $0) }
    }

    func delete(_ articles: [Article]) {
        perform { context in
            for article in articles {
                try LocalChanges.delete(article, storage: storage, in: context)
            }
        }
    }

    func patch(_ articles: [Article], _ patch: ArticlePatch) {
        perform { context in
            for article in articles {
                try LocalChanges.patch(article, patch, in: context)
            }
        }
    }

    private func patch(_ article: Article, _ patch: ArticlePatch, syncDelay: TimeInterval = 1.5) {
        perform(syncDelay: syncDelay) { try LocalChanges.patch(article, patch, in: $0) }
    }

    // MARK: Highlights

    @discardableResult
    func createHighlight(articleID: String, _ input: HighlightInput) -> Highlight? {
        var created: Highlight?
        perform { created = try LocalChanges.createHighlight(articleID: articleID, input, in: $0) }
        return created
    }

    func setComment(_ highlight: Highlight, _ comment: String?) {
        var input = highlight.input
        let trimmed = comment?.trimmingCharacters(in: .whitespacesAndNewlines)
        input.comment = (trimmed?.isEmpty ?? true) ? nil : trimmed
        perform { try LocalChanges.updateHighlight(highlight, input, in: $0) }
    }

    func setColor(_ highlight: Highlight, _ color: String) {
        var input = highlight.input
        input.color = color
        perform { try LocalChanges.updateHighlight(highlight, input, in: $0) }
    }

    func delete(_ highlight: Highlight) {
        perform { try LocalChanges.deleteHighlight(highlight, in: $0) }
    }

    // MARK: Folders

    func createFolder(named name: String) async {
        do {
            let dto = try await client.createFolder(name: name)
            try Merge.upsert(dto, in: context)
            try context.save()
        } catch {
            lastSyncError = error.localizedDescription
        }
    }

    // MARK: Plumbing

    private func perform(syncDelay: TimeInterval = 1.5, _ change: (ModelContext) throws -> Void) {
        do {
            try change(context)
        } catch {
            lastSyncError = error.localizedDescription
        }
        scheduleSync(after: syncDelay)
    }

    /// Coalesces bursts of edits (swiping through a list, scrolling an article)
    /// into one upload.
    private func scheduleSync(after delay: TimeInterval) {
        pendingSyncTask?.cancel()
        pendingSyncTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }
}
