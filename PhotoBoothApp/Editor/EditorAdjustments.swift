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

struct EditorSnapshot: Equatable, Sendable {
    var adjustments: EditorAdjustments
    var styleId: String?
    var autoEnhanceEnabled: Bool = false

    static let initial = EditorSnapshot(adjustments: .neutral, styleId: "ci-none", autoEnhanceEnabled: false)
}