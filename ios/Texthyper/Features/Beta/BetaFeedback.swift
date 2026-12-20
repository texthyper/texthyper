import UIKit

/// An email to us with the version and device filled in. Not TestFlight's
/// own feedback, which many testers never find and we can't reply to.
enum BetaFeedback {
    static let address = "hello@texthyper.com"

    static let betaSubject = "Texthyper beta feedback"

    @MainActor
    static func emailURL(subject: String = betaSubject) -> URL {
        emailURL(subject: subject, version: version, device: "\(deviceModel), \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
    }

    static func emailURL(subject: String = betaSubject, version: String, device: String) -> URL {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = address
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: "\n\n\nTexthyper \(version)\n\(device)"),
        ]
        return components.url!
    }

    /// "1.3.1 (300)"
    static var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] ?? "") (\(info["CFBundleVersion"] ?? ""))"
    }

    /// "iPhone18,1"
    private static var deviceModel: String {
        var system = utsname()
        uname(&system)
        return withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
}
