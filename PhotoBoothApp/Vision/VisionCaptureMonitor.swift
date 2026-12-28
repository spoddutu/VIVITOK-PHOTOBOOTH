import AVFoundation
import CoreGraphics
import Foundation
import Vision

/// Face stillness + optional hand pose for hands-free capture. Runs off the main actor.
final class VisionCaptureMonitor: @unchecked Sendable {
    enum Mode: Sendable {
        case off
        case framing
        case paused
    }

    struct Configuration: Sendable {
        var minFaceHeightFraction: CGFloat = 0.11
        var stillnessDisplacementFraction: CGFloat = 0.025
        var stillnessDurationRange: ClosedRange<TimeInterval> = 0.8 ... 1.2
        var targetFPS: Double = 5
        var handPoseTriggerEnabled: Bool = false
    }

    private let queue = DispatchQueue(label: "com.vivitok.vision.capture", qos: .userInitiated)
    private let lock = NSLock()
    private var config: Configuration
    private var mode: Mode = .off
    private var lastProcessTime: CFAbsoluteTime = 0
    private var stillnessAnchor: CGPoint?
    private var stillnessStartTime: CFAbsoluteTime?
    private var readyNotifiedForFramingSpell = false

    private let faceRequest = VNDetectFaceRectanglesRequest()
    private let handRequest = VNDetectHumanHandPoseRequest()

    var onReadyForCapture: (@Sendable () -> Void)?

    init(configuration: Configuration = Configuration()) {
        config = configuration
    }

    func updateConfiguration(_ configuration: Configuration) {
        lock.lock()
        config = configuration
        lock.unlock()
    }

    func setMode(_ newMode: Mode) {
        lock.lock()
        if mode != newMode {
            resetStillnessLocked()
            if newMode == .framing {
                readyNotifiedForFramingSpell = false
            }
        }
        mode = newMode
        lock.unlock()
    }

    func resetFramingSpell() {
        lock.lock()
        readyNotifiedForFramingSpell = false
        resetStillnessLocked()
        lock.unlock()
    }

    func enqueue(sampleBuffer: CMSampleBuffer) {
        queue.async { [weak self] in
            self?.process(sampleBuffer: sampleBuffer)
        }
    }

    private func process(sampleBuffer: CMSampleBuffer) {
        lock.lock()
        let currentMode = mode
        let cfg = config
        lock.unlock()

        guard currentMode == .framing else { return }

        let now = CFAbsoluteTimeGetCurrent()
        let interval = 1.0 / max(cfg.targetFPS, 1)
        lock.lock()
        if now - lastProcessTime < interval {
            lock.unlock()
            return
        }
        lastProcessTime = now
        let alreadyReady = readyNotifiedForFramingSpell
        lock.unlock()
        guard !alreadyReady else { return }

        guard let format = CMSampleBufferGetFormatDescription(sampleBuffer),
              let dimensions = formatDimensions(format) else {
            return
        }

        let bufferSize = CGSize(width: dimensions.width, height: dimensions.height)
        let safeRect = SafeFrameGeometry.safeRectNormalized(containerSize: bufferSize)

        if cfg.handPoseTriggerEnabled,
           checkHandPoseTrigger(sampleBuffer: sampleBuffer, safeRect: safeRect) {
            notifyReady()
            return
        }

        evaluateFaceStillness(sampleBuffer: sampleBuffer, safeRect: safeRect, config: cfg)
    }

    private func evaluateFaceStillness(
        sampleBuffer: CMSampleBuffer,
        safeRect: CGRect,
        config: Configuration
    ) {
        let handler = VNImageRequestHandler(
            cmSampleBuffer: sampleBuffer,
            orientation: .leftMirrored,
            options: [:]
        )
        do {
            try handler.perform([faceRequest])
        } catch {
            return
        }

        guard let faces = faceRequest.results, !faces.isEmpty else {
            lock.lock()
            resetStillnessLocked()
            lock.unlock()
            return
        }

        let qualifying = faces.compactMap { face -> (center: CGPoint, height: CGFloat)? in
            let mirrored = mirroredTopLeftRect(face.boundingBox)
            guard mirrored.height >= config.minFaceHeightFraction else { return nil }
            let center = CGPoint(x: mirrored.midX, y: mirrored.midY)
            guard safeRect.contains(center) else { return nil }
            return (center, mirrored.height)
        }

        guard let primary = qualifying.max(by: { $0.height < $1.height }) else {
            lock.lock()
            resetStillnessLocked()
            lock.unlock()
            return
        }

        let now = CFAbsoluteTimeGetCurrent()
        lock.lock()
        defer { lock.unlock() }

        if let anchor = stillnessAnchor, let start = stillnessStartTime {
            let dx = abs(primary.center.x - anchor.x)
            let dy = abs(primary.center.y - anchor.y)
            let displacement = hypot(dx, dy)
            if displacement > config.stillnessDisplacementFraction {
                stillnessAnchor = primary.center
                stillnessStartTime = now
                return
            }
            let elapsed = now - start
            let required = (config.stillnessDurationRange.lowerBound + config.stillnessDurationRange.upperBound) / 2
            if elapsed >= required {
                notifyReadyLocked()
            }
        } else {
            stillnessAnchor = primary.center
            stillnessStartTime = now
        }
    }

    private func checkHandPoseTrigger(sampleBuffer: CMSampleBuffer, safeRect: CGRect) -> Bool {
        let handler = VNImageRequestHandler(
            cmSampleBuffer: sampleBuffer,
            orientation: .leftMirrored,
            options: [:]
        )
        do {
            try handler.perform([handRequest])
        } catch {
            return false
        }

        guard let hands = handRequest.results else { return false }
        for hand in hands {
            guard let wrist = try? hand.recognizedPoint(.wrist),
                  wrist.confidence > 0.5 else { continue }
            let location = mirroredTopLeftPoint(x: wrist.location.x, y: wrist.location.y)
            if safeRect.contains(location) {
                return true
            }
        }
        return false
    }

    private func notifyReady() {
        lock.lock()
        notifyReadyLocked()
        lock.unlock()
    }

    private func notifyReadyLocked() {
        guard !readyNotifiedForFramingSpell else { return }
        readyNotifiedForFramingSpell = true
        resetStillnessLocked()
        let callback = onReadyForCapture
        if let callback {
            DispatchQueue.main.async { callback() }
        }
    }

    private func resetStillnessLocked() {
        stillnessAnchor = nil
        stillnessStartTime = nil
    }

    /// Vision bounding boxes use bottom-left origin; convert to top-left preview space with horizontal mirror.
    private func mirroredTopLeftRect(_ visionRect: CGRect) -> CGRect {
        let x = 1 - visionRect.origin.x - visionRect.width
        let y = 1 - visionRect.origin.y - visionRect.height
        return CGRect(x: x, y: y, width: visionRect.width, height: visionRect.height)
    }

    private func mirroredTopLeftPoint(x: CGFloat, y: CGFloat) -> CGPoint {
        CGPoint(x: 1 - x, y: 1 - y)
    }

    private func formatDimensions(_ format: CMFormatDescription) -> (width: CGFloat, height: CGFloat)? {
        let mediaType = CMFormatDescriptionGetMediaType(format)
        guard mediaType == kCMMediaType_Video else { return nil }
        let dimensions = CMVideoFormatDescriptionGetDimensions(format)
        guard dimensions.width > 0, dimensions.height > 0 else { return nil }
        return (CGFloat(dimensions.width), CGFloat(dimensions.height))
    }
}