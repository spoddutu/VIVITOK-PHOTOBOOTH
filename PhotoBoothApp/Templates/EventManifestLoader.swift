import Foundation

enum EventManifestLoaderError: LocalizedError {
    case missingManifest(String)
    case decodeFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .missingManifest(let eventId):
            return "Event manifest not found for \(eventId)"
        case .decodeFailed(let underlying):
            return "Invalid manifest: \(underlying.localizedDescription)"
        }
    }
}

struct EventManifestValidation: Sendable {
    var warnings: [String] = []
    var isRunnable: Bool = true
}

struct EventManifestLoader: Sendable {
    private let templateLoader = TemplateLoader()

    func load(eventId: String) throws -> EventManifest {
        let url = BoothContentPaths.manifestURL(eventId: eventId)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw EventManifestLoaderError.missingManifest(eventId)
        }
        return try load(url: url)
    }

    func load(url: URL) throws -> EventManifest {
        let data = try Data(contentsOf: url)
        do {
            let decoder = JSONDecoder()
            return try decoder.decode(EventManifest.self, from: data)
        } catch {
            throw EventManifestLoaderError.decodeFailed(underlying: error)
        }
    }

    func validate(_ manifest: EventManifest) -> EventManifestValidation {
        var result = EventManifestValidation()

        for entry in manifest.templates {
            appendCatalogEntryValidation(entry, manifest: manifest, into: &result)
        }

        for mode in manifest.enabledCaptureModes {
            if mode.isAnimated { continue }
            let listed = manifest.templates.filter { $0.captureMode == mode }
            if listed.isEmpty {
                guard let fallback = manifest.defaultTemplate(for: mode) else {
                    result.warnings.append("No templates and no default for mode \(mode.rawValue).")
                    result.isRunnable = false
                    continue
                }
                if !manifest.templates.contains(where: { $0.id == fallback.id }) {
                    appendCatalogEntryValidation(fallback, manifest: manifest, into: &result)
                }
            }
        }

        for (modeKey, catalogId) in manifest.defaultTemplateByMode {
            guard let mode = EventTemplate.CaptureMode(rawValue: modeKey) else {
                result.warnings.append("defaultTemplateByMode has unknown capture mode key \"\(modeKey)\".")
                result.isRunnable = false
                continue
            }
            if mode.isAnimated { continue }
            guard let entry = manifest.templateCatalogEntry(id: catalogId) else {
                result.warnings.append("defaultTemplateByMode[\(modeKey)] references missing catalog id \"\(catalogId)\".")
                result.isRunnable = false
                continue
            }
            if entry.captureMode != mode {
                result.warnings.append(
                    "defaultTemplateByMode[\(modeKey)] points to \"\(catalogId)\" with captureMode \(entry.captureMode.rawValue)."
                )
                if manifest.enabledCaptureModes.contains(mode) {
                    result.isRunnable = false
                }
            }
        }

        for pose in manifest.poses {
            if BoothContentPaths.poseImageURL(fileName: pose.imageFileName, eventId: manifest.eventId) == nil {
                result.warnings.append("Missing pose image \(pose.imageFileName) for pose \(pose.id).")
            }
        }

        if manifest.stickersEnabled {
            for sticker in manifest.stickers {
                if BoothContentPaths.stickerImageURL(fileName: sticker.imageFileName, eventId: manifest.eventId) == nil {
                    result.warnings.append("Missing sticker image \(sticker.imageFileName) for sticker \(sticker.id).")
                }
            }
        }

        return result
    }

    private func appendCatalogEntryValidation(
        _ entry: TemplateCatalogEntry,
        manifest: EventManifest,
        into result: inout EventManifestValidation
    ) {
        guard let layoutURL = BoothContentPaths.layoutFileURL(
            fileName: entry.layoutFileName,
            eventId: manifest.eventId
        ) else {
            result.warnings.append("Missing layout file \(entry.layoutFileName) for template \(entry.id).")
            result.isRunnable = false
            let namingOnly = TemplateNaming.validate(entry: entry, layout: nil)
            for item in namingOnly where item.severity == .error {
                result.warnings.append(item.message)
            }
            return
        }

        let layout: EventTemplate?
        do {
            layout = try templateLoader.loadTemplate(from: layoutURL)
        } catch {
            result.warnings.append("Could not read layout \(entry.layoutFileName): \(error.localizedDescription)")
            result.isRunnable = false
            layout = nil
        }

        for item in TemplateNaming.validate(entry: entry, layout: layout) {
            result.warnings.append(item.message)
            if item.severity == .error {
                result.isRunnable = false
            }
        }
    }

    /// Choices for the current setup step (requirements §2.A; template step shows when count ≥ 1).
    func choices(
        for step: SessionSetupStep,
        manifest: EventManifest,
        context: SessionSetupContext
    ) -> [SessionSetupChoice] {
        switch step {
        case .captureMode:
            return manifest.enabledCaptureModes.map { .captureMode($0) }
        case .template:
            guard let mode = context.selectedCaptureMode else { return [] }
            let listed = manifest.templates.filter { entry in
                entry.captureMode == mode && layoutExists(entry, eventId: manifest.eventId)
            }
            return listed.map { .template($0) }
        case .pose:
            let available = manifest.poses.filter { poseExists($0, eventId: manifest.eventId) }
            return available.map { .pose($0) }
        }
    }

    func resolveTemplateEntry(
        manifest: EventManifest,
        context: SessionSetupContext
    ) -> TemplateCatalogEntry? {
        guard let mode = context.selectedCaptureMode else { return nil }
        if let id = context.selectedTemplateCatalogId {
            return manifest.templateCatalogEntry(id: id)
        }
        let listed = manifest.templates.filter { $0.captureMode == mode && layoutExists($0, eventId: manifest.eventId) }
        if listed.count == 1 { return listed[0] }
        if listed.isEmpty { return manifest.defaultTemplate(for: mode) }
        return nil
    }

    private func layoutExists(_ entry: TemplateCatalogEntry, eventId: String) -> Bool {
        BoothContentPaths.layoutFileURL(fileName: entry.layoutFileName, eventId: eventId) != nil
    }

    func availablePoses(manifest: EventManifest) -> [PoseDescriptor] {
        manifest.poses.filter { poseExists($0, eventId: manifest.eventId) }
    }

    func availableStickers(manifest: EventManifest) -> [StickerDescriptor] {
        guard manifest.stickersEnabled else { return [] }
        return manifest.stickers.filter { stickerExists($0, eventId: manifest.eventId) }
    }

    private func poseExists(_ pose: PoseDescriptor, eventId: String) -> Bool {
        BoothContentPaths.poseImageURL(fileName: pose.imageFileName, eventId: eventId) != nil
    }

    private func stickerExists(_ sticker: StickerDescriptor, eventId: String) -> Bool {
        BoothContentPaths.stickerImageURL(fileName: sticker.imageFileName, eventId: eventId) != nil
    }
}