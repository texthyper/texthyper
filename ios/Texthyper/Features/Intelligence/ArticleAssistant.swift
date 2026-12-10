import Foundation
import FoundationModels
import TexthyperKit

@Generable
struct GeneratedKeyPoints {
    @Guide(description: "The article's main points, each one short sentence of at most 25 words, in the order the article makes them.", .count(3 ... 5))
    var points: [String]
}

/// Apple's language model on the article: key points at the top, and
/// answers to questions about it. On the device for articles that fit its
/// context; on Private Cloud Compute for longer ones where that is
/// available, and from the opening of the article where it isn't. Nothing
/// goes to our server.
enum ArticleAssistant {
    static var isAvailable: Bool {
        SystemLanguageModel.default.isAvailable
    }

    /// The share of a model's context the article may take, leaving room
    /// for the instructions, the answer and a few follow-up questions.
    private static func budget(_ contextSize: Int) -> Int { contextSize * 55 / 100 }

    /// Whether the text fits the on-device model, counted in its tokens
    /// where the system can count them (iOS 26.4), else estimated from
    /// characters: about four per token in English, fewer in other
    /// languages, one in Chinese or Japanese.
    private static func fitsOnDevice(_ text: ArticleText) async -> Bool {
        let model = SystemLanguageModel.default
        if #available(iOS 26.4, *), let tokens = try? await model.tokenCount(for: text.string) {
            return tokens <= budget(model.contextSize)
        }
        return text.string.count <= budget(model.contextSize) * 2
    }

    /// The opening of the text that fits the on-device model.
    private static func onDeviceOpening(_ text: ArticleText) async -> ArticleText {
        var words = budget(SystemLanguageModel.default.contextSize) / 2
        var opening = text.prefix(words: words)
        while words > 200, await !fitsOnDevice(opening) {
            words = words * 3 / 4
            opening = text.prefix(words: words)
        }
        return opening
    }

    private static func instructions(for text: ArticleText, title: String, partial: Bool) -> String {
        """
        You help someone read an article they saved. Base everything only on the article below; \
        don't add facts it doesn't contain. Write in the language the article is written in. \
        Be plain and direct, without introductions like "The article says".
        \(partial ? "Only the opening of the article fits here; it continues after this.\n" : "")
        Title: \(title)

        \(text.string)
        """
    }

    /// A session with the article in its instructions, on the model it fits.
    static func session(for text: ArticleText, title: String) async -> (session: LanguageModelSession, partial: Bool) {
        if await fitsOnDevice(text) {
            return (LanguageModelSession(instructions: instructions(for: text, title: title, partial: false)), false)
        }
        if #available(iOS 27.0, *) {
            let cloud = PrivateCloudComputeLanguageModel()
            if cloud.isAvailable, !cloud.quotaUsage.isLimitReached,
               let size = try? await cloud.contextSize
            {
                // Words, not tokens: a third of the context stays well clear.
                let fitting = text.prefix(words: size / 3)
                let partial = fitting.wordCount < text.wordCount
                return (LanguageModelSession(model: cloud, instructions: instructions(for: fitting, title: title, partial: partial)), partial)
            }
        }
        let opening = await onDeviceOpening(text)
        return (LanguageModelSession(instructions: instructions(for: opening, title: title, partial: true)), true)
    }

    static func keyPoints(for text: ArticleText, title: String, contentVersion: String) async throws -> KeyPoints {
        let (session, partial) = await session(for: text, title: title)
        let response = try await session.respond(
            to: "List the key points of this article.",
            generating: GeneratedKeyPoints.self,
            options: GenerationOptions(temperature: 0.3)
        )
        return KeyPoints(contentVersion: contentVersion, points: response.content.points, partial: partial)
    }

    /// Why the model can't answer, in words for the reader.
    static func message(for error: any Error) -> String {
        if #available(iOS 27.0, *), let error = error as? LanguageModelError {
            switch error {
            case .contextSizeExceeded: return "This conversation got too long. Start a new one."
            case .guardrailViolation, .refusal: return "Apple Intelligence can't answer that about this article."
            case .unsupportedLanguageOrLocale: return "Apple Intelligence doesn't support this article's language yet."
            case .rateLimited: return "Apple Intelligence is busy. Try again in a moment."
            default: break
            }
        }
        if let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .exceededContextWindowSize: return "This conversation got too long. Start a new one."
            case .guardrailViolation, .refusal: return "Apple Intelligence can't answer that about this article."
            case .unsupportedLanguageOrLocale: return "Apple Intelligence doesn't support this article's language yet."
            case .rateLimited: return "Apple Intelligence is busy. Try again in a moment."
            case .assetsUnavailable: return "Apple Intelligence is still getting ready on this device."
            default: break
            }
        }
        return "Apple Intelligence couldn't answer. Try again."
    }
}
