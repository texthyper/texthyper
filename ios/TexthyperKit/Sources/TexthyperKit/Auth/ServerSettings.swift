import Foundation

/// Where the app talks to and who it is. Backed by the app group's defaults
/// and keychain so the share extension sees the same account.
public struct ServerSettings: Sendable {
    public enum Mode: String, Sendable, CaseIterable {
        /// A Rails server at `serverURL`.
        case server
        /// Bundled fixture JSON; no network. For development before the server exists.
        case fixtures
    }

    private static let serverURLKey = "serverURL"
    private static let modeKey = "serverMode"
    private static let fixtureAccountKey = "fixtureAccount"
    private static let tokenAccount = "token"
    private static let accountEmailKey = "accountEmail"

    // UserDefaults is thread-safe.
    private nonisolated(unsafe) let defaults: UserDefaults
    private let keychain: Keychain

    public init(defaults: UserDefaults = AppGroup.defaults, keychain: Keychain = Keychain()) {
        self.defaults = defaults
        self.keychain = keychain
    }

    public static let defaultDevelopmentURL = URL(string: "http://localhost:3000")!
    public static let productionURL = URL(string: "https://app.texthyper.com")!

    /// Where a fresh install points: debug builds at a local Rails server,
    /// release builds at app.texthyper.com. The sign-in screen can change it.
    public static var defaultServerURL: URL {
        #if DEBUG
            defaultDevelopmentURL
        #else
            productionURL
        #endif
    }

    /// Kept after signing out, so someone on their own server types it once.
    public var serverURL: URL {
        get { defaults.string(forKey: Self.serverURLKey).flatMap(URL.init(string:)) ?? Self.defaultServerURL }
        nonmutating set { defaults.set(newValue.absoluteString, forKey: Self.serverURLKey) }
    }

    /// The web page that takes an export from Pocket, Instapaper and the rest.
    /// Importing lives on the web only; `from` tells the server's log that
    /// the visit came from this app.
    public var importURL: URL {
        serverURL.appending(path: "import").appending(queryItems: [URLQueryItem(name: "from", value: "ios")])
    }

    /// Takes the sign-in screen's server field. Leaving it empty goes back to
    /// the default server.
    public func useServer(at address: String) throws(ServerAddress.Invalid) {
        if address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            defaults.removeObject(forKey: Self.serverURLKey)
        } else {
            serverURL = try ServerAddress.url(from: address)
        }
    }

    public var mode: Mode {
        get { Mode(rawValue: defaults.string(forKey: Self.modeKey) ?? "") ?? .server }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.modeKey) }
    }

    /// The bundled fixture account fixtures mode serves: `account` (the demo),
    /// `screenshots` (public-domain essays for the App Store and the homepage)
    /// or `large` (those essays cloned into a 7,000-article library).
    public var fixtureAccount: String {
        get { defaults.string(forKey: Self.fixtureAccountKey) ?? "account" }
        nonmutating set { defaults.set(newValue, forKey: Self.fixtureAccountKey) }
    }

    public var token: String? {
        get { keychain.string(for: Self.tokenAccount) }
        nonmutating set { keychain.set(newValue, for: Self.tokenAccount) }
    }

    public var accountEmail: String? {
        get { defaults.string(forKey: Self.accountEmailKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.accountEmailKey) }
    }

    public var isSignedIn: Bool {
        mode == .fixtures || token != nil
    }

    public func signOut() {
        token = nil
        accountEmail = nil
    }

    /// Builds the client for the current mode. Switching to the real server is
    /// `settings.mode = .server`; nothing else in the app changes.
    public func makeClient() -> any APIClient {
        switch mode {
        case .fixtures:
            FixtureAPIClient()
        case .server:
            HTTPAPIClient(settings: self)
        }
    }
}
