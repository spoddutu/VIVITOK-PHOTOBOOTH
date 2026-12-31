import Foundation
import UIKit

/// Finished capture payload for one round within a guest `sessionId`.
enum RoundMediaPayload: Sendable {
    case layout(
        templateCatalogId: String,
        composite: UIImage,
        slotImages: [String: UIImage],
        slotEditorSnapshots: [String: EditorSnapshot],
        stickerPlacements: [StickerPlacement]
    )
    case boomerang(mediaFileURL: URL, poster: UIImage)
    case gifLoop(mediaFileURL: URL, poster: UIImage)
}

/// One finished capture layout or animation within a guest `sessionId`.
struct SessionCaptureRound: Identifiable, Sendable {
    let id: UUID
    let captureMode: EventTemplate.CaptureMode
    let displayLabel: String
    let media: RoundMediaPayload

    init(
        id: UUID = UUID(),
        captureMode: EventTemplate.CaptureMode,
        displayLabel: String,
        media: RoundMediaPayload
    ) {
        self.id = id
        self.captureMode = captureMode
        self.displayLabel = displayLabel
        self.media = media
    }

    var isPrintable: Bool {
        if case .layout = media { return true }
        return false
    }

    var posterPreview: UIImage? {
        switch media {
        case .layout(_, let composite, _, _, _):
            return composite
        case .boomerang(_, let poster), .gifLoop(_, let poster):
            return poster
        }
    }

    var templateCatalogId: String? {
        if case .layout(let catalogId, _, _, _, _) = media { return catalogId }
        return nil
    }

    /// Layout composite when this round is a still template; nil for animated modes.
    var layoutComposite: UIImage? {
        if case .layout(_, let composite, _, _, _) = media { return composite }
        return nil
    }

    var slotImages: [String: UIImage] {
        if case .layout(_, _, let slots, _, _) = media { return slots }
        return [:]
    }

    var slotEditorSnapshots: [String: EditorSnapshot] {
        if case .layout(_, _, _, let snapshots, _) = media { return snapshots }
        return [:]
    }

    var stickerPlacements: [StickerPlacement] {
        if case .layout(_, _, _, _, let stickers) = media { return stickers }
        return []
    }

    var animatedMediaFileURL: URL? {
        switch media {
        case .boomerang(let url, _), .gifLoop(let url, _):
            return url
        case .layout:
            return nil
        }
    }

    var galleryAnimationKind: String? {
        switch media {
        case .boomerang: return "mp4"
        case .gifLoop: return "gif"
        case .layout: return nil
        }
    }
}