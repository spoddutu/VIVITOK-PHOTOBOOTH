import Foundation

enum TemplateLayoutSource: Equatable, Sendable {
    case preset(LayoutPreset)
    case linkedLayoutFileName(String)
}

struct TemplateSetupDraft: Identifiable, Equatable, Sendable {
    var id: String
    var captureMode: EventTemplate.CaptureMode
    var displayName: String
    var voiceAliases: [String]
    var layoutFileName: String
    var layoutSource: TemplateLayoutSource
    var overlayFileName: String?
    /// File copied on save when set (document picker / security-scoped).
    var pendingOverlaySourceURL: URL?

    var summarySubtitle: String {
        switch layoutSource {
        case .preset(let preset):
            return "preset: \(preset.displayName)"
        case .linkedLayoutFileName(let name):
            return "linked: \(name)"
        }
    }
}

struct PoseSetupDraft: Identifiable, Equatable, Sendable {
    var id: String
    var imageFileName: String
    var displayTitle: String
    var ttsHint: String
    var voiceAliases: [String]
    var pendingImportURL: URL?
}

struct StickerSetupDraft: Identifiable, Equatable, Sendable {
    var id: String
    var imageFileName: String
    var displayTitle: String
    var defaultScale: Double
    var voiceAliases: [String]
    var pendingImportURL: URL?
}

/// Mutable wizard state for create / edit event flows.
struct EventSetupDraft: Sendable {
    var isEditingExisting: Bool
    var eventId: String
    var displayName: String
    var rentalContactInfo: String
    var galleryBaseURL: String
    var googleReviewURL: String
    var printEnabled: Bool
    var maxPrintsPerSession: Int?
    var stickersEnabled: Bool
    var maxStickersPerRound: Int?
    var enabledCaptureModes: Set<EventTemplate.CaptureMode>
    var templates: [TemplateSetupDraft]
    var defaultTemplateByMode: [EventTemplate.CaptureMode: String]
    var poses: [PoseSetupDraft]
    var stickers: [StickerSetupDraft]
    var setActiveAfterSave: Bool

    static func emptyNew() -> EventSetupDraft {
        EventSetupDraft(
            isEditingExisting: false,
            eventId: "",
            displayName: "",
            rentalContactInfo: "",
            galleryBaseURL: "https://yourdomain.com/s/",
            googleReviewURL: "",
            printEnabled: true,
            maxPrintsPerSession: nil,
            stickersEnabled: true,
            maxStickersPerRound: EventManifest.defaultMaxStickersPerRound,
            enabledCaptureModes: [.single4x6],
            templates: [],
            defaultTemplateByMode: [:],
            poses: [],
            stickers: [],
            setActiveAfterSave: true
        )
    }

    static func from(manifest: EventManifest) -> EventSetupDraft {
        var defaults: [EventTemplate.CaptureMode: String] = [:]
        for (key, value) in manifest.defaultTemplateByMode {
            if let mode = EventTemplate.CaptureMode(rawValue: key) {
                defaults[mode] = value
            }
        }

        let loader = TemplateLoader()
        let templateDrafts = manifest.templates.map { entry -> TemplateSetupDraft in
            var overlayName: String?
            if let url = BoothContentPaths.layoutFileURL(fileName: entry.layoutFileName, eventId: manifest.eventId),
               let layout = try? loader.loadTemplate(from: url) {
                overlayName = layout.overlay.assetPath
            }
            return TemplateSetupDraft(
                id: entry.id,
                captureMode: entry.captureMode,
                displayName: entry.displayName,
                voiceAliases: entry.voiceAliases,
                layoutFileName: entry.layoutFileName,
                layoutSource: .linkedLayoutFileName(entry.layoutFileName),
                overlayFileName: overlayName,
                pendingOverlaySourceURL: nil
            )
        }

        return EventSetupDraft(
            isEditingExisting: true,
            eventId: manifest.eventId,
            displayName: manifest.displayName,
            rentalContactInfo: manifest.rentalContactInfo ?? "",
            galleryBaseURL: manifest.galleryBaseURL,
            googleReviewURL: manifest.googleReviewURL ?? "",
            printEnabled: manifest.printEnabled,
            maxPrintsPerSession: manifest.maxPrintsPerSession,
            stickersEnabled: manifest.stickersEnabled,
            maxStickersPerRound: manifest.maxStickersPerRound ?? EventManifest.defaultMaxStickersPerRound,
            enabledCaptureModes: Set(manifest.enabledCaptureModes),
            templates: templateDrafts,
            defaultTemplateByMode: defaults,
            poses: manifest.poses.map {
                PoseSetupDraft(
                    id: $0.id,
                    imageFileName: $0.imageFileName,
                    displayTitle: $0.displayTitle,
                    ttsHint: $0.ttsHint ?? "",
                    voiceAliases: $0.voiceAliases,
                    pendingImportURL: nil
                )
            },
            stickers: manifest.stickers.map {
                StickerSetupDraft(
                    id: $0.id,
                    imageFileName: $0.imageFileName,
                    displayTitle: $0.displayTitle,
                    defaultScale: $0.defaultScale ?? 1.0,
                    voiceAliases: $0.voiceAliases,
                    pendingImportURL: nil
                )
            },
            setActiveAfterSave: false
        )
    }

    func toManifest() -> EventManifest {
        var defaultMap: [String: String] = [:]
        for (mode, catalogId) in defaultTemplateByMode {
            defaultMap[mode.rawValue] = catalogId
        }

        let rentalLine = rentalContactInfo.trimmingCharacters(in: .whitespacesAndNewlines)

        return EventManifest(
            eventId: eventId,
            displayName: displayName,
            galleryBaseURL: galleryBaseURL,
            rentalContactInfo: rentalLine.isEmpty ? nil : rentalLine,
            googleReviewURL: googleReviewURL.isEmpty ? nil : googleReviewURL,
            enabledCaptureModes: EventTemplate.CaptureMode.allCases.filter { enabledCaptureModes.contains($0) },
            templates: templates.map {
                TemplateCatalogEntry(
                    id: $0.id,
                    layoutFileName: $0.layoutFileName,
                    captureMode: $0.captureMode,
                    displayName: $0.displayName,
                    voiceAliases: $0.voiceAliases
                )
            },
            defaultTemplateByMode: defaultMap,
            poses: poses.map {
                PoseDescriptor(
                    id: $0.id,
                    imageFileName: $0.imageFileName,
                    displayTitle: $0.displayTitle,
                    ttsHint: $0.ttsHint.isEmpty ? nil : $0.ttsHint,
                    voiceAliases: $0.voiceAliases
                )
            },
            stickersEnabled: stickersEnabled,
            stickers: stickers.map {
                StickerDescriptor(
                    id: $0.id,
                    imageFileName: $0.imageFileName,
                    displayTitle: $0.displayTitle,
                    defaultScale: $0.defaultScale,
                    voiceAliases: $0.voiceAliases
                )
            },
            maxStickersPerRound: maxStickersPerRound,
            printEnabled: printEnabled,
            maxPrintsPerSession: maxPrintsPerSession
        )
    }
}