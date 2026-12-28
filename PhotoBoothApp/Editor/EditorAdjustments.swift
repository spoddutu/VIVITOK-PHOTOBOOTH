import Foundation

/// Non-destructive manual adjustment parameters (−1…1 unless noted).
struct EditorAdjustments: Equatable, Sendable {
    var brightness: Double = 0
    var exposure: Double = 0
    var contrast: Double = 0
    var warmth: Double = 0
    var vignette: Double = 0

    static let neutral = EditorAdjustments()
}

/// Pan/zoom re-frame before adjustments (aspect ratio locked to template slot).
struct EditorCropSettings: Equatable, Sendable {
    /// 1 = minimum cover zoom; larger values zoom in (max 4).
    var zoom: Double = 1
    /// Normalized pan within allowable range (−1…1).
    var offsetX: Double = 0
    var offsetY: Double = 0

    static let identity = EditorCropSettings()
}

struct EditorSnapshot: Equatable, Sendable {
    var adjustments: EditorAdjustments
    var styleId: String?
    var autoEnhanceEnabled: Bool = false
    var crop: EditorCropSettings = .identity

    static let initial = EditorSnapshot(adjustments: .neutral, styleId: "ci-none", autoEnhanceEnabled: false)
}