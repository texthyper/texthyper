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
}
