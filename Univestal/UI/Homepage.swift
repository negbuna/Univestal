//
//  HomepageView.swift
//  Univestal
//
//  Created by Nathan Egbuna on 7/6/24.
//

import SwiftUI

struct HomepageView: View {
    var body: some View {
        TabView {
            UVHubView()
                .tabItem {
                    Label("Hub", systemImage: "globe")
                }

            Watchlist()
                .tabItem {
                    Label("Watchlist", systemImage: "star.fill")
                }

            TradingView()
                .tabItem {
                    Label("Trade", systemImage: "chart.bar.xaxis")
                }

            Learn()
                .tabItem {
                    Label("Learn", systemImage: "puzzlepiece.extension.fill")
                }

            ProfileView()
                .tabItem {
                    Label("Me", systemImage: "person.fill")
                }
        }
        .tint(.blue)
    }
}

#Preview {
    HomepageView()
        .environmentObject(AppData(context: PersistenceController.preview.container.viewContext))
        .environmentObject(SessionManager())
        .environmentObject(TradingEnvironment.shared)
        .environmentObject(News())
        .environmentObject(Finnhub())
}
