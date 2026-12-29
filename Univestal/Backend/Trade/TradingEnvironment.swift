//
//  TradingEnvironment.swift
//  Univestal
//
//  Created by Nathan Egbuna on 2/14/25.
//

import SwiftUI
import CoreData
import Combine

@MainActor
class TradingEnvironment: ObservableObject {
    static let shared = TradingEnvironment(context: PersistenceController.preview.container.viewContext)
    private let context: NSManagedObjectContext
    private let dataManager = DataManager.shared
    private var subscriptions = Set<AnyCancellable>()
    let crypto = Crypto.shared
    
    @Published var currentPortfolio: CDPortfolio?
    @Published var stocks: [Stock] = []
    @Published var coins: [Coin] = []
    
    init(context: NSManagedObjectContext) {
        self.context = context
        setupPortfolio()
        setupDataSubscriptions()
    }
    
    private func setupDataSubscriptions() {
        dataManager.$stocks
            .sink { [weak self] updates in self?.mergeStocks(updates) }
            .store(in: &subscriptions)
        
        dataManager.$coins
            .assign(to: &$coins)
    }
    
    private func setupPortfolio() {
        let fetchRequest: NSFetchRequest<CDPortfolio> = CDPortfolio.fetchRequest()
        
        do {
            let portfolios = try context.fetch(fetchRequest)
            if let existingPortfolio = portfolios.first {
                self.currentPortfolio = existingPortfolio
            } else {
                let newPortfolio = CDPortfolio(context: context)
                newPortfolio.balance = 100_000 // Initial balance
                try context.save()
                self.currentPortfolio = newPortfolio
            }
        } catch {
            context.rollback()
            print("Error setting up portfolio: \(error)")
        }
    }

    var portfolioBalance: Double { currentPortfolio?.balance ?? 0 }
    var totalPortfolioValue: Double { portfolioBalance + holdings.reduce(0) { $0 + $1.totalValue } }

    private func saveTrade() throws {
        do {
            try context.save()
            objectWillChange.send()
        } catch {
            context.rollback()
            throw error
        }
    }

    // A decimal input can differ from the result of prior Double arithmetic by
    // a few representable steps. Never grant an absolute allowance on a tiny position.
    static func closingAmount(_ requested: Double, available: Double) -> Double {
        guard requested > 0, available > 0, requested.isFinite, available.isFinite,
              abs(requested - available) <= 4 * available.ulp else { return requested }
        return available
    }

    static func canFill(_ requested: Double, available: Double) -> Bool {
        requested.isFinite && requested > 0 && available.isFinite &&
            closingAmount(requested, available: available) <= available
    }

    private func validate(id: String, type: AssetType, quantity: Double, price: Double, selling: Bool) throws -> (CDPortfolio, Double, Double) {
        guard let portfolio = currentPortfolio else { throw PaperTradingError.generalError }
        let value = quantity * price
        guard !id.isEmpty, price > 0, quantity > 0, value > 0, value.isFinite else {
            throw PaperTradingError.invalidQuantity
        }
        if selling {
            let owned = holdings.first { $0.type == type && $0.id == id }?.quantity ?? 0
            guard Self.canFill(quantity, available: owned) else { throw PaperTradingError.insufficientHoldings }
            let sold = Self.closingAmount(quantity, available: owned)
            let balance = portfolio.balance + sold * price
            guard balance.isFinite else { throw PaperTradingError.invalidQuantity }
            return (portfolio, -sold, balance)
        }
        guard Self.canFill(value, available: portfolio.balance) else { throw PaperTradingError.insufficientBalance }
        let debit = Self.closingAmount(value, available: portfolio.balance)
        return (portfolio, quantity, portfolio.balance - debit)
    }

    func executeTrade(coinId: String, symbol: String, name: String, quantity: Double, currentPrice: Double) throws {
        try recordCoin(id: coinId, symbol: symbol, name: name, quantity: quantity, price: currentPrice, selling: false)
    }

    func executeSell(coinId: String, symbol: String, name: String, quantity: Double, currentPrice: Double) throws {
        try recordCoin(id: coinId, symbol: symbol, name: name, quantity: quantity, price: currentPrice, selling: true)
    }

    private func recordCoin(id: String, symbol: String, name: String, quantity: Double, price: Double, selling: Bool) throws {
        let (portfolio, filled, newBalance) = try validate(id: id, type: .crypto, quantity: quantity, price: price, selling: selling)
        let trade = CDTrade(context: context)
        trade.id = UUID()
        trade.coinId = id
        trade.coinSymbol = symbol
        trade.coinName = name
        trade.quantity = filled
        trade.purchasePrice = price
        trade.purchaseDate = Date()
        trade.currentPrice = price
        trade.portfolio = portfolio
        portfolio.balance = newBalance
        try saveTrade()
    }

    func mergeStocks(_ updates: [Stock]) {
        let symbols = Set(updates.map(\.symbol))
        stocks = stocks.filter { !symbols.contains($0.symbol) } + updates
    }

    func loadMissingStocks(_ symbols: Set<String>) async {
        let missing = symbols.subtracting(stocks.map(\.symbol))
        guard !missing.isEmpty else { return }
        if let updates = try? await Finnhub.shared.fetchStocks(symbols: missing.sorted()), !Task.isCancelled {
            mergeStocks(updates)
        }
    }

    func loadHeldAssets() async {
        let positions = holdings
        if coins.isEmpty && positions.contains(where: { $0.type == .crypto }) { await fetchCryptoData() }
        await loadMissingStocks(Set(positions.filter { $0.type == .stock }.map(\.symbol)))
    }

    func fetchCryptoData() async {
        let crypto = Crypto.shared
        do {
            let response = try await crypto.fetchMarketData(page: 1)
            await MainActor.run {
                self.coins = response.items
                objectWillChange.send()  // <-- Explicitly notify observers
            }
        } catch {
            print("Error fetching crypto data: \(error)")
        }
    }
    
    // Add computed property for filtered coins
    func filteredCoins(matching text: String) -> [Coin] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return coins.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
            || $0.symbol.localizedCaseInsensitiveContains(query) }
    }

    // Add coin lookup method
    func findCoin(byId id: String) -> Coin? {
        return coins.first { $0.id == id }
    }
    
    func resetPortfolio() throws {
        
        guard let portfolio = currentPortfolio else { throw PaperTradingError.generalError }
        do {
            try context.fetch(CDTrade.fetchRequest()).forEach(context.delete)
            try context.fetch(StockTrade.fetchRequest()).forEach(context.delete)
            portfolio.balance = 100_000
            try saveTrade()
        } catch {
            context.rollback()
            throw error
        }
    }

    // Add dollar amount trading support
    func calculateQuantityFromAmount(dollars: Double, price: Double) -> Double {
        guard price > 0, price.isFinite, dollars.isFinite else { return 0 }
        return dollars / price
    }
    
    func calculateAmountFromQuantity(quantity: Double, price: Double) -> Double {
        return quantity * price
    }
    
    // Add this method to support crypto search with pagination
    func searchCoins(query: String, page: Int) async throws -> PaginatedResponse<Coin> {
        return try await crypto.searchCoins(query: query, page: page)
    }
}

struct AssetHolding: Identifiable {
    let id: String
    let symbol: String
    let name: String
    let quantity: Double
    let currentPrice: Double
    let purchasePrice: Double
    let type: AssetType
    
    var totalValue: Double { quantity * currentPrice }
    var profitLoss: Double { (currentPrice - purchasePrice) * quantity }
    var percentageChange: Double { ((currentPrice - purchasePrice) / purchasePrice) * 100 }
}

enum AssetType {
    case crypto
    case stock
}

extension TradingEnvironment {
    var holdings: [AssetHolding] {
        let stockLots = fetchStockTrades().reversed().compactMap { trade -> AssetHolding? in
            guard let symbol = trade.symbol else { return nil }
            return AssetHolding(id: symbol, symbol: symbol, name: trade.name ?? symbol,
                                quantity: trade.quantity, currentPrice: trade.purchasePrice,
                                purchasePrice: trade.purchasePrice, type: .stock)
        }
        let coinLots = fetchCryptoTrades().reversed().compactMap { trade -> AssetHolding? in
            guard let id = trade.coinId else { return nil }
            return AssetHolding(id: id, symbol: trade.coinSymbol ?? id, name: trade.coinName ?? id,
                                quantity: trade.quantity, currentPrice: trade.purchasePrice,
                                purchasePrice: trade.purchasePrice, type: .crypto)
        }
        return Self.positions(stockLots) { id in stocks.first { $0.symbol == id }?.quote.currentPrice }
            + Self.positions(coinLots) { id in coins.first { $0.id == id }?.current_price }
    }

    // Apply trades oldest first. A sale reduces units without changing the remaining average cost.
    static func positions(_ trades: [AssetHolding], quote: (String) -> Double?) -> [AssetHolding] {
        Dictionary(grouping: trades, by: \.id).compactMap { id, lots -> AssetHolding? in
            guard let latest = lots.last else { return nil }
            var units = 0.0
            var average = 0.0
            for lot in lots {
                if lot.quantity > 0 {
                    average = (average * units + lot.purchasePrice * lot.quantity) / (units + lot.quantity)
                    units += lot.quantity
                } else {
                    let sold = closingAmount(-lot.quantity, available: units)
                    units = max(0, units - sold)
                }
            }
            guard units > 0 else { return nil }
            let price = quote(id) ?? 0
            return AssetHolding(id: id, symbol: latest.symbol, name: latest.name, quantity: units,
                                currentPrice: price > 0 ? price : latest.purchasePrice,
                                purchasePrice: average, type: latest.type)
        }.sorted { $0.symbol < $1.symbol }
    }

    func executeStockTrade(symbol: String, name: String, quantity: Double, currentPrice: Double) throws {
        try recordStock(symbol: symbol, name: name, quantity: quantity, price: currentPrice, selling: false)
    }

    func executeStockSell(symbol: String, name: String, quantity: Double, currentPrice: Double) throws {
        try recordStock(symbol: symbol, name: name, quantity: quantity, price: currentPrice, selling: true)
    }

    private func recordStock(symbol: String, name: String, quantity: Double, price: Double, selling: Bool) throws {
        let (portfolio, filled, newBalance) = try validate(id: symbol, type: .stock, quantity: quantity, price: price, selling: selling)
        let trade = StockTrade(context: context)
        trade.id = UUID()
        trade.symbol = symbol
        trade.name = name
        trade.quantity = filled
        trade.purchasePrice = price
        trade.purchaseDate = Date()
        trade.currentPrice = price
        trade.portfolio = portfolio
        portfolio.balance = newBalance
        try saveTrade()
    }

    // Public methods for fetching trades
    func fetchCryptoTrades() -> [CDTrade] {
        let fetchRequest: NSFetchRequest<CDTrade> = CDTrade.fetchRequest()
        fetchRequest.sortDescriptors = [NSSortDescriptor(keyPath: \CDTrade.purchaseDate, ascending: false)]
        return (try? context.fetch(fetchRequest)) ?? []
    }
    
    func fetchStockTrades() -> [StockTrade] {
        let fetchRequest: NSFetchRequest<StockTrade> = StockTrade.fetchRequest()
        fetchRequest.sortDescriptors = [NSSortDescriptor(keyPath: \StockTrade.purchaseDate, ascending: false)]
        return (try? context.fetch(fetchRequest)) ?? []
    }
}

extension Optional where Wrapped == String {
    var isNilOrEmpty: Bool {
        self?.isEmpty ?? true
    }
}
