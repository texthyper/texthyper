import NaturalLanguage
import SwiftUI
import TexthyperKit
import Translation

/// The article in the reader's language, translated on the device by
/// Apple's Translation framework, paragraph by paragraph as it goes. The
/// system offers to download the languages the first time.
struct TranslatedArticleView: View {
    let title: String
    let text: ArticleText
    let source: Locale.Language

    @Environment(\.dismiss) private var dismiss
    @State private var configuration: TranslationSession.Configuration?
    @State private var translated: [Int: String] = [:]
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(translated[0] ?? title)
                        .font(.custom("Literata", size: 26, relativeTo: .title).weight(.semibold))
                    Text("Translated from \(Locale.current.localizedString(forLanguageCode: source.languageCode?.identifier ?? "") ?? "another language") on this device")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let failure {
                        Text(failure).foregroundStyle(.secondary)
                    }
                    ForEach(Array(text.paragraphs.enumerated()), id: \.offset) { index, paragraph in
                        Text(translated[index + 1] ?? paragraph)
                            .font(.custom("Literata", size: 18, relativeTo: .body))
                            .lineSpacing(5)
                            .foregroundStyle(translated[index + 1] == nil ? .secondary : .primary)
                            .textSelection(.enabled)
                    }
                }
                .frame(maxWidth: 640, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Translation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear { configuration = TranslationSession.Configuration(source: source, target: nil) }
        .translationTask(configuration) { session in
            await translate(with: session)
        }
    }

    private func translate(with session: TranslationSession) async {
        let requests = ([title] + text.paragraphs).enumerated().map {
            TranslationSession.Request(sourceText: $1, clientIdentifier: String($0))
        }
        do {
            for try await response in session.translate(batch: requests) {
                if let index = response.clientIdentifier.flatMap(Int.init) {
                    translated[index] = response.targetText
                }
            }
        } catch {
            failure = "Couldn't translate this article: \(error.localizedDescription)"
        }
    }

    /// The article's language when it isn't one the reader reads, so the
    /// menu offers to translate it.
    static func foreignLanguage(of text: ArticleText) -> Locale.Language? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text.prefix(words: 300).string)
        guard let language = recognizer.dominantLanguage, language != .undetermined else { return nil }
        let code = language.rawValue
        let readable = Locale.preferredLanguages.compactMap { Locale.Language(identifier: $0).languageCode?.identifier }
        guard !readable.contains(where: { code.hasPrefix($0) }) else { return nil }
        return Locale.Language(identifier: code)
    }
}
