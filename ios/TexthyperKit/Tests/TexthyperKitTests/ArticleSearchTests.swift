import Foundation
import SwiftData
import Testing
@testable import TexthyperKit

struct ArticleSearchTests {
    @Test func searchRunsInTheStoreAndCombinesWithASectionFilter() async throws {
        let container = try Store.inMemoryContainer()
        let context = ModelContext(container)
        try Merge.apply(await FixtureStore().sync(since: nil), storage: nil, in: context)
        try context.save()

        let search = Article.matching("THOREAU")
        #expect(try context.fetch(FetchDescriptor(predicate: search)).map(\.title) == ["Reading"])
        #expect(try context.fetchCount(FetchDescriptor(predicate: Article.matching("wikisource.org"))) == 4)

        let unarchived = #Predicate<Article> { !$0.archived }
        let both = #Predicate<Article> { unarchived.evaluate($0) && search.evaluate($0) }
        #expect(try context.fetchCount(FetchDescriptor(predicate: both)) == 1)
        let archived = #Predicate<Article> { $0.archived }
        let neither = #Predicate<Article> { archived.evaluate($0) && search.evaluate($0) }
        #expect(try context.fetchCount(FetchDescriptor(predicate: neither)) == 0)
    }
}
