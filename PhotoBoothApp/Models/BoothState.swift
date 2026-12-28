import Foundation

/// Canonical booth flow states. Countdown and shutter live under `capturing`, not as a top-level state.
enum BoothState: Equatable, Sendable {
    case idle
    case framing
    case capturing(CaptureSubphase)
    case reviewEdit
    case printShare
    case feedback
}

/// UI phases while `BoothState` is `capturing`.
enum CaptureSubphase: Equatable, Sendable {
    case countdown(remaining: Int)
    case shutter
    case processing
}

extension BoothState {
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
}