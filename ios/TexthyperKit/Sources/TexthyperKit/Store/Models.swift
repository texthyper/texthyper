import Foundation
import SwiftData

@Model
public final class Article {
    @Attribute(.unique) public var id: String
    public var url: String
    public var title: String
    public var author: String?
    public var siteName: String?
    public var excerpt: String?
    public var thumbnailURL: String?
    public var publishedAt: Date?
    public var wordCount: Int?
    public var status: String
    /// Why a failed save failed, in the server's words for a reader.
    public var failureReason: String?
    public var liked: Bool
    public var archived: Bool
    public var folderID: String?
    /// Change it with `setTags`, which keeps `tagIndex` in step.
    public private(set) var tags: [String]
    /// The tags as text, one per line. The store keeps `tags` as encoded data,
    /// and a predicate that looks inside that crashes. Nil until indexed
    /// (`SyncEngine.indexTags`) for articles from before this existed.
    var tagIndex: String?
    /// One of the articles every account starts with, not one someone saved.
    public var isStarter: Bool = false
    public var progressFraction: Double
    public var progressPosition: Int?
    public var highlightCount: Int
    /// Digest of the HTML the server has; compared with `downloadedContentVersion`
    /// to know when the offline copy is stale.
    public var contentVersion: String?
    public var downloadedContentVersion: String?
    public var contentDownloadedAt: Date?
    public var imagesDownloaded: Bool
    public var savedAt: Date
    public var createdAt: Date
    public var updatedAt: Date

    public init(dto: ArticleDTO) {
        id = dto.id
        url = dto.url
        title = dto.title
        author = dto.author
        siteName = dto.siteName
        excerpt = dto.excerpt
        thumbnailURL = dto.thumbnailURL
        publishedAt = dto.publishedAt
        wordCount = dto.wordCount
        status = dto.status
        failureReason = dto.failureReason
        liked = dto.liked
        archived = dto.archived
        folderID = dto.folderID
        tags = dto.tags
        tagIndex = Self.tagIndex(for: dto.tags)
        isStarter = dto.starter
        progressFraction = dto.progress?.fraction ?? 0
        progressPosition = dto.progress?.position
        highlightCount = dto.highlightCount ?? dto.highlights?.count ?? 0
        contentVersion = dto.contentVersion
        downloadedContentVersion = nil
        contentDownloadedAt = nil
        imagesDownloaded = false
        savedAt = dto.savedAt
        createdAt = dto.createdAt
        updatedAt = dto.updatedAt
    }

    /// A placeholder for an article saved while offline; replaced by the
    /// server's record when the save uploads.
    public init(localSave input: SaveArticleInput, localID: String) {
        let now = Date()
        id = localID
        url = input.url
        title = input.title ?? ArticleDTO.placeholderTitle(for: input.url)
        author = nil
        siteName = URL(string: input.url)?.host()
        excerpt = nil
        thumbnailURL = nil
        publishedAt = nil
        wordCount = nil
        status = "pending"
        liked = false
        archived = input.archived ?? false
        folderID = input.folderID
        tags = input.tags ?? []
        tagIndex = Self.tagIndex(for: input.tags ?? [])
        progressFraction = 0
        progressPosition = nil
        highlightCount = 0
        contentVersion = nil
        downloadedContentVersion = nil
        contentDownloadedAt = nil
        imagesDownloaded = false
        savedAt = now
        createdAt = now
        updatedAt = now
    }

    public var domain: String {
        if let siteName, !siteName.isEmpty { return siteName }
        let host = URL(string: url)?.host() ?? url
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    public var readingMinutes: Int? {
        guard let wordCount, wordCount > 0 else { return nil }
        return max(1, Int((Double(wordCount) / 250).rounded(.up)))
    }

    public var minutesLeft: Int? {
        guard let readingMinutes else { return nil }
        guard progressFraction > 0 else { return readingMinutes }
        return max(1, Int((Double(readingMinutes) * (1 - progressFraction)).rounded()))
    }

    /// Articles whose title, excerpt, author, site or address contain the
    /// text (ignoring case and accents), and the articles in `ids`: what the
    /// server's search found in the article text, which the store doesn't
    /// hold. A predicate, so a search runs in the store and finds articles
    /// the list hasn't loaded yet.
    public static func matching(_ text: String, orIn ids: [String] = []) -> Predicate<Article> {
        #Predicate<Article> { article in
            article.title.localizedStandardContains(text)
                || article.url.localizedStandardContains(text)
                || (article.excerpt.flatMap { $0.localizedStandardContains(text) } ?? false)
                || (article.author.flatMap { $0.localizedStandardContains(text) } ?? false)
                || (article.siteName.flatMap { $0.localizedStandardContains(text) } ?? false)
                || ids.contains(article.id)
        }
    }

    /// Articles with this tag.
    public static func tagged(_ name: String) -> Predicate<Article> {
        let line = tagIndex(for: [name])
        return #Predicate<Article> { article in
            article.tagIndex.flatMap { $0.contains(line) } ?? false
        }
    }

    static func tagIndex(for tags: [String]) -> String {
        "\n" + tags.map { $0 + "\n" }.joined()
    }

    private func setTags(_ tags: [String]) {
        self.tags = tags
        tagIndex = Self.tagIndex(for: tags)
    }

    public var isReady: Bool { status == "ready" }
    public var isPending: Bool { status == "pending" }
    public var isFailed: Bool { status == "failed" }

    public var hasContent: Bool { downloadedContentVersion != nil }

    public var needsContentDownload: Bool {
        isReady && (downloadedContentVersion == nil || downloadedContentVersion != contentVersion)
    }

    /// Fields the server owns. Local-only state (download status) is kept.
    public func apply(_ dto: ArticleDTO) {
        url = dto.url
        title = dto.title
        author = dto.author
        siteName = dto.siteName
        excerpt = dto.excerpt
        thumbnailURL = dto.thumbnailURL
        publishedAt = dto.publishedAt
        wordCount = dto.wordCount
        status = dto.status
        failureReason = dto.failureReason
        liked = dto.liked
        archived = dto.archived
        folderID = dto.folderID
        setTags(dto.tags)
        isStarter = dto.starter
        if let progress = dto.progress {
            progressFraction = progress.fraction
            progressPosition = progress.position
        }
        if let count = dto.highlightCount ?? dto.highlights?.count {
            highlightCount = count
        }
        contentVersion = dto.contentVersion ?? contentVersion
        savedAt = dto.savedAt
        createdAt = dto.createdAt
        updatedAt = dto.updatedAt
    }

    public func apply(_ patch: ArticlePatch) {
        if let title = patch.title { self.title = title }
        if let liked = patch.liked { self.liked = liked }
        if let archived = patch.archived { self.archived = archived }
        if let folderID = patch.folderID { self.folderID = folderID }
        if let tags = patch.tags { setTags(tags) }
        if let progress = patch.progress {
            progressFraction = progress.fraction
            progressPosition = progress.position
        }
    }
}

@Model
public final class Highlight {
    /// The server id, or a `local-` prefixed UUID until the highlight uploads.
    @Attribute(.unique) public var id: String
    public var articleID: String
    public var quoteExact: String
    public var quotePrefix: String
    public var quoteSuffix: String
    public var positionStart: Int
    public var positionEnd: Int
    public var contentVersion: String
    public var color: String
    public var comment: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(dto: HighlightDTO) {
        id = dto.id
        articleID = dto.articleID
        quoteExact = dto.quote.exact
        quotePrefix = dto.quote.prefix
        quoteSuffix = dto.quote.suffix
        positionStart = dto.position.start
        positionEnd = dto.position.end
        contentVersion = dto.contentVersion
        color = dto.color
        comment = dto.comment
        createdAt = dto.createdAt
        updatedAt = dto.updatedAt
    }

    public init(localID: String, articleID: String, input: HighlightInput) {
        let now = Date()
        id = localID
        self.articleID = articleID
        quoteExact = input.quote.exact
        quotePrefix = input.quote.prefix
        quoteSuffix = input.quote.suffix
        positionStart = input.position.start
        positionEnd = input.position.end
        contentVersion = input.contentVersion
        color = input.color
        comment = input.comment
        createdAt = now
        updatedAt = now
    }

    public static let localIDPrefix = "local-"

    public var isLocalOnly: Bool { id.hasPrefix(Self.localIDPrefix) }

    public var input: HighlightInput {
        HighlightInput(
            quote: QuoteSelector(exact: quoteExact, prefix: quotePrefix, suffix: quoteSuffix),
            position: PositionSelector(start: positionStart, end: positionEnd),
            contentVersion: contentVersion,
            color: color,
            comment: comment
        )
    }

    public var dto: HighlightDTO {
        HighlightDTO(
            id: id, articleID: articleID,
            quote: QuoteSelector(exact: quoteExact, prefix: quotePrefix, suffix: quoteSuffix),
            position: PositionSelector(start: positionStart, end: positionEnd),
            contentVersion: contentVersion, color: color, comment: comment,
            createdAt: createdAt, updatedAt: updatedAt
        )
    }

    public func apply(_ dto: HighlightDTO) {
        articleID = dto.articleID
        quoteExact = dto.quote.exact
        quotePrefix = dto.quote.prefix
        quoteSuffix = dto.quote.suffix
        positionStart = dto.position.start
        positionEnd = dto.position.end
        contentVersion = dto.contentVersion
        color = dto.color
        comment = dto.comment
        createdAt = dto.createdAt
        updatedAt = dto.updatedAt
    }

    public func apply(_ input: HighlightInput) {
        quoteExact = input.quote.exact
        quotePrefix = input.quote.prefix
        quoteSuffix = input.quote.suffix
        positionStart = input.position.start
        positionEnd = input.position.end
        contentVersion = input.contentVersion
        color = input.color
        comment = input.comment
        updatedAt = Date()
    }
}

@Model
public final class Folder {
    @Attribute(.unique) public var id: String
    public var name: String
    public var position: Int
    public var articleCount: Int

    public init(dto: FolderDTO) {
        id = dto.id
        name = dto.name
        position = dto.position ?? 0
        articleCount = dto.articleCount ?? 0
    }

    public func apply(_ dto: FolderDTO) {
        name = dto.name
        position = dto.position ?? position
        articleCount = dto.articleCount ?? articleCount
    }
}

@Model
public final class Tag {
    @Attribute(.unique) public var name: String
    public var articleCount: Int

    public init(dto: TagDTO) {
        name = dto.name
        articleCount = dto.articleCount ?? 0
    }
}

/// A local change waiting to be sent to the server, in order.
@Model
public final class PendingChange {
    public enum Kind: String, Codable, Sendable {
        case saveArticle, patchArticle, deleteArticle
        case createHighlight, updateHighlight, deleteHighlight
    }

    @Attribute(.unique) public var id: UUID
    public var createdAt: Date
    public var kindRaw: String
    /// Article id for article changes, highlight id for highlight changes.
    public var targetID: String
    /// The article a highlight belongs to; needed to create it.
    public var articleID: String?
    public var payload: Data?
    public var attempts: Int
    public var lastError: String?

    public init(kind: Kind, targetID: String, articleID: String? = nil, payload: Data? = nil) {
        id = UUID()
        createdAt = Date()
        kindRaw = kind.rawValue
        self.targetID = targetID
        self.articleID = articleID
        self.payload = payload
        attempts = 0
        lastError = nil
    }

    public var kind: Kind { Kind(rawValue: kindRaw) ?? .patchArticle }

    public func decodePayload<T: Decodable>(_ type: T.Type) -> T? {
        guard let payload else { return nil }
        return try? APIJSON.decoder.decode(type, from: payload)
    }
}

/// One row: where the last sync left off.
@Model
public final class SyncState {
    public var cursor: String?
    public var lastSyncedAt: Date?
    public var lastError: String?

    public init() {
        cursor = nil
        lastSyncedAt = nil
        lastError = nil
    }
}

public enum TexthyperSchema {
    public static let models: [any PersistentModel.Type] = [
        Article.self, Highlight.self, Folder.self, Tag.self, PendingChange.self, SyncState.self,
    ]
}
