import AppIntents
import Sentry
import SwiftData
import SwiftUI
import TexthyperKit

/// Client key for the killbridge/texthyper-ios Sentry project. A DSN is
/// publishable (safe to ship in the binary).
private let sentryDSN = "https://b83a9df5a25956ff9a31963a5ecec017@o4506794798546944.ingest.us.sentry.io/4512585235169280"

@main
struct TexthyperApp: App {
    @State private var model: AppModel
    @State private var readerSettings = ReaderSettings()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // First thing, so crashes in the rest of init() are caught too.
        SentrySDK.start { options in
            options.dsn = sentryDSN
            options.sendDefaultPii = false
            #if DEBUG
                options.environment = "debug"
                options.enabled = false
            #else
                options.environment = "production"
            #endif
            // Crash and hang diagnostics from MetricKit, symbolicated by Sentry.
            options.enableMetricKit = true
            // Errors only; no performance tracing.
            options.tracesSampleRate = 0
        }
        // Hangs count only while the app is on screen. Sentry takes an app
        // launched for a background refresh to be in the foreground, and
        // reports it as hanging for as long as the system suspends it.
        // MetricKit alone misses a frozen app that is force quit. Not from
        // scenePhase: SwiftUI can't deliver it while the main thread is stuck.
        SentrySDK.pauseAppHangTracking()
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { _ in
            SentrySDK.resumeAppHangTracking()
        }
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { _ in
            SentrySDK.pauseAppHangTracking()
        }

        let model = AppModel()
        _model = State(initialValue: model)
        // Siri, Spotlight and Shortcuts run their intents against the same model.
        AppDependencyManager.shared.add(dependency: model)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(readerSettings)
                // The reader's theme sets light or dark for the whole app, so
                // the list doesn't flip when coming back from an article.
                .preferredColorScheme(readerSettings.preferredColorScheme)
                .modelContainer(model.container)
                .task {
                    await model.syncIfSignedIn()
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task { await model.syncIfSignedIn() }
                    } else if phase == .background {
                        model.scheduleBackgroundSync()
                    }
                }
        }
        .backgroundTask(.appRefresh(AppModel.backgroundSyncTaskID)) {
            await model.backgroundSync()
        }
    }
}
