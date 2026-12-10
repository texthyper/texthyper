import AppIntents
import SwiftData
import SwiftUI
import TexthyperKit

@main
struct TexthyperApp: App {
    @State private var model: AppModel
    @State private var readerSettings = ReaderSettings()
    @Environment(\.scenePhase) private var scenePhase

    init() {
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
