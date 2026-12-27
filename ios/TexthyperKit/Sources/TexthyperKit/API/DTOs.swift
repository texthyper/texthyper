import Foundation

// Wire types for /api/v1 as documented in the Rails repo's docs/openapi.yml.
// Ids are strings on our side so the client does not care whether the server
// uses integers or UUIDs.

public struct ArticleDTO: Codable, Sendable, Equatable, Identifiable {
    public var id: String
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
    public var tags: [String]
    /// One of the articles every account starts with, not one someone saved.
    public var starter: Bool
    public var progress: ProgressDTO?
    public var highlightCount: Int?
    public var contentHTML: String?
    public var contentVersion: String?
    public var highlights: [HighlightDTO]?
    public var savedAt: Date
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String, url: String, title: String, author: String? = nil, siteName: String? = nil,
        excerpt: String? = nil, thumbnailURL: String? = nil, publishedAt: Date? = nil,
        wordCount: Int? = nil, status: String = "ready", liked: Bool = false, archived: Bool = false,
        folderID: String? = nil, tags: [String] = [], starter: Bool = false, progress: ProgressDTO? = nil,
        highlightCount: Int? = nil, contentHTML: String? = nil, contentVersion: String? = nil,
        highlights: [HighlightDTO]? = nil, savedAt: Date, createdAt: Date, updatedAt: Date
    ) {
        self.id = id
        self.url = url
        self.title = title
        self.author = author
        self.siteName = siteName
        self.excerpt = excerpt
        self.thumbnailURL = thumbnailURL
        self.publishedAt = publishedAt
        self.wordCount = wordCount
        self.status = status
        self.liked = liked
        self.archived = archived
        self.folderID = folderID
        self.tags = tags
        self.starter = starter
        self.progress = progress
        self.highlightCount = highlightCount
        self.contentHTML = contentHTML
        self.contentVersion = contentVersion
        self.highlights = highlights
        self.savedAt = savedAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, url, title, author, excerpt, status, liked, archived, tags, starter, progress, highlights
        case siteName = "site_name"
        case thumbnailURL = "thumbnail_url"
        case publishedAt = "published_at"
        case wordCount = "word_count"
        case folderID = "folder_id"
        case failureReason = "failure_reason"
        case highlightCount = "highlights_count"
        case contentHTML = "content_html"
        case contentVersion = "content_version"
        case savedAt = "saved_at"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    private enum AlternateKeys: String, CodingKey {
        case leadImageURL = "lead_image_url"
        case highlightCount = "highlight_count"
    }

    /// `example.com/path` while the server has no title yet.
    public static func placeholderTitle(for url: String) -> String {
        guard let parsed = URL(string: url), let host = parsed.host() else { return url }
        let path = parsed.path().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return path.isEmpty ? host : "\(host)/\(path)"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(FlexibleID.self, forKey: .id).value
        url = try c.decode(String.self, forKey: .url)
        // Pending articles come with an empty title until extraction finishes.
        let decodedTitle = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        title = decodedTitle.isEmpty ? Self.placeholderTitle(for: url) : decodedTitle
        author = try c.decodeIfPresent(String.self, forKey: .author)
        siteName = try c.decodeIfPresent(String.self, forKey: .siteName)
        excerpt = try c.decodeIfPresent(String.self, forKey: .excerpt)
        // The server says lead_image_url and highlights_count; the overview's
        // names are still accepted so the fixtures and older servers decode.
        let alternate = try decoder.container(keyedBy: AlternateKeys.self)
        thumbnailURL = try c.decodeIfPresent(String.self, forKey: .thumbnailURL)
            ?? alternate.decodeIfPresent(String.self, forKey: .leadImageURL)
        publishedAt = try c.decodeIfPresent(Date.self, forKey: .publishedAt)
        wordCount = try c.decodeIfPresent(Int.self, forKey: .wordCount)
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "ready"
        failureReason = try c.decodeIfPresent(String.self, forKey: .failureReason)
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked) ?? false
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived) ?? false
        folderID = try c.decodeIfPresent(FlexibleID.self, forKey: .folderID)?.value
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        starter = try c.decodeIfPresent(Bool.self, forKey: .starter) ?? false
        progress = try c.decodeIfPresent(ProgressDTO.self, forKey: .progress)
        highlightCount = try c.decodeIfPresent(Int.self, forKey: .highlightCount)
            ?? alternate.decodeIfPresent(Int.self, forKey: .highlightCount)
        contentHTML = try c.decodeIfPresent(String.self, forKey: .contentHTML)
        contentVersion = try c.decodeIfPresent(String.self, forKey: .contentVersion)
        highlights = try c.decodeIfPresent([HighlightDTO].self, forKey: .highlights)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        savedAt = try c.decodeIfPresent(Date.self, forKey: .savedAt) ?? createdAt
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
    }
}

public struct ProgressDTO: Codable, Sendable, Equatable {
    /// 0...1, how far down the article the reader has scrolled.
    public var fraction: Double
    /// Character offset into the normalized article text, for scrolling back to
    /// the exact passage on another device.
    public var position: Int?
    /// When the reader was there. The server ignores updates older than what
    /// it has, so a device that was offline cannot rewind a newer one.
    public var updatedAt: Date?

    public init(fraction: Double, position: Int? = nil, updatedAt: Date? = nil) {
        self.fraction = fraction
        self.position = position
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case fraction, position
        case updatedAt = "updated_at"
    }
}

public struct QuoteSelector: Codable, Sendable, Equatable, Hashable {
    public var exact: String
    public var prefix: String
    public var suffix: String

    public init(exact: String, prefix: String = "", suffix: String = "") {
        self.exact = exact
        self.prefix = prefix
        self.suffix = suffix
    }

    // Imported highlights that were never located carry only `exact`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        exact = try c.decodeIfPresent(String.self, forKey: .exact) ?? ""
        prefix = try c.decodeIfPresent(String.self, forKey: .prefix) ?? ""
        suffix = try c.decodeIfPresent(String.self, forKey: .suffix) ?? ""
    }
}

public struct PositionSelector: Codable, Sendable, Equatable, Hashable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decodeIfPresent(Int.self, forKey: .start) ?? 0
        end = try c.decodeIfPresent(Int.self, forKey: .end) ?? 0
    }
}

public struct HighlightDTO: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var articleID: String
    public var quote: QuoteSelector
    public var position: PositionSelector
    public var contentVersion: String
    public var color: String
    public var comment: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String, articleID: String, quote: QuoteSelector, position: PositionSelector,
        contentVersion: String, color: String = "yellow", comment: String? = nil,
        createdAt: Date, updatedAt: Date
    ) {
        self.id = id
        self.articleID = articleID
        self.quote = quote
        self.position = position
        self.contentVersion = contentVersion
        self.color = color
        self.comment = comment
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, quote, position, color, comment
        case articleID = "article_id"
        case contentVersion = "content_version"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(FlexibleID.self, forKey: .id).value
        articleID = try c.decode(FlexibleID.self, forKey: .articleID).value
        quote = try c.decode(QuoteSelector.self, forKey: .quote)
        position = try c.decode(PositionSelector.self, forKey: .position)
        contentVersion = try c.decodeIfPresent(String.self, forKey: .contentVersion) ?? ""
        color = try c.decodeIfPresent(String.self, forKey: .color) ?? "yellow"
        comment = try c.decodeIfPresent(String.self, forKey: .comment)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
    }
}

/// What the client sends when creating or editing a highlight.
public struct HighlightInput: Codable, Sendable, Equatable {
    public var quote: QuoteSelector
    public var position: PositionSelector
    public var contentVersion: String
    public var color: String
    public var comment: String?

    public init(quote: QuoteSelector, position: PositionSelector, contentVersion: String, color: String = "yellow", comment: String? = nil) {
        self.quote = quote
        self.position = position
        self.contentVersion = contentVersion
        self.color = color
        self.comment = comment
    }

    enum CodingKeys: String, CodingKey {
        case quote, position, color, comment
        case contentVersion = "content_version"
    }
}

public struct FolderDTO: Codable, Sendable, Equatable, Identifiable {
    public var id: String
    public var name: String
    public var position: Int?
    public var articleCount: Int?
    public var updatedAt: Date?

    public init(id: String, name: String, position: Int? = nil, articleCount: Int? = nil, updatedAt: Date? = nil) {
        self.id = id
        self.name = name
        self.position = position
        self.articleCount = articleCount
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, name, position
        case articleCount = "article_count"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(FlexibleID.self, forKey: .id).value
        name = try c.decode(String.self, forKey: .name)
        position = try c.decodeIfPresent(Int.self, forKey: .position)
        articleCount = try c.decodeIfPresent(Int.self, forKey: .articleCount)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt)
    }
}

public struct TagDTO: Codable, Sendable, Equatable, Identifiable {
    public var id: String { name }
    public var name: String
    public var articleCount: Int?

    public init(name: String, articleCount: Int? = nil) {
        self.name = name
        self.articleCount = articleCount
    }

    enum CodingKeys: String, CodingKey {
        case name
        case articleCount = "article_count"
    }
}

/// `GET /api/v1/sync?since=<cursor>`
public struct SyncResponse: Codable, Sendable, Equatable {
    public var cursor: String
    public var hasMore: Bool
    public var articles: [ArticleDTO]
    public var highlights: [HighlightDTO]
    public var folders: [FolderDTO]
    public var tags: [TagDTO]
    public var deletions: [Tombstone]

    public init(cursor: String, hasMore: Bool = false, articles: [ArticleDTO] = [], highlights: [HighlightDTO] = [], folders: [FolderDTO] = [], tags: [TagDTO] = [], deletions: [Tombstone] = []) {
        self.cursor = cursor
        self.hasMore = hasMore
        self.articles = articles
        self.highlights = highlights
        self.folders = folders
        self.tags = tags
        self.deletions = deletions
    }

    enum CodingKeys: String, CodingKey {
        case cursor, articles, highlights, folders, tags, deletions
        case hasMore = "has_more"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        cursor = try c.decode(FlexibleID.self, forKey: .cursor).value
        hasMore = try c.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
        articles = try c.decodeIfPresent([ArticleDTO].self, forKey: .articles) ?? []
        highlights = try c.decodeIfPresent([HighlightDTO].self, forKey: .highlights) ?? []
        folders = try c.decodeIfPresent([FolderDTO].self, forKey: .folders) ?? []
        tags = try c.decodeIfPresent([TagDTO].self, forKey: .tags) ?? []
        deletions = try c.decodeIfPresent([Tombstone].self, forKey: .deletions) ?? []
    }
}

public struct Tombstone: Codable, Sendable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case article, highlight, folder, tag
    }

    public var type: Kind
    public var id: String

    public init(type: Kind, id: String) {
        self.type = type
        self.id = id
    }

    enum CodingKeys: String, CodingKey {
        case type = "record_type"
        case id = "record_id"
    }

    private enum ShortKeys: String, CodingKey {
        case type, id
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let short = try decoder.container(keyedBy: ShortKeys.self)
        type = try c.decodeIfPresent(Kind.self, forKey: .type) ?? short.decode(Kind.self, forKey: .type)
        id = try (c.decodeIfPresent(FlexibleID.self, forKey: .id) ?? short.decode(FlexibleID.self, forKey: .id)).value
    }
}

public struct ArticleListPage: Codable, Sendable, Equatable {
    public var articles: [ArticleDTO]
    public var nextCursor: String?

    public init(articles: [ArticleDTO], nextCursor: String? = nil) {
        self.articles = articles
        self.nextCursor = nextCursor
    }

    enum CodingKeys: String, CodingKey {
        case articles
        case nextCursor = "next_cursor"
    }
}

public struct ArticlePatch: Codable, Sendable, Equatable {
    public var title: String?
    public var liked: Bool?
    public var archived: Bool?
    /// `.some(nil)` moves the article back to Home; `nil` leaves the folder alone.
    public var folderID: String??
    public var tags: [String]?
    public var progress: ProgressDTO?

    public init(title: String? = nil, liked: Bool? = nil, archived: Bool? = nil, folderID: String?? = nil, tags: [String]? = nil, progress: ProgressDTO? = nil) {
        self.title = title
        self.liked = liked
        self.archived = archived
        self.folderID = folderID
        self.tags = tags
        self.progress = progress
    }

    public var isEmpty: Bool {
        title == nil && liked == nil && archived == nil && folderID == nil && tags == nil && progress == nil
    }

    enum CodingKeys: String, CodingKey {
        case title, liked, archived, tags, progress
        case folderID = "folder_id"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(title, forKey: .title)
        try c.encodeIfPresent(liked, forKey: .liked)
        try c.encodeIfPresent(archived, forKey: .archived)
        if let folderID {
            try c.encode(folderID, forKey: .folderID)
        }
        try c.encodeIfPresent(tags, forKey: .tags)
        try c.encodeIfPresent(progress, forKey: .progress)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title)
        liked = try c.decodeIfPresent(Bool.self, forKey: .liked)
        archived = try c.decodeIfPresent(Bool.self, forKey: .archived)
        if c.contains(.folderID) {
            folderID = try .some(c.decodeIfPresent(FlexibleID.self, forKey: .folderID)?.value)
        } else {
            folderID = nil
        }
        tags = try c.decodeIfPresent([String].self, forKey: .tags)
        progress = try c.decodeIfPresent(ProgressDTO.self, forKey: .progress)
    }

    /// Later edits to the same article override earlier ones field by field.
    public func merging(_ later: ArticlePatch) -> ArticlePatch {
        ArticlePatch(
            title: later.title ?? title,
            liked: later.liked ?? liked,
            archived: later.archived ?? archived,
            folderID: later.folderID ?? folderID,
            tags: later.tags ?? tags,
            progress: later.progress ?? progress
        )
    }
}

public struct SaveArticleInput: Codable, Sendable, Equatable {
    public var url: String
    public var html: String?
    public var title: String?
    public var folderID: String?
    public var tags: [String]?
    public var archived: Bool?

    public init(url: String, html: String? = nil, title: String? = nil, folderID: String? = nil, tags: [String]? = nil, archived: Bool? = nil) {
        self.url = url
        self.html = html
        self.title = title
        self.folderID = folderID
        self.tags = tags
        self.archived = archived
    }

    enum CodingKeys: String, CodingKey {
        case url, html, title, tags, archived
        case folderID = "folder_id"
    }
}

/// A reader telling the server an article came out wrong, so its site's
/// extraction can be fixed.
public struct ArticleReportInput: Codable, Sendable, Equatable {
    public enum Problem: String, Codable, Sendable, CaseIterable, Identifiable {
        case formatting
        case images
        case missingText = "missing_text"
        case wrongPage = "wrong_page"
        case other

        public var id: String { rawValue }
    }

    public var problem: Problem
    public var comment: String?
    public var appVersion: String?

    public init(problem: Problem, comment: String? = nil, appVersion: String? = nil) {
        self.problem = problem
        self.comment = comment
        self.appVersion = appVersion
    }

    enum CodingKeys: String, CodingKey {
        case problem, comment
        case appVersion = "app_version"
    }
}

/// What the What's New or review screen did, counted on the server.
public struct PromptEvent: Codable, Sendable, Equatable {
    public enum Prompt: String, Codable, Sendable {
        case whatsNew = "whats_new"
        case review
    }

    public enum Name: String, Codable, Sendable {
        case shown, requested, rated, feedback
    }

    public var prompt: Prompt
    public var name: Name
    public var appVersion: String?

    public init(prompt: Prompt, name: Name, appVersion: String? = nil) {
        self.prompt = prompt
        self.name = name
        self.appVersion = appVersion
    }

    enum CodingKeys: String, CodingKey {
        case prompt, name
        case appVersion = "app_version"
    }
}

public struct TokenResponse: Codable, Sendable {
    public var token: String

    public init(token: String) {
        self.token = token
    }
}

/// Accepts `"42"` and `42` for an id and keeps it as a string.
struct FlexibleID: Codable, Sendable {
    var value: String

    init(_ value: String) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let int = try? c.decode(Int.self) {
            value = String(int)
        } else {
            value = try c.decode(String.self)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        if let int = Int(value) {
            try c.encode(int)
        } else {
            try c.encode(value)
        }
    }
}

/// The first accounts keep what's free today for good.
public struct FoundingOffer: Codable, Sendable, Equatable {
    public var open: Bool
    public var limit: Int

    public init(open: Bool, limit: Int) {
        self.open = open
        self.limit = limit
    }
}

public enum APIJSON {
    public static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let s = try decoder.singleValueContainer().decode(String.self)
            if let date = iso8601Fractional.date(from: s) ?? iso8601.date(from: s) {
                return date
            }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not an ISO 8601 date: \(s)"))
        }
        return d
    }

    public static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(iso8601Fractional.string(from: date))
        }
        return e
    }

    // ISO8601DateFormatter is documented as thread-safe.
    private nonisolated(unsafe) static let iso8601Fractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private nonisolated(unsafe) static let iso8601: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
}
