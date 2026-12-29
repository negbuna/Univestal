//
//  StockSearch.swift
//  Univestal
//
//  Created by Nathan Egbuna on 1/26/25.
//

import SwiftUI

struct StockSearch: View {
    @EnvironmentObject var appData: AppData
    @EnvironmentObject var environment: TradingEnvironment
    @EnvironmentObject var finnhub: Finnhub
    @Environment(\.dismiss) private var dismiss
    @Binding var searchText: String
    @State private var isLoading = true
    @State private var results: [Stock] = []
    @State private var error: String?
    @State private var page = 1
    @State private var hasMore = false

    private var query: String { searchText.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            List {
                ForEach(results, id: \.symbol) { stock in StockRowItem(stock: stock) }
                if isLoading {
                    ProgressView().frame(maxWidth: .infinity)
                } else if let error {
                    Text(error).foregroundStyle(.secondary)
                } else if hasMore {
                    Button("Load More") { page += 1 }
                }
            }
            .overlay {
                if !isLoading && results.isEmpty && error == nil { ContentUnavailableView.search(text: query) }
            }
            .navigationTitle("Stocks")
            .navigationBarBackButtonHidden(true)
            .searchable(text: $searchText)
            .onChange(of: query) { page = 1 }
            .task(id: "\(page):\(query)") { await search(query, page: page) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "chevron.left") }.accessibilityLabel("Back")
                }
            }
        }
    }

    private func search(_ term: String, page: Int) async {
        isLoading = true
        error = nil
        if page == 1 { results = [] }
        defer { if !Task.isCancelled { isLoading = false } }
        guard !Config.finnhubKey.isEmpty else { error = "Stock quotes aren’t configured."; return }
        do {
            let symbols: [String]
            let more: Bool
            if term.isEmpty {
                let all = Storage().commonStocks
                symbols = Array(all.dropFirst((page - 1) * 8).prefix(8))
                more = page * 8 < all.count
            } else {
                try await Task.sleep(for: .milliseconds(350))
                let matches = try await finnhub.searchStocks(query: term, page: page)
                symbols = matches.items.map(\.symbol)
                more = matches.hasNextPage
            }
            try Task.checkCancellation()
            hasMore = more
            var seen = Set(results.map(\.symbol))
            for symbol in symbols where seen.insert(symbol).inserted {
                try Task.checkCancellation()
                if let existing = environment.stocks.first(where: { $0.symbol == symbol }) {
                    results.append(existing)
                } else if let stock = try await finnhub.fetchStocks(symbols: [symbol]).first {
                    try Task.checkCancellation()
                    environment.mergeStocks([stock])
                    results.append(stock)
                }
            }
            if !symbols.isEmpty && results.isEmpty && !Task.isCancelled { error = "Quotes are unavailable. Try again later." }
        } catch {
            if !Task.isCancelled { self.error = "Couldn’t load stocks. Please try again." }
        }
    }
}

struct StockRowItem: View {
    let stock: Stock
    
    var body: some View {
        NavigationLink {
            StockDetailView(stock: stock)
        } label: {
            StockRowView(stock: stock)
        }
    }
}

// Update row view to accept Stock directly
struct StockRowView: View {
    let stock: Stock
    @EnvironmentObject var appData: AppData
    
    var body: some View {
        HStack {
            watchlistButton
            
            VStack(alignment: .leading) {
                Text(stock.symbol)
                    .font(.headline)
                Text(stock.lookup?.description ?? "")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            
            Spacer()
            
            // Add price information to match coin display
            VStack(alignment: .trailing) {
                Text(String(format: "$%.2f", stock.quote.currentPrice))
                    .font(.headline)
                    .foregroundColor(.primary)
                
                if let percentChange = stock.quote.percentChange {
                    Text("\(percentChange >= 0 ? "+" : "")\(String(format: "%.2f", percentChange))%")
                        .font(.subheadline)
                        .foregroundColor(appData.percentColor(percentChange))
                }
            }
        }
        .padding(.vertical, 4)
    }
    
    private var watchlistButton: some View {
        Button {
            withAnimation {
                appData.toggleStockWatchlist(for: stock.symbol)
            }
        } label: {
            Image(systemName: appData.stockWatchlist.contains(stock.symbol) ? "star.fill" : "star")
                .foregroundColor(appData.stockWatchlist.contains(stock.symbol) ? .yellow : .gray)
        }
        .buttonStyle(BorderlessButtonStyle())
    }
}
    
#Preview {
    StockSearch(searchText: .constant(""))
        .environmentObject(AppData(context: PersistenceController.preview.container.viewContext))
        .environmentObject(TradingEnvironment.shared)
        .environmentObject(Finnhub())
}
