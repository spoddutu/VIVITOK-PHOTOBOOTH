import SwiftUI

struct EventSetupRootView: View {
    @Environment(\.dismiss) private var dismiss
    let boothViewModel: BoothViewModel

    @State private var setupModel: EventSetupViewModel
    @State private var showWizard = false
    @State private var showReindexAlert = false
    @State private var reindexTargetId: String?
    @State private var showDeleteEventAlert = false
    @State private var deleteEventTargetId: String?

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
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            if eventId != KioskSettings.activeEventId {
                                Button(role: .destructive) {
                                    deleteEventTargetId = eventId
                                    showDeleteEventAlert = true
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    Text("On device")
                } footer: {
                    Text("Events live at events/{eventId}/manifest.json under BoothContent. Swipe to delete inactive events.")
                }
            }
            .navigationTitle("Events")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear { setupModel.refreshEventIds() }
            .alert("Could not delete event", isPresented: deleteErrorPresented) {
                Button("OK", role: .cancel) { setupModel.saveErrorMessage = nil }
            } message: {
                Text(setupModel.saveErrorMessage ?? "")
            }
            .fullScreenCover(isPresented: $showWizard) {
                EventSetupWizardView(setupModel: setupModel) {
                    showWizard = false
                    setupModel.refreshEventIds()
                }
            }
            .alert("Delete event?", isPresented: $showDeleteEventAlert) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive) {
                    guard let id = deleteEventTargetId else { return }
                    Task {
                        _ = await setupModel.deleteEvent(eventId: id)
                        deleteEventTargetId = nil
                    }
                }
            } message: {
                if let id = deleteEventTargetId {
                    Text("Permanently removes events/\(id)/ and all templates, poses, and stickers for that event. The active event cannot be deleted.")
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

    private var deleteErrorPresented: Binding<Bool> {
        Binding(
            get: { setupModel.saveErrorMessage != nil },
            set: { if !$0 { setupModel.saveErrorMessage = nil } }
        )
    }
}