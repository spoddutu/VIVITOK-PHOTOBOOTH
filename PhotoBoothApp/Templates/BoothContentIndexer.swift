import Foundation

struct BoothContentReindexResult: Sendable {
    let manifest: EventManifest
    let summaryLines: [String]
}

/// Rebuilds catalog sections from on-disk assets under `events/{eventId}/`.
struct BoothContentIndexer: Sendable {
    private let templateLoader = TemplateLoader()
    private let manifestLoader = EventManifestLoader()

    func reindex(eventId: String, preserving base: EventManifest?) throws -> BoothContentReindexResult {
        let existing = base ?? loadManifestIfPresent(eventId: eventId)
        var summary: [String] = []

        let templates = try buildTemplateCatalog(eventId: eventId, existing: existing)
        summary.append("Templates: \(templates.entries.count) from layout JSON")
        let poses = buildPoseCatalog(eventId: eventId, existing: existing)
        summary.append("Poses: \(poses.count) from PNG files")
        let stickers = buildStickerCatalog(eventId: eventId, existing: existing)
        summary.append("Stickers: \(stickers.count) from PNG files")

        let modesFromTemplates = Set(templates.entries.map(\.captureMode))
        let enabledModes: [EventTemplate.CaptureMode]
        if modesFromTemplates.isEmpty {
            enabledModes = existing?.enabledCaptureModes ?? [.single4x6]
        } else {
            enabledModes = EventTemplate.CaptureMode.allCases.filter { modesFromTemplates.contains($0) }
        }

        var defaults = existing?.defaultTemplateByMode ?? [:]
        for mode in enabledModes {
            let modeKey = mode.rawValue
            if let current = defaults[modeKey],
               templates.entries.contains(where: { $0.id == current && $0.captureMode == mode }) {
                continue
            }
            if let first = templates.entries.first(where: { $0.captureMode == mode }) {
                defaults[modeKey] = first.id
            }
        }

        let displayName = existing?.displayName ?? eventId
        let gallery = existing?.galleryBaseURL ?? "https://yourdomain.com/s/"

        let manifest = EventManifest(
            eventId: eventId,
            displayName: displayName,
            galleryBaseURL: gallery,
            rentalContactInfo: existing?.rentalContactInfo,
            googleReviewURL: existing?.googleReviewURL,
            enabledCaptureModes: enabledModes,
            templates: templates.entries,
            defaultTemplateByMode: defaults,
            poses: poses,
            stickersEnabled: existing?.stickersEnabled ?? true,
            stickers: stickers,
            maxStickersPerRound: existing?.maxStickersPerRound,
            printEnabled: existing?.printEnabled ?? true,
            maxPrintsPerSession: existing?.maxPrintsPerSession
        )

        return BoothContentReindexResult(manifest: manifest, summaryLines: summary)
    }

    private func loadManifestIfPresent(eventId: String) -> EventManifest? {
        try? manifestLoader.load(eventId: eventId)
    }

    private struct TemplateBuild {
        let entries: [TemplateCatalogEntry]
    }

    private func buildTemplateCatalog(eventId: String, existing: EventManifest?) throws -> TemplateBuild {
        let fm = FileManager.default
        let dir = BoothContentPaths.eventTemplatesURL(eventId: eventId)
        guard let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return TemplateBuild(entries: existing?.templates ?? [])
        }

        var entries: [TemplateCatalogEntry] = []
        for url in items.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
            where url.pathExtension.lowercased() == "json" {
            let fileName = url.lastPathComponent
            guard let mode = TemplateNaming.captureMode(fromLayoutFileName: fileName) else { continue }
            let layout = try? templateLoader.loadTemplate(from: url)

            let prior = existing?.templates.first { $0.layoutFileName == fileName }
            let templateId = layout?.templateId ?? (fileName as NSString).deletingPathExtension
            let id = prior?.id ?? templateId
            let displayName = layout?.displayName ?? prior?.displayName ?? templateId
            let voiceAliases = prior?.voiceAliases ?? []

            entries.append(
                TemplateCatalogEntry(
                    id: id,
                    layoutFileName: fileName,
                    captureMode: mode,
                    displayName: displayName,
                    voiceAliases: voiceAliases
                )
            )
        }

        if entries.isEmpty {
            return TemplateBuild(entries: existing?.templates ?? [])
        }
        return TemplateBuild(entries: entries)
    }

    private func buildPoseCatalog(eventId: String, existing: EventManifest?) -> [PoseDescriptor] {
        catalogImages(
            in: BoothContentPaths.eventPosesURL(eventId: eventId),
            existing: existing?.poses ?? [],
            fileKey: \PoseDescriptor.imageFileName
        ) { fileName, prior in
            PoseDescriptor(
                id: prior?.id ?? "pose-\(EventSetupSlug.sanitizeFileComponent((fileName as NSString).deletingPathExtension))",
                imageFileName: fileName,
                displayTitle: prior?.displayTitle ?? humanized(baseName: fileName),
                ttsHint: prior?.ttsHint,
                voiceAliases: prior?.voiceAliases ?? []
            )
        }
    }

    private func buildStickerCatalog(eventId: String, existing: EventManifest?) -> [StickerDescriptor] {
        catalogImages(
            in: BoothContentPaths.eventStickersURL(eventId: eventId),
            existing: existing?.stickers ?? [],
            fileKey: \StickerDescriptor.imageFileName
        ) { fileName, prior in
            StickerDescriptor(
                id: prior?.id ?? "sticker-\(EventSetupSlug.sanitizeFileComponent((fileName as NSString).deletingPathExtension))",
                imageFileName: fileName,
                displayTitle: prior?.displayTitle ?? humanized(baseName: fileName),
                defaultScale: prior?.defaultScale ?? 1.0,
                voiceAliases: prior?.voiceAliases ?? []
            )
        }
    }

    private func catalogImages<T>(
        in directory: URL,
        existing: [T],
        fileKey: KeyPath<T, String>,
        make: (_ fileName: String, _ prior: T?) -> T
    ) -> [T] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else {
            return existing
        }
        return items
            .filter { ["png", "jpg", "jpeg"].contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { url in
                let fileName = url.lastPathComponent
                let prior = existing.first { $0[keyPath: fileKey] == fileName }
                return make(fileName, prior)
            }
    }

    private func humanized(baseName: String) -> String {
        let base = (baseName as NSString).deletingPathExtension
        return base
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .capitalized
    }
}