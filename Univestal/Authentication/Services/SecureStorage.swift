import Foundation
import Security

protocol SecureStorageProtocol {
    func insert(_ credentials: Credentials) throws
    func updatePassword(_ password: String, for username: String) throws
    func getCredentials(for username: String) throws -> Credentials
    func legacyUsernames() throws -> [String]
    func deleteUser(_ username: String) throws
}

struct SecureStorage: SecureStorageProtocol {
    var service = "com.univestal.auth"

    private func query(_ username: String? = nil) -> [String: Any] {
        var attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ]
        attributes[kSecAttrAccount as String] = username
        return attributes
    }

    func insert(_ credentials: Credentials) throws {
        var item = query(credentials.username)
        item[kSecValueData as String] = Data(credentials.password.utf8)
        item[kSecAttrGeneric as String] = Data((credentials.accountID ?? UUID()).uuidString.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        switch SecItemAdd(item as CFDictionary, nil) {
        case errSecSuccess: return
        case errSecDuplicateItem: throw AuthError.usernameTaken
        default: throw AuthError.storageError
        }
    }

    func updatePassword(_ password: String, for username: String) throws {
        let change = [kSecValueData as String: Data(password.utf8)]
        guard SecItemUpdate(query(username) as CFDictionary, change as CFDictionary) == errSecSuccess
        else { throw AuthError.storageError }
    }

    func getCredentials(for username: String) throws -> Credentials {
        var request = query(username)
        request[kSecReturnData as String] = true
        request[kSecReturnAttributes as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        if status == errSecItemNotFound { throw AuthError.userNotFound }
        guard status == errSecSuccess, let item = result as? [String: Any],
              let data = item[kSecValueData as String] as? Data,
              let password = String(data: data, encoding: .utf8)
        else { throw AuthError.storageError }

        var id: UUID?
        if let value = item[kSecAttrGeneric as String] as? Data {
            id = UUID(uuidString: String(decoding: value, as: UTF8.self))
            guard id != nil else { throw AuthError.storageError }
        }
        return Credentials(username: username, password: password, accountID: id,
                           joinedAt: item[kSecAttrCreationDate as String] as? Date)
    }

    // Older builds wrote only the password hash and shared one database.
    func legacyUsernames() throws -> [String] {
        var request = query()
        request[kSecReturnAttributes as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitAll
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let items = result as? [[String: Any]] else { throw AuthError.storageError }
        return items.filter { $0[kSecAttrGeneric as String] == nil }
            .compactMap { $0[kSecAttrAccount as String] as? String }
    }

    func deleteUser(_ username: String) throws {
        let status = SecItemDelete(query(username) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw AuthError.storageError }
    }
}
