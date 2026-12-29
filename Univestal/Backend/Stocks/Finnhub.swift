//
//  Finnhub.swift
//  Univestal
//
//  Created by Nathan Egbuna on 2/14/25.
//

import SwiftUI
enum FinnhubEndpoint {
    struct Quote: APIEndpoint {
        typealias Response = StockQuote
        let symbol: String
        
        var baseURL: String { "https://finnhub.io/api/v1" }
        var path: String { "/quote" }
        var queryItems: [URLQueryItem] {
            [
                .init(name: "symbol", value: symbol),
                .init(name: "token", value: Config.finnhubKey)
            ]
        }
        var resourceType: APIResourceType { .stockQuote }
        var cacheKey: String { "quote_\(symbol)" }
    }
    
    struct Metrics: APIEndpoint {
        typealias Response = StockMetricsResponse
        let symbol: String
        
        var baseURL: String { "https://finnhub.io/api/v1" }
        var path: String { "/stock/metric" }
        var queryItems: [URLQueryItem] {
            [
                .init(name: "symbol", value: symbol),
                .init(name: "metric", value: "all"),
                .init(name: "token", value: Config.finnhubKey)
            ]
        }
        var resourceType: APIResourceType { .stockMetrics }
        var cacheKey: String { "metrics_\(symbol)" }
    }
    
    struct Lookup: APIEndpoint {
        typealias Response = StockLookupResponse
        let query: String
        
        var baseURL: String { "https://finnhub.io/api/v1" }
        var path: String { "/search" }
        var queryItems: [URLQueryItem] {
            [
                .init(name: "q", value: query),
                .init(name: "exchange", value: "US"),
                .init(name: "token", value: Config.finnhubKey)
            ]
        }
        var resourceType: APIResourceType { .stockLookup }
        var cacheKey: String { "lookup_\(query)" }
    }
}

@MainActor
class Finnhub: ObservableObject {
    static let shared = Finnhub()

    private let client = APIClient.shared
    
    func fetchStockQuote(symbol: String) async throws -> StockQuote {
        try await client.send(FinnhubEndpoint.Quote(symbol: symbol))
    }

    func fetchStockMetrics(symbol: String) async throws -> StockMetrics? {
        try await client.send(FinnhubEndpoint.Metrics(symbol: symbol)).metric
    }

    func lookupStock(query: String) async throws -> StockLookup? {
        let results = try await client.send(FinnhubEndpoint.Lookup(query: query)).result
        return results.first { $0.symbol == query } ?? results.first
    }

    func fetchStocks(symbols: [String]) async throws -> [Stock] {
        guard !Config.finnhubKey.isEmpty else { throw APIError.invalidRequestConfiguration }
        let cache = StockCache.shared
        let metadata = await cache.getCachedMetadata()
        var stocks: [Stock] = []
        for symbol in symbols {
            try Task.checkCancellation()
            do {
                let quote = try await fetchStockQuote(symbol: symbol)
                guard quote.currentPrice.isFinite, quote.currentPrice > 0 else { continue }
                // A missing company profile or metric must not hide a valid quote.
                var lookup = metadata[symbol]?.lookup
                var metrics = metadata[symbol]?.metrics
                if lookup == nil { lookup = try? await lookupStock(query: symbol) }
                if metrics == nil { metrics = try? await fetchStockMetrics(symbol: symbol) }
                try Task.checkCancellation()
                stocks.append(Stock(symbol: symbol, quote: quote, metrics: metrics, lookup: lookup))
                await cache.cacheMetadata(symbol: symbol, lookup: lookup, metrics: metrics)
            } catch APIError.rateLimitExceeded {
                if stocks.isEmpty { throw APIError.rateLimitExceeded }
                break
            } catch {
                try Task.checkCancellation()
                if symbols.count == 1 { throw error }
            }
        }
        return stocks
    }

    func searchStocks(query: String, page: Int = 1) async throws -> PaginatedResponse<StockLookup> {
        let result = try await client.send(FinnhubEndpoint.Lookup(query: query)).result
        let size = 8
        let start = max(0, page - 1) * size
        return PaginatedResponse(items: Array(result.dropFirst(start).prefix(size)), page: page,
                                 totalItems: result.count, itemsPerPage: size)
    }
}
