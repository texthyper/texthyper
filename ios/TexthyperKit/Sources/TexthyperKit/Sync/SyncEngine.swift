import Foundation
import SwiftData

public struct SyncOutcome: Sendable, Equatable {
    public var pushed: Int
    public var pulled: Int
    public var downloaded: Int
    /// The server is still extracting an article saved or retried in the last minutes.
    public var awaitsExtraction = false
    public var cancelled = false
    public var error: String?

    public init(pushed: Int = 0, pulled: Int = 0, downloaded: Int = 0, error: String? = nil) {
        self.pushed = pushed
        self.pulled = pulled
        self.downloaded = downloaded
        self.error = error
    }
}

/// How far a running sync has got, for the UI.
public enum SyncProgress: Sendable, Equatable {
    /// A page of changes is in: the articles received so far in this sync,
    /// and whether the server has more pages.
    case pulled(articles: Int, more: Bool)
    /// Everything is pulled; article bodies are downloading for offline reading.
    case downloadingContent
}

/// Owns a background `ModelContext` on the shared container and does all the
/// talking to the server: uploads queued changes, pulls what changed, and
/// downloads article bodies and images for offline reading.
@ModelActor
public actor SyncEngine {
    private var makeClient: @Sendable () -> any APIClient = { FixtureAPIClient() }
    private var storage = ArticleStorage()
    private var inbox = SavedInbox()
    private var isRunning = false

    public init(modelContainer: ModelContainer, storage: ArticleStorage, inbox: SavedInbox = SavedInbox(), makeClient: @escaping @Sendable () -> any APIClient) {
        let context = ModelContext(modelContainer)
        context.autosaveEnabled = false
        modelExecutor = QueueModelExecutor(modelContext: context)
        self.modelContainer = modelContainer
        self.storage = storage
        self.inbox = inbox
        self.makeClient = makeClient
    }

    private var client: any APIClient { makeClient() }

    /// Upload, download, fetch bodies. Safe to call often; overlapping calls
    /// return immediately.
    public func sync(
        contentLimit: Int = 20,
        progress: @escaping @MainActor @Sendable (SyncProgress) -> Void = { _ in }
    ) async -> SyncOutcome {
        guard !isRunning else { return SyncOutcome() }
        isRunning = true
        defer { isRunning = false }

        var outcome = SyncOutcome()
        do {
            try indexTags()
            try mergeInbox()
            outcome.pushed = try await push()
            outcome.pulled = try await pull(progress: progress)
            await progress(.downloadingContent)
            outcome.downloaded = try await downloadPendingContent(limit: contentLimit)
            let state = try modelContext.syncState()
            state.lastSyncedAt = Date()
            state.lastError = nil
            try modelContext.save()
            outcome.awaitsExtraction = try awaitsExtraction()
        } catch is CancellationError {
            // The next sync picks up where this one stopped.
            outcome.cancelled = true
        } catch {
            outcome.error = error.localizedDescription
            if let state = try? modelContext.syncState() {
                state.lastError = error.localizedDescription
                try? modelContext.save()
            }
        }
        return outcome
    }

    // MARK: Saves from the share extension

    /// Brings in what the share extension saved, without any request. Never
    /// waits for a running sync: it runs between that sync's awaits.
    public func mergeInbox() throws {
        let articles = inbox.drain()
        guard !articles.isEmpty else { return }
        for dto in articles {
            // An earlier pull may have brought a newer copy.
            if let existing = try modelContext.article(id: dto.id), existing.updatedAt >= dto.updatedAt { continue }
            try Merge.upsert(dto, in: modelContext)
        }
        try modelContext.save()
    }

    /// Recent only: an article can stay pending when its page doesn't answer.
    /// By update, not save: sharing a failed article again keeps its save date.
    private func awaitsExtraction() throws -> Bool {
        let recent = Date(timeIntervalSinceNow: -5 * 60)
        return try modelContext.fetchCount(FetchDescriptor<Article>(
            predicate: #Predicate { $0.status == "pending" && $0.updatedAt > recent }
        )) > 0
    }

    /// Fills `tagIndex` for articles stored before it existed. In batches, so
    /// tags the user changes meanwhile aren't indexed from an old copy.
    private func indexTags() throws {
        var descriptor = FetchDescriptor<Article>(predicate: #Predicate { $0.tagIndex == nil })
        descriptor.fetchLimit = 200
        while case let articles = try modelContext.fetch(descriptor), !articles.isEmpty {
            for article in articles {
                article.tagIndex = Article.tagIndex(for: article.tags)
            }
            try modelContext.save()
        }
    }

    // MARK: Push

    /// Replays the outbox in order. Stops at the first transient failure so
    /// the order of dependent changes is preserved.
    public func push() async throws -> Int {
        let client = client
        var pushed = 0
        for change in try modelContext.pendingChanges() {
            do {
                try await perform(change, with: client)
                modelContext.delete(change)
                try modelContext.save()
                pushed += 1
            } catch let error as APIError where error.isTransient {
                change.attempts += 1
                change.lastError = error.localizedDescription
                try modelContext.save()
                throw error
            } catch let error as APIError {
                // The server rejected it for good (gone, invalid): drop it rather
                // than block everything behind it.
                change.attempts += 1
                change.lastError = error.localizedDescription
                if error == .notFound || change.attempts >= 3 {
                    modelContext.delete(change)
                }
                try modelContext.save()
                if error == .unauthorized || error == .notSignedIn {
                    throw error
                }
            }
        }
        return pushed
    }

    private func perform(_ change: PendingChange, with client: any APIClient) async throws {
        switch change.kind {
        case .saveArticle:
            guard let input = change.decodePayload(SaveArticleInput.self) else { return }
            let dto = try await client.saveArticle(input)
            try Merge.replaceLocalArticle(localID: change.targetID, with: dto, in: modelContext)
        case .patchArticle:
            guard let patch = change.decodePayload(ArticlePatch.self), !patch.isEmpty else { return }
            if change.targetID.hasPrefix(Highlight.localIDPrefix) {
                // The save ahead of it failed for good; nothing to patch.
                return
            }
            let dto = try await client.updateArticle(id: change.targetID, patch)
            if let article = try modelContext.article(id: dto.id) {
                article.apply(dto)
            }
        case .deleteArticle:
            try await client.deleteArticle(id: change.targetID)
        case .createHighlight:
            guard let input = change.decodePayload(HighlightInput.self), let articleID = change.articleID else { return }
            if articleID.hasPrefix(Highlight.localIDPrefix) {
                return
            }
            let dto = try await client.createHighlight(articleID: articleID, input)
            try Merge.replaceLocalHighlight(localID: change.targetID, with: dto, in: modelContext)
        case .updateHighlight:
            guard let input = change.decodePayload(HighlightInput.self) else { return }
            if change.targetID.hasPrefix(Highlight.localIDPrefix) {
                return
            }
            let dto = try await client.updateHighlight(id: change.targetID, input)
            if let highlight = try modelContext.highlight(id: dto.id) {
                highlight.apply(dto)
            }
        case .deleteHighlight:
            try await client.deleteHighlight(id: change.targetID)
        }
    }

    // MARK: Pull

    public func pull(progress: @MainActor @Sendable (SyncProgress) -> Void = { _ in }) async throws -> Int {
        let client = client
        let state = try modelContext.syncState()
        var cursor = state.cursor
        var pulled = 0
        var articles = 0
        repeat {
            let response = try await client.sync(since: cursor)
            try Merge.apply(response, storage: storage, in: modelContext)
            pulled += response.articles.count + response.highlights.count + response.deletions.count
            articles += response.articles.count
            cursor = response.cursor
            state.cursor = cursor
            try modelContext.save()
            await progress(.pulled(articles: articles, more: response.hasMore))
            if !response.hasMore { break }
        } while true
        return pulled
    }

    // MARK: Content

    /// Downloads bodies (and their images) for ready articles that have none
    /// or whose content changed on the server. Unread and liked first.
    public func downloadPendingContent(limit: Int) async throws -> Int {
        var descriptor = FetchDescriptor<Article>(
            predicate: #Predicate { $0.status == "ready" },
            sortBy: [SortDescriptor(\.savedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 500
        let candidates = try modelContext.fetch(descriptor)
            .filter(\.needsContentDownload)
            .sorted { !$0.archived && $1.archived }
            .prefix(limit)
        var downloaded = 0
        for article in candidates {
            try Task.checkCancellation()
            do {
                try await downloadContent(articleID: article.id, waitForImages: true)
                downloaded += 1
            } catch let error as APIError where error.isTransient {
                throw error
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                continue
            }
        }
        return downloaded
    }

    /// Fetches one article's body and highlights and stores them. Returns as
    /// soon as the text is on disk; the images follow (`downloadImages`) so
    /// the reader can open immediately, pulling any missing image from the
    /// network until the offline copy is in.
    public func downloadContent(articleID: String, waitForImages: Bool = false) async throws {
        let client = client
        let dto = try await client.article(id: articleID)
        guard let html = dto.contentHTML else { return }
        guard let article = try modelContext.article(id: articleID) else { return }
        try storage.writeContent(html, articleID: articleID)
        article.apply(dto)
        article.downloadedContentVersion = dto.contentVersion ?? "unversioned"
        article.contentDownloadedAt = Date()
        article.imagesDownloaded = false
        try modelContext.save()

        if waitForImages {
            await downloadImages(articleID: articleID, html: html, thumbnailURL: article.thumbnailURL)
        } else {
            Task { await downloadImages(articleID: articleID, html: html, thumbnailURL: article.thumbnailURL) }
        }
    }

    private func downloadImages(articleID: String, html: String, thumbnailURL: String?) async {
        let client = client
        let manifest = storage.imageManifest(articleID: articleID)
        var urls = ArticleStorage.imageURLs(in: html)
        if let thumbnailURL, let url = URL(string: thumbnailURL) {
            urls.append(url)
        }
        var allDone = true
        await withTaskGroup(of: (URL, Data?).self) { group in
            for url in urls where manifest[url.absoluteString] == nil {
                group.addTask { (url, try? await client.download(url)) }
            }
            for await (url, data) in group {
                if let data {
                    try? storage.writeImage(data, remoteURL: url, articleID: articleID)
                } else {
                    allDone = false
                }
            }
        }
        if let article = try? modelContext.article(id: articleID) {
            article.imagesDownloaded = allDone
            try? modelContext.save()
        }
    }

    // MARK: Account

    public func resetLocalData() throws {
        try Store.reset(modelContext)
        storage.deleteAll()
        inbox.deleteAll()
    }
}

/// Runs the engine on a queue of its own. SwiftData's default executor runs
/// it on the thread that calls or resumes it: the main thread, for a call from
/// the UI and for everything after a progress report.
private final class QueueModelExecutor: SerialModelExecutor, @unchecked Sendable {
    let modelContext: ModelContext
    private let queue = DispatchQueue(label: "com.texthyper.sync", qos: .userInitiated)

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func enqueue(_ job: consuming ExecutorJob) {
        let job = UnownedJob(job)
        queue.async { job.runSynchronously(on: self.asUnownedSerialExecutor()) }
    }
}
