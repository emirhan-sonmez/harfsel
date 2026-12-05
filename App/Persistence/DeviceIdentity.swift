import Foundation
import Security

@MainActor
enum DeviceIdentity {
    enum IdentityError: Error { case unavailable }

    private static func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "com.emirhansonmez.harfsel.identity",
            kSecAttrAccount as String: "anonymous-device",
            kSecAttrSynchronizable as String: false
        ]
    }

    static func load() throws -> String {
        let query = baseQuery()
        var lookup = query
        lookup[kSecReturnData as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(lookup as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data,
           let value = String(data: data, encoding: .utf8), UUID(uuidString: value) != nil {
            return value
        }
        guard status == errSecItemNotFound else { throw IdentityError.unavailable }
        return try create(query: query)
    }

    static func reset() throws -> String {
        let query = baseQuery()
        let deleted = SecItemDelete(query as CFDictionary)
        guard deleted == errSecSuccess || deleted == errSecItemNotFound else { throw IdentityError.unavailable }
        return try create(query: query)
    }

    private static func create(query: [String: Any]) throws -> String {
        let value = UUID().uuidString.lowercased()
        var insertion = query
        insertion[kSecValueData as String] = Data(value.utf8)
        insertion[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(insertion as CFDictionary, nil)
        guard added == errSecSuccess else { throw IdentityError.unavailable }
        return value
    }
}
