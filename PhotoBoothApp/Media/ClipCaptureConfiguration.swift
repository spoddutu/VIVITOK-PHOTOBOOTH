import CoreGraphics
import Foundation

/// Defaults for animated capture modes (requirements — Boomerang / GIF).
enum ClipCaptureConfiguration: Sendable {
    /// Record length after countdown.
    static let recordDurationSeconds: TimeInterval = 2.0

    /// Target width for exported boomerang MP4 (height scales).
    static let exportVideoMaxWidth: CGFloat = 720

    /// GIF frame rate after downsampling from clip.
    static let gifFramesPerSecond = 12

    /// Max GIF width in pixels.
    static let gifMaxWidthPx = 640

    /// Frames sampled from forward clip for boomerang / GIF encode (~2s × 15 fps).
    static let sampleFrameCount = 30
}