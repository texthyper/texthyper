import Foundation
import SwiftData
import Testing
@testable import TexthyperKit

struct ResurfacedHighlightTests {
    @Test func picksDistinctHighlightsWithTheirArticles() async throws {
        let context = ModelContext(try Store.inMemoryContainer())
        try Merge.apply(await FixtureStore().sync(since: nil), storage: nil, in: context)
        try context.save()
        let total = try context.fetchCount(FetchDescriptor<Highlight>())
        #expect(total > 3)

        let picked = try context.randomHighlights(count: 3)
        #expect(picked.count == 3)
        #expect(Set(picked.map(\.id)).count == 3)
        for item in picked {
            let highlight = try #require(try context.highlight(id: item.id))
            let article = try #require(try context.article(id: item.articleID))
            #expect(item.quote == highlight.quoteExact)
            #expect(item.articleTitle == article.title)
        }

        #expect(try context.randomHighlights(count: total + 5).count == total)
    }

    @Test func skipsHighlightsWhoseArticleIsGone() throws {
        let context = ModelContext(try Store.inMemoryContainer())
        let input = HighlightInput(
            quote: QuoteSelector(exact: "Orphan", prefix: "", suffix: ""),
            position: PositionSelector(start: 0, end: 6), contentVersion: "v1", color: "yellow", comment: nil
        )
        context.insert(Highlight(localID: "local-1", articleID: "missing", input: input))
        try context.save()
        #expect(try context.randomHighlights(count: 5).isEmpty)
    }

    @Test func linkOpensTheArticleAtTheHighlight() {
        let url = ArticleLink.url(articleID: "42", highlightID: "7")
        #expect(url.absoluteString == "texthyper://articles/42?highlight=7")
        #expect(ArticleLink.articleID(from: url) == "42")
        #expect(ArticleLink.highlightID(from: url) == "7")
        #expect(ArticleLink.highlightID(from: ArticleLink.url(articleID: "42")) == nil)
    }
}
