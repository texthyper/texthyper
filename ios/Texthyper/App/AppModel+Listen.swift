import Foundation
import SwiftData
import TexthyperKit

/// Reading aloud, and opening articles from outside the app (Spotlight,
/// Siri, Shortcuts).
extension AppModel {
    /// The top of the reading list: the newest ready article in Home not
    /// read to the end.
    func nextArticle() throws -> Article? {
        var descriptor = FetchDescriptor<Article>(
            predicate: #Predicate { !$0.archived && $0.status == "ready" && $0.progressFraction < 0.95 },
            sortBy: [SortDescriptor(\.savedAt, order: .reverse)]
        )
        descriptor.fetchLimit = 1
        return try container.mainContext.fetch(descriptor).first
    }

    /// Reads the article aloud, downloading its text first if it isn't on
    /// the device yet.
    func listen(to article: Article) async throws {
        if !storage.hasContent(articleID: article.id) {
            try? await downloadContent(articleID: article.id)
        }
        guard let text = storage.text(articleID: article.id), !text.paragraphs.isEmpty else {
            throw TexthyperIntentError.notDownloaded
        }
        speaker.play(articleID: article.id, title: article.title, site: article.domain, text: text, from: article.progressFraction)
    }

    /// Reading aloud moves the reading position along with it, never back.
    func wireSpeaker() {
        speaker.onProgress = { [weak self] articleID, fraction in
            guard let self, let article = try? container.mainContext.article(id: articleID), fraction > article.progressFraction else { return }
            saveProgress(article, fraction: fraction, position: nil)
        }
    }

    func open(articleID: String, highlightID: String? = nil) {
        openRequest = OpenRequest(articleID: articleID, highlightID: highlightID)
    }

    struct OpenRequest: Equatable {
        let id = UUID()
        let articleID: String
        let highlightID: String?
    }
}
