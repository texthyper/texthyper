import AppIntents
import Foundation
import SwiftData
import TexthyperKit

/// "Save to Texthyper": a link from Shortcuts, Siri or the share sheet of
/// any app that hands over a URL. Saved the way the share extension saves,
/// then uploaded before the intent returns when the network allows.
struct SaveArticleIntent: AppIntent {
    static let title: LocalizedStringResource = "Save to Texthyper"
    static let description = IntentDescription("Saves a web page to your Texthyper library to read later.")

    @Parameter(title: "Address", description: "The web page to save.")
    var url: URL

    @Dependency private var model: AppModel

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$url) to Texthyper")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard model.isSignedIn else { throw TexthyperIntentError.signedOut }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw TexthyperIntentError.notAWebPage
        }
        model.saveURL(url)
        await model.sync()
        return .result(dialog: "Saved to Texthyper.")
    }
}

/// Opens an article from Spotlight, Siri or a shortcut.
struct OpenArticleIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Article"
    static let description = IntentDescription("Opens an article from your Texthyper library.")

    @Parameter(title: "Article")
    var target: ArticleEntity

    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult {
        model.open(articleID: target.id)
        return .result()
    }
}

/// Opens the article a highlight is in, at that passage.
struct OpenHighlightIntent: OpenIntent {
    static let title: LocalizedStringResource = "Open Highlight"
    static let description = IntentDescription("Opens the article a highlight is in, at the highlight.")

    @Parameter(title: "Highlight")
    var target: HighlightEntity

    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult {
        model.open(articleID: target.articleID, highlightID: target.id)
        return .result()
    }
}

/// "Read my next article": the newest unread article in Home, read aloud,
/// without opening the app (Siri on AirPods, CarPlay, the Action button).
struct ListenToNextArticleIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Read My Next Article"
    static let description = IntentDescription("Reads the next article in your Texthyper reading list aloud.")

    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard model.isSignedIn else { throw TexthyperIntentError.signedOut }
        guard let article = try model.nextArticle() else { throw TexthyperIntentError.nothingToRead }
        try await model.listen(to: article)
        return .result(dialog: "Reading \(article.title).")
    }
}

/// Reads one article aloud.
struct ListenToArticleIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Read Article Aloud"
    static let description = IntentDescription("Reads an article from your Texthyper library aloud.")

    @Parameter(title: "Article")
    var article: ArticleEntity

    @Dependency private var model: AppModel

    static var parameterSummary: some ParameterSummary {
        Summary("Read \(\.$article) aloud")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let stored = try model.container.mainContext.article(id: article.id) else { throw TexthyperIntentError.nothingToRead }
        try await model.listen(to: stored)
        return .result()
    }
}

enum TexthyperIntentError: Error, CustomLocalizedStringResourceConvertible {
    case signedOut
    case notAWebPage
    case nothingToRead
    case notDownloaded

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .signedOut: "Sign in to Texthyper first."
        case .notAWebPage: "That isn't a web page address."
        case .nothingToRead: "There's nothing left to read in your Texthyper list."
        case .notDownloaded: "That article's text isn't on this device yet. Open Texthyper to download it."
        }
    }
}

struct TexthyperShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ListenToNextArticleIntent(),
            phrases: [
                "Read my next article in \(.applicationName)",
                "Read my next \(.applicationName) article",
                "Play my next article in \(.applicationName)",
                "Listen to \(.applicationName)",
            ],
            shortTitle: "Read Next Article",
            systemImageName: "headphones"
        )
        AppShortcut(
            intent: SaveArticleIntent(),
            phrases: [
                "Save to \(.applicationName)",
                "Save this to \(.applicationName)",
                "Save a link to \(.applicationName)",
            ],
            shortTitle: "Save to Texthyper",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: OpenArticleIntent(),
            phrases: [
                "Open \(\.$target) in \(.applicationName)",
                "Find an article in \(.applicationName)",
            ],
            shortTitle: "Open Article",
            systemImageName: "doc.text"
        )
    }
}
