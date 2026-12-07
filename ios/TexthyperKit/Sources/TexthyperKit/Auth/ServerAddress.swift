import Foundation
import Network

/// Turns what someone types for a server into the URL the API client uses.
public enum ServerAddress {
    public enum Invalid: LocalizedError, Equatable {
        case noHost
        case insecure

        public var errorDescription: String? {
            switch self {
            case .noHost: "Enter a server address like app.texthyper.com."
            case .insecure: "This server needs https. Plain http only works for local addresses."
            }
        }
    }

    /// A bare host gets `https://`; trailing slashes, queries and fragments go.
    public static func url(from input: String) throws(Invalid) -> URL {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let address = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard var components = URLComponents(string: address),
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host?.lowercased(), !host.isEmpty
        else { throw .noHost }
        guard scheme == "https" || isLocal(host) else { throw .insecure }

        components.scheme = scheme
        components.host = host
        components.user = nil
        components.password = nil
        components.query = nil
        components.fragment = nil
        while components.path.hasSuffix("/") { components.path.removeLast() }
        guard let url = components.url else { throw .noHost }
        return url
    }

    /// The address as the sign-in screen names it: `app.texthyper.com`. Plain
    /// http stays visible.
    public static func label(for url: URL) -> String {
        let address = url.absoluteString
        return address.hasPrefix("https://") ? String(address.dropFirst("https://".count)) : address
    }

    /// The hosts App Transport Security lets the app reach over plain http
    /// (with `NSAllowsLocalNetworking`, as the app and share extension have):
    /// IP addresses, unqualified names such as `localhost`, and `.local`.
    static func isLocal(_ host: String) -> Bool {
        let bare = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        return !bare.contains(".") || bare.hasSuffix(".local") || IPv4Address(bare) != nil || IPv6Address(bare) != nil
    }
}
