import SwiftUI
import UniformTypeIdentifiers

struct EventSetupTemplateEditorSheet: View {
    @Bindable var setupModel: EventSetupViewModel
    let existing: TemplateSetupDraft?
    var onSave: (TemplateSetupDraft) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var useExistingLayout = false
    @State private var catalogId = ""
    @State private var displayName = ""
    @State private var voiceAliasText = ""
    @State private var captureMode: EventTemplate.CaptureMode = .single4x6
    @State private var preset: LayoutPreset = .singleOneSlot
    @State private var linkedLayoutFileName = ""
    @State private var overlayFileName = ""
    @State private var pendingOverlayURL: URL?
    @State private var showOverlayImporter = false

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
                        ForEach(Array(setupModel.draft.enabledCaptureModes).sorted(by: { $0.rawValue < $1.rawValue }), id: \.self) { mode in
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

                Section("Overlay PNG") {
                    Button("Choose overlay image") { showOverlayImporter = true }
                    if let pendingOverlayURL {
                        Text(pendingOverlayURL.lastPathComponent)
                            .font(.footnote)
                    } else if !overlayFileName.isEmpty {
                        Text(overlayFileName)
                            .font(.footnote)
                    }
                    Text("Recommended 1200×1800 px transparent PNG.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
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
            .fileImporter(
                isPresented: $showOverlayImporter,
                allowedContentTypes: EventAssetImporter.pngContentTypes,
                allowsMultipleSelection: false
            ) { result in
                if case .success(let url) = result, let first = url.first {
                    pendingOverlayURL = first
                    overlayFileName = first.lastPathComponent
                }
            }
            .onAppear { loadExisting() }
            .onChange(of: captureMode) { _, mode in
                let presets = LayoutPreset.presets(for: mode)
                if !presets.contains(preset), let first = presets.first {
                    preset = first
                }
            }
        }
    }

    private var availableLayouts: [String] {
        BoothContentPaths.listLayoutJSONFileNames(eventId: setupModel.draft.eventId)
    }

    private var canSave: Bool {
        !catalogId.trimmingCharacters(in: .whitespaces).isEmpty
            && !displayName.trimmingCharacters(in: .whitespaces).isEmpty
            && (pendingOverlayURL != nil || !overlayFileName.isEmpty)
            && (!useExistingLayout || !linkedLayoutFileName.isEmpty)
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
        overlayFileName = existing.overlayFileName ?? ""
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

        let draft = TemplateSetupDraft(
            id: catalogId,
            captureMode: captureMode,
            displayName: displayName,
            voiceAliases: setupModel.parseVoiceAliases(voiceAliasText),
            layoutFileName: layoutFileName,
            layoutSource: layoutSource,
            overlayFileName: pendingOverlayURL == nil ? overlayFileName : nil,
            pendingOverlaySourceURL: pendingOverlayURL
        )
        onSave(draft)
        dismiss()
    }
}