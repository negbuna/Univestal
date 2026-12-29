import SwiftUI

@main
struct UnivestalApp: App {
    @StateObject private var authService = AuthenticationService(sessionManager: SessionManager())

    var body: some Scene {
        WindowGroup {
            Stage()
                .environmentObject(authService)
                .environmentObject(authService.sessionManager)
        }
    }
}

#Preview {
    let service = AuthenticationService(sessionManager: SessionManager())
    Stage()
        .environmentObject(service)
        .environmentObject(service.sessionManager)
}
