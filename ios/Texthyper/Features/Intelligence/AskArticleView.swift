import FoundationModels
import SwiftUI
import TexthyperKit

/// Questions about the open article, answered by Apple Intelligence from
/// the article alone. Follow-up questions keep the conversation.
struct AskArticleView: View {
    let articleID: String
    let title: String

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var session: LanguageModelSession?
    @State private var partial = false
    @State private var exchanges: [Exchange] = []
    @State private var question = ""
    @State private var answering: Task<Void, Never>?
    @FocusState private var focused: Bool

    private struct Exchange: Identifiable {
        let id = UUID()
        let question: String
        var answer = ""
        var failed = false
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if exchanges.isEmpty {
                            intro
                        }
                        ForEach(exchanges) { exchange in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(exchange.question)
                                    .font(.headline)
                                if exchange.answer.isEmpty, !exchange.failed {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Text(exchange.answer)
                                        .foregroundStyle(exchange.failed ? .secondary : .primary)
                                        .textSelection(.enabled)
                                }
                            }
                            .id(exchange.id)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                }
                .onChange(of: exchanges.last?.answer) { _, _ in
                    if let last = exchanges.last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle("Ask")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task { await prepare() }
        .onDisappear { answering?.cancel() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(partial
                ? "Answers come from the opening of this article, which is too long to read whole here."
                : "Ask anything about this article. Answers come from its text, on your device or Apple's Private Cloud Compute.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Ask about this article", text: $question, axis: .vertical)
                .lineLimit(1 ... 4)
                .focused($focused)
                .submitLabel(.send)
                .onSubmit(ask)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
            Button(action: ask) {
                Image(systemName: "arrow.up")
                    .fontWeight(.semibold)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .disabled(!canAsk)
            .accessibilityLabel("Ask")
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    private var canAsk: Bool {
        session != nil && answering == nil && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func prepare() async {
        guard session == nil, let text = model.storage.text(articleID: articleID) else { return }
        let prepared = await ArticleAssistant.session(for: text, title: title)
        session = prepared.session
        partial = prepared.partial
        prepared.session.prewarm()
        focused = true
    }

    private func ask() {
        guard canAsk, let session else { return }
        let asked = question.trimmingCharacters(in: .whitespacesAndNewlines)
        question = ""
        exchanges.append(Exchange(question: asked))
        let index = exchanges.count - 1
        answering = Task {
            defer { answering = nil }
            do {
                for try await partial in session.streamResponse(to: asked) {
                    exchanges[index].answer = partial.content
                }
            } catch is CancellationError {
            } catch {
                exchanges[index].answer = ArticleAssistant.message(for: error)
                exchanges[index].failed = true
            }
        }
    }
}
