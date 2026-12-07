import Foundation
import Testing
import TexthyperKit

/// What the Safari extension gets when it asks the app for its token. Here
/// rather than in TexthyperKit's tests, which have no host app and so no keychain.
struct SafariExtensionReplyTests {
    let settings = ServerSettings(
        defaults: UserDefaults(suiteName: "SafariExtensionReplyTests.\(UUID())")!,
        keychain: Keychain(service: "SafariExtensionReplyTests.\(UUID())", accessGroup: nil)
    )

    init() {
        settings.serverURL = URL(string: "https://read.example.org")!
        settings.accountEmail = "reader@example.com"
    }

    @Test func handsOverTheTokenWithItsServer() {
        settings.token = "secret"
        defer { settings.token = nil }
        let reply = SafariExtensionReply.reply(to: ["type": "token"], settings: settings)
        #expect(reply["token"] as? String == "secret")
        #expect(reply["server"] as? String == "https://read.example.org")
        #expect(reply["email"] as? String == "reader@example.com")
    }

    @Test func saysNothingWhenSignedOut() {
        #expect(SafariExtensionReply.reply(to: ["type": "token"], settings: settings).isEmpty)
    }

    @Test func saysNothingInFixturesMode() {
        settings.token = "secret"
        settings.mode = .fixtures
        defer { settings.token = nil }
        #expect(SafariExtensionReply.reply(to: ["type": "token"], settings: settings).isEmpty)
    }

    @Test func ignoresOtherMessages() {
        settings.token = "secret"
        defer { settings.token = nil }
        #expect(SafariExtensionReply.reply(to: ["type": "delete-everything"], settings: settings).isEmpty)
        #expect(SafariExtensionReply.reply(to: nil, settings: settings).isEmpty)
    }
}
