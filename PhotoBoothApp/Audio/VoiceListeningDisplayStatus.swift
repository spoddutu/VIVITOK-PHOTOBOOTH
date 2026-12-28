import Foundation

/// UI-facing mic state for the listening pill.
enum VoiceListeningDisplayStatus: Equatable, Sendable {
    case off
    case listening
    case paused
}