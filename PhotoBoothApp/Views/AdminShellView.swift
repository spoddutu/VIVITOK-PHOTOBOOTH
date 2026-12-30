import SwiftUI

/// Operator shell: kiosk toggles, active event manifest, and content library path.
struct AdminShellView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: BoothViewModel
    @State private var showEventSetup = false
    @State private var showReindexConfirm = false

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

                Section("Events") {
                    Button("Manage events…") {
                        showEventSetup = true
                    }
                    .disabled(viewModel.state != .idle)
                    Button("Reindex active event from folder") {
                        showReindexConfirm = true
                    }
                    .disabled(viewModel.state != .idle)
                }

                Section("Content library") {
                    Text(viewModel.filesAppContentHint)
                        .font(.subheadline)
                    Text(viewModel.contentLibraryPath)
                        .font(.footnote)
                        .textSelection(.enabled)
                    Text("Shared pools: templates/, poses/, stickers/. Per-event overrides (same filename wins): events/{eventId}/templates/, poses/, stickers/. Manifest: events/{eventId}/manifest.json.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("Layout JSON files must be named {captureMode}_{variant}.json (e.g. single_4x6_classic.json) with matching templateId and captureMode in the file.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Reload from Files") {
                        viewModel.reloadContentLibraryFromDisk()
                    }
                    .disabled(viewModel.state != .idle)
                }

                Section("Capture") {
                    Toggle("Auto-capture (Vision)", isOn: $viewModel.autoCaptureEnabled)
                    Toggle("Hand-pose trigger", isOn: $viewModel.handPoseTriggerEnabled)
                    Toggle("Voice commands", isOn: $viewModel.voiceCommandsEnabled)
                    Toggle("Post-capture edit (filters & adjust)", isOn: $viewModel.postCaptureEditEnabled)
                    if !viewModel.postCaptureEditEnabled {
                        Text("Guests can still retake frames, add stickers, and confirm with Looks Good. Review/edit timeout is off.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Session timeouts") {
                    if viewModel.postCaptureEditEnabled {
                        Toggle("Review / edit timeout", isOn: $viewModel.reviewEditTimeoutEnabled)
                        if viewModel.reviewEditTimeoutEnabled {
                            Stepper(
                                "Review / edit: \(viewModel.reviewEditTimeoutSeconds) s",
                                value: $viewModel.reviewEditTimeoutSeconds,
                                in: KioskSettings.sessionTimeoutSecondsRange
                            )
                        } else {
                            Text("Guests stay on review until Looks Good or Retake.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Stepper(
                        "Feedback reset: \(viewModel.feedbackAutoResetSeconds) s",
                        value: $viewModel.feedbackAutoResetSeconds,
                        in: KioskSettings.sessionTimeoutSecondsRange
                    )
                    Stepper(
                        idleLabel(
                            title: "Nice shots! idle",
                            seconds: viewModel.roundCompleteIdleTimeoutSeconds
                        ),
                        value: $viewModel.roundCompleteIdleTimeoutSeconds,
                        in: KioskSettings.postRoundIdleTimeoutSecondsRange
                    )
                    Stepper(
                        idleLabel(
                            title: "Download / print idle",
                            seconds: viewModel.printShareIdleTimeoutSeconds
                        ),
                        value: $viewModel.printShareIdleTimeoutSeconds,
                        in: KioskSettings.postRoundIdleTimeoutSecondsRange
                    )
                    Text(
                        (viewModel.postCaptureEditEnabled
                            ? "Review timeout saves layouts (captures, committed edits, stickers). "
                            : "With post-capture edit off, there is no review timer. ")
                            + "Idle values of 0 mean no timer — guest stays until they tap a button. "
                            + "Idle timeouts return to Tap to Start for the next guest."
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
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
                    Text("Per-event print limits are configured in Manage events (Event basics).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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
            .fullScreenCover(isPresented: $showEventSetup) {
                EventSetupRootView(boothViewModel: viewModel)
            }
            .alert("Reindex active event?", isPresented: $showReindexConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Reindex") {
                    Task { await viewModel.reindexActiveEventFromDisk() }
                }
            } message: {
                Text("Rebuilds templates, poses, and stickers in the manifest from files under events/\(KioskSettings.activeEventId)/. Display name and URLs are preserved when possible.")
            }
        }
    }

    private var activeEventBinding: Binding<String> {
        Binding(
            get: { KioskSettings.activeEventId },
            set: { viewModel.setActiveEvent(id: $0) }
        )
    }

    private func idleLabel(title: String, seconds: Int) -> String {
        if seconds == 0 {
            return "\(title): off"
        }
        return "\(title): \(seconds) s"
    }
}