import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Step 1

struct EventSetupBasicsStepView: View {
    @Bindable var setupModel: EventSetupViewModel

    var body: some View {
        Form {
            Section("Event") {
                TextField("Event ID", text: $setupModel.draft.eventId)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(setupModel.draft.isEditingExisting)
                TextField("Display name", text: $setupModel.draft.displayName)
                TextField(
                    "Rental contact (attract screen)",
                    text: $setupModel.draft.rentalContactInfo,
                    axis: .vertical
                )
                .lineLimit(2 ... 6)
            }
            Section("Sharing") {
                TextField("Gallery base URL", text: $setupModel.draft.galleryBaseURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Google review URL (optional)", text: $setupModel.draft.googleReviewURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
            Section("Print & stickers") {
                Toggle("Print enabled", isOn: $setupModel.draft.printEnabled)
                Stepper(
                    "Max prints per session: \(setupModel.draft.maxPrintsPerSession ?? KioskSettings.maxPrintsPerSession)",
                    value: Binding(
                        get: { setupModel.draft.maxPrintsPerSession ?? KioskSettings.maxPrintsPerSession },
                        set: { setupModel.draft.maxPrintsPerSession = $0 }
                    ),
                    in: 0 ... 20
                )
                Toggle("Stickers enabled", isOn: $setupModel.draft.stickersEnabled)
                Stepper(
                    "Max stickers per round: \(setupModel.draft.maxStickersPerRound ?? EventManifest.defaultMaxStickersPerRound)",
                    value: Binding(
                        get: { setupModel.draft.maxStickersPerRound ?? EventManifest.defaultMaxStickersPerRound },
                        set: { setupModel.draft.maxStickersPerRound = $0 }
                    ),
                    in: 1 ... 30
                )
            }
            if !setupModel.draft.isEditingExisting,
               BoothContentPaths.manifestExists(eventId: setupModel.draft.eventId),
               !setupModel.draft.eventId.isEmpty {
                Text("An event with this ID already exists. Choose another ID or edit the existing event.")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        }
    }
}

// MARK: - Step 2

struct EventSetupModesStepView: View {
    @Bindable var setupModel: EventSetupViewModel

    var body: some View {
        Form {
            Section {
                ForEach(EventTemplate.CaptureMode.allCases, id: \.self) { mode in
                    Toggle(mode.guestDisplayName, isOn: modeBinding(mode))
                }
            } header: {
                Text("Capture modes")
            } footer: {
                Text("Boomerang and GIF do not use frame templates. Other modes use the Templates step when multiple layouts exist.")
            }
        }
    }

    private func modeBinding(_ mode: EventTemplate.CaptureMode) -> Binding<Bool> {
        Binding(
            get: { setupModel.draft.enabledCaptureModes.contains(mode) },
            set: { enabled in
                if enabled {
                    setupModel.draft.enabledCaptureModes.insert(mode)
                } else {
                    setupModel.draft.enabledCaptureModes.remove(mode)
                    setupModel.draft.defaultTemplateByMode.removeValue(forKey: mode)
                    setupModel.draft.templates.removeAll { $0.captureMode == mode }
                }
                setupModel.refreshValidation()
            }
        )
    }
}

// MARK: - Step 3

struct EventSetupTemplatesStepView: View {
    @Bindable var setupModel: EventSetupViewModel
    @State private var editingTemplate: TemplateSetupDraft?
    @State private var showEditor = false
    @State private var editorPendingOverlayURL: URL?
    @State private var editorOverlayFileName = ""

    var body: some View {
        Form {
            Section {
                Button {
                    editingTemplate = nil
                    editorPendingOverlayURL = nil
                    editorOverlayFileName = ""
                    showEditor = true
                } label: {
                    Label("Add template", systemImage: "plus")
                }
            }

            Section {
                if setupModel.draft.templates.isEmpty {
                    Text("No templates yet. Add at least one layout per enabled mode guests should pick from.")
                        .foregroundStyle(.secondary)
                }
                ForEach(setupModel.draft.templates) { template in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(template.displayName)
                            .font(.headline)
                        Text("\(template.captureMode.rawValue) · \(template.summarySubtitle)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            removeTemplate(template)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .onTapGesture {
                        editingTemplate = template
                        editorPendingOverlayURL = template.pendingOverlaySourceURL
                        editorOverlayFileName = template.overlayFileName
                            ?? template.pendingOverlaySourceURL?.lastPathComponent
                            ?? ""
                        showEditor = true
                    }
                }
            } header: {
                Text("Templates")
            } footer: {
                Text("Swipe to delete a template, then save the event. Deletes layout JSON and overlays under this event's folder only—not shared BoothContent/templates.")
            }

            if !setupModel.draft.enabledCaptureModes.isEmpty {
                Section("Default template per mode") {
                    ForEach(Array(setupModel.draft.enabledCaptureModes).sorted(by: { $0.rawValue < $1.rawValue }), id: \.self) { mode in
                        Picker(mode.guestDisplayName, selection: defaultBinding(for: mode)) {
                            Text("—").tag("")
                            ForEach(setupModel.draft.templates.filter { $0.captureMode == mode }) { template in
                                Text(template.displayName).tag(template.id)
                            }
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            EventSetupTemplateEditorSheet(
                setupModel: setupModel,
                existing: editingTemplate,
                pendingOverlayURL: $editorPendingOverlayURL,
                overlayFileName: $editorOverlayFileName
            ) { saved in
                upsertTemplate(saved)
                showEditor = false
            }
        }
        .onChange(of: setupModel.draft.templates) { _, _ in
            setupModel.ensureDefaultTemplates()
            setupModel.refreshValidation()
        }
    }

    private func defaultBinding(for mode: EventTemplate.CaptureMode) -> Binding<String> {
        Binding(
            get: { setupModel.draft.defaultTemplateByMode[mode] ?? "" },
            set: { setupModel.draft.defaultTemplateByMode[mode] = $0.isEmpty ? nil : $0 }
        )
    }

    private func removeTemplate(_ template: TemplateSetupDraft) {
        EventPendingImportFiles.removeTemporaryImport(at: template.pendingOverlaySourceURL)
        setupModel.draft.templates.removeAll { $0.id == template.id }
        for mode in EventTemplate.CaptureMode.allCases {
            if setupModel.draft.defaultTemplateByMode[mode] == template.id {
                setupModel.draft.defaultTemplateByMode.removeValue(forKey: mode)
            }
        }
        setupModel.ensureDefaultTemplates()
        setupModel.refreshValidation()
    }

    private func upsertTemplate(_ template: TemplateSetupDraft) {
        if let index = setupModel.draft.templates.firstIndex(where: { $0.id == template.id }) {
            setupModel.draft.templates[index] = template
        } else {
            setupModel.draft.templates.append(template)
        }
    }

}

// MARK: - Step 4

struct EventSetupPosesStepView: View {
    @Bindable var setupModel: EventSetupViewModel
    @State private var pickerItems: [PhotosPickerItem] = []

    var body: some View {
        Form {
            Section {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 12, matching: .images) {
                    Label("Import pose images", systemImage: "photo.on.rectangle.angled")
                }
            }
            Section {
                if setupModel.draft.poses.isEmpty {
                    Text("Optional. Skip if you do not want a pose gallery.")
                        .foregroundStyle(.secondary)
                }
                ForEach($setupModel.draft.poses) { $pose in
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Title", text: $pose.displayTitle)
                        TextField("TTS hint (optional)", text: $pose.ttsHint)
                        Text(pose.imageFileName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            removePose(id: pose.id, pendingURL: pose.pendingImportURL)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            } header: {
                Text("Poses")
            } footer: {
                Text("Swipe to delete. Save the event to remove files from this event's poses folder.")
            }
        }
        .onChange(of: pickerItems) { _, items in
            Task { await importPoses(from: items) }
        }
    }

    private func removePose(id: String, pendingURL: URL?) {
        EventPendingImportFiles.removeTemporaryImport(at: pendingURL)
        setupModel.draft.poses.removeAll { $0.id == id }
        setupModel.refreshValidation()
    }

    private func importPoses(from items: [PhotosPickerItem]) async {
        let importer = EventAssetImporter()
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let fileName = importer.sanitizedFileName("pose_\(UUID().uuidString.prefix(6))", defaultExtension: "png")
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            try? data.write(to: temp)
            let base = (fileName as NSString).deletingPathExtension
            await MainActor.run {
                setupModel.draft.poses.append(
                    PoseSetupDraft(
                        id: "pose-\(base)",
                        imageFileName: fileName,
                        displayTitle: EventSetupDraftHumanize.title(fromFileName: fileName),
                        ttsHint: "",
                        voiceAliases: [],
                        pendingImportURL: temp
                    )
                )
            }
        }
        await MainActor.run {
            pickerItems = []
            setupModel.refreshValidation()
        }
    }
}

// MARK: - Step 5

struct EventSetupStickersStepView: View {
    @Bindable var setupModel: EventSetupViewModel
    @State private var pickerItems: [PhotosPickerItem] = []

    var body: some View {
        Form {
            if !setupModel.draft.stickersEnabled {
                Text("Stickers are disabled in Event basics.")
                    .foregroundStyle(.secondary)
            }
            Section {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 24, matching: .images) {
                    Label("Import sticker PNGs", systemImage: "star.square.on.square")
                }
                .disabled(!setupModel.draft.stickersEnabled)
            }
            Section {
                if setupModel.draft.stickers.isEmpty {
                    Text("Optional. Import PNG stickers guests can place on composites.")
                        .foregroundStyle(.secondary)
                }
                ForEach($setupModel.draft.stickers) { $sticker in
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Title", text: $sticker.displayTitle)
                        HStack {
                            Text("Scale")
                            Slider(value: $sticker.defaultScale, in: 0.5 ... 2.5, step: 0.1)
                            Text(String(format: "%.1f", sticker.defaultScale))
                                .monospacedDigit()
                        }
                        Text(sticker.imageFileName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            removeSticker(id: sticker.id, pendingURL: sticker.pendingImportURL)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            } header: {
                Text("Stickers")
            } footer: {
                Text("Swipe to delete. Save the event to remove files from this event's stickers folder.")
            }
        }
        .onChange(of: pickerItems) { _, items in
            Task { await importStickers(from: items) }
        }
    }

    private func removeSticker(id: String, pendingURL: URL?) {
        EventPendingImportFiles.removeTemporaryImport(at: pendingURL)
        setupModel.draft.stickers.removeAll { $0.id == id }
    }

    private func importStickers(from items: [PhotosPickerItem]) async {
        let importer = EventAssetImporter()
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { continue }
            let fileName = importer.sanitizedFileName("sticker_\(UUID().uuidString.prefix(6))", defaultExtension: "png")
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
            try? data.write(to: temp)
            let base = (fileName as NSString).deletingPathExtension
            await MainActor.run {
                setupModel.draft.stickers.append(
                    StickerSetupDraft(
                        id: "sticker-\(base)",
                        imageFileName: fileName,
                        displayTitle: EventSetupDraftHumanize.title(fromFileName: fileName),
                        defaultScale: 1.0,
                        voiceAliases: [],
                        pendingImportURL: temp
                    )
                )
            }
        }
        await MainActor.run { pickerItems = [] }
    }
}

// MARK: - Step 6

struct EventSetupReviewStepView: View {
    @Bindable var setupModel: EventSetupViewModel

    var body: some View {
        Form {
            Section("Summary") {
                LabeledContent("Event", value: setupModel.draft.displayName)
                LabeledContent("ID", value: setupModel.draft.eventId)
                LabeledContent(
                    "Modes",
                    value: setupModel.draft.enabledCaptureModes.map(\.guestDisplayName).joined(separator: ", ")
                )
                LabeledContent("Templates", value: "\(setupModel.draft.templates.count)")
                LabeledContent("Poses", value: "\(setupModel.draft.poses.count)")
                LabeledContent("Stickers", value: "\(setupModel.draft.stickers.count)")
            }

            Section("Validation") {
                if setupModel.validationWarnings.isEmpty {
                    Label("Ready to save", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    ForEach(setupModel.validationWarnings, id: \.self) { warning in
                        Text(warning)
                            .font(.footnote)
                            .foregroundStyle(setupModel.validationIsRunnable ? .orange : .red)
                    }
                }
                if let error = setupModel.saveErrorMessage {
                    Text(error)
                        .foregroundStyle(.red)
                }
                if !setupModel.reindexSummary.isEmpty {
                    ForEach(setupModel.reindexSummary, id: \.self) { line in
                        Text(line)
                            .font(.caption)
                    }
                }
            }

            Section {
                Toggle("Set as active event after save", isOn: $setupModel.draft.setActiveAfterSave)
            }
        }
        .onAppear { setupModel.refreshValidation() }
    }
}

enum EventSetupDraftHumanize {
    static func title(fromFileName fileName: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        return base
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .capitalized
    }
}