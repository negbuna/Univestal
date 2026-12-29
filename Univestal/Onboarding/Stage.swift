import SwiftUI
import CoreData

struct Stage: View {
    @EnvironmentObject private var sessionManager: SessionManager
    @EnvironmentObject private var authService: AuthenticationService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let user = sessionManager.currentUser, let store = sessionManager.store {
                AccountHome(context: store.container.viewContext).id(user.id)
            } else {
                AuthenticationView(service: authService)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: sessionManager.currentUser?.id)
    }
}

private struct AccountHome: View {
    @StateObject private var appData: AppData
    @StateObject private var trading: TradingEnvironment
    @StateObject private var news = News()
    let context: NSManagedObjectContext

    init(context: NSManagedObjectContext) {
        self.context = context
        _appData = StateObject(wrappedValue: AppData(context: context))
        _trading = StateObject(wrappedValue: TradingEnvironment(context: context))
    }

    var body: some View {
        HomepageView()
            .environment(\.managedObjectContext, context)
            .environmentObject(appData)
            .environmentObject(trading)
            .environmentObject(news)
            .environmentObject(Finnhub.shared)
    }
}
