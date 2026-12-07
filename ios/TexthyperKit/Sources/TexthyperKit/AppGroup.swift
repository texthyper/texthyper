import Foundation

/// Identifiers shared by the app and the share extension. They must match
/// the entitlements in project.yml.
public enum AppGroup {
    public static let identifier = "group.com.texthyper"

    /// The app group doubles as the keychain access group on iOS.
    public static let keychainAccessGroup = identifier

    public static var containerURL: URL {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier)
            ?? FileManager.default.temporaryDirectory
    }

    public static var defaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }
}
