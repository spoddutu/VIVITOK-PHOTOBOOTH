import Foundation

/// Removes per-event template files under `events/{eventId}/templates/` when catalog entries are dropped or replaced.
/// Never deletes files under the shared `BoothContent/templates/` pool.
struct EventTemplateAssetPruner: Sendable {
    private let loader = TemplateLoader()

    func pruneAfterCatalogChange(
        eventId: String,
        previousManifest: EventManifest?,
        newDraft: EventSetupDraft
    ) {
        guard let previous = previousManifest else { return }

        let fm = FileManager.default
        let eventTemplatesDir = BoothContentPaths.eventTemplatesURL(eventId: eventId)
        let newLayoutFiles = Set(newDraft.templates.map(\.layoutFileName))
        let previousLayoutFiles = Set(previous.templates.map(\.layoutFileName))
        let retainedOverlayNames = overlayNamesReferenced(in: newDraft, eventId: eventId, fm: fm)

        var overlayCandidates = Set<String>()

        for fileName in previousLayoutFiles.subtracting(newLayoutFiles) {
            let layoutURL = eventTemplatesDir.appendingPathComponent(fileName)
            guard fm.fileExists(atPath: layoutURL.path) else { continue }
            if let layout = try? loader.loadTemplate(from: layoutURL) {
                overlayCandidates.insert(layout.overlay.assetPath)
            }
            try? fm.removeItem(at: layoutURL)
        }

        for entry in previous.templates {
            guard let current = newDraft.templates.first(where: { $0.id == entry.id }) else { continue }
            let oldOverlay = overlayName(forCatalogEntry: entry, eventId: eventId, fm: fm)
            let newOverlay = overlayName(forTemplateDraft: current, eventId: eventId, fm: fm)
            if let oldOverlay, oldOverlay != newOverlay {
                overlayCandidates.insert(oldOverlay)
            }
        }

        for overlayName in overlayCandidates {
            guard !retainedOverlayNames.contains(overlayName) else { continue }
            let overlayURL = eventTemplatesDir.appendingPathComponent(overlayName)
            guard fm.fileExists(atPath: overlayURL.path) else { continue }
            try? fm.removeItem(at: overlayURL)
        }
    }

    private func overlayNamesReferenced(
        in draft: EventSetupDraft,
        eventId: String,
        fm: FileManager
    ) -> Set<String> {
        var names = Set<String>()
        for template in draft.templates {
            if let name = overlayName(forTemplateDraft: template, eventId: eventId, fm: fm) {
                names.insert(name)
            }
        }
        return names
    }

    private func overlayName(
        forCatalogEntry entry: TemplateCatalogEntry,
        eventId: String,
        fm: FileManager
    ) -> String? {
        let eventLayout = BoothContentPaths.eventTemplatesURL(eventId: eventId)
            .appendingPathComponent(entry.layoutFileName)
        if fm.fileExists(atPath: eventLayout.path),
           let layout = try? loader.loadTemplate(from: eventLayout) {
            return layout.overlay.assetPath
        }
        return nil
    }

    private func overlayName(
        forTemplateDraft template: TemplateSetupDraft,
        eventId: String,
        fm: FileManager
    ) -> String? {
        if let pending = template.pendingOverlaySourceURL {
            return pending.lastPathComponent
        }
        if let name = template.overlayFileName, !name.isEmpty {
            return name
        }
        let eventLayout = BoothContentPaths.eventTemplatesURL(eventId: eventId)
            .appendingPathComponent(template.layoutFileName)
        if fm.fileExists(atPath: eventLayout.path),
           let layout = try? loader.loadTemplate(from: eventLayout) {
            return layout.overlay.assetPath
        }
        return nil
    }
}