import Foundation

enum APIResourceType: String {
    case stockQuote
    case stockMetrics
    case stockLookup
    case cryptoPrice
    case cryptoDetails
    case newsArticle
    
    var cachePolicy: CachePolicy {
        switch self {
        case .stockQuote:    return .short    // 30 sec
        case .stockMetrics:  return .medium   // 5 min
        case .stockLookup:   return .long     // 30 min
        case .cryptoPrice:   return .medium   // 5 min
        case .cryptoDetails: return .medium   // 5 min
        case .newsArticle:   return .long     // 30 min
        }
    }
    
}

@MainActor
class APICache {
    static let shared = APICache()
    
    private var cacheStores: [APIResourceType: any ExpiringCache] = [:]
    
    private func store<T: Codable & Sendable>(for type: APIResourceType) -> CacheStore<String, T> {
        if let existing = cacheStores[type] as? CacheStore<String, T> {
            return existing
        }
        let new = CacheStore<String, T>(name: type.rawValue)
        cacheStores[type] = new
        return new
    }
    
    func cache<T: Codable & Sendable>(_ value: T, type: APIResourceType, key: String) async {
        do {
            try await store(for: type).cache(value, for: key, policy: type.cachePolicy)
        } catch {
            print("❌ Failed to cache value: \(error)")
        }
    }
    
    func value<T: Codable & Sendable>(type: APIResourceType, key: String) async -> T? {
        await store(for: type).value(for: key)
    }

    func clearExpired() async {
        for cache in cacheStores.values { await cache.clearExpired() }
    }
}
