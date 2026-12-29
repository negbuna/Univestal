//
//  Trade.swift
//  Univestal
//
//  Created by Nathan Egbuna on 12/9/24.
//

import SwiftUI
import Combine
import CoreData

struct TradingView: View {
    @EnvironmentObject private var environment: TradingEnvironment
    @State private var resetFailed = false
    @State private var showingResetAlert = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    let positions = environment.holdings
                    PortfolioHeader(balance: environment.portfolioBalance, positions: positions)

                    Group {
                        holdingsSection(
                            title: "Crypto Holdings",
                            holdings: positions.filter { $0.type == .crypto }
                        )

                        holdingsSection(
                            title: "Stock Holdings",
                            holdings: positions.filter { $0.type == .stock }
                        )
                    }
                }
                .padding()
                .frame(maxWidth: 680)
            }
            .task { await environment.loadHeldAssets() }
            .navigationTitle("Trading")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    NavigationLink(destination: PastTrades()) {
                        Text("History")
                            .foregroundColor(.blue)
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { showingResetAlert = true }) {
                        Image(systemName: "arrow.clockwise")
                    }
                    .accessibilityLabel("Reset portfolio")
                }
            }
            .alert("Couldn’t reset portfolio", isPresented: $resetFailed) { Button("OK") {} }
            .alert("Reset Portfolio", isPresented: $showingResetAlert) {
                Button("Cancel", role: .cancel) { }
                Button("Reset", role: .destructive) {
                    do { try environment.resetPortfolio() } catch { resetFailed = true }
                }
            } message: {
                Text("Are you sure you want to reset your portfolio?")
            }
        }
    }

    private func holdingsSection(title: String, holdings: [AssetHolding]) -> some View {
        WatchlistSection(
            title: title,
            isEmpty: holdings.isEmpty
        ) {
            LazyVStack(spacing: 0) {
                ForEach(holdings) { holding in
                    TradeHoldingRow(holding: holding)
                }
            }
        }
    }
}

struct TradeHoldingRow: View {
    let holding: AssetHolding
    @EnvironmentObject var environment: TradingEnvironment

    var body: some View {
        if let asset = assetForHolding {
            NavigationLink(destination: UnifiedTradeView(asset: asset, type: .sell)) {
                HoldingRowContent(holding: holding)
            }
        } else {
            HoldingRowContent(holding: holding)
                .opacity(0.5)
                .overlay(
                    Text("Asset data unavailable")
                        .font(.caption)
                        .foregroundColor(.secondary)
                )
        }
    }

    private var assetForHolding: Tradeable? {

        switch holding.type {
        case .crypto:
            let asset = environment.coins.first { $0.id == holding.id }
            return asset
        case .stock:
            let asset = environment.stocks.first { $0.symbol == holding.symbol }
            return asset
        }
    }
}

struct PortfolioHeader: View {
    let balance: Double
    let positions: [AssetHolding]

    private var portfolioValue: Double { balance + positions.reduce(0) { $0 + $1.totalValue } }

    private var portfolioChange: (amount: Double, percentage: Double)? {
        let cost = positions.reduce(0) { $0 + $1.purchasePrice * $1.quantity }
        guard cost > 0 else { return nil }
        let change = positions.reduce(0) { $0 + $1.profitLoss }
        return (change, 100 * change / cost)
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Portfolio Value")
                .font(.subheadline)
                .foregroundColor(.secondary)

            Text(portfolioValue, format: .currency(code: "USD"))
                .font(.title.bold())

            VStack(spacing: 6) {
                Text("Available: \(balance, format: .currency(code: "USD"))")
                if let change = portfolioChange {
                    Label("Open gain/loss  \(change.amount, format: .currency(code: "USD")) (\(change.percentage, specifier: "%.1f")%)",
                          systemImage: change.amount >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .foregroundStyle(change.amount >= 0 ? .green : .red)
                }
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
            .font(.subheadline)
        }
        .padding()
        .background(Color.secondary.opacity(0.1))
        .cornerRadius(12)
    }
}

struct HoldingRowContent: View {
    let holding: AssetHolding

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(holding.symbol.uppercased())
                    .font(.headline)
                Text("\(AssetFormatter.format(quantity: holding.quantity)) units")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }

            Spacer()

            VStack(alignment: .trailing) {
                Text(holding.totalValue, format: .currency(code: "USD"))
                    .font(.headline)

                HStack(spacing: 2) {
                    // Show both dollar and percentage change
                    Text(holding.profitLoss >= 0 ? "+" : "")
                        .foregroundColor(holding.profitLoss >= 0 ? .green : .red)
                    Text(holding.profitLoss, format: .currency(code: "USD"))
                        .foregroundColor(holding.profitLoss >= 0 ? .green : .red)

                    // Add percentage change
                    if holding.purchasePrice > 0 {
                        let percentChange = ((holding.currentPrice - holding.purchasePrice) / holding.purchasePrice) * 100
                        Text("(\(percentChange >= 0 ? "+" : "")\(String(format: "%.1f", percentChange))%)")
                            .foregroundColor(percentChange >= 0 ? .green : .red)
                            .font(.subheadline)
                    }
                }
                .font(.subheadline)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

#Preview {
    TradingView()
        .environmentObject(TradingEnvironment.shared)
        .environmentObject(AppData())
        .environmentObject(Finnhub())
}
