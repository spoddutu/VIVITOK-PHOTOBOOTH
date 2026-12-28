import Foundation
import CoreGraphics

/// One guest-placed sticker on the full layout canvas (canvas pixel coordinates).
struct StickerPlacement: Identifiable, Equatable, Sendable, Codable {
    let instanceId: UUID
    /// References `StickerDescriptor.id` from the event manifest.
    var catalogId: String
    var centerX: CGFloat
    var centerY: CGFloat
    /// Multiplier on the sticker’s display size (pinch).
    var scale: CGFloat
    var rotationDegrees: CGFloat
    var zIndex: Int

    var id: UUID { instanceId }

    init(
        instanceId: UUID = UUID(),
        catalogId: String,
        centerX: CGFloat,
        centerY: CGFloat,
        scale: CGFloat = 1,
        rotationDegrees: CGFloat = 0,
        zIndex: Int = 0
    ) {
        self.instanceId = instanceId
        self.catalogId = catalogId
        self.centerX = centerX
        self.centerY = centerY
        self.scale = scale
        self.rotationDegrees = rotationDegrees
        self.zIndex = zIndex
    }
}

struct StickerDescriptor: Codable, Sendable, Identifiable, Equatable {
    let id: String
    let imageFileName: String
    let displayTitle: String
    /// Optional multiplier when first dropped (1 = native pixel size on canvas).
    let defaultScale: Double?
    let voiceAliases: [String]

    init(
        id: String,
        imageFileName: String,
        displayTitle: String,
        defaultScale: Double? = nil,
        voiceAliases: [String] = []
    ) {
        self.id = id
        self.imageFileName = imageFileName
        self.displayTitle = displayTitle
        self.defaultScale = defaultScale
        self.voiceAliases = voiceAliases
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        imageFileName = try container.decode(String.self, forKey: .imageFileName)
        displayTitle = try container.decode(String.self, forKey: .displayTitle)
        defaultScale = try container.decodeIfPresent(Double.self, forKey: .defaultScale)
        voiceAliases = try container.decodeIfPresent([String].self, forKey: .voiceAliases) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case id, imageFileName, displayTitle, defaultScale, voiceAliases
    }

    var resolvedDefaultScale: CGFloat {
        CGFloat(defaultScale ?? 1)
    }
}