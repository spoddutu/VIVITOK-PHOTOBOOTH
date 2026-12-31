import Foundation
import UIKit

/// One guest session from Tap Start through feedback. `sessionId` is created at Start, not per snap/retake.
struct CaptureSession: Sendable {
    let sessionId: UUID
    let eventId: String
    let startedAt: Date

    private(set) var captureMode: EventTemplate.CaptureMode?
    private(set) var templateCatalogId: String?
    /// Finished layouts in visit order; active in-progress capture uses `slotImages` only.
    private(set) var completedRounds: [SessionCaptureRound]
    private(set) var printsConsumedThisSession: Int

    /// Slot id → in-memory capture for the **active** round.
    private(set) var slotImages: [String: UIImage]

    init(sessionId: UUID = UUID(), eventId: String, startedAt: Date = Date()) {
        self.sessionId = sessionId
        self.eventId = eventId
        self.startedAt = startedAt
        self.captureMode = nil
        self.templateCatalogId = nil
        self.completedRounds = []
        self.printsConsumedThisSession = 0
        self.slotImages = [:]
    }

    mutating func recordSetup(
        captureMode: EventTemplate.CaptureMode,
        templateCatalogId: String? = nil
    ) {
        self.captureMode = captureMode
        self.templateCatalogId = templateCatalogId
    }

    mutating func setImage(_ image: UIImage, forSlot slotId: String) {
        slotImages[slotId] = image
    }

    mutating func appendCompletedRound(_ round: SessionCaptureRound) {
        completedRounds.append(round)
    }

    mutating func clearActiveCapture() {
        captureMode = nil
        templateCatalogId = nil
        slotImages = [:]
    }

    mutating func recordPrintsIssued(_ sheetCount: Int) {
        printsConsumedThisSession += max(sheetCount, 0)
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