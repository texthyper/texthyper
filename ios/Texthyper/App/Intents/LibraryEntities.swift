import AppIntents
import CoreSpotlight
import CoreTransferable
import SwiftData
import TexthyperKit
import UniformTypeIdentifiers

/// A saved article, for Spotlight, Siri and Shortcuts. Spotlight's semantic
/// index gets its title, author, site, excerpt and tags, so "that article
/// about pricing I saved in May" finds it.
struct ArticleEntity: IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Article", numericFormat: "\(placeholder: .int) articles")
    static let defaultQuery = ArticleQuery()

    let id: String

    @Property(title: "Title")
    var title: String

    @Property(title: "Author")
    var author: String?

    @Property(title: "Site")
    var site: String

    @Property(title: "Address")
    var url: URL?

    @Property(title: "Saved")
    var savedAt: Date

    @Property(title: "Archived")
    var archived: Bool

    var excerpt: String?
    var tags: [String]

    init(_ article: Article) {
        id = article.id
        excerpt = article.excerpt
        tags = article.tags
        title = article.title
        author = article.author
        site = article.domain
        url = URL(string: article.url)
        savedAt = article.savedAt
        archived = article.archived
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(site)", image: .init(systemName: "doc.text"))
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet
        set.title = title
        set.displayName = title
        set.contentDescription = excerpt
        set.authorNames = author.map { [$0] }
        set.keywords = tags + [site]
        set.contentURL = url
        set.addedDate = savedAt
        return set
    }
}

/// Siri and other apps get the article's text, so "summarize this" works
/// on the article on screen.
extension ArticleEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { entity in
            let text = ArticleStorage().text(articleID: entity.id)?.string ?? entity.excerpt ?? ""
            return Data("\(entity.title)\n\n\(text)".utf8)
        }
        ProxyRepresentation { entity in
            entity.url ?? ArticleLink.url(articleID: entity.id)
        }
    }
}

struct ArticleQuery: EntityStringQuery {
    @Dependency private var model: AppModel

    @MainActor
    func entities(for identifiers: [String]) async throws -> [ArticleEntity] {
        let ids = identifiers
        let articles = try model.container.mainContext.fetch(FetchDescriptor<Article>(predicate: #Predicate { ids.contains($0.id) }))
        return articles.map(ArticleEntity.init)
    }

    @MainActor
    func entities(matching string: String) async throws -> [ArticleEntity] {
        var descriptor = FetchDescriptor<Article>(predicate: Article.matching(string), sortBy: [SortDescriptor(\.savedAt, order: .reverse)])
        descriptor.fetchLimit = 30
        return try model.container.mainContext.fetch(descriptor).map(ArticleEntity.init)
    }

    @MainActor
    func suggestedEntities() async throws -> [ArticleEntity] {
        var descriptor = FetchDescriptor<Article>(predicate: #Predicate { !$0.archived }, sortBy: [SortDescriptor(\.savedAt, order: .reverse)])
        descriptor.fetchLimit = 10
        return try model.container.mainContext.fetch(descriptor).map(ArticleEntity.init)
    }
}

/// A highlight and its note, findable by the words in the passage.
struct HighlightEntity: IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Highlight", numericFormat: "\(placeholder: .int) highlights")
    static let defaultQuery = HighlightQuery()

    let id: String
    let articleID: String

    @Property(title: "Passage")
    var quote: String

    @Property(title: "Note")
    var note: String?

    @Property(title: "Article")
    var articleTitle: String

    @Property(title: "Created")
    var createdAt: Date

    init(_ highlight: Highlight, articleTitle: String) {
        id = highlight.id
        articleID = highlight.articleID
        quote = highlight.quoteExact
        note = highlight.comment
        self.articleTitle = articleTitle
        createdAt = highlight.createdAt
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(quote)", subtitle: "\(articleTitle)", image: .init(systemName: "highlighter"))
    }

    var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet
        set.title = articleTitle
        set.displayName = quote
        set.contentDescription = [quote, note].compactMap(\.self).joined(separator: "\n\n")
        set.textContent = quote
        set.addedDate = createdAt
        return set
    }
}

extension HighlightEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation { entity in
            [entity.quote, entity.note].compactMap(\.self).joined(separator: "\n\n")
        }
    }
}

struct HighlightQuery: EntityStringQuery {
    @Dependency private var model: AppModel

    @MainActor
    func entities(for identifiers: [String]) async throws -> [HighlightEntity] {
        let ids = identifiers
        let highlights = try model.container.mainContext.fetch(FetchDescriptor<Highlight>(predicate: #Predicate { ids.contains($0.id) }))
        return entities(highlights)
    }

    @MainActor
    func entities(matching string: String) async throws -> [HighlightEntity] {
        var descriptor = FetchDescriptor<Highlight>(
            predicate: #Predicate { $0.quoteExact.localizedStandardContains(string) || ($0.comment.flatMap { $0.localizedStandardContains(string) } ?? false) },
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        descriptor.fetchLimit = 30
        return try entities(model.container.mainContext.fetch(descriptor))
    }

    @MainActor
    func suggestedEntities() async throws -> [HighlightEntity] {
        var descriptor = FetchDescriptor<Highlight>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        descriptor.fetchLimit = 10
        return try entities(model.container.mainContext.fetch(descriptor))
    }

    @MainActor
    private func entities(_ highlights: [Highlight]) -> [HighlightEntity] {
        let context = model.container.mainContext
        return highlights.map { highlight in
            HighlightEntity(highlight, articleTitle: (try? context.article(id: highlight.articleID))?.title ?? "")
        }
    }
}
