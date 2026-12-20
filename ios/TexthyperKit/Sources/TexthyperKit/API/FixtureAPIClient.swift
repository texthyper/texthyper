import Foundation

/// An in-memory server seeded from `Resources/Fixtures/account.json` (or
/// `screenshots.json`, see `ServerSettings.fixtureAccount`). It
/// behaves like the real API (ids, cursors, tombstones) so the app can be
/// developed and demoed before the Rails server exists. State lives for the
/// process; the share extension sees its own copy.
public struct FixtureAPIClient: APIClient {
    private let store: FixtureStore

    public init(store: FixtureStore = .shared) {
        self.store = store
    }

    public func foundingOffer() async throws -> FoundingOffer {
        FoundingOffer(open: true, limit: 1000)
    }

    public func requestLoginCode(email _: String) async throws {}

    public func signIn(email: String, code: String, deviceName _: String) async throws -> String {
        guard !email.isEmpty, !code.isEmpty else {
            throw APIError.server(status: 422, message: "Email and code are required.")
        }
        return "fixture-token"
    }

    public func signOut() async throws {}

    public func requestDeletionCode() async throws {}

    public func deleteAccount(code _: String) async throws {}

    public func articles(_ query: ArticleQuery) async throws -> ArticleListPage {
        ArticleListPage(articles: await store.articles(matching: query))
    }

    public func article(id: String) async throws -> ArticleDTO {
        guard let article = await store.article(id: id, includingContent: true) else { throw APIError.notFound }
        return article
    }

    public func saveArticle(_ input: SaveArticleInput) async throws -> ArticleDTO {
        await store.save(input)
    }

    public func updateArticle(id: String, _ patch: ArticlePatch) async throws -> ArticleDTO {
        guard let article = await store.update(id: id, patch) else { throw APIError.notFound }
        return article
    }

    public func deleteArticle(id: String) async throws {
        guard await store.deleteArticle(id: id) else { throw APIError.notFound }
    }

    public func reportArticle(id _: String, _: ArticleReportInput) async throws {}

    public func recordPromptEvent(_: PromptEvent) async throws {}

    public func highlights(articleID: String) async throws -> [HighlightDTO] {
        await store.highlights(articleID: articleID)
    }

    public func createHighlight(articleID: String, _ input: HighlightInput) async throws -> HighlightDTO {
        guard let highlight = await store.createHighlight(articleID: articleID, input) else { throw APIError.notFound }
        return highlight
    }

    public func updateHighlight(id: String, _ input: HighlightInput) async throws -> HighlightDTO {
        guard let highlight = await store.updateHighlight(id: id, input) else { throw APIError.notFound }
        return highlight
    }

    public func deleteHighlight(id: String) async throws {
        guard await store.deleteHighlight(id: id) else { throw APIError.notFound }
    }

    public func folders() async throws -> [FolderDTO] {
        await store.folders()
    }

    public func createFolder(name: String) async throws -> FolderDTO {
        await store.createFolder(name: name)
    }

    public func tags() async throws -> [TagDTO] {
        await store.tags()
    }

    public func sync(since cursor: String?) async throws -> SyncResponse {
        if store.pageLatency > .zero {
            try await Task.sleep(for: store.pageLatency)
        }
        return await store.sync(since: cursor)
    }

    public func search(_ query: String) async throws -> [ArticleDTO] {
        await store.search(query)
    }

    public func download(_ url: URL) async throws -> Data {
        // Fixture images point at public placeholder services; offline they
        // degrade to a transparent pixel so the article still renders.
        if let (data, response) = try? await URLSession.shared.data(from: url),
           (response as? HTTPURLResponse).map({ (200 ..< 300).contains($0.statusCode) }) ?? true
        {
            return data
        }
        return Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
    }
}

public actor FixtureStore {
    public static let shared = FixtureStore(account: ServerSettings().fixtureAccount)

    struct Account: Decodable {
        var articles: [ArticleDTO]
        var highlights: [HighlightDTO]
        var folders: [FolderDTO]
        var tags: [String]
    }

    private var articles: [String: ArticleDTO] = [:]
    private var highlights: [String: HighlightDTO] = [:]
    private var foldersByID: [String: FolderDTO] = [:]
    private var tagNames: Set<String> = []
    /// Every change in order; the sync cursor is an index into this log.
    private var changeLog: [Change] = []
    private var nextID = 1000

    private enum Change {
        case article(String), highlight(String), folder(String), tag(String)
        case deleted(Tombstone)
    }

    /// Changes per sync page, as on the server.
    static let pageSize = 200
    /// Round trip per sync page, so a big first sync takes as long as it
    /// would against the server.
    nonisolated let pageLatency: Duration

    /// `large` is the screenshot account's essays cloned into a library the
    /// size of an Instapaper import, for performance work.
    public init(seedFromBundle: Bool = true, account: String = "account") {
        let isLarge = account == "large"
        pageLatency = isLarge ? .milliseconds(250) : .zero
        guard seedFromBundle,
              let url = Bundle.module.url(forResource: isLarge ? "screenshots" : account, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              var account = try? APIJSON.decoder.decode(Account.self, from: data)
        else {
            return
        }
        if isLarge {
            account = Self.large(from: account)
        }
        for article in account.articles {
            articles[article.id] = article
            changeLog.append(.article(article.id))
        }
        for highlight in account.highlights {
            highlights[highlight.id] = highlight
            changeLog.append(.highlight(highlight.id))
        }
        for folder in account.folders {
            foldersByID[folder.id] = folder
            changeLog.append(.folder(folder.id))
        }
        for tag in account.tags {
            tagNames.insert(tag)
            changeLog.append(.tag(tag))
        }
    }

    /// 7,000 articles (a third archived, some liked, in folders, 40 tags) and
    /// 200 highlights, cycling through the template essays.
    static func large(from templates: Account, count: Int = 7000) -> Account {
        let tagNames = (0 ..< 40).map { "topic-\($0)" }
        let now = Date()
        var articles: [ArticleDTO] = []
        var highlights: [HighlightDTO] = []
        for i in 0 ..< count {
            let template = templates.articles[i % templates.articles.count]
            var article = template
            article.id = String(100_000 + i)
            article.url = "\(template.url)?copy=\(i)"
            article.title = "\(template.title) \(i + 1)"
            article.archived = i % 3 == 2
            article.liked = i % 17 == 0
            article.folderID = i % 5 == 0 ? templates.folders[i % templates.folders.count].id : nil
            article.tags = [tagNames[i % tagNames.count], tagNames[(i * 7) % tagNames.count]]
            article.progress = nil
            article.contentVersion = "large-\(i)"
            article.savedAt = now.addingTimeInterval(-Double(i) * 3600)
            article.createdAt = article.savedAt
            article.updatedAt = article.savedAt
            articles.append(article)
            if highlights.count < 200 {
                for template in templates.highlights where template.articleID == templates.articles[i % templates.articles.count].id {
                    var highlight = template
                    highlight.id = String(500_000 + highlights.count)
                    highlight.articleID = article.id
                    highlight.contentVersion = article.contentVersion ?? ""
                    highlights.append(highlight)
                }
            }
        }
        return Account(articles: articles, highlights: highlights, folders: templates.folders, tags: tagNames)
    }

    private func mintID() -> String {
        nextID += 1
        return String(nextID)
    }

    // MARK: Articles

    func articles(matching query: ArticleQuery) -> [ArticleDTO] {
        articles.values
            .filter { article in
                switch query.state {
                case .unread: !article.archived
                case .liked: article.liked
                case .archived: article.archived
                case nil: true
                }
            }
            .filter { query.folderID == nil || $0.folderID == query.folderID }
            .filter { query.tag == nil || $0.tags.contains(query.tag!) }
            .sorted { $0.savedAt > $1.savedAt }
            .map { stripped($0) }
    }

    func article(id: String, includingContent: Bool) -> ArticleDTO? {
        guard var article = articles[id] else { return nil }
        if includingContent {
            article.highlights = highlights(articleID: id)
            return article
        }
        return stripped(article)
    }

    private func stripped(_ article: ArticleDTO) -> ArticleDTO {
        var a = article
        a.contentHTML = nil
        a.highlights = nil
        a.highlightCount = highlights.values.filter { $0.articleID == article.id }.count
        return a
    }

    func save(_ input: SaveArticleInput) -> ArticleDTO {
        let now = Date()
        let id = mintID()
        let host = URL(string: input.url)?.host() ?? input.url
        let body = "<p>This article was saved through the fixture server. The real server extracts the article from <a href=\"\(input.url)\">\(input.url)</a>.</p>"
        let article = ArticleDTO(
            id: id, url: input.url, title: input.title ?? host, author: nil, siteName: host,
            excerpt: "Saved from \(host).", wordCount: 24, status: "ready", liked: false,
            archived: input.archived ?? false, folderID: input.folderID, tags: input.tags ?? [],
            contentHTML: body, contentVersion: "fixture-\(id)",
            savedAt: now, createdAt: now, updatedAt: now
        )
        articles[id] = article
        for tag in article.tags where !tagNames.contains(tag) {
            tagNames.insert(tag)
            changeLog.append(.tag(tag))
        }
        changeLog.append(.article(id))
        return stripped(article)
    }

    func update(id: String, _ patch: ArticlePatch) -> ArticleDTO? {
        guard var article = articles[id] else { return nil }
        if let title = patch.title { article.title = title }
        if let liked = patch.liked { article.liked = liked }
        if let archived = patch.archived { article.archived = archived }
        if let folderID = patch.folderID { article.folderID = folderID }
        if let tags = patch.tags {
            article.tags = tags
            for tag in tags where !tagNames.contains(tag) {
                tagNames.insert(tag)
                changeLog.append(.tag(tag))
            }
        }
        if let progress = patch.progress { article.progress = progress }
        article.updatedAt = Date()
        articles[id] = article
        changeLog.append(.article(id))
        return stripped(article)
    }

    func deleteArticle(id: String) -> Bool {
        guard articles.removeValue(forKey: id) != nil else { return false }
        for highlight in highlights.values where highlight.articleID == id {
            highlights[highlight.id] = nil
            changeLog.append(.deleted(Tombstone(type: .highlight, id: highlight.id)))
        }
        changeLog.append(.deleted(Tombstone(type: .article, id: id)))
        return true
    }

    // MARK: Highlights

    func highlights(articleID: String) -> [HighlightDTO] {
        highlights.values.filter { $0.articleID == articleID }.sorted { $0.position.start < $1.position.start }
    }

    func createHighlight(articleID: String, _ input: HighlightInput) -> HighlightDTO? {
        guard articles[articleID] != nil else { return nil }
        let now = Date()
        let highlight = HighlightDTO(
            id: mintID(), articleID: articleID, quote: input.quote, position: input.position,
            contentVersion: input.contentVersion, color: input.color, comment: input.comment,
            createdAt: now, updatedAt: now
        )
        highlights[highlight.id] = highlight
        changeLog.append(.highlight(highlight.id))
        touch(articleID)
        return highlight
    }

    func updateHighlight(id: String, _ input: HighlightInput) -> HighlightDTO? {
        guard var highlight = highlights[id] else { return nil }
        highlight.quote = input.quote
        highlight.position = input.position
        highlight.contentVersion = input.contentVersion
        highlight.color = input.color
        highlight.comment = input.comment
        highlight.updatedAt = Date()
        highlights[id] = highlight
        changeLog.append(.highlight(id))
        return highlight
    }

    func deleteHighlight(id: String) -> Bool {
        guard let highlight = highlights.removeValue(forKey: id) else { return false }
        changeLog.append(.deleted(Tombstone(type: .highlight, id: id)))
        touch(highlight.articleID)
        return true
    }

    private func touch(_ articleID: String) {
        guard var article = articles[articleID] else { return }
        article.updatedAt = Date()
        articles[articleID] = article
        changeLog.append(.article(articleID))
    }

    // MARK: Organize

    func folders() -> [FolderDTO] {
        foldersByID.values.sorted { ($0.position ?? 0, $0.name) < ($1.position ?? 0, $1.name) }.map { folder in
            var f = folder
            f.articleCount = articles.values.filter { $0.folderID == folder.id && !$0.archived }.count
            return f
        }
    }

    func createFolder(name: String) -> FolderDTO {
        let folder = FolderDTO(id: mintID(), name: name, position: foldersByID.count, articleCount: 0, updatedAt: Date())
        foldersByID[folder.id] = folder
        changeLog.append(.folder(folder.id))
        return folder
    }

    func tags() -> [TagDTO] {
        tagNames.sorted().map { name in
            TagDTO(name: name, articleCount: articles.values.filter { $0.tags.contains(name) }.count)
        }
    }

    // MARK: Sync and search

    func sync(since cursor: String?) -> SyncResponse {
        let start = min(cursor.flatMap(Int.init) ?? 0, changeLog.count)
        let end = min(start + Self.pageSize, changeLog.count)
        let slice = changeLog[start ..< end]
        var articleIDs: [String] = []
        var highlightIDs: [String] = []
        var folderIDs: [String] = []
        var tags: [String] = []
        var deletions: [Tombstone] = []
        for change in slice {
            switch change {
            case let .article(id): if !articleIDs.contains(id) { articleIDs.append(id) }
            case let .highlight(id): if !highlightIDs.contains(id) { highlightIDs.append(id) }
            case let .folder(id): if !folderIDs.contains(id) { folderIDs.append(id) }
            case let .tag(name): if !tags.contains(name) { tags.append(name) }
            case let .deleted(tombstone): deletions.append(tombstone)
            }
        }
        let allTags = tags.isEmpty ? [] : self.tags()
        return SyncResponse(
            cursor: String(end),
            hasMore: end < changeLog.count,
            articles: articleIDs.compactMap { articles[$0] }.map { stripped($0) },
            highlights: highlightIDs.compactMap { highlights[$0] },
            folders: folderIDs.compactMap { id in folders()[safe: id] },
            tags: allTags.filter { tags.contains($0.name) },
            deletions: deletions
        )
    }

    func search(_ query: String) -> [ArticleDTO] {
        let needle = query.lowercased()
        return articles.values
            .filter { $0.title.lowercased().contains(needle) || ($0.excerpt ?? "").lowercased().contains(needle) || ($0.contentHTML ?? "").lowercased().contains(needle) }
            .sorted { $0.savedAt > $1.savedAt }
            .map { stripped($0) }
    }
}

private extension Array where Element == FolderDTO {
    subscript(safe id: String) -> FolderDTO? {
        first { $0.id == id }
    }
}
