import SwiftUI

/// Operator shell: kiosk toggles, active event manifest, and content library path.
struct AdminShellView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: BoothViewModel

    var body: some View {
        NavigationStack {
            List {
                Section("Active event") {
                    if viewModel.availableEventIds.isEmpty {
                        Text("No manifests in content library. Check path below.")
                            .foregroundStyle(.secondary)
                    } else {
                        Picker("Event", selection: activeEventBinding) {
                            ForEach(viewModel.availableEventIds, id: \.self) { eventId in
                                Text(eventId).tag(eventId)
                            }
                        }
                        .disabled(viewModel.state != .idle)
                    }
                    ForEach(viewModel.manifestPreviewLines(), id: \.self) { line in
                        Text(line)
                            .font(.subheadline)
                    }
                    if !viewModel.manifestDiagnostics.isEmpty {
                        ForEach(viewModel.manifestDiagnostics, id: \.self) { warning in
                            Text(warning)
                                .font(.footnote)
                                .foregroundStyle(.orange)
                        }
                    }
                }

                Section("Content library") {
                    Text(viewModel.contentLibraryPath)
                        .font(.footnote)
                        .textSelection(.enabled)
                    Text("Add templates under templates/, poses under poses/, stickers under stickers/ (or events/{eventId}/stickers/), and manifest.json under events/{eventId}/ via Files, Finder, or Apple Configurator.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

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
                    Stepper(
                        "Max prints per guest session: \(KioskSettings.maxPrintsPerSession)",
                        value: Binding(
                            get: { KioskSettings.maxPrintsPerSession },
                            set: { KioskSettings.bindMaxPrintsPerSession($0) }
                        ),
                        in: 0 ... 20
                    )
                    Stepper(
                        "Max copies per print action: \(KioskSettings.maxPrintCopies)",
                        value: Binding(
                            get: { KioskSettings.maxPrintCopies },
                            set: { KioskSettings.maxPrintCopies = max(1, $0) }
                        ),
                        in: 1 ... 10
                    )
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
                viewModel.reloadActiveEventFromSettings()
                await viewModel.refreshReviewSummary()
                await viewModel.refreshPendingUploadCount()
            }
        }
    }

    private var activeEventBinding: Binding<String> {
        Binding(
            get: { KioskSettings.activeEventId },
            set: { viewModel.setActiveEvent(id: $0) }
        )
    }
}