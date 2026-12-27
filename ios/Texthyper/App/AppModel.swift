import BackgroundTasks
import Foundation
import Observation
import SwiftData
import TexthyperKit
import UIKit
import WidgetKit

/// The app's one shared object: account, store, sync engine and the status
/// the UI shows for them.
@MainActor
@Observable
final class AppModel {
    static let backgroundSyncTaskID = "com.texthyper.app.sync"

    let settings = ServerSettings()
    let container: ModelContainer
    let storage = ArticleStorage()
    let engine: SyncEngine
    let speaker = ArticleSpeaker()
    /// An article to open, asked for from outside the app (Spotlight, Siri, a shortcut).
    var openRequest: OpenRequest?

    /// A build for testers, which says so and asks for feedback.
    let isBeta: Bool
    private(set) var isSignedIn: Bool
    private(set) var isSyncing = false
    var lastSyncError: String?
    private(set) var lastSyncedAt: Date?
    /// The running sync is the account's first: the library is still coming in.
    private(set) var isFirstSync = false
    /// The running sync's download of changes; nil when no sync is running,
    /// or once it has moved on to article bodies.
    private(set) var pullProgress: PullProgress?

    struct PullProgress: Equatable {
        var articles = 0
        /// Worth showing: the first sync, or one with more than a page to
        /// pull. The quick syncs after every edit stay quiet.
        var isLong: Bool
    }

    var serverMode: ServerSettings.Mode {
        didSet { settings.mode = serverMode }
    }

    /// Goes up after any context saves, the sync engine's included. Views
    /// that summarize the whole library recompute from it in the background
    /// instead of observing every article.
    private(set) var storeRevision = 0

    @ObservationIgnored var pendingSyncTask: Task<Void, Never>?
    /// Syncs that follow from another one. Not `pendingSyncTask`, which every
    /// edit cancels.
    @ObservationIgnored private var followUpTask: Task<Void, Never>?
    /// The share extension saved something while a sync was running.
    @ObservationIgnored private var syncAgain = false
    @ObservationIgnored private var extractionChecks = 0
    @ObservationIgnored private var didSaveObserver: (any NSObjectProtocol)?

    /// `--open <article id>` opens straight into an article (debug builds).
    let initialArticleID: String?

    init() {
        container = (try? Store.sharedContainer()) ?? Self.recoverContainer()
        let settings = settings
        var initialArticleID: String?
        // Set when building (project.yml), not read from the sandbox receipt:
        // App Review runs in the sandbox too, and turns down betas.
        var isBeta = Bundle.main.object(forInfoDictionaryKey: "ReleaseChannel") as? String == "Beta"
        #if DEBUG
            // `--fixtures` runs against the bundled demo account (`--fixtures screenshots`
            // against the one the App Store screenshots use); `--reset` wipes local data first.
            let arguments = CommandLine.arguments
            if arguments.contains("--reset") {
                try? Store.reset(ModelContext(container))
                ArticleStorage().deleteAll()
                SavedInbox().deleteAll()
                UserDefaults.standard.removeObject(forKey: "reader.listBeside")
            }
            if let index = arguments.firstIndex(of: "--fixtures") {
                settings.mode = .fixtures
                let next = arguments.indices.contains(index + 1) ? arguments[index + 1] : ""
                settings.fixtureAccount = next.isEmpty || next.hasPrefix("--") ? "account" : next
            }
            // `--server <url>` points a debug build at a Rails server; `--sign-out` forgets the token.
            if let index = arguments.firstIndex(of: "--server"), index + 1 < arguments.count, let url = URL(string: arguments[index + 1]) {
                settings.mode = .server
                settings.serverURL = url
            }
            if arguments.contains("--sign-out") {
                settings.signOut()
            }
            if let index = arguments.firstIndex(of: "--open"), index + 1 < arguments.count {
                initialArticleID = arguments[index + 1]
            }
            // `--beta` shows what testers see.
            if arguments.contains("--beta") { isBeta = true }
            if arguments.contains("--hitches") {
                HitchMonitor.shared.start()
            }
        #endif
        self.initialArticleID = initialArticleID
        self.isBeta = isBeta
        engine = SyncEngine(modelContainer: container, storage: storage) { settings.makeClient() }
        isSignedIn = settings.isSignedIn
        serverMode = settings.mode
        lastSyncedAt = (try? ModelContext(container).syncState().lastSyncedAt) ?? nil
        // Posted on the saving context's queue. Hop to the main actor without
        // waiting: a `.main` operation queue would block the sync engine's
        // save on the main thread, which may itself be waiting on that context.
        didSaveObserver = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: nil) { [weak self] _ in
            Task { @MainActor in self?.storeRevision += 1 }
        }
        SavedInbox.observe { [weak self] in
            Task { @MainActor in await self?.receiveSaves() }
        }
        wireSpeaker()
    }

    /// A store from an older schema we can't open: start over, the server has everything.
    private static func recoverContainer() -> ModelContainer {
        let url = AppGroup.containerURL.appending(path: "Texthyper.store")
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(filePath: url.path() + suffix))
        }
        ArticleStorage().deleteAll()
        do {
            return try Store.sharedContainer()
        } catch {
            fatalError("Cannot open the local store: \(error)")
        }
    }

    var client: any APIClient { settings.makeClient() }

    // MARK: Account

    /// Step one of signing in: the address gets a code by email, from the
    /// server named on the sign-in screen.
    func requestLoginCode(email: String, server: String) async throws {
        if serverMode == .server {
            try settings.useServer(at: server)
        }
        try await client.requestLoginCode(email: email)
    }

    /// Step two: the code from the email.
    func signIn(email: String, code: String) async throws {
        let token = try await client.signIn(email: email, code: code, deviceName: await Self.deviceName())
        settings.token = token
        settings.accountEmail = email
        isSignedIn = true
        await sync()
    }

    func signOut() async {
        let client = client
        Task.detached { try? await client.signOut() }
        await forgetAccount()
    }

    func requestDeletionCode() async throws {
        try await client.requestDeletionCode()
    }

    /// Throws, leaving the device signed in, when the server refuses or can't be reached.
    func deleteAccount(code: String) async throws {
        try await client.deleteAccount(code: code)
        await forgetAccount()
    }

    private func forgetAccount() async {
        pendingSyncTask?.cancel()
        followUpTask?.cancel()
        syncAgain = false
        settings.signOut()
        isSignedIn = false
        lastSyncedAt = nil
        lastSyncError = nil
        speaker.stop()
        try? await engine.resetLocalData()
        WidgetCenter.shared.reloadAllTimelines()
        await SpotlightIndexer.shared.removeAll()
    }

    private static func deviceName() async -> String {
        UIDevice.current.name
    }

    // MARK: Sync

    func syncIfSignedIn() async {
        guard isSignedIn else { return }
        try? await engine.mergeInbox()
        await sync()
    }

    private func receiveSaves() async {
        if isSyncing { syncAgain = true }
        await syncIfSignedIn()
    }

    func sync() async {
        guard !isSyncing else { return }
        isSyncing = true
        isFirstSync = lastSyncedAt == nil
        pullProgress = PullProgress(isLong: isFirstSync)
        defer {
            isSyncing = false
            pullProgress = nil
            if syncAgain {
                syncAgain = false
                followUp(after: 0)
            }
        }
        let outcome = await engine.sync { [weak self] progress in
            self?.apply(progress)
        }
        guard !outcome.cancelled else { return }
        if let error = outcome.error {
            lastSyncError = error
            if error == APIError.unauthorized.localizedDescription {
                settings.signOut()
                isSignedIn = false
            }
        } else {
            lastSyncError = nil
            lastSyncedAt = Date()
            checkExtraction(outcome)
            WidgetCenter.shared.reloadAllTimelines()
            let container = container
            Task.detached(priority: .utility) { await SpotlightIndexer.shared.update(from: container) }
        }
    }

    /// Fetches a just saved article's text as soon as the server has it,
    /// asking less often the longer it takes.
    private func checkExtraction(_ outcome: SyncOutcome) {
        guard outcome.awaitsExtraction else {
            extractionChecks = 0
            return
        }
        extractionChecks += 1
        followUp(after: min(30, pow(2, Double(extractionChecks))))
    }

    private func followUp(after delay: TimeInterval) {
        followUpTask?.cancel()
        followUpTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            await self?.syncIfSignedIn()
        }
    }

    private func apply(_ progress: SyncProgress) {
        switch progress {
        case let .pulled(articles, more):
            pullProgress?.articles = articles
            if more { pullProgress?.isLong = true }
        case .downloadingContent:
            // The library is current; bodies follow quietly in the background.
            pullProgress = nil
            lastSyncError = nil
            lastSyncedAt = Date()
        }
    }

    /// The last sync failed because the device is offline, as opposed to the server not answering.
    var isOffline: Bool {
        lastSyncError == APIError.offline.localizedDescription
    }

    /// Fetch one article's body now (opening an article that hasn't downloaded yet).
    func downloadContent(articleID: String) async throws {
        try await engine.downloadContent(articleID: articleID)
    }

    func scheduleBackgroundSync() {
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundSyncTaskID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    func backgroundSync() async {
        scheduleBackgroundSync()
        await syncIfSignedIn()
    }
}
