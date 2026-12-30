import SwiftUI

struct EventSetupRootView: View {
    @Environment(\.dismiss) private var dismiss
    let boothViewModel: BoothViewModel

    @State private var setupModel: EventSetupViewModel
    @State private var showWizard = false
    @State private var showReindexAlert = false
    @State private var reindexTargetId: String?

    init(boothViewModel: BoothViewModel) {
        self.boothViewModel = boothViewModel
        _setupModel = State(initialValue: EventSetupViewModel(boothViewModel: boothViewModel))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        setupModel.beginNewEvent()
                        showWizard = true
                    } label: {
                        Label("Create new event", systemImage: "plus.circle.fill")
                    }
                }

                Section {
                    if setupModel.eventIds.isEmpty {
                        Text("No events with manifest.json yet.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(setupModel.eventIds, id: \.self) { eventId in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(eventId)
                                    .font(.headline)
                                if eventId == KioskSettings.activeEventId {
                                    Text("Active")
                                        .font(.caption)
                                        .foregroundStyle(.green)
                                }
                            }
                            Spacer()
                            Button("Edit") {
                                setupModel.loadForEdit(eventId: eventId)
                                showWizard = true
                            }
                            Button("Reindex") {
                                reindexTargetId = eventId
                                showReindexAlert = true
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                } header: {
                    Text("On device")
                } footer: {
                    Text("Events live at events/{eventId}/manifest.json under BoothContent.")
                }
            }
            .navigationTitle("Events")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { setupModel.refreshEventIds() }
            .fullScreenCover(isPresented: $showWizard) {
                EventSetupWizardView(setupModel: setupModel) {
                    showWizard = false
                    setupModel.refreshEventIds()
                }
            }
            .alert("Reindex from folder?", isPresented: $showReindexAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Reindex") {
                    guard let id = reindexTargetId else { return }
                    Task {
                        await setupModel.applyReindex(eventId: id)
                        setupModel.loadForEdit(eventId: id)
                        showWizard = true
                    }
                }
            } message: {
                if let id = reindexTargetId {
                    Text("Scans events/\(id)/templates, poses, and stickers. Keeps display name and URLs when possible.")
                }
            }
        }
    }
}