import SwiftUI
import TexthyperKit

/// Shown while the server is still getting an article's text. Keeps asking
/// for as long as it is on screen; the reader loads the text when it arrives.
struct PendingArticleView: View {
    let article: Article
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isSlow = false

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            var waited = 0
            var pause = 2
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(pause))
                guard !Task.isCancelled else { return }
                // Its own task: this one is cancelled the moment the text is
                // in, and a sync shouldn't stop halfway.
                await Task { await model.syncIfSignedIn() }.value
                waited += pause
                isSlow = isSlow || waited > 45
                pause = min(pause + 1, isSlow ? 30 : 10)
            }
        }
    }

    private var content: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
                .padding(.bottom, 6)
            Text(article.title)
                .font(.literata(22, relativeTo: .title2).weight(.semibold))
                .lineLimit(3)
            Text(message)
                .foregroundStyle(.secondary)
            if let url = URL(string: article.url) {
                Button("Open Original") { openURL(url) }
                    .padding(.top, 6)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 320)
        .padding(24)
    }

    private var message: String {
        if model.isOffline {
            "You're offline. The article will load when you're back online."
        } else if isSlow {
            "This page is taking longer than usual. It will still load here by itself."
        } else {
            "Getting the article. It will load here by itself."
        }
    }
}
