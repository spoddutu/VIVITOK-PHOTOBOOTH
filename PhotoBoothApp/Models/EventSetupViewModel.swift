import Foundation
import Observation

@Observable
final class EventSetupViewModel {
    var draft: EventSetupDraft
    var currentStep = 0
    var isSaving = false
    var saveErrorMessage: String?
    var validationWarnings: [String] = []
    var validationIsRunnable = true
    var reindexSummary: [String] = []
    var eventIds: [String] = []

    private let manifestLoader = EventManifestLoader()
    private let persistence = EventSetupPersistence()
    private let indexer = BoothContentIndexer()
    private weak var boothViewModel: BoothViewModel?
    /// Manifest on disk when edit began; used to prune removed per-event template files on save.
    private var manifestSnapshotBeforeEdit: EventManifest?

    init(draft: EventSetupDraft = .emptyNew(), boothViewModel: BoothViewModel? = nil) {
        self.draft = draft
        self.boothViewModel = boothViewModel
        refreshEventIds()
        refreshValidation()
    }

    static let stepCount = 6

    var canProceedFromCurrentStep: Bool {
        switch currentStep {
        case 0:
            return EventSetupSlug.isValidEventId(draft.eventId)
                && !draft.displayName.trimmingCharacters(in: .whitespaces).isEmpty
                && !draft.galleryBaseURL.trimmingCharacters(in: .whitespaces).isEmpty
                && (draft.isEditingExisting || !BoothContentPaths.manifestExists(eventId: draft.eventId))
        case 1:
            return !draft.enabledCaptureModes.isEmpty
        default:
            return true
        }
    }

    func refreshEventIds() {
        eventIds = BoothContentPaths.listEventIds()
    }

    func loadForEdit(eventId: String) {
        guard let manifest = try? manifestLoader.load(eventId: eventId) else { return }
        manifestSnapshotBeforeEdit = manifest
        draft = EventSetupDraft.from(manifest: manifest)
        currentStep = 0
        refreshValidation()
    }

    func beginNewEvent() {
        manifestSnapshotBeforeEdit = nil
        draft = .emptyNew()
        currentStep = 0
        refreshValidation()
    }

    func refreshValidation() {
        var warnings: [String] = []
        var runnable = true

        if draft.enabledCaptureModes.isEmpty {
            warnings.append("Enable at least one capture mode.")
            runnable = false
        }

        for template in draft.templates {
            let layoutOnDisk = BoothContentPaths.layoutFileURL(
                fileName: template.layoutFileName,
                eventId: draft.eventId
            ) != nil
            let hasOverlay = template.pendingOverlaySourceURL != nil
                || !(template.overlayFileName ?? "").isEmpty
            if !layoutOnDisk && !hasOverlay {
                warnings.append("Template \"\(template.displayName)\" needs an overlay PNG.")
                runnable = false
            }
        }

        let result = manifestLoader.validate(draft.toManifest())
        for warning in result.warnings {
            if warning.contains("Missing layout file"),
               draft.templates.contains(where: {
                   warning.contains($0.layoutFileName)
                       && BoothContentPaths.layoutFileURL(fileName: $0.layoutFileName, eventId: draft.eventId) == nil
               }) {
                continue
            }
            warnings.append(warning)
            if !result.isRunnable { runnable = false }
        }

        for mode in draft.enabledCaptureModes where mode.usesLayoutTemplates {
            let templatesForMode = draft.templates.filter { $0.captureMode == mode }
            if let defaultId = draft.defaultTemplateByMode[mode],
               !templatesForMode.contains(where: { $0.id == defaultId }),
               templatesForMode.count > 1 {
                warnings.append("Default template for \(mode.rawValue) is invalid.")
                runnable = false
            }
        }

        validationWarnings = warnings
        validationIsRunnable = runnable
    }

    func applyReindex(eventId: String) async {
        let isIdle = await MainActor.run { boothViewModel?.state == .idle }
        guard isIdle else { return }
        let preserving = draft.isEditingExisting ? draft.toManifest() : try? manifestLoader.load(eventId: eventId)
        do {
            let result = try await Task.detached {
                try self.indexer.reindex(eventId: eventId, preserving: preserving)
            }.value
            await MainActor.run {
                draft = EventSetupDraft.from(manifest: result.manifest)
                draft.isEditingExisting = true
                reindexSummary = result.summaryLines
                ensureDefaultTemplates()
                refreshValidation()
            }
        } catch {
            await MainActor.run {
                saveErrorMessage = error.localizedDescription
            }
        }
    }

    func save() async -> Bool {
        let isIdle = await MainActor.run { boothViewModel?.state == .idle }
        guard isIdle else {
            await MainActor.run {
                saveErrorMessage = "Save is only allowed while the booth is idle."
            }
            return false
        }
        refreshValidation()
        guard validationIsRunnable else { return false }

        isSaving = true
        saveErrorMessage = nil
        defer { isSaving = false }

        ensureDefaultTemplates()

        do {
            let snapshot = manifestSnapshotBeforeEdit
            let savedDraft = draft
            _ = try await Task.detached {
                try self.persistence.save(savedDraft, previousManifest: snapshot)
            }.value
            await MainActor.run {
                draft.isEditingExisting = true
                manifestSnapshotBeforeEdit = draft.toManifest()
                if draft.setActiveAfterSave {
                    boothViewModel?.setActiveEvent(id: draft.eventId)
                }
                boothViewModel?.reloadContentLibraryFromDisk()
                refreshEventIds()
                refreshValidation()
            }
            return true
        } catch {
            await MainActor.run {
                saveErrorMessage = error.localizedDescription
            }
            return false
        }
    }

    func ensureDefaultTemplates() {
        for mode in draft.enabledCaptureModes {
            let ids = draft.templates.filter { $0.captureMode == mode }.map(\.id)
            guard !ids.isEmpty else { continue }
            if draft.defaultTemplateByMode[mode] == nil || !ids.contains(draft.defaultTemplateByMode[mode]!) {
                draft.defaultTemplateByMode[mode] = ids[0]
            }
        }
    }

    func parseVoiceAliases(_ text: String) -> [String] {
        text.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    func voiceAliasesJoined(_ aliases: [String]) -> String {
        aliases.joined(separator: ", ")
    }

    func deleteEvent(eventId: String) async -> Bool {
        let isIdle = await MainActor.run { boothViewModel?.state == .idle }
        guard isIdle else {
            await MainActor.run {
                saveErrorMessage = "Delete is only allowed while the booth is idle."
            }
            return false
        }
        guard eventId != KioskSettings.activeEventId else {
            await MainActor.run {
                saveErrorMessage = BoothEventDeletionError.cannotDeleteActiveEvent.localizedDescription
            }
            return false
        }

        do {
            let activeId = KioskSettings.activeEventId
            try await Task.detached {
                try BoothEventDeletion().deleteEvent(eventId: eventId, activeEventId: activeId)
            }.value
            await MainActor.run {
                saveErrorMessage = nil
                boothViewModel?.reloadContentLibraryFromDisk()
                refreshEventIds()
            }
            return true
        } catch {
            await MainActor.run {
                saveErrorMessage = error.localizedDescription
            }
            return false
        }
    }
}