import Foundation
import Combine
import CoreData

@MainActor
final class SessionManager: ObservableObject {
    @Published private(set) var currentUser: User?
    private(set) var store: PersistenceController?
    private let directory: URL

    init(directory: URL = NSPersistentContainer.defaultDirectoryURL()) {
        self.directory = directory
    }

    func saveSession(user: User) throws {
        store = try PersistenceController(user: user, directory: directory)
        currentUser = user
    }

    var photoURL: URL? {
        currentUser.map { directory.appendingPathComponent("Profile-\($0.id).jpg") }
    }

    func clearSession() {
        currentUser = nil
        store = nil
    }
}
