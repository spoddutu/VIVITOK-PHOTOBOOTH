import SwiftUI

struct AdminPinView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var pin = ""
    @State private var errorMessage: String?
    var onSuccess: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("Operator PIN")
                    .font(.title.weight(.bold))

                if AdminPinStore.isLockedOut() {
                    Text("Too many attempts. Try again in \(AdminPinStore.lockoutRemainingSeconds())s.")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else {
                    SecureField("4+ digit PIN", text: $pin)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .multilineTextAlignment(.center)
                        .font(.title2)
                        .padding()
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                        .frame(maxWidth: 280)
                        .onChange(of: pin) { _, newValue in
                            let filtered = newValue.filter(\.isNumber)
                            if filtered != newValue { pin = filtered }
                        }

                    Button("Unlock") {
                        submit()
                    }
                    .buttonStyle(.borderedProminent)
                    .font(.title3.weight(.semibold))
                    .disabled(pin.count < 4)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }

                Spacer()
            }
            .padding(32)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func submit() {
        guard !AdminPinStore.isLockedOut() else { return }
        if AdminPinStore.verify(pin) {
            errorMessage = nil
            dismiss()
            onSuccess()
        } else {
            pin = ""
            if AdminPinStore.isLockedOut() {
                errorMessage = nil
            } else {
                errorMessage = "Incorrect PIN."
            }
        }
    }
}