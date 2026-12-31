import Foundation

/// Canonical booth flow states. Countdown and shutter live under `capturing`, not as a top-level state.
enum BoothState: Equatable, Sendable {
    case idle
    case sessionSetup(SessionSetupStep)
    case framing
    case capturing(CaptureSubphase)
    case reviewEdit
    case roundComplete
    case printShare
    case feedback
}

/// Internal steps while `BoothState` is `sessionSetup` (mode → template → pose).
enum SessionSetupStep: Equatable, Sendable, CaseIterable {
    case captureMode
    case template
    case pose
}

/// UI phases while `BoothState` is `capturing`.
enum CaptureSubphase: Equatable, Sendable {
    case countdown(remaining: Int)
    case shutter
    case recording(progress: Double)
    case processing
}

extension BoothState {
    /// Guest cannot Cancel or navigate Back from setup once live capture begins until the round is saved.
    var isCaptureRoundLocked: Bool {
        switch self {
        case .framing, .capturing, .reviewEdit:
            return true
        default:
            return false
        }
    }

    var isVisionActive: Bool {
        self == .framing
    }

    var showsLiveCamera: Bool {
        switch self {
        case .framing, .capturing:
            return true
        default:
            return false
        }
    }

    var sessionSetupStep: SessionSetupStep? {
        if case .sessionSetup(let step) = self { return step }
        return nil
    }
}