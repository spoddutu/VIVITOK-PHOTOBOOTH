import Foundation

enum UploadItemState: String, Codable, Sendable {
    case pending
    case uploading
    case done
    case failed
}

struct SessionUploadManifest: Codable, Sendable {
    let sessionId: UUID
    let eventId: String
    let createdAt: Date
    var compositeAssetId: String
    var slotAssetIds: [String: String]
    var objectKeyPrefix: String
}

struct PendingUploadRow: Sendable, Identifiable {
    var id: Int64
    var sessionId: UUID
    var eventId: String
    var assetId: String
    var objectKey: String
    var localFilePath: String
    var state: UploadItemState
    var attempts: Int
    var lastError: String?
}

struct GalleryManifest: Codable, Sendable {
    let sessionId: String
    let eventId: String
    /// Latest round composite for legacy gallery clients.
    let compositeURL: String
    /// Legacy single-layout slot list; empty when `rounds` is populated.
    let slots: [Slot]
    let rounds: [Round]?
    let updatedAt: String

    struct Slot: Codable, Sendable {
        let slotId: String
        let url: String
    }

    struct Round: Codable, Sendable {
        let roundId: String
        let label: String
        /// Layout composite or animated poster JPEG.
        let compositeURL: String
        let slots: [Slot]
        let animationURL: String?
        let animationKind: String?

        init(
            roundId: String,
            label: String,
            compositeURL: String,
            slots: [Slot],
            animationURL: String? = nil,
            animationKind: String? = nil
        ) {
            self.roundId = roundId
            self.label = label
            self.compositeURL = compositeURL
            self.slots = slots
            self.animationURL = animationURL
            self.animationKind = animationKind
        }
    }
}

enum SessionSharePaths {
    static func objectKeyPrefix(eventId: String, sessionId: UUID) -> String {
        "events/\(eventId)/sessions/\(sessionId.uuidString)"
    }

    static func objectKey(
        eventId: String,
        sessionId: UUID,
        assetId: String,
        fileExtension: String = "jpg"
    ) -> String {
        "\(objectKeyPrefix(eventId: eventId, sessionId: sessionId))/\(assetId).\(fileExtension)"
    }

    /// Flat index for web gallery `/s/:sessionId` when CDN maps this path publicly.
    static func galleryIndexKey(sessionId: UUID) -> String {
        "sessions/\(sessionId.uuidString)/manifest.json"
    }

    static func galleryURL(base: String, sessionId: UUID) -> String {
        let trimmed = base.hasSuffix("/") ? String(base.dropLast()) : base
        if trimmed.hasSuffix("/s") {
            return "\(trimmed)/\(sessionId.uuidString)"
        }
        return "\(trimmed)/\(sessionId.uuidString)"
    }
}