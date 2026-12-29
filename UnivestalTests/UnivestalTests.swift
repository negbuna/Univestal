import XCTest
import CryptoKit
import CoreData
@testable import Univestal

private final class TestCredentials: SecureStorageProtocol {
    var rows: [String: Credentials] = [:]

    func insert(_ credentials: Credentials) throws {
        guard rows[credentials.username] == nil else { throw AuthError.usernameTaken }
        rows[credentials.username] = credentials
    }

    func updatePassword(_ password: String, for username: String) throws {
        let previous = try getCredentials(for: username)
        rows[username] = Credentials(username: username, password: password, accountID: previous.accountID)
    }

    func getCredentials(for username: String) throws -> Credentials {
        guard let row = rows[username] else { throw AuthError.userNotFound }
        return row
    }

    func legacyUsernames() -> [String] { rows.values.filter { $0.accountID == nil }.map(\.username) }
    func deleteUser(_ username: String) { rows[username] = nil }
}

final class UnivestalTests: XCTestCase {
    @MainActor
    func testLegacyLoginAndSharedHistory() async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storage = TestCredentials()
        let service = AuthenticationService(storage: storage, sessionManager: SessionManager(directory: FileManager.default.temporaryDirectory), defaults: defaults)
        let oldHash = SHA256.hash(data: Data("test".utf8)).map { String(format: "%02x", $0) }.joined()
        try storage.insert(Credentials(username: "ab", password: oldHash))
        let original = try await service.signIn(username: "ab", password: "test")
        XCTAssertTrue(original.usesLegacyStore)
        XCTAssertTrue(try storage.getCredentials(for: "ab").password.hasPrefix("v2:"))
        try storage.insert(Credentials(username: "cd", password: oldHash))
        let second = try await service.signIn(username: "cd", password: "test")
        XCTAssertFalse(second.usesLegacyStore)
        storage.deleteUser("cd")
        let remaining = try await service.signIn(username: "ab", password: "test")
        XCTAssertFalse(remaining.usesLegacyStore)
        XCTAssertEqual(remaining.id, original.id)
    }

    @MainActor
    func testMissingNewsKeyAndRateLimit() async {
        let missing = News(apiKey: "") { _ in
            XCTFail("No request should run without a key")
            throw URLError(.badURL)
        }
        await missing.refresh("")
        XCTAssertNotNil(missing.message)
        XCTAssertFalse(missing.isLoading)
        let limited = News(apiKey: "fixture", limiter: NewsRequestManager()) { url in
            (Data(), HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: nil)!)
        }
        await limited.refresh("")
        XCTAssertTrue(limited.message?.contains("limit") == true)
        XCTAssertFalse(limited.isLoading)
    }

    func testQuoteCacheExpiry() async throws {
        let name = UUID().uuidString
        defer { UserDefaults.standard.removeObject(forKey: "com.univestal.cache.\(name)") }
        let cache = CacheStore<String, Double>(name: name)
        try await cache.cache(25.0, for: "ABC", policy: .short)
        let fresh = await cache.value(for: "ABC")
        XCTAssertEqual(fresh, 25)
        try await cache.cache(26.0, for: "ABC", policy: .custom(0))
        let expired = await cache.value(for: "ABC")
        XCTAssertNil(expired)
        XCTAssertNotEqual(CoinGeckoEndpoint.MarketData(page: 1).cacheKey, CoinGeckoEndpoint.MarketData(page: 2).cacheKey)
    }

    func testRegistration() {
        XCTAssertFalse(Registration(username: "ab ", password: "123456", confirmation: "123456").isValid)
        XCTAssertFalse(Registration(username: "abc", password: "", confirmation: "").matches)
        XCTAssertFalse(Registration(username: "abc", password: "short", confirmation: "short").isValid)
        XCTAssertFalse(Registration(username: "abc", password: "abc123", confirmation: "abc124").isValid)
        XCTAssertTrue(Registration(username: " abc ", password: "abc123", confirmation: "abc123").isValid)
    }

    @MainActor
    func testAccountLifecycle() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let session = SessionManager(directory: directory)
        let storage = TestCredentials()
        let service = AuthenticationService(storage: storage, sessionManager: session)
        let form = AuthenticationViewModel(service: service)
        form.navigate(to: .signup)
        await form.submit(Registration(username: "alice", password: "abc123", confirmation: "oops"))
        XCTAssertNil(session.currentUser)
        XCTAssertTrue(storage.rows.isEmpty)
        await form.submit(Registration(username: " alice ", password: "abc123", confirmation: "abc123"))
        let first = try XCTUnwrap(session.currentUser)
        XCTAssertEqual(first.username, "alice")
        XCTAssertFalse(form.busy)
        let context = try XCTUnwrap(session.store?.container.viewContext)
        let trading = TradingEnvironment(context: context)
        XCTAssertEqual(trading.portfolioBalance, 100_000)
        try trading.executeStockTrade(symbol: "ABC", name: "Example", quantity: 2, currentPrice: 10)
        AppData(context: context).toggleWatchlist(for: "bitcoin")
        try await service.signOut()
        XCTAssertNil(session.store)
        await form.submit(Registration(username: "alice", password: "new123", confirmation: "new123"))
        XCTAssertNil(session.currentUser)
        XCTAssertNotNil(form.errorMessage)
        form.navigate(to: .login)
        await form.submit(Registration(username: "alice", password: "wrong", confirmation: ""))
        XCTAssertNil(session.currentUser)
        form.navigate(to: .signup)
        await form.submit(Registration(username: "bravo", password: "abc123", confirmation: "abc123"))
        let other = try XCTUnwrap(session.store?.container.viewContext)
        XCTAssertEqual(TradingEnvironment(context: other).portfolioBalance, 100_000)
        XCTAssertTrue(AppData(context: other).watchlist.isEmpty)
        XCTAssertThrowsError(try service.deleteAccount(username: "alice"))
        try service.deleteAccount(username: "bravo")
        XCTAssertNil(session.currentUser)
        XCTAssertNil(storage.rows["bravo"])
        form.navigate(to: .login)
        await form.submit(Registration(username: "alice", password: "abc123", confirmation: ""))
        XCTAssertEqual(session.currentUser?.id, first.id)
        let restored = try XCTUnwrap(session.store?.container.viewContext)
        XCTAssertEqual(TradingEnvironment(context: restored).portfolioBalance, 99_980)
        XCTAssertEqual(AppData(context: restored).watchlist, ["bitcoin"])
        try await service.resetPassword(username: "alice", currentPassword: "abc123", newPassword: "changed")
        try await service.signOut()
        let updated = try await service.signIn(username: "alice", password: "changed")
        XCTAssertEqual(updated.id, first.id)
    }

    @MainActor
    func testTrading() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let user = User(id: UUID().uuidString, username: "demo", joinedAt: nil, usesLegacyStore: false)
        let store = try PersistenceController(user: user, directory: directory)
        let t = TradingEnvironment(context: store.container.viewContext)
        for units in [0, -1, Double.nan, .infinity] {
            XCTAssertThrowsError(try t.executeStockTrade(symbol: "X", name: "X", quantity: units, currentPrice: 8))
        }
        XCTAssertThrowsError(try t.executeSell(coinId: "x", symbol: "X", name: "X", quantity: 0.0000001, currentPrice: 10))
        XCTAssertThrowsError(try t.executeStockTrade(symbol: "X", name: "X", quantity: 1, currentPrice: 0))
        XCTAssertThrowsError(try t.executeStockTrade(symbol: "X", name: "X", quantity: 1, currentPrice: 100_001))
        try t.executeTrade(coinId: "x", symbol: "X", name: "X", quantity: 2, currentPrice: 10)
        try t.executeTrade(coinId: "x", symbol: "X", name: "X", quantity: 2, currentPrice: 20)
        try t.executeSell(coinId: "x", symbol: "X", name: "X", quantity: 1, currentPrice: 30)
        XCTAssertEqual(t.holdings.count, 1)
        XCTAssertEqual(t.holdings.first?.purchasePrice, 15)
        XCTAssertEqual(t.holdings.first?.quantity, 3)
        XCTAssertEqual(t.portfolioBalance, 99_970)
        try t.executeSell(coinId: "x", symbol: "X", name: "X", quantity: 3, currentPrice: 30)
        XCTAssertTrue(t.holdings.isEmpty)
        XCTAssertEqual(t.totalPortfolioValue, 100_060)
        try t.resetPortfolio()
        XCTAssertEqual(t.portfolioBalance, 100_000)
        XCTAssertTrue(t.fetchCryptoTrades().isEmpty)
    }

    @MainActor
    func testNewsSearchAndPagination() async throws {
        var requests = 0
        let news = News(apiKey: "fixture", limiter: NewsRequestManager()) { url in
            requests += 1
            let parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
            XCTAssertEqual(parts?.queryItems?.first { $0.name == "search" }?.value, "A&B")
            let payload = """
            {"meta":{"found":2,"returned":1,"limit":1,"page":\(requests)},"data":[
            {"uuid":"\(requests)","title":"Market","url":"https://example.org","language":"en",
            "published_at":"2025-03-01T10:00:00Z","source":"Fixture","categories":[]}]}
            """
            return (Data(payload.utf8), HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        }
        await news.refresh(" A&B ")
        XCTAssertEqual(news.articles.count, 1)
        await news.nextPage()
        await news.nextPage()
        XCTAssertEqual(news.articles.map(\.id), ["1", "2"])
        await news.refresh("blocked")
        XCTAssertNotNil(news.message)
        XCTAssertEqual(news.articles.count, 2)
        XCTAssertEqual(requests, 2)
        XCTAssertFalse(news.isLoading)
    }
}

private final class MarketFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        var status = 200
        let payload: String
        switch url.path {
        case "/api/v1/quote":
            if url.query?.contains("LIMIT") == true { status = 429 }
            payload = #"{"c":40,"d":1,"dp":2.56,"h":41,"l":38,"o":39,"pc":39,"t":1700000000}"#
        case "/api/v1/search":
            payload =
                #"{"count":1,"result":[{"description":"Test Stock","displaySymbol":"XYZ","symbol":"XYZ","type":"Common Stock"}]}"#
        case "/api/v3/coins/markets":
            payload =
                #"[{"id":"bitcoin","symbol":"btc","name":"Bitcoin","current_price":90000,"market_cap":1000000,"total_volume":9999}]"#
        default:
            status = 404
            payload = ""
        }
        client?.urlProtocol(
            self, didReceive: HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!,
            cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
final class MarketChecks: XCTestCase {
    @MainActor func testQuotesAndStockSale() async throws {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.protocolClasses = [MarketFixture.self]
        let api = APIClient(session: URLSession(configuration: cfg), useCache: false)
        let lookup = try await api.send(FinnhubEndpoint.Lookup(query: "Test Stock"))
        XCTAssertEqual(lookup.result.first?.symbol, "XYZ")
        let quote = try await api.send(FinnhubEndpoint.Quote(symbol: "XYZ"))
        XCTAssertEqual(quote.currentPrice, 40)
        let coins = try await api.send(CoinGeckoEndpoint.MarketData(page: 901))
        XCTAssertEqual(coins.first?.current_price, 90000)
        do {
            _ = try await api.send(FinnhubEndpoint.Quote(symbol: "LIMIT"))
            XCTFail("Should reject 429")
        } catch APIError.rateLimitExceeded {}
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let user = User(id: UUID().uuidString, username: "fixture", joinedAt: nil, usesLegacyStore: false)
        let store = try PersistenceController(user: user, directory: dir)
        let t = TradingEnvironment(context: store.container.viewContext)
        t.mergeStocks([Stock(symbol: "XYZ", quote: quote, metrics: nil, lookup: lookup.result.first)])
        t.coins = coins
        try t.executeStockTrade(symbol: "XYZ", name: "Test", quantity: 2.5, currentPrice: 30)
        try t.executeTrade(coinId: "bitcoin", symbol: "btc", name: "Bitcoin", quantity: 0.05, currentPrice: 80000)
        XCTAssertEqual(t.totalPortfolioValue, 100525, accuracy: 1e-7)
        XCTAssertThrowsError(try t.executeStockSell(symbol: "XYZ", name: "Test", quantity: 2.6, currentPrice: 40))
        try t.executeStockSell(symbol: "XYZ", name: "Test", quantity: 0.5, currentPrice: 40)
        XCTAssertEqual(t.fetchStockTrades().count, 2)
        XCTAssertEqual(t.holdings.first(where: { $0.id == "XYZ" })?.quantity, 2)
        try t.executeStockSell(symbol: "XYZ", name: "Test", quantity: 2, currentPrice: 40)
        try t.executeSell(coinId: "bitcoin", symbol: "btc", name: "Bitcoin", quantity: 0.05, currentPrice: 90000)
        XCTAssertEqual(t.portfolioBalance, 100525, accuracy: 1e-7)
        XCTAssertTrue(t.holdings.isEmpty)
        try t.resetPortfolio()
        XCTAssertEqual(t.totalPortfolioValue, 100000)
        XCTAssertTrue(t.fetchStockTrades().isEmpty)
    }
    @MainActor func testPreviewStore() {
        XCTAssertEqual(
            PersistenceController.preview.container.persistentStoreCoordinator.persistentStores.first?.type,
            NSInMemoryStoreType)
    }

    @MainActor func testFractionalClose() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let user = User(id: UUID().uuidString, username: "fixture", joinedAt: nil, usesLegacyStore: false)
        let store = try PersistenceController(user: user, directory: dir)
        let t = TradingEnvironment(context: store.container.viewContext)
        try t.executeStockTrade(symbol: "ABC", name: "A", quantity: 0.1, currentPrice: 100)
        try t.executeStockTrade(symbol: "ABC", name: "A", quantity: 0.2, currentPrice: 100)
        try t.executeStockSell(symbol: "ABC", name: "A", quantity: 0.3, currentPrice: 100)
        XCTAssertTrue(t.holdings.isEmpty, "Unexpected remaining units \(t.holdings.map(\.quantity))")
        try t.resetPortfolio()
        try t.executeTrade(coinId: "X", symbol: "x", name: "X", quantity: 0.3, currentPrice: 100)
        try t.executeSell(coinId: "X", symbol: "x", name: "X", quantity: 0.1, currentPrice: 100)
        XCTAssertThrowsError(
            try t.executeSell(coinId: "X", symbol: "x", name: "X", quantity: 0.200001, currentPrice: 100))
        try t.executeSell(coinId: "X", symbol: "x", name: "X", quantity: 0.2, currentPrice: 100)
        XCTAssertEqual(t.portfolioBalance, 100_000, accuracy: 0.000001)
        XCTAssertFalse(TradingEnvironment.canFill(1e-15, available: 0))
        XCTAssertFalse(TradingEnvironment.canFill(2e-15, available: 1e-15))
        XCTAssertTrue(TradingEnvironment.canFill(0.1 + 0.2, available: 0.3))
        XCTAssertTrue(t.holdings.isEmpty)
    }
}
