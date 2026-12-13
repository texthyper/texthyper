import SwiftUI
import TexthyperKit

/// The article's key points, made when asked for: from the reader's menu,
/// where they don't show at the top of every article.
struct KeyPointsView: View {
    let articleID: String
    let title: String
    let text: ArticleText
    let contentVersion: String
    let onAsk: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var points: KeyPoints?
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(title).font(.headline)
                    if let points {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(points.points, id: \.self) { point in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text("•")
                                    Text(point).textSelection(.enabled)
                                }
                            }
                        }
                        if points.partial {
                            Text("From the opening of the article.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Button("Ask About This Article", systemImage: "sparkles", action: onAsk)
                            .buttonStyle(.glass)
                    } else if let failure {
                        Text(failure).foregroundStyle(.secondary)
                        Button("Try Again") {
                            self.failure = nil
                            Task { await load() }
                        }
                        .buttonStyle(.glass)
                    } else {
                        ProgressView().controlSize(.small)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
            }
            .navigationTitle("Key Points")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { await load() }
    }

    /// Made once per version of the text and kept with the offline copy.
    private func load() async {
        if let cached = model.storage.keyPoints(articleID: articleID, contentVersion: contentVersion) {
            points = cached
            return
        }
        do {
            let made = try await ArticleAssistant.keyPoints(for: text, title: title, contentVersion: contentVersion)
            try? model.storage.writeKeyPoints(made, articleID: articleID)
            points = made
        } catch {
            failure = ArticleAssistant.message(for: error)
        }
    }
}
