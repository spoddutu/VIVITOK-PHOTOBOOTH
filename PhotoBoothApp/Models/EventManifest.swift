import Foundation

/// Per-event manifest: capture modes, template catalog, poses, and defaults (requirements §2.D).
struct EventManifest: Codable, Sendable, Identifiable, Equatable {
    var id: String { eventId }

    let eventId: String
    let displayName: String
    /// Multiline rental / operator contact shown on the attract (Tap to Start) screen.
    let rentalContactInfo: String?
    let galleryBaseURL: String
    let googleReviewURL: String?
    let enabledCaptureModes: [EventTemplate.CaptureMode]
    let templates: [TemplateCatalogEntry]
    let defaultTemplateByMode: [String: String]
    let poses: [PoseDescriptor]
    /// When false, sticker tray is hidden even if assets are listed.
    let stickersEnabled: Bool
    let stickers: [StickerDescriptor]
    /// Optional cap on stickers per finished layout; falls back to `EventManifest.defaultMaxStickersPerRound`.
    let maxStickersPerRound: Int?
    /// Guest-facing silent AirPrint; when false, share screen is QR/download only.
    let printEnabled: Bool
    /// Overrides kiosk default max physical sheets per guest session when set.
    let maxPrintsPerSession: Int?

    enum CodingKeys: String, CodingKey {
        case eventId, displayName, rentalContactInfo, galleryBaseURL, googleReviewURL
        case enabledCaptureModes, templates, defaultTemplateByMode, poses
        case stickersEnabled, stickers, maxStickersPerRound
        case printEnabled, maxPrintsPerSession
    }

    init(
        eventId: String,
        displayName: String,
        galleryBaseURL: String,
        rentalContactInfo: String? = nil,
        googleReviewURL: String? = nil,
        enabledCaptureModes: [EventTemplate.CaptureMode],
        templates: [TemplateCatalogEntry],
        defaultTemplateByMode: [String: String],
        poses: [PoseDescriptor] = [],
        stickersEnabled: Bool = true,
        stickers: [StickerDescriptor] = [],
        maxStickersPerRound: Int? = nil,
        printEnabled: Bool = true,
        maxPrintsPerSession: Int? = nil
    ) {
        self.eventId = eventId
        self.displayName = displayName
        self.rentalContactInfo = rentalContactInfo
        self.galleryBaseURL = galleryBaseURL
        self.googleReviewURL = googleReviewURL
        self.enabledCaptureModes = enabledCaptureModes
        self.templates = templates
        self.defaultTemplateByMode = defaultTemplateByMode
        self.poses = poses
        self.stickersEnabled = stickersEnabled
        self.stickers = stickers
        self.maxStickersPerRound = maxStickersPerRound
        self.printEnabled = printEnabled
        self.maxPrintsPerSession = maxPrintsPerSession
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        eventId = try container.decode(String.self, forKey: .eventId)
        displayName = try container.decode(String.self, forKey: .displayName)
        rentalContactInfo = try container.decodeIfPresent(String.self, forKey: .rentalContactInfo)
        galleryBaseURL = try container.decode(String.self, forKey: .galleryBaseURL)
        googleReviewURL = try container.decodeIfPresent(String.self, forKey: .googleReviewURL)
        enabledCaptureModes = try container.decode([EventTemplate.CaptureMode].self, forKey: .enabledCaptureModes)
        templates = try container.decode([TemplateCatalogEntry].self, forKey: .templates)
        defaultTemplateByMode = try container.decode([String: String].self, forKey: .defaultTemplateByMode)
        poses = try container.decodeIfPresent([PoseDescriptor].self, forKey: .poses) ?? []
        stickers = try container.decodeIfPresent([StickerDescriptor].self, forKey: .stickers) ?? []
        stickersEnabled = try container.decodeIfPresent(Bool.self, forKey: .stickersEnabled) ?? true
        maxStickersPerRound = try container.decodeIfPresent(Int.self, forKey: .maxStickersPerRound)
        printEnabled = try container.decodeIfPresent(Bool.self, forKey: .printEnabled) ?? true
        maxPrintsPerSession = try container.decodeIfPresent(Int.self, forKey: .maxPrintsPerSession)
    }

    func templateCatalogEntry(id: String) -> TemplateCatalogEntry? {
        templates.first { $0.id == id }
    }

    func defaultTemplate(for mode: EventTemplate.CaptureMode) -> TemplateCatalogEntry? {
        guard let catalogId = defaultTemplateByMode[mode.rawValue] else { return nil }
        return templateCatalogEntry(id: catalogId)
    }

    static let bundledSampleId = "sample-event"
    static let defaultMaxStickersPerRound = 15

    func stickerCatalogEntry(id: String) -> StickerDescriptor? {
        stickers.first { $0.id == id }
    }
}

struct TemplateCatalogEntry: Codable, Sendable, Identifiable, Equatable {
    let id: String
    let layoutFileName: String
    let captureMode: EventTemplate.CaptureMode
    let displayName: String
    let voiceAliases: [String]

    init(
        id: String,
        layoutFileName: String,
        captureMode: EventTemplate.CaptureMode,
        displayName: String,
        voiceAliases: [String] = []
    ) {
        self.id = id
        self.layoutFileName = layoutFileName
        self.captureMode = captureMode
        self.displayName = displayName
        self.voiceAliases = voiceAliases
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        layoutFileName = try container.decode(String.self, forKey: .layoutFileName)
        captureMode = try container.decode(EventTemplate.CaptureMode.self, forKey: .captureMode)
        displayName = try container.decode(String.self, forKey: .displayName)
        voiceAliases = try container.decodeIfPresent([String].self, forKey: .voiceAliases) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case id, layoutFileName, captureMode, displayName, voiceAliases
    }
}

struct PoseDescriptor: Codable, Sendable, Identifiable, Equatable {
    let id: String
    let imageFileName: String
    let displayTitle: String
    let ttsHint: String?
    let voiceAliases: [String]

    init(
        id: String,
        imageFileName: String,
        displayTitle: String,
        ttsHint: String? = nil,
        voiceAliases: [String] = []
    ) {
        self.id = id
        self.imageFileName = imageFileName
        self.displayTitle = displayTitle
        self.ttsHint = ttsHint
        self.voiceAliases = voiceAliases
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        imageFileName = try container.decode(String.self, forKey: .imageFileName)
        displayTitle = try container.decode(String.self, forKey: .displayTitle)
        ttsHint = try container.decodeIfPresent(String.self, forKey: .ttsHint)
        voiceAliases = try container.decodeIfPresent([String].self, forKey: .voiceAliases) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case id, imageFileName, displayTitle, ttsHint, voiceAliases
    }
}

/// Guest selections resolved during `sessionSetup`.
struct SessionSetupContext: Equatable, Sendable {
    var selectedCaptureMode: EventTemplate.CaptureMode?
    var selectedTemplateCatalogId: String?
}

/// Unified choice row for session setup UI and voice.
enum SessionSetupChoice: Equatable, Sendable, Identifiable {
    case captureMode(EventTemplate.CaptureMode)
    case template(TemplateCatalogEntry)
    case pose(PoseDescriptor)

    var id: String {
        switch self {
        case .captureMode(let mode): return "mode-\(mode.rawValue)"
        case .template(let entry): return "template-\(entry.id)"
        case .pose(let pose): return "pose-\(pose.id)"
        }
    }

    var displayTitle: String {
        switch self {
        case .captureMode(let mode): return mode.guestDisplayName
        case .template(let entry): return entry.displayName
        case .pose(let pose): return pose.displayTitle
        }
    }
}

extension EventTemplate.CaptureMode {
    var guestDisplayName: String {
        switch self {
        case .single4x6: return "Single 4×6 Postcard"
        case .strip2x6: return "2×6 Photo Strip"
        case .grid4x6: return "4×6 Multi-Photo Grid"
        case .boomerang: return "Boomerang"
        case .gifLoop: return "GIF"
        }
    }

    var isAnimated: Bool {
        switch self {
        case .boomerang, .gifLoop: return true
        default: return false
        }
    }

    /// Modes that use slot templates and silent print.
    var usesLayoutTemplates: Bool { !isAnimated }
}