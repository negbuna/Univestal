import CoreData

struct PersistenceController {
    private static let model: NSManagedObjectModel = {
        let bundle = Bundle(for: WatchlistItem.self)
        guard let url = bundle.url(forResource: "Entities", withExtension: "momd"),
              let model = NSManagedObjectModel(contentsOf: url) else {
            preconditionFailure("The application bundle is missing its Entities model.")
        }
        return model
    }()

    static let preview = PersistenceController()
    let container: NSPersistentContainer

    // Previews must never open the real device database.
    private init() {
        container = NSPersistentContainer(name: "Entities", managedObjectModel: Self.model)
        let description = NSPersistentStoreDescription()
        description.type = NSInMemoryStoreType
        container.persistentStoreDescriptions = [description]
        container.loadPersistentStores { _, error in
            if let error { assertionFailure(error.localizedDescription) }
        }
    }

    init(user: User, directory: URL = NSPersistentContainer.defaultDirectoryURL()) throws {
        container = NSPersistentContainer(name: "Entities", managedObjectModel: Self.model)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let filename = user.usesLegacyStore ? "Entities.sqlite" : "Account-\(user.id).sqlite"
        let description = NSPersistentStoreDescription(url: directory.appendingPathComponent(filename))
        description.shouldAddStoreAsynchronously = false
        container.persistentStoreDescriptions = [description]
        var failure: Error?
        container.loadPersistentStores { _, error in failure = error }
        if let failure { throw failure }
    }

    func clearAccount() throws {
        let context = container.viewContext
        do {
            for entity in ["CDTrade", "StockTrade", "CDPortfolio", "WatchlistItem", "StockWatchlistItem"] {
                let request = NSFetchRequest<NSManagedObject>(entityName: entity)
                try context.fetch(request).forEach(context.delete)
            }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}
