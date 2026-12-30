import Foundation

enum EventSetupPersistenceError: LocalizedError {
    case missingOverlay(String)
    case missingLinkedLayout(String)
    case invalidTemplate(String)

    var errorDescription: String? {
        switch self {
        case .missingOverlay(let id): return "Template \(id) is missing an overlay PNG."
        case .missingLinkedLayout(let name): return "Linked layout not found: \(name)"
        case .invalidTemplate(let message): return message
        }
    }
}

/// Writes draft assets and manifest under `Documents/BoothContent`.
struct EventSetupPersistence: Sendable {
    private let writer = EventManifestWriter()
    private let importer = EventAssetImporter()
    private let templateLoader = TemplateLoader()
    private let templatePruner = EventTemplateAssetPruner()
    private let poseStickerPruner = EventPoseStickerAssetPruner()

    func save(_ draft: EventSetupDraft, previousManifest: EventManifest?) throws -> EventManifest {
        try writer.ensureEventTree(eventId: draft.eventId)
        templatePruner.pruneAfterCatalogChange(
            eventId: draft.eventId,
            previousManifest: previousManifest,
            newDraft: draft
        )
        poseStickerPruner.pruneAfterCatalogChange(
            eventId: draft.eventId,
            previousManifest: previousManifest,
            newDraft: draft
        )
        try persistTemplates(draft)
        try persistPoses(draft)
        try persistStickers(draft)
        let manifest = draft.toManifest()
        try writer.write(manifest, eventId: draft.eventId)
        return manifest
    }

    private func persistTemplates(_ draft: EventSetupDraft) throws {
        let templatesDir = BoothContentPaths.eventTemplatesURL(eventId: draft.eventId)
        for template in draft.templates {
            let overlayName = try resolveOverlayName(for: template, eventId: draft.eventId)
            let layoutURL = templatesDir.appendingPathComponent(template.layoutFileName)

            switch template.layoutSource {
            case .preset(let preset):
                let base = (template.layoutFileName as NSString).deletingPathExtension
                let layout = try preset.makeLayout(
                    templateId: base,
                    displayName: template.displayName,
                    overlayFileName: overlayName
                )
                try writer.writeLayout(layout, to: layoutURL)
            case .linkedLayoutFileName(let sourceName):
                guard let sourceURL = BoothContentPaths.layoutFileURL(
                    fileName: sourceName,
                    eventId: draft.eventId
                ) else {
                    throw EventSetupPersistenceError.missingLinkedLayout(sourceName)
                }
                var layout = try templateLoader.loadTemplate(from: sourceURL)
                let base = (template.layoutFileName as NSString).deletingPathExtension
                layout = EventTemplate(
                    templateId: base,
                    displayName: template.displayName,
                    captureMode: template.captureMode,
                    canvas: layout.canvas,
                    slots: layout.slots,
                    overlay: EventTemplate.OverlayRef(assetPath: overlayName)
                )
                try writer.writeLayout(layout, to: layoutURL)
            }
        }
    }

    private func resolveOverlayName(for template: TemplateSetupDraft, eventId: String) throws -> String {
        if let pending = template.pendingOverlaySourceURL {
            let accessed = pending.startAccessingSecurityScopedResource()
            defer { if accessed { pending.stopAccessingSecurityScopedResource() } }
            return try importer.importFile(from: pending, eventId: eventId, kind: .overlay)
        }
        if let name = template.overlayFileName, !name.isEmpty {
            return name
        }
        let layoutURL = BoothContentPaths.eventTemplatesURL(eventId: eventId)
            .appendingPathComponent(template.layoutFileName)
        if FileManager.default.fileExists(atPath: layoutURL.path),
           let layout = try? templateLoader.loadTemplate(from: layoutURL) {
            return layout.overlay.assetPath
        }
        throw EventSetupPersistenceError.missingOverlay(template.id)
    }

    private func persistPoses(_ draft: EventSetupDraft) throws {
        for pose in draft.poses {
            if let pending = pose.pendingImportURL {
                let accessed = pending.startAccessingSecurityScopedResource()
                defer { if accessed { pending.stopAccessingSecurityScopedResource() } }
                _ = try importer.importFile(
                    from: pending,
                    eventId: draft.eventId,
                    kind: .pose,
                    preferredFileName: pose.imageFileName
                )
            }
        }
    }

    private func persistStickers(_ draft: EventSetupDraft) throws {
        for sticker in draft.stickers {
            if let pending = sticker.pendingImportURL {
                let accessed = pending.startAccessingSecurityScopedResource()
                defer { if accessed { pending.stopAccessingSecurityScopedResource() } }
                _ = try importer.importFile(
                    from: pending,
                    eventId: draft.eventId,
                    kind: .sticker,
                    preferredFileName: sticker.imageFileName
                )
            }
        }
    }
}