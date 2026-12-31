import SwiftUI

struct EventSetupTemplateEditorSheet: View {
    @Bindable var setupModel: EventSetupViewModel
    let existing: TemplateSetupDraft?
    @Binding var pendingOverlayURL: URL?
    @Binding var overlayFileName: String
    var onSave: (TemplateSetupDraft) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var showBoothOverlayPicker = false
    @State private var useExistingLayout = false
    @State private var catalogId = ""
    @State private var displayName = ""
    @State private var voiceAliasText = ""
    @State private var captureMode: EventTemplate.CaptureMode = .single4x6
    @State private var preset: LayoutPreset = .singleOneSlot
    @State private var linkedLayoutFileName = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Source") {
                    Picker("Layout source", selection: $useExistingLayout) {
                        Text("New overlay + preset").tag(false)
                        Text("Use existing layout JSON").tag(true)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Catalog") {
                    Picker("Capture mode", selection: $captureMode) {
                        ForEach(
                            Array(setupModel.draft.enabledCaptureModes.filter(\.usesLayoutTemplates))
                                .sorted(by: { $0.rawValue < $1.rawValue }),
                            id: \.self
                        ) { mode in
                            Text(mode.guestDisplayName).tag(mode)
                        }
                    }
                    TextField("Catalog ID", text: $catalogId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Guest title", text: $displayName)
                    TextField("Voice aliases (comma separated)", text: $voiceAliasText)
                        .textInputAutocapitalization(.never)
                }

                if useExistingLayout {
                    Section("Linked layout") {
                        Picker("Layout JSON", selection: $linkedLayoutFileName) {
                            ForEach(availableLayouts, id: \.self) { name in
                                Text(name).tag(name)
                            }
                        }
                    }
                } else {
                    Section("Preset") {
                        Picker("Slot layout", selection: $preset) {
                            ForEach(LayoutPreset.presets(for: captureMode)) { option in
                                Text(option.displayName).tag(option)
                            }
                        }
                    }
                }

                Section {
                    Button {
                        showBoothOverlayPicker = true
                    } label: {
                        Label("Choose from BoothContent", systemImage: "folder")
                    }
                    if hasOverlaySelection {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(overlayDisplayName)
                                .font(.body)
                            Text("Overlay PNG")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                clearOverlaySelection()
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } header: {
                    Text("Overlay PNG")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Opens \(BoothContentPaths.filesAppBoothContentHint) (templates for this event when available).")
                        Text("Recommended 1200×1800 px transparent PNG. Swipe overlay to remove.")
                    }
                }
            }
            .background {
                BoothOverlayDocumentPicker(
                    isPresented: $showBoothOverlayPicker,
                    directoryURL: overlayPickerDirectory,
                    onPick: { url in importOverlayFromFiles(url) }
                )
                .frame(width: 0, height: 0)
            }
            .navigationTitle(existing == nil ? "Add template" : "Edit template")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { saveTemplate() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                loadExisting()
                alignCaptureModeWithEnabledModes()
            }
            .onChange(of: captureMode) { _, mode in
                let presets = LayoutPreset.presets(for: mode)
                if !presets.contains(preset), let first = presets.first {
                    preset = first
                }
            }
        }
    }

    private var overlayPickerDirectory: URL {
        let eventId = setupModel.draft.eventId.trimmingCharacters(in: .whitespacesAndNewlines)
        if eventId.isEmpty {
            return BoothContentPaths.templatesURL
        }
        return BoothContentPaths.eventTemplatesURL(eventId: eventId)
    }

    private func importOverlayFromFiles(_ source: URL) {
        let accessed = source.startAccessingSecurityScopedResource()
        defer { if accessed { source.stopAccessingSecurityScopedResource() } }
        let importer = EventAssetImporter()
        let fileName = importer.sanitizedPNGName(from: source)
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: temp)
        guard (try? FileManager.default.copyItem(at: source, to: temp)) != nil else { return }
        pendingOverlayURL = temp
        overlayFileName = fileName
    }

    private var availableLayouts: [String] {
        BoothContentPaths.listLayoutJSONFileNames(eventId: setupModel.draft.eventId)
    }

    private var hasOverlaySelection: Bool {
        pendingOverlayURL != nil || !overlayFileName.isEmpty
    }

    private var overlayDisplayName: String {
        if !overlayFileName.isEmpty { return overlayFileName }
        return pendingOverlayURL?.lastPathComponent ?? ""
    }

    private func clearOverlaySelection() {
        EventPendingImportFiles.removeTemporaryImport(at: pendingOverlayURL)
        pendingOverlayURL = nil
        overlayFileName = ""
    }

    private var canSave: Bool {
        !catalogId.trimmingCharacters(in: .whitespaces).isEmpty
            && !displayName.trimmingCharacters(in: .whitespaces).isEmpty
            && (pendingOverlayURL != nil || !overlayFileName.isEmpty)
            && (!useExistingLayout || !linkedLayoutFileName.isEmpty)
    }

    private func alignCaptureModeWithEnabledModes() {
        let enabled = setupModel.draft.enabledCaptureModes
        guard !enabled.isEmpty else { return }
        if !enabled.contains(captureMode), let first = enabled.sorted(by: { $0.rawValue < $1.rawValue }).first {
            captureMode = first
        }
    }

    private func loadExisting() {
        guard let existing else {
            if let first = setupModel.draft.enabledCaptureModes.first {
                captureMode = first
                preset = LayoutPreset.presets(for: first).first ?? .singleOneSlot
            }
            linkedLayoutFileName = availableLayouts.first ?? ""
            return
        }
        catalogId = existing.id
        displayName = existing.displayName
        voiceAliasText = setupModel.voiceAliasesJoined(existing.voiceAliases)
        captureMode = existing.captureMode
        overlayFileName = existing.overlayFileName ?? existing.pendingOverlaySourceURL?.lastPathComponent ?? ""
        pendingOverlayURL = existing.pendingOverlaySourceURL
        switch existing.layoutSource {
        case .preset(let p):
            useExistingLayout = false
            preset = p
        case .linkedLayoutFileName(let name):
            useExistingLayout = true
            linkedLayoutFileName = name
        }
    }

    private func saveTemplate() {
        let variantSlug = EventSetupSlug.sanitizeFileComponent(catalogId)
        let layoutFileName = "\(EventSetupSlug.layoutBaseName(captureMode: captureMode, variantSlug: variantSlug)).json"
        let layoutSource: TemplateLayoutSource
        if useExistingLayout {
            layoutSource = .linkedLayoutFileName(linkedLayoutFileName)
        } else {
            layoutSource = .preset(preset)
        }

        let resolvedOverlayName: String? = pendingOverlayURL == nil
            ? (overlayFileName.isEmpty ? nil : overlayFileName)
            : nil

        let draft = TemplateSetupDraft(
            id: catalogId,
            captureMode: captureMode,
            displayName: displayName,
            voiceAliases: setupModel.parseVoiceAliases(voiceAliasText),
            layoutFileName: layoutFileName,
            layoutSource: layoutSource,
            overlayFileName: resolvedOverlayName,
            pendingOverlaySourceURL: pendingOverlayURL
        )
        onSave(draft)
        dismiss()
    }
}