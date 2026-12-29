import SwiftUI

struct RegistrationChecklist: View {
    let input: Registration

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            requirement("Username has at least 3 characters", met: input.validName)
            requirement("Password has at least 6 characters", met: input.validPassword)
            let mismatch = !input.confirmation.isEmpty && !input.matches
            requirement(mismatch ? "Passwords don’t match" : "Passwords match", met: input.matches, mismatch: mismatch)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func requirement(_ label: String, met: Bool, mismatch: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: met ? "checkmark.circle.fill" : (mismatch ? "xmark.circle.fill" : "circle"))
                .foregroundStyle(met ? Color.green : (mismatch ? .red : .secondary))
            Text(label).foregroundStyle(.secondary)
        }
        .font(.footnote)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(met ? "Met" : "Not met")
    }
}
