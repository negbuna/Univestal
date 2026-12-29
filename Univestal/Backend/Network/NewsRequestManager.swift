import Foundation

actor NewsRequestManager {
    static let shared = NewsRequestManager()
    private var nextSearch: Date?

    // Reserve atomically so two overlapping searches cannot both spend the same quota.
    func reserveSearch(now: Date = .now) -> Int? {
        if let nextSearch, nextSearch > now {
            return Int(ceil(nextSearch.timeIntervalSince(now) / 60))
        }
        nextSearch = now.addingTimeInterval(3600)
        return nil
    }
}
