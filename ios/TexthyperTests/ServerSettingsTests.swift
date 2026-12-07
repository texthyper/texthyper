import Foundation
import Testing
import TexthyperKit

/// Which server the app, the share extension and the Safari extension talk to.
/// Here rather than in TexthyperKit's tests, which have no host app and so no keychain.
struct ServerSettingsTests {
    let settings = ServerSettings(
        defaults: UserDefaults(suiteName: "ServerSettingsTests.\(UUID())")!,
        keychain: Keychain(service: "ServerSettingsTests.\(UUID())", accessGroup: nil)
    )

    @Test func startsAtTheDefaultServer() {
        #expect(settings.serverURL == ServerSettings.defaultServerURL)
    }

    @Test func usesTheServerTypedOnTheSignInScreen() throws {
        try settings.useServer(at: "read.example.org/")
        #expect(settings.serverURL.absoluteString == "https://read.example.org")
    }

    @Test func keepsTheServerWhenTheAddressIsRefused() throws {
        try settings.useServer(at: "read.example.org")
        #expect(throws: ServerAddress.Invalid.insecure) { try settings.useServer(at: "http://read.example.org") }
        #expect(throws: ServerAddress.Invalid.noHost) { try settings.useServer(at: "https://") }
        #expect(settings.serverURL.absoluteString == "https://read.example.org")
    }

    @Test func anEmptyAddressGoesBackToTheDefault() throws {
        try settings.useServer(at: "read.example.org")
        try settings.useServer(at: "  ")
        #expect(settings.serverURL == ServerSettings.defaultServerURL)
    }

    @Test func signingOutKeepsTheServer() throws {
        try settings.useServer(at: "read.example.org")
        settings.token = "secret"
        settings.accountEmail = "reader@example.com"
        settings.signOut()
        #expect(settings.token == nil)
        #expect(settings.accountEmail == nil)
        #expect(settings.serverURL.absoluteString == "https://read.example.org")
    }

    @Test func theSafariExtensionGetsTheChosenServer() throws {
        try settings.useServer(at: "read.example.org")
        settings.token = "secret"
        defer { settings.token = nil }
        let reply = SafariExtensionReply.reply(to: ["type": "token"], settings: settings)
        #expect(reply["server"] as? String == "https://read.example.org")
    }
}
