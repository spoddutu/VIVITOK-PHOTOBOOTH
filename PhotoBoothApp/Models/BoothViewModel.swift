import Foundation
import Observation
import UIKit

/// Booth state machine and session orchestration (MVVM).
@Observable
@MainActor
final class BoothViewModel {
    private(set) var state: BoothState = .idle
    private(set) var eventConfig: EventConfig
    private(set) var template: EventTemplate?
    private(set) var captureSession: CaptureSession?
    private(set) var currentSlotIndex: Int = 0
    private(set) var compositePreview: UIImage?
    private(set) var retakeSlotId: String?
    private(set) var lastErrorMessage: String?

    let camera = CameraManager()
    private let templateLoader = TemplateLoader()
    private let compositor = TemplateCompositor()

    private var countdownTask: Task<Void, Never>?
    private static let countdownSeconds = 3

    init(eventConfig: EventConfig = .sample) {
        self.eventConfig = eventConfig
        loadTemplate()
    }

    func loadTemplate() {
        do {
            template = try templateLoader.loadTemplate(named: eventConfig.templateBundleName)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func clearError() {
        lastErrorMessage = nil
    }

    // MARK: - Intents

    func tapStart() async {
        guard state == .idle, let template else { return }
        lastErrorMessage = nil
        retakeSlotId = nil
        compositePreview = nil
        captureSession = CaptureSession(eventId: eventConfig.eventId)
        currentSlotIndex = 0
        await camera.startSession()
        state = .framing
    }

    func tapSnap() {
        guard state == .framing, captureSession != nil else { return }
        beginCaptureSequence()
    }

    func cancelToIdle() async {
        cancelCountdown()
        await camera.stopSession()
        resetSession()
        state = .idle
    }

    func retake(slotId: String) {
        guard state == .reviewEdit, let template,
              template.slots.contains(where: { $0.id == slotId }) else { return }
        retakeSlotId = slotId
        if let index = template.orderedSlotIds.firstIndex(of: slotId) {
            currentSlotIndex = index
        }
        compositePreview = nil
        state = .framing
    }

    func looksGood() {
        guard state == .reviewEdit else { return }
        retakeSlotId = nil
        state = .printShare
    }

    func donePrintShare() {
        guard state == .printShare else { return }
        state = .feedback
    }

    func finishFeedback() async {
        guard state == .feedback else { return }
        await camera.stopSession()
        resetSession()
        state = .idle
    }

    // MARK: - Capture flow

    private func beginCaptureSequence() {
        cancelCountdown()
        state = .capturing(.countdown(remaining: Self.countdownSeconds))
        countdownTask = Task { [weak self] in
            guard let self else { return }
            for remaining in stride(from: Self.countdownSeconds, through: 1, by: -1) {
                guard !Task.isCancelled else { return }
                self.state = .capturing(.countdown(remaining: remaining))
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled else { return }
            await self.fireShutter()
        }
    }

    private func fireShutter() async {
        state = .capturing(.shutter)
        state = .capturing(.processing)
        do {
            try await camera.lockExposureFocusWhiteBalance()
            let image = try await camera.capturePhoto()
            await handleCapturedImage(image)
        } catch {
            lastErrorMessage = error.localizedDescription
            state = .framing
        }
    }

    private func handleCapturedImage(_ image: UIImage) async {
        guard var session = captureSession, let template else {
            state = .framing
            return
        }

        let slotId = retakeSlotId ?? template.orderedSlotIds[currentSlotIndex]
        session.setImage(image, forSlot: slotId)
        captureSession = session
        let wasRetake = retakeSlotId != nil
        retakeSlotId = nil

        if session.allSlotsFilled(in: template) {
            await rebuildComposite()
            state = .reviewEdit
        } else if wasRetake {
            state = .framing
        } else if let next = template.orderedSlotIds.firstIndex(where: { session.slotImages[$0] == nil }) {
            currentSlotIndex = next
            state = .framing
        } else {
            await rebuildComposite()
            state = .reviewEdit
        }
    }

    private func rebuildComposite() async {
        guard let session = captureSession, let template else { return }
        do {
            let image = try await compositor.composite(template: template, slotImages: session.slotImages)
            compositePreview = image
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    private func cancelCountdown() {
        countdownTask?.cancel()
        countdownTask = nil
    }

    private func resetSession() {
        cancelCountdown()
        captureSession = nil
        compositePreview = nil
        currentSlotIndex = 0
        retakeSlotId = nil
    }

    var currentSlotLabel: String {
        guard let template else { return "" }
        if let retakeSlotId { return retakeSlotId }
        guard currentSlotIndex < template.orderedSlotIds.count else { return "" }
        return template.orderedSlotIds[currentSlotIndex]
    }

    var progressText: String {
        guard let template, let session = captureSession else { return "" }
        let filled = session.filledSlotCount(in: template)
        return "Photo \(min(filled + (state == .framing ? 1 : 0), template.slots.count)) of \(template.slots.count)"
    }
}

/// Type alias for architecture doc naming.
typealias BoothStateMachine = BoothViewModel