import Foundation

struct User: Identifiable {
    let id: String
    let username: String
    let joinedAt: Date?
    let usesLegacyStore: Bool
}

struct Credentials: Codable {
    let username: String
    let password: String
    var accountID: UUID?
    var joinedAt: Date?
}

struct Registration {
    let username: String
    let password: String
    let confirmation: String

    var name: String { username.trimmingCharacters(in: .whitespacesAndNewlines) }
    var validName: Bool { name.count >= 3 }
    var validPassword: Bool { password.count >= 6 }
    var matches: Bool { !confirmation.isEmpty && password == confirmation }
    var isValid: Bool { validName && validPassword && matches }
}

enum AuthError: LocalizedError {
    case invalidInput, usernameTaken, userNotFound, invalidPassword, storageError

    var errorDescription: String? {
        switch self {
        case .invalidInput: return "Check your username and password."
        case .usernameTaken: return "That username is taken on this device. Try another or log in."
        case .userNotFound, .invalidPassword: return "Check your username and password and try again."
        case .storageError: return "Unable to access your account on this device. Please try again."
        }
    }
}
