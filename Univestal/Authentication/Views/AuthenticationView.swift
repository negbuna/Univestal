import SwiftUI

struct AuthenticationView: View {
    @StateObject private var model: AuthenticationViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(service: AuthenticationService) {
        _model = StateObject(wrappedValue: AuthenticationViewModel(service: service))
    }

    var body: some View {
        Group {
            switch model.currentFlow {
            case .welcome:
                WelcomeView()
            case .signup, .login:
                AccountForm(signingUp: model.currentFlow == .signup)
                    .id(model.currentFlow)
            }
        }
        .environmentObject(model)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: model.currentFlow)
    }
}
