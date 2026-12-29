import SwiftUI
import Combine

enum TradeType {
    case buy, sell
    
    var title: String {
        switch self {
        case .buy: return "Buy"
        case .sell: return "Sell"
        }
    }
    
    var color: Color {
        switch self {
        case .buy: return .blue
        case .sell: return .gray.opacity(0.2)
        }
    }
}

// Make a protocol to consolidate assets
protocol Tradeable {
    var tradeSymbol: String { get }
    var tradeName: String { get }
    var currentPrice: Double { get }
    var assetId: String { get }
}

extension Coin: Tradeable {
    var tradeSymbol: String { symbol }
    var tradeName: String { name }
    var currentPrice: Double { current_price }
    var assetId: String { id }
}

extension Stock: Tradeable {
    var tradeSymbol: String { symbol }
    var tradeName: String { lookup?.description ?? symbol }
    var currentPrice: Double { quote.currentPrice }
    var assetId: String { symbol }
}

struct UnifiedTradeView: View {
    let asset: Tradeable
    let type: TradeType
    @State private var quantity: String = ""
    @State private var showAlert = false
    @State private var alertType: TradeAlertType?
    @State private var tradeMode: TradeMode = .quantity
    @State private var dollarAmount: String = ""
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var environment: TradingEnvironment
    
    private var tradePreview: (quantity: Double, total: Double)? {
        let text = tradeMode == .quantity ? quantity : dollarAmount
        let decimal = Locale.current.decimalSeparator ?? "."
        let normalized = text.replacingOccurrences(of: decimal, with: ".")
        guard let value = Double(normalized), value > 0, value.isFinite,
              asset.currentPrice.isFinite, asset.currentPrice > 0 else { return nil }
        let units = tradeMode == .quantity ? value : value / asset.currentPrice
        let total = units * asset.currentPrice
        guard units > 0, total.isFinite, total > 0 else { return nil }
        return (units, total)
    }

    private var isValidInput: Bool {
        guard let preview = tradePreview else { return false }
        switch type {
        case .buy: return TradingEnvironment.canFill(preview.total, available: environment.portfolioBalance)
        case .sell: return TradingEnvironment.canFill(preview.quantity, available: getCurrentHolding() ?? 0)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Text("\(type.title) \(asset.tradeName)")
                        .font(.headline)
                    
                    if type == .sell {
                        if let currentHolding = getCurrentHolding() {
                            HoldingSummaryView(
                                asset: asset,
                                currentHolding: currentHolding,
                                sellingAmount: tradePreview?.quantity ?? 0
                            )
                        }
                    }
                    
                    VStack(spacing: 10) {
                        Text("Available Balance: \(environment.portfolioBalance, specifier: "$%.2f")")
                            .font(.subheadline)
                        
                        Picker("Trade Mode", selection: $tradeMode) {
                            Text("Quantity").tag(TradeMode.quantity)
                            Text("Amount ($)").tag(TradeMode.amount)
                        }
                        .pickerStyle(SegmentedPickerStyle())
                        
                        TextField(tradeMode == .quantity ? "Quantity" : "Amount in USD",
                                  text: tradeMode == .quantity ? $quantity : $dollarAmount)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.center)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 240)

                        // Show preview of the trade
                        if let preview = tradePreview {
                            VStack(spacing: 4) {
                                Text("You will \(type.title.lowercased()):")
                                    .font(.subheadline)
                                Text("\(AssetFormatter.format(quantity: preview.quantity)) \(asset.tradeSymbol)")
                                    .bold()
                                Text("Total: \(preview.total, specifier: "$%.2f")")
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    .padding()
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.secondary.opacity(0.1))
                    )
                    
                    if tradePreview != nil && !isValidInput {
                        Text(type == .buy ? "Not enough available cash." : "You don’t own that many units.")
                            .foregroundStyle(.red).font(.callout)
                    }
                    Button("Confirm \(type.title)") {
                        executeTrade()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!isValidInput)
                    .opacity(isValidInput ? 1.0 : 0.5)
                }
            }
            .padding()
            .alert(item: $alertType) { type in
                Alert(
                    title: Text(type.title),
                    message: Text(type.message),
                    dismissButton: .default(Text("OK"))
                )
            }
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .foregroundColor(.blue)
                    }
                }
            }
        }
    }
    
    private func getCurrentHolding() -> Double? {
        let holdings = environment.holdings
        return holdings.first { 
            $0.id == asset.assetId && 
            ((asset is Coin && $0.type == .crypto) || 
             (asset is Stock && $0.type == .stock))
        }?.quantity
    }
    
    private func executeTrade() {
        guard isValidInput, let preview = tradePreview else { return }
        alertType = nil
        
        do {
            switch type {
            case .buy:
                if asset is Coin {
                    try environment.executeTrade(
                        coinId: asset.assetId,
                        symbol: asset.tradeSymbol,
                        name: asset.tradeName,
                        quantity: preview.quantity,
                        currentPrice: asset.currentPrice
                    )
                } else if asset is Stock {
                    try environment.executeStockTrade(
                        symbol: asset.tradeSymbol,
                        name: asset.tradeName,
                        quantity: preview.quantity,
                        currentPrice: asset.currentPrice
                    )
                }
            case .sell:
                if asset is Coin {
                    try environment.executeSell(
                        coinId: asset.assetId,
                        symbol: asset.tradeSymbol,
                        name: asset.tradeName,
                        quantity: preview.quantity,
                        currentPrice: asset.currentPrice
                    )
                } else if asset is Stock {
                    try environment.executeStockSell(
                        symbol: asset.tradeSymbol,
                        name: asset.tradeName,
                        quantity: preview.quantity,
                        currentPrice: asset.currentPrice
                    )
                }
            }
            dismiss()
        } catch {
            print("DEBUG: Trade error: \(error)")
            alertType = .tradeError
        }
    }
}
