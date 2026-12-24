import Foundation

public enum ArticleState: String, Sendable, Codable, CaseIterable {
    case unread, liked, archived
}

public struct ArticleQuery: Sendable, Equatable {
    public var state: ArticleState?
    public var folderID: String?
    public var tag: String?
    public var cursor: String?

    public init(state: ArticleState? = nil, folderID: String? = nil, tag: String? = nil, cursor: String? = nil) {
        self.state = state
        self.folderID = folderID
        self.tag = tag
        self.cursor = cursor
    }
}

public enum APIError: Error, Sendable, Equatable, LocalizedError {
    case notSignedIn
    case unauthorized
    case notFound
    case server(status: Int, message: String?)
    case offline
    /// The device is online but the server didn't answer.
    case unreachable(host: String)
    case invalidServerURL
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .notSignedIn: "You are not signed in."
        case .unauthorized: "Your session has expired. Sign in again."
        case .notFound: "Not found on the server."
        case let .server(status, message): message ?? "The server answered with status \(status)."
        case .offline: "You are offline."
        case let .unreachable(host): "Couldn't reach \(host)."
        case .invalidServerURL: "The server address is not a valid URL."
        case let .decoding(detail): "The server sent something unexpected: \(detail)"
        }
    }

    /// Errors worth retrying later rather than dropping the queued change.
    public var isTransient: Bool {
        switch self {
        case .offline, .unreachable: true
        case let .server(status, _): status >= 500 || status == 429
        default: false
        }
    }
}

/// Everything the app needs from `/api/v1`. `HTTPAPIClient` talks to a Rails
/// server; `FixtureAPIClient` serves JSON fixtures from the bundle so the app
/// can be built and demoed before the server exists.
public protocol APIClient: Sendable {
    /// Whether a new account is free for good, for the sign-in screen.
    func foundingOffer() async throws -> FoundingOffer
    /// Step one of signing in: the address gets a six-digit code by email.
    func requestLoginCode(email: String) async throws
    /// Step two: the code buys a token.
    func signIn(email: String, code: String, deviceName: String) async throws -> String
    func signOut() async throws
    /// Step one of deleting the account: a six-digit code goes to its address.
    func requestDeletionCode() async throws
    /// Step two: the code deletes the account and everything in it.
    func deleteAccount(code: String) async throws

    func articles(_ query: ArticleQuery) async throws -> ArticleListPage
    func article(id: String) async throws -> ArticleDTO
    func saveArticle(_ input: SaveArticleInput) async throws -> ArticleDTO
    func updateArticle(id: String, _ patch: ArticlePatch) async throws -> ArticleDTO
    func deleteArticle(id: String) async throws
    func reportArticle(id: String, _ input: ArticleReportInput) async throws
    /// Counts what the What's New or review screen did.
    func recordPromptEvent(_ event: PromptEvent) async throws

    func highlights(articleID: String) async throws -> [HighlightDTO]
    func createHighlight(articleID: String, _ input: HighlightInput) async throws -> HighlightDTO
    func updateHighlight(id: String, _ input: HighlightInput) async throws -> HighlightDTO
    func deleteHighlight(id: String) async throws

    func folders() async throws -> [FolderDTO]
    func createFolder(name: String) async throws -> FolderDTO
    func tags() async throws -> [TagDTO]

    func sync(since cursor: String?) async throws -> SyncResponse
    /// The server's full-text search, best matches first: up to 200, with
    /// the last word matched from its start, for searching while typing.
    func search(_ query: String) async throws -> [ArticleDTO]

    /// Fetches a resource referenced from `content_html` (an archived image).
    func download(_ url: URL) async throws -> Data
}
