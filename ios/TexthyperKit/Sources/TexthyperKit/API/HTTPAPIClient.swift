import Foundation

/// `/api/v1` over URLSession. Reads the server URL and token from
/// `ServerSettings` on every call so changes apply without rebuilding the client.
public struct HTTPAPIClient: APIClient {
    private let settings: ServerSettings
    private let session: URLSession

    public init(settings: ServerSettings, session: URLSession = .shared) {
        self.settings = settings
        self.session = session
    }

    // MARK: Accounts

    public func foundingOffer() async throws -> FoundingOffer {
        try await send("GET", "founding_offer", authenticated: false)
    }

    public func requestLoginCode(email: String) async throws {
        let request = try makeRequest("POST", "login_codes", query: [], bodyData: APIJSON.encoder.encode(["email": email]), authenticated: false)
        _ = try await perform(request)
    }

    public func signIn(email: String, code: String, deviceName: String) async throws -> String {
        let body = ["email": email, "code": code, "device_name": deviceName, "platform": "ios"]
        do {
            let response: TokenResponse = try await send("POST", "tokens", body: body, authenticated: false)
            return response.token
        } catch APIError.unauthorized {
            // 401 here is a wrong or expired code, not a dead session.
            throw APIError.server(status: 401, message: "That code didn't work. Check it, or request a new one.")
        }
    }

    public func signOut() async throws {
        try await sendIgnoringBody("DELETE", "tokens/current")
    }

    public func requestDeletionCode() async throws {
        try await sendIgnoringBody("POST", "me/deletion_code")
    }

    public func deleteAccount(code: String) async throws {
        try await sendIgnoringBody("DELETE", "me", bodyData: APIJSON.encoder.encode(["code": code]))
    }

    // MARK: Articles

    public func articles(_ query: ArticleQuery) async throws -> ArticleListPage {
        var items: [URLQueryItem] = []
        if let state = query.state { items.append(.init(name: "state", value: state.rawValue)) }
        if let folderID = query.folderID { items.append(.init(name: "folder_id", value: folderID)) }
        if let tag = query.tag { items.append(.init(name: "tag", value: tag)) }
        if let cursor = query.cursor { items.append(.init(name: "cursor", value: cursor)) }
        return try await send("GET", "articles", query: items)
    }

    public func article(id: String) async throws -> ArticleDTO {
        try await send("GET", "articles/\(id)")
    }

    public func saveArticle(_ input: SaveArticleInput) async throws -> ArticleDTO {
        try await send("POST", "articles", body: input)
    }

    public func updateArticle(id: String, _ patch: ArticlePatch) async throws -> ArticleDTO {
        try await send("PATCH", "articles/\(id)", body: patch)
    }

    public func deleteArticle(id: String) async throws {
        try await sendIgnoringBody("DELETE", "articles/\(id)")
    }

    public func reportArticle(id: String, _ input: ArticleReportInput) async throws {
        try await sendIgnoringBody("POST", "articles/\(id)/reports", bodyData: APIJSON.encoder.encode(input))
    }

    public func recordPromptEvent(_ event: PromptEvent) async throws {
        try await sendIgnoringBody("POST", "prompt_events", bodyData: APIJSON.encoder.encode(event))
    }

    // MARK: Highlights

    public func highlights(articleID: String) async throws -> [HighlightDTO] {
        try await send("GET", "articles/\(articleID)/highlights")
    }

    public func createHighlight(articleID: String, _ input: HighlightInput) async throws -> HighlightDTO {
        try await send("POST", "articles/\(articleID)/highlights", body: input)
    }

    public func updateHighlight(id: String, _ input: HighlightInput) async throws -> HighlightDTO {
        try await send("PATCH", "highlights/\(id)", body: input)
    }

    public func deleteHighlight(id: String) async throws {
        try await sendIgnoringBody("DELETE", "highlights/\(id)")
    }

    // MARK: Organize

    public func folders() async throws -> [FolderDTO] {
        try await send("GET", "folders")
    }

    public func createFolder(name: String) async throws -> FolderDTO {
        try await send("POST", "folders", body: ["name": name])
    }

    public func tags() async throws -> [TagDTO] {
        try await send("GET", "tags")
    }

    // MARK: Sync and search

    public func sync(since cursor: String?) async throws -> SyncResponse {
        var items: [URLQueryItem] = []
        if let cursor { items.append(.init(name: "since", value: cursor)) }
        return try await send("GET", "sync", query: items)
    }

    public func search(_ query: String) async throws -> [ArticleDTO] {
        struct Response: Decodable { var articles: [ArticleDTO] }
        let response: Response = try await send("GET", "search", query: [
            .init(name: "q", value: query),
            .init(name: "prefix", value: "true"),
            .init(name: "limit", value: "200"),
        ])
        return response.articles
    }

    public func download(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        if let token = settings.token {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await perform(request)
        guard (200 ..< 300).contains(response.statusCode) else {
            throw APIError.server(status: response.statusCode, message: nil)
        }
        return data
    }

    // MARK: Plumbing

    private func send<Response: Decodable>(_ method: String, _ path: String, query: [URLQueryItem] = [], authenticated: Bool = true) async throws -> Response {
        let request = try makeRequest(method, path, query: query, bodyData: nil, authenticated: authenticated)
        return try await decode(perform(request))
    }

    private func send<Body: Encodable, Response: Decodable>(_ method: String, _ path: String, body: Body, authenticated: Bool = true) async throws -> Response {
        let data = try APIJSON.encoder.encode(body)
        let request = try makeRequest(method, path, query: [], bodyData: data, authenticated: authenticated)
        return try await decode(perform(request))
    }

    private func sendIgnoringBody(_ method: String, _ path: String, bodyData: Data? = nil) async throws {
        let request = try makeRequest(method, path, query: [], bodyData: bodyData, authenticated: true)
        _ = try await perform(request)
    }

    private func makeRequest(_ method: String, _ path: String, query: [URLQueryItem], bodyData: Data?, authenticated: Bool) throws -> URLRequest {
        var components = URLComponents(url: settings.serverURL.appending(path: "api/v1/\(path)"), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw APIError.invalidServerURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if authenticated {
            guard let token = settings.token else { throw APIError.notSignedIn }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let bodyData {
            request.httpBody = bodyData
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            switch error.code {
            case .cancelled:
                // Not an answer from the server: a queued change must not count it as a failed attempt.
                throw CancellationError()
            case .notConnectedToInternet, .networkConnectionLost, .internationalRoamingOff, .dataNotAllowed:
                throw APIError.offline
            case .cannotConnectToHost, .cannotFindHost, .timedOut, .dnsLookupFailed:
                throw APIError.unreachable(host: Self.displayHost(request.url))
            default:
                throw APIError.server(status: 0, message: error.localizedDescription)
            }
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.server(status: 0, message: "Not an HTTP response")
        }
        switch http.statusCode {
        case 200 ..< 300:
            return (data, http)
        case 401:
            throw APIError.unauthorized
        case 404:
            throw APIError.notFound
        default:
            throw APIError.server(status: http.statusCode, message: Self.errorMessage(from: data))
        }
    }

    private func decode<Response: Decodable>(_ result: (Data, HTTPURLResponse)) throws -> Response {
        do {
            return try APIJSON.decoder.decode(Response.self, from: result.0)
        } catch {
            throw APIError.decoding(String(describing: error))
        }
    }

    private static func errorMessage(from data: Data) -> String? {
        struct ErrorBody: Decodable { var error: String?; var errors: [String]? }
        guard let body = try? JSONDecoder().decode(ErrorBody.self, from: data) else { return nil }
        return body.error ?? body.errors?.joined(separator: "\n")
    }

    private static func displayHost(_ url: URL?) -> String {
        guard let host = url?.host() else { return "the server" }
        return url?.port.map { "\(host):\($0)" } ?? host
    }
}
