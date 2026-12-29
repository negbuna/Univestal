import SwiftUI

enum AuthFlow { case welcome, signup, login }

@MainActor
final class AuthenticationViewModel: ObservableObject {
    @Published var currentFlow: AuthFlow = .welcome
    @Published private(set) var busy = false
    @Published var errorMessage: String?
    private let service: AuthenticationService

    init(service: AuthenticationService) { self.service = service }

    func navigate(to flow: AuthFlow) {
        guard !busy else { return }
        errorMessage = nil
        currentFlow = flow
    }

    func submit(_ input: Registration) async {
        guard !busy, currentFlow != .welcome else { return }
        busy = true
        errorMessage = nil
        defer { busy = false }
        do {
            let user: User
            if currentFlow == .signup {
                guard input.isValid else { throw AuthError.invalidInput }
                user = try await service.signUp(username: input.name, password: input.password)
            } else {
                user = try await service.signIn(username: input.username, password: input.password)
            }
            do {
                try service.sessionManager.saveSession(user: user)
            } catch {
                currentFlow = .login
                errorMessage = "Your account exists, but its data couldn’t be opened. Check device storage and log in again."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
