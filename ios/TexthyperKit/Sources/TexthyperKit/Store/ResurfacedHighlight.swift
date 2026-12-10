import Foundation
import SwiftData

/// A highlight brought back from the library, with what the highlights
/// widget shows beside it. A plain value, so a widget timeline can hold it.
public struct ResurfacedHighlight: Codable, Hashable, Sendable {
    public var id: String
    public var articleID: String
    public var quote: String
    public var color: String
    public var articleTitle: String
    public var articleDomain: String

    public init(id: String, articleID: String, quote: String, color: String, articleTitle: String, articleDomain: String) {
        self.id = id
        self.articleID = articleID
        self.quote = quote
        self.color = color
        self.articleTitle = articleTitle
        self.articleDomain = articleDomain
    }

    public var link: URL { ArticleLink.url(articleID: articleID, highlightID: id) }
}

public extension ModelContext {
    /// Up to `count` highlights picked at random, each fetched on its own so
    /// a library of thousands is never loaded whole (the widget has little
    /// memory). Highlights whose article is gone are skipped.
    func randomHighlights(count: Int, using generator: inout some RandomNumberGenerator) throws -> [ResurfacedHighlight] {
        let total = try fetchCount(FetchDescriptor<Highlight>())
        guard total > 0, count > 0 else { return [] }
        let offsets = Array(0 ..< total).shuffled(using: &generator).prefix(count)
        return try offsets.compactMap { offset in
            var descriptor = FetchDescriptor<Highlight>(sortBy: [SortDescriptor(\.id)])
            descriptor.fetchOffset = offset
            descriptor.fetchLimit = 1
            guard let highlight = try fetch(descriptor).first,
                  let article = try article(id: highlight.articleID) else { return nil }
            return ResurfacedHighlight(
                id: highlight.id, articleID: article.id, quote: highlight.quoteExact,
                color: highlight.color, articleTitle: article.title, articleDomain: article.domain
            )
        }
    }

    func randomHighlights(count: Int) throws -> [ResurfacedHighlight] {
        var generator = SystemRandomNumberGenerator()
        return try randomHighlights(count: count, using: &generator)
    }
}
