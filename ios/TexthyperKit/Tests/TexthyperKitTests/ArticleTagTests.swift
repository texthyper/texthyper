import Foundation
import SwiftData
import Testing
@testable import TexthyperKit

struct ArticleTagTests {
    @Test func findsArticlesByWholeTagInTheStore() throws {
        let container = try Store.inMemoryContainer()
        let context = ModelContext(container)
        for (title, tags) in [("Swift", ["swift", "to read"]), ("SwiftUI", ["swiftui"]), ("Korean", ["읽기", "Müller"]), ("Untagged", [])] {
            context.insert(article(title, tags: tags))
        }
        try context.save()

        #expect(try titles(tagged: "swift", in: container) == ["Swift"])
        #expect(try titles(tagged: "to read", in: container) == ["Swift"])
        #expect(try titles(tagged: "read", in: container).isEmpty)
        #expect(try titles(tagged: "읽기", in: container) == ["Korean"])
        #expect(try titles(tagged: "Müller", in: container) == ["Korean"])
    }

    @Test func changingTagsMovesTheArticleBetweenThem() throws {
        let container = try Store.inMemoryContainer()
        let context = ModelContext(container)
        let article = article("Essay", tags: ["before"])
        context.insert(article)
        try LocalChanges.patch(article, ArticlePatch(tags: ["after"]), in: context)

        #expect(try titles(tagged: "before", in: container).isEmpty)
        #expect(try titles(tagged: "after", in: container) == ["Essay"])
    }

    @Test func indexesArticlesStoredBeforeTheIndex() async throws {
        let container = try Store.inMemoryContainer()
        let context = ModelContext(container)
        let article = article("Old", tags: ["kept"])
        article.tagIndex = nil
        context.insert(article)
        try context.save()
        #expect(try titles(tagged: "kept", in: container).isEmpty)

        let engine = SyncEngine(modelContainer: container, storage: .temporary()) { FixtureAPIClient() }
        _ = await engine.sync(contentLimit: 0)
        #expect(try titles(tagged: "kept", in: container) == ["Old"])
    }

    private func article(_ title: String, tags: [String]) -> Article {
        Article(localSave: SaveArticleInput(url: "https://example.com", title: title, tags: tags), localID: "local-\(title)")
    }

    private func titles(tagged name: String, in container: ModelContainer) throws -> [String] {
        try ModelContext(container).fetch(FetchDescriptor(predicate: Article.tagged(name))).map(\.title)
    }
}
