import SwiftUI
import TexthyperKit

struct RootView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("sawBetaWelcome") private var sawBetaWelcome = false
    @State private var showingBetaWelcome = false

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
    }
}
