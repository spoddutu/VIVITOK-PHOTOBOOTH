import Foundation
import UIKit

/// One guest session from Tap Start through feedback. `sessionId` is created at Start, not per snap/retake.
struct CaptureSession: Sendable {
    let sessionId: UUID
    let eventId: String
    let startedAt: Date

    private(set) var captureMode: EventTemplate.CaptureMode?
    private(set) var templateId: String?
    private(set) var poseId: String?

    /// Slot id → in-memory capture (Phase 1); later persisted URLs.
    private(set) var slotImages: [String: UIImage]

    init(sessionId: UUID = UUID(), eventId: String, startedAt: Date = Date()) {
        self.sessionId = sessionId
        self.eventId = eventId
        self.startedAt = startedAt
        self.captureMode = nil
        self.templateId = nil
        self.poseId = nil
        self.slotImages = [:]
    }

    mutating func recordSetup(
        captureMode: EventTemplate.CaptureMode,
        templateId: String,
        poseId: String?
    ) {
        self.captureMode = captureMode
        self.templateId = templateId
        self.poseId = poseId
    }

    mutating func setImage(_ image: UIImage, forSlot slotId: String) {
        slotImages[slotId] = image
    }

    func image(forSlot slotId: String) -> UIImage? {
        slotImages[slotId]
    }

    func filledSlotCount(in template: EventTemplate) -> Int {
        template.orderedSlotIds.filter { slotImages[$0] != nil }.count
    }

    func allSlotsFilled(in template: EventTemplate) -> Bool {
        filledSlotCount(in: template) == template.slots.count
    }
}