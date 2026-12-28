import Foundation
import Testing
import TexthyperKit

/// Here rather than in TexthyperKit's tests, which have no host app and so no keychain.
struct HTTPAPIClientTests {
    @Test func aServerThatDoesNotAnswerIsUnreachableNotOffline() async {
        let settings = ServerSettings(
            defaults: UserDefaults(suiteName: "HTTPAPIClientTests.\(UUID())")!,
            keychain: Keychain(service: "HTTPAPIClientTests.\(UUID())", accessGroup: nil)
        )
        settings.serverURL = URL(string: "http://127.0.0.1:1")!
        await #expect(throws: APIError.unreachable(host: "127.0.0.1:1")) {
            try await HTTPAPIClient(settings: settings).requestLoginCode(email: "reader@example.com")
        }
    }

    /// As an answer from the server it would count against a queued change,
    /// which is dropped after three.
    @Test func aCancelledRequestIsNotAnAnswer() async {
        let settings = ServerSettings(
            defaults: UserDefaults(suiteName: "HTTPAPIClientTests.\(UUID())")!,
            keychain: Keychain(service: "HTTPAPIClientTests.\(UUID())", accessGroup: nil)
        )
        settings.serverURL = URL(string: "http://127.0.0.1:1")!
        let request = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await HTTPAPIClient(settings: settings).requestLoginCode(email: "reader@example.com")
        }
        await #expect(throws: CancellationError.self) { try await request.value }
    }

    /// Images load from whatever host the page used, and archived ones from
    /// public signed addresses. A page can also name an API address as an image.
    @Test(arguments: [
        "https://images.example.net/photo.png",
        "https://read.example.org/rails/active_storage/blobs/proxy/signed/photo.png",
        "https://read.example.org/api/v1/sync",
    ])
    func imageDownloadsCarryNoToken(address: String) async throws {
        let settings = ServerSettings(
            defaults: UserDefaults(suiteName: "HTTPAPIClientTests.\(UUID())")!,
            keychain: Keychain(service: "HTTPAPIClientTests.\(UUID())", accessGroup: nil)
        )
        settings.serverURL = URL(string: "https://read.example.org")!
        settings.token = "th_test"
        defer { settings.signOut() }
        try #require(settings.token == "th_test")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [EchoAuthorization.self]
        let client = HTTPAPIClient(settings: settings, session: URLSession(configuration: configuration))
        let answer = try await client.download(#require(URL(string: address)))
        #expect(String(decoding: answer, as: UTF8.self) == "none")
    }
}

/// Answers every request with the Authorization header it carried.
private final class EchoAuthorization: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let authorization = request.value(forHTTPHeaderField: "Authorization") ?? "none"
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(authorization.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
