import Foundation
import Security

/// Minimal keychain wrapper for the API token, shared with the extension
/// through the app group.
public struct Keychain: Sendable {
    public var service: String
    public var accessGroup: String?

    public init(service: String = "com.texthyper.api", accessGroup: String? = AppGroup.keychainAccessGroup) {
        self.service = service
        self.accessGroup = accessGroup
    }

    public func string(for account: String) -> String? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public func set(_ value: String?, for account: String) {
        guard let value else {
            SecItemDelete(baseQuery(account: account) as CFDictionary)
            return
        }
        let data = Data(value.utf8)
        var query = baseQuery(account: account)
        let update: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    private func baseQuery(account: String) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        // The simulator has no shared keychain; access groups only work on devices
        // and in the extension on device.
        #if !targetEnvironment(simulator)
            if let accessGroup {
                query[kSecAttrAccessGroup as String] = accessGroup
            }
        #endif
        return query
    }
}
