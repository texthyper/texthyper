import Foundation
import Testing
@testable import TexthyperKit

/// What the sign-in screen's server field accepts.
struct ServerAddressTests {
    @Test(arguments: [
        ("read.example.org", "https://read.example.org"),
        ("  read.example.org/ \n", "https://read.example.org"),
        ("https://read.example.org///", "https://read.example.org"),
        ("HTTPS://Read.Example.org", "https://read.example.org"),
        ("read.example.org:8443", "https://read.example.org:8443"),
        ("https://example.org/texthyper/", "https://example.org/texthyper"),
        ("https://read.example.org/?utm=1#top", "https://read.example.org"),
        ("https://someone:secret@read.example.org", "https://read.example.org"),
        ("localhost:3000", "https://localhost:3000"),
    ])
    func normalizes(input: String, expected: String) throws {
        #expect(try ServerAddress.url(from: input).absoluteString == expected)
    }

    /// App Transport Security lets these through without https.
    @Test(arguments: [
        "http://localhost:3000",
        "http://127.0.0.1:3000",
        "http://192.168.1.20",
        "http://[::1]:3000",
        "http://nas",
        "http://nas.local:3000/",
    ])
    func keepsPlainHTTPForLocalAddresses(input: String) throws {
        let url = try ServerAddress.url(from: input)
        #expect(url.scheme == "http")
        #expect(!url.absoluteString.hasSuffix("/"))
    }

    @Test(arguments: ["http://read.example.org", "http://app.texthyper.com/", "HTTP://example.org:3000"])
    func refusesPlainHTTPForPublicHosts(input: String) {
        #expect(throws: ServerAddress.Invalid.insecure) { try ServerAddress.url(from: input) }
    }

    @Test(arguments: ["", "   ", "https://", "http:///path", "ftp://read.example.org", "texthyper://articles", "not a host"])
    func refusesAddressesWithoutAHost(input: String) {
        #expect(throws: ServerAddress.Invalid.noHost) { try ServerAddress.url(from: input) }
    }

    @Test func labelsDropHTTPSButShowPlainHTTP() {
        #expect(ServerAddress.label(for: ServerSettings.productionURL) == "app.texthyper.com")
        #expect(ServerAddress.label(for: URL(string: "https://example.org/texthyper")!) == "example.org/texthyper")
        #expect(ServerAddress.label(for: ServerSettings.defaultDevelopmentURL) == "http://localhost:3000")
    }

    @Test func importPageIsOnTheAccountsServer() throws {
        let defaults = try #require(UserDefaults(suiteName: "import-url-\(UUID().uuidString)"))
        let settings = ServerSettings(defaults: defaults)
        settings.serverURL = ServerSettings.productionURL
        #expect(settings.importURL.absoluteString == "https://app.texthyper.com/import?from=ios")
        try settings.useServer(at: "example.org/texthyper/")
        #expect(settings.importURL.absoluteString == "https://example.org/texthyper/import?from=ios")
    }
}
