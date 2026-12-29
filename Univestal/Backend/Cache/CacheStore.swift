import Foundation

enum CachePolicy {
    case short     // 30 seconds
    case medium    // 5 minutes
    case long      // 30 minutes
    case custom(TimeInterval)
    
    var duration: TimeInterval {
        switch self {
        case .short:  return 30
        case .medium: return 300
        case .long:   return 1800
        case .custom(let interval): return interval
        }
    }
}

protocol ExpiringCache: Actor {
    func clearExpired()
}

actor CacheStore<Key: Codable & Hashable & Sendable, Value: Codable & Sendable>: ExpiringCache {
    private struct CachedItem: Codable {
        let value: Value
        let timestamp: Date
        let policy: TimeInterval
        var isExpired: Bool { Date().timeIntervalSince(timestamp) >= policy }
    }

    private let persistentStore: String
    private lazy var storage: [Key: CachedItem] = {
        guard let data = UserDefaults.standard.data(forKey: persistentStore),
              let entries = try? JSONDecoder().decode([Key: CachedItem].self, from: data) else { return [:] }
        return entries.filter { !$0.value.isExpired }
    }()

    init(name: String) {
        persistentStore = "com.univestal.cache.\(name)"
    }

    func cache(_ value: Value, for key: Key, policy: CachePolicy) throws {
        storage[key] = CachedItem(value: value, timestamp: Date(), policy: policy.duration)
        try save()
    }

    func value(for key: Key) -> Value? {
        guard let item = storage[key], !item.isExpired else {
            storage[key] = nil
            return nil
        }
        return item.value
    }

    func clearExpired() {
        storage = storage.filter { !$0.value.isExpired }
        try? save()
    }

    private func save() throws {
        let data = try JSONEncoder().encode(storage)
        UserDefaults.standard.set(data, forKey: persistentStore)
    }
}
