import AppIntents
import CoreSpotlight
import Foundation
import SwiftData
import TexthyperKit

/// Keeps Spotlight's copy of the library in step with the store: after each
/// sync it indexes what changed since the last pass and removes what is gone.
/// What was indexed, and at which `updatedAt`, is kept in a file beside the
/// store, so a 7,000-article library is indexed once, not on every sync.
actor SpotlightIndexer {
    static let shared = SpotlightIndexer()

    private struct Indexed: Codable {
        var articles: [String: Date] = [:]
        var highlights: [String: Date] = [:]
    }

    private let stateURL = AppGroup.containerURL.appending(path: "spotlight-index.json")
    // CSSearchableIndex is thread-safe but not marked Sendable.
    private nonisolated(unsafe) let index = CSSearchableIndex.default()

    /// Goes up on sign-out, so a pass that was waiting on the index when
    /// it happened doesn't write back what it had indexed.
    private var generation = 0

    func update(from container: ModelContainer) async {
        guard CSSearchableIndex.isIndexingAvailable() else { return }
        let started = generation
        var state = load()
        let context = ModelContext(container)
        guard let articles = try? context.fetch(FetchDescriptor<Article>()),
              let highlights = try? context.fetch(FetchDescriptor<Highlight>())
        else { return }

        let titles = Dictionary(articles.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        let changedArticles = articles.filter { !$0.id.hasPrefix(Highlight.localIDPrefix) && state.articles[$0.id] != $0.updatedAt }
        let changedHighlights = highlights.filter { !$0.isLocalOnly && state.highlights[$0.id] != $0.updatedAt }
        let goneArticles = Set(state.articles.keys).subtracting(articles.map(\.id))
        let goneHighlights = Set(state.highlights.keys).subtracting(highlights.map(\.id))

        do {
            for batch in changedArticles.chunked(500) {
                try await index.indexAppEntities(batch.map(ArticleEntity.init))
                for article in batch {
                    state.articles[article.id] = article.updatedAt
                }
            }
            for batch in changedHighlights.chunked(500) {
                try await index.indexAppEntities(batch.map { HighlightEntity($0, articleTitle: titles[$0.articleID] ?? "") })
                for highlight in batch {
                    state.highlights[highlight.id] = highlight.updatedAt
                }
            }
            if !goneArticles.isEmpty {
                try await index.deleteAppEntities(identifiedBy: Array(goneArticles), ofType: ArticleEntity.self)
                for id in goneArticles {
                    state.articles[id] = nil
                }
            }
            if !goneHighlights.isEmpty {
                try await index.deleteAppEntities(identifiedBy: Array(goneHighlights), ofType: HighlightEntity.self)
                for id in goneHighlights {
                    state.highlights[id] = nil
                }
            }
        } catch {
            // Partly done is kept; the next sync carries on from there.
        }
        if generation == started { save(state) }
    }

    /// Signing out takes the library out of Spotlight.
    func removeAll() async {
        generation += 1
        try? await index.deleteAppEntities(ofType: ArticleEntity.self)
        try? await index.deleteAppEntities(ofType: HighlightEntity.self)
        try? FileManager.default.removeItem(at: stateURL)
    }

    private func load() -> Indexed {
        guard let data = try? Data(contentsOf: stateURL) else { return Indexed() }
        return (try? JSONDecoder().decode(Indexed.self, from: data)) ?? Indexed()
    }

    private func save(_ state: Indexed) {
        try? JSONEncoder().encode(state).write(to: stateURL, options: .atomic)
    }
}

private extension Array {
    func chunked(_ size: Int) -> [ArraySlice<Element>] {
        stride(from: 0, to: count, by: size).map { self[$0 ..< Swift.min($0 + size, count)] }
    }
}
