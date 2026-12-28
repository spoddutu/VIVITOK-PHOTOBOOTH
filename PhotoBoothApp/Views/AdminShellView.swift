import SwiftUI

/// Minimal operator shell (full drawer controls deferred).
struct AdminShellView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: BoothViewModel

    var body: some View {
        NavigationStack {
            List {
                Section("Capture") {
                    Toggle("Auto-capture (Vision)", isOn: $viewModel.autoCaptureEnabled)
                    Toggle("Hand-pose trigger", isOn: $viewModel.handPoseTriggerEnabled)
                    Toggle("Voice commands", isOn: $viewModel.voiceCommandsEnabled)
                }

                Section("Reviews") {
                    LabeledContent("Saved reviews", value: "\(viewModel.reviewSummary.reviewCount)")
                    if viewModel.reviewSummary.reviewCount > 0 {
                        LabeledContent(
                            "Average rating",
                            value: String(format: "%.1f ★", viewModel.reviewSummary.averageRating)
                        )
                    }
                }

                Section("Print & uploads") {
                    TextField("Kodak printer URL (ipp://…)", text: Binding(
                        get: { KioskSettings.kodakPrinterURLString },
                        set: { viewModel.bindPrinterURLString($0) }
                    ))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    LabeledContent("Pending uploads", value: "\(viewModel.pendingUploadCount)")
                    LabeledContent("Print retries", value: "\(viewModel.silentPrintManager.pendingRetryCount)")
                    Button("Test print") {
                        viewModel.adminTestPrint()
                    }
                }

                Section {
                    Text("Default PIN is \(KioskSettings.defaultAdminPIN) until changed. Use Guided Access for kiosk lock.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Admin")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task {
                await viewModel.refreshReviewSummary()
                await viewModel.refreshPendingUploadCount()
            }
        }
    }
}