import SwiftUI

struct WelcomeView: View {
    @EnvironmentObject private var model: AuthenticationViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        CenteredPage {
            WelcomeContent(progress: appeared || reduceMotion ? 1 : 0) {
                model.navigate(to: $0)
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.38)) { appeared = true }
        }
    }
}

struct WelcomeContent: View {
    @Environment(\.dynamicTypeSize) private var textSize
    let progress: Double
    let navigate: (AuthFlow) -> Void

    var body: some View {
        VStack(spacing: 32) {
            VStack(spacing: 12) {
                Image(systemName: "globe")
                    .font(.system(size: 54, weight: .light))
                    .foregroundStyle(.blue)
                    .accessibilityHidden(true)
                Text("Univestal")
                    .font(.largeTitle.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("Practice investing with $100,000 in virtual cash.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: 290)
            }
            .offset(y: 22 * (1 - progress))
            .opacity(progress)

            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 16))
            layout {
                AuthButton(title: "Log In") { navigate(.login) }
                AuthButton(title: "Sign Up") { navigate(.signup) }
            }
            .opacity(max(0, 1.4 * progress - 0.4))
        }
        .multilineTextAlignment(.center)
    }
}

struct CenteredPage<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { bounds in
            ScrollView {
                content()
                    .frame(maxWidth: 440)
                    .padding(20)
                    .frame(maxWidth: .infinity, minHeight: bounds.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
    }
}

struct AuthButton: View {
    let title: String
    var enabled = true
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(.semibold))
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 55)
                .foregroundStyle(.white)
                .opacity(busy ? 0 : 1)
                .overlay { if busy { ProgressView().tint(.white) } }
                .background(Color.blue, in: RoundedRectangle(cornerRadius: 20))
        }
        .buttonStyle(AuthPressStyle())
        .disabled(!enabled || busy)
        .opacity(enabled ? 1 : 0.65)
    }
}

private struct AuthPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.8 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
