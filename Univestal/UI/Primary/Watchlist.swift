//
//  Watchlist.swift
//  Univestal
//
//  Created by Nathan Egbuna on 11/25/24.
//

import SwiftUI

struct Watchlist: View {
    @EnvironmentObject var appData: AppData
    @EnvironmentObject var environment: TradingEnvironment
    @EnvironmentObject var finnhub: Finnhub
    @State private var isLoading = true

    private var watchlistCoins: [Coin] {
        environment.coins.filter { appData.watchlist.contains($0.id) }
    }

    private var watchlistStocks: [Stock] {
        environment.stocks.filter { appData.stockWatchlist.contains($0.symbol) }
    }

    private func reload(refresh: Bool = false) async {
        isLoading = true
        if (refresh || environment.coins.isEmpty) && !appData.watchlist.isEmpty {
            await environment.fetchCryptoData()
        }
        if refresh, !appData.stockWatchlist.isEmpty {
            if let quotes = try? await finnhub.fetchStocks(symbols: appData.stockWatchlist.sorted()) {
                environment.mergeStocks(quotes)
            }
        } else {
            await environment.loadMissingStocks(appData.stockWatchlist)
        }
        isLoading = false
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if isLoading {
                        ProgressView()
                    } else if watchlistCoins.count < appData.watchlist.count || watchlistStocks.count < appData.stockWatchlist.count {
                        Text("Some quotes are unavailable. Pull down to retry.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    // Crypto Section
                    WatchlistSection(
                        title: "Cryptocurrencies",
                        isEmpty: watchlistCoins.isEmpty
                    ) {
                        LazyVStack(spacing: 0, pinnedViews: []) {
                            ForEach(watchlistCoins) { coin in
                                CoinWatchlistRow(coin: coin)
                                    .id(coin.id)
                            }
                        }
                    }
                    
                    // Stocks Section
                    WatchlistSection(
                        title: "Stocks",
                        isEmpty: watchlistStocks.isEmpty
                    ) {
                        LazyVStack(spacing: 0, pinnedViews: []) {
                            ForEach(watchlistStocks, id: \.symbol) { stock in
                                StockWatchlistRow(stock: stock)
                            }
                        }
                    }
                }
                .padding()
            }
            .task { await reload() }
            .refreshable { await reload(refresh: true) }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    NavigationLink(destination: Search()) {
                        Image(systemName: "plus")
                            .foregroundStyle(.blue)
                    }
                }
            }
            .navigationTitle("Watchlist")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
        }
    }
}

struct WatchlistSection<Content: View>: View {
    let title: String
    let isEmpty: Bool
    let content: () -> Content
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            Text(title)
                .font(.headline)
                .padding(.horizontal)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(0.1))
            
            // Content
            if isEmpty {
                Text("No assets yet")
                    .font(.subheadline)
                    .foregroundColor(.gray)
                    .padding()
            } else {
                content()
                    .background(.background, in: Rectangle())
            }
        }
        .background(.background, in: Rectangle())
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
        )
    }
}

struct CoinWatchlistRow: View {
    @EnvironmentObject var appData: AppData
    let coin: Coin
    
    var body: some View {
        HStack {
            Button(action: {
                appData.toggleWatchlist(for: coin.id)
            }) {
                Image(systemName: "star.fill")
                    .foregroundColor(.yellow)
            }
            .buttonStyle(BorderlessButtonStyle())
            
            NavigationLink(destination: CoinDetailView(coin: coin)) {
                VStack(alignment: .leading) {
                    Text(coin.name)
                        .font(.headline)
                    Text(coin.symbol.uppercased())
                        .font(.subheadline)
                }
                
                Spacer()
                
                VStack(alignment: .trailing) {
                    Text(coin.current_price, format: .currency(code: "USD"))
                        .font(.headline)
                    
                    if let percentChange = coin.price_change_percentage_24h {
                        Text("\(percentChange >= 0 ? "+" : "")\(percentChange, specifier: "%.2f")%")
                            .foregroundColor(percentChange >= 0 ? .green : .red)
                    }
                        
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal)
        .background(.background, in: Rectangle())
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Color.secondary.opacity(0.2))
                .offset(y: 16),
            alignment: .bottom
        )
    }
}

struct StockWatchlistRow: View {
    @EnvironmentObject var appData: AppData
    let stock: Stock
    
    var body: some View {
        HStack {
            Button(action: {
                appData.toggleStockWatchlist(for: stock.symbol)
            }) {
                Image(systemName: appData.stockWatchlist.contains(stock.symbol) ? "star.fill" : "star")
                    .foregroundColor(appData.stockWatchlist.contains(stock.symbol) ? .yellow : .gray)
            }
            .buttonStyle(BorderlessButtonStyle())
            
            NavigationLink(destination: StockDetailView(stock: stock)) {
                VStack(alignment: .leading) {
                    Text(stock.symbol)
                        .font(.headline)
                    Text(stock.lookup?.description ?? "")
                        .font(.subheadline)
                }
                
                Spacer()
                
                VStack(alignment: .trailing) {
                    Text(String(format: "$%.2f", stock.quote.currentPrice))
                        .font(.headline)
                    if let change = stock.quote.percentChange {
                        Text("\(change >= 0 ? "+" : "")\(change, specifier: "%.2f")%")
                            .foregroundColor(change >= 0 ? .green : .red)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal)
        .background(.background, in: Rectangle())
        .overlay(
            Rectangle()
                .frame(height: 1)
                .foregroundColor(Color.secondary.opacity(0.2))
                .offset(y: 16),
            alignment: .bottom
        )
    }
}

#Preview {
    Watchlist()
        .environmentObject(AppData(context: PersistenceController.preview.container.viewContext))
        .environmentObject(TradingEnvironment.shared)
        .environmentObject(Finnhub())
}
