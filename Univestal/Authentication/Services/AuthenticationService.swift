import Foundation
import CryptoKit
import CommonCrypto
import Combine

@MainActor
final class AuthenticationService: ObservableObject, AuthenticationServiceProtocol {
    private let storage: SecureStorageProtocol
    private let defaults: UserDefaults
    let sessionManager: SessionManager

    init(storage: SecureStorageProtocol = SecureStorage(), sessionManager: SessionManager, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.storage = storage
        self.sessionManager = sessionManager
    }

    func signIn(username: String, password: String) async throws -> User {
        guard !username.isEmpty, !password.isEmpty else { throw AuthError.invalidInput }
        // Try the exact legacy spelling first, including any surrounding spaces.
        let record: Credentials
        do {
            record = try storage.getCredentials(for: username)
        } catch AuthError.userNotFound {
            let trimmed = username.trimmingCharacters(in: .whitespacesAndNewlines)
            guard username != trimmed, !trimmed.isEmpty else { throw AuthError.userNotFound }
            record = try storage.getCredentials(for: trimmed)
        }
        try await Password.verify(password, against: record.password)
        if !record.password.hasPrefix("v2:") {
            let upgraded = try await Password.encode(password)
            try storage.updatePassword(upgraded, for: record.username)
        }

        if let id = record.accountID {
            return User(id: id.uuidString, username: record.username, joinedAt: record.joinedAt, usesLegacyStore: false)
        }
        // Never assign shared history to a guessed owner, even after another user deletes their account.
        let key = "univestal.legacy.shared"
        if try storage.legacyUsernames().count > 1 { defaults.set(true, forKey: key) }
        return User(id: Password.digest(record.username), username: record.username, joinedAt: record.joinedAt,
                    usesLegacyStore: !defaults.bool(forKey: key))
    }

    func signUp(username: String, password: String) async throws -> User {
        let input = Registration(username: username, password: password, confirmation: password)
        guard input.isValid else { throw AuthError.invalidInput }
        let id = UUID()
        let encoded = try await Password.encode(password)
        try storage.insert(Credentials(username: input.name, password: encoded, accountID: id))
        return User(id: id.uuidString, username: input.name, joinedAt: Date(), usesLegacyStore: false)
    }

    func signOut() async throws { sessionManager.clearSession() }

    func resetPassword(username: String, currentPassword: String, newPassword: String) async throws {
        guard newPassword.count >= 6 else { throw AuthError.invalidInput }
        let record = try storage.getCredentials(for: username)
        try await Password.verify(currentPassword, against: record.password)
        let encoded = try await Password.encode(newPassword)
        try storage.updatePassword(encoded, for: username)
    }

    func migrateUser(username: String, legacyCredentials: String) async throws {
        guard let data = Data(base64Encoded: legacyCredentials),
              let record = try? JSONDecoder().decode(Credentials.self, from: data),
              record.username == username else { throw AuthError.invalidInput }
        try storage.insert(Credentials(username: username, password: record.password))
    }

    func deleteAccount(username: String) throws {
        guard let user = sessionManager.currentUser, user.username == username,
              let store = sessionManager.store else { throw AuthError.invalidInput }
        if let url = sessionManager.photoURL, FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        try store.clearAccount()
        try storage.deleteUser(username)
        sessionManager.clearSession()
    }
}

private enum Password {
    static func digest(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func encode(_ password: String) async throws -> String {
        let salt = UUID().uuidString
        return try await derive(password, salt: salt)
    }

    static func verify(_ password: String, against stored: String) async throws {
        let parts = stored.split(separator: ":")
        let candidate: String
        if parts.count == 3, parts.first == "v2" {
            candidate = try await derive(password, salt: String(parts[1]))
        } else {
            candidate = digest(password)
        }
        guard candidate == stored else { throw AuthError.invalidPassword }
    }

    private static func derive(_ password: String, salt: String) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            var bytes = [UInt8](repeating: 0, count: 32)
            let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.utf8.count,
                                              Array(salt.utf8), salt.utf8.count,
                                              CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &bytes, 32)
            guard status == kCCSuccess else { throw AuthError.storageError }
            return "v2:\(salt):\(Data(bytes).base64EncodedString())"
        }.value
    }
}
