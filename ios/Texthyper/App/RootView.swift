import SwiftUI
import TexthyperKit

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("sawBetaWelcome") private var sawBetaWelcome = false
    @State private var showingBetaWelcome = false
    @AppStorage("whatsNewSeenVersion") private var whatsNewSeenVersion: String?
    @AppStorage("reviewRatedAt") private var reviewRatedAt: Double = 0
    @State private var showingWhatsNew = false
    #if DEBUG
        /// `--how-to-save` opens the how-to straight away (screenshots, trying it out).
        @State private var showingHowToSave = CommandLine.arguments.contains("--how-to-save")
    #endif

    var body: some View {
        Group {
            if model.isSignedIn {
                MainSplitView()
            } else {
                SignInView()
            }
        }
        // Once signed in: it points at a button above the articles.
        .onChange(of: model.isBeta && model.isSignedIn, initial: true) { _, ready in
            if ready, !sawBetaWelcome { showingBetaWelcome = true }
        }
        .sheet(isPresented: $showingBetaWelcome) {
            sawBetaWelcome = true
        } content: {
            BetaWelcomeView()
        }
        .task { showWhatsNewIfDue() }
        .fullScreenCover(isPresented: $showingWhatsNew) {
            WhatsNewView(
                release: WhatsNew.release,
                asksForReview: WhatsNew.asksForReview(lastRatedAt: reviewRatedAt > 0 ? Date(timeIntervalSince1970: reviewRatedAt) : nil),
                record: record
            )
        }
        #if DEBUG
        .fullScreenCover(isPresented: $showingHowToSave) { HowToSaveView() }
        #endif
    }

    /// At launch only, and only for someone already signed in: a new reader
    /// has nothing to compare with, so their first launch counts as seen.
    /// Never on the launch that shows the beta welcome.
    private func showWhatsNewIfDue() {
        let release = WhatsNew.release.version
        #if DEBUG
            // `--whats-new` shows it whatever the version (screenshots, trying it out).
            if CommandLine.arguments.contains("--whats-new") {
                showingWhatsNew = true
                return
            }
        #endif
        guard model.isSignedIn else {
            whatsNewSeenVersion = release
            return
        }
        guard !(model.isBeta && !sawBetaWelcome) else { return }
        if WhatsNew.isDue(release: release, appVersion: WhatsNew.appVersion, seenVersion: whatsNewSeenVersion) {
            whatsNewSeenVersion = release
            showingWhatsNew = true
        }
    }

    private func record(_ prompt: PromptEvent.Prompt, _ name: PromptEvent.Name) {
        let client = model.client
        Task {
            try? await client.recordPromptEvent(PromptEvent(prompt: prompt, name: name, appVersion: WhatsNew.appVersion))
        }
    }
}
