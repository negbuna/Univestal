import SwiftUI

struct AccountForm: View {
    @EnvironmentObject private var model: AuthenticationViewModel
    @State private var username = ""
    @State private var password = ""
    @State private var confirmation = ""
    @FocusState private var focus: Field?
    let signingUp: Bool

    private enum Field { case username, password, confirmation }

    private var input: Registration {
        Registration(username: username, password: password, confirmation: confirmation)
    }

    private var valid: Bool {
        signingUp ? input.isValid : !username.isEmpty && !password.isEmpty
    }

    var body: some View {
        CenteredPage {
            VStack(spacing: 22) {
                Text(signingUp ? "Create Account" : "Welcome Back")
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 14) {
                    field(.username, icon: "person") {
                        TextField(signingUp ? "Choose a username" : "Username", text: $username)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("username")
                    }
                    field(.password, icon: "lock") {
                        SecureField(signingUp ? "Create password" : "Password", text: $password)
                            .textContentType(signingUp ? .newPassword : .password)
                            .accessibilityIdentifier("password")
                    }
                    if signingUp {
                        field(.confirmation, icon: "lock.rotation") {
                            SecureField("Confirm password", text: $confirmation)
                                .textContentType(.newPassword)
                                .accessibilityIdentifier("confirmation")
                        }
                    }
                }
                if signingUp { RegistrationChecklist(input: input) }

                if let message = model.errorMessage {
                    Text(message).font(.callout).foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }
                AuthButton(title: signingUp ? "Create Account" : "Log In", enabled: valid,
                           busy: model.busy, action: submit)
                Button {
                    model.navigate(to: signingUp ? .login : .signup)
                } label: {
                    Text(signingUp ? "Already have an account? **Log In**" : "Don’t have an account? **Sign Up**")
                        .frame(minHeight: 44)
                        .multilineTextAlignment(.center)
                }
            }
            .disabled(model.busy)
        }
        .safeAreaInset(edge: .top, alignment: .leading, spacing: 0) {
            Button { model.navigate(to: .welcome) } label: {
                Image(systemName: "chevron.left").font(.headline).frame(width: 48, height: 44)
            }
            .accessibilityLabel("Back")
            .disabled(model.busy)
        }
        .onChange(of: [username, password, confirmation]) { model.errorMessage = nil }
    }

    private func field<V: View>(_ id: Field, icon: String, @ViewBuilder content: () -> V) -> some View {
        let last = id == .confirmation || (id == .password && !signingUp)
        return HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 24).accessibilityHidden(true)
            content()
                .focused($focus, equals: id)
                .submitLabel(last ? .done : .next)
                .onSubmit {
                    if last { submit() }
                    else { focus = id == .username ? .password : .confirmation }
                }
        }
        .padding(16)
        .background(Color(.systemGray6), in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(focus == id ? Color.blue : .clear) }
    }

    private func submit() {
        guard valid, !model.busy else { return }
        focus = nil
        let values = input
        Task { await model.submit(values) }
    }
}
