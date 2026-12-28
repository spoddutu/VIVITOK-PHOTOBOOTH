import Foundation
import UIKit

/// One finished capture layout within a guest `sessionId` (mode + template + slots + composite).
struct SessionCaptureRound: Identifiable, Sendable {
    let id: UUID
    let templateCatalogId: String
    let captureMode: EventTemplate.CaptureMode
    let displayLabel: String
    let composite: UIImage
    let slotImages: [String: UIImage]
    let slotEditorSnapshots: [String: EditorSnapshot]
    let stickerPlacements: [StickerPlacement]

    init(
        id: UUID = UUID(),
        templateCatalogId: String,
        captureMode: EventTemplate.CaptureMode,
        displayLabel: String,
        composite: UIImage,
        slotImages: [String: UIImage],
        slotEditorSnapshots: [String: EditorSnapshot],
        stickerPlacements: [StickerPlacement] = []
    ) {
        self.id = id
        self.templateCatalogId = templateCatalogId
        self.captureMode = captureMode
        self.displayLabel = displayLabel
        self.composite = composite
        self.slotImages = slotImages
        self.slotEditorSnapshots = slotEditorSnapshots
        self.stickerPlacements = stickerPlacements
    }
}