import UIKit

/// Kiosk defaults. Operators should enable Guided Access or Single App Mode separately.
enum KioskSettings {
    /// Review/edit screen timeout (requirements: 30–45 s). Operators can change for events.
    static var reviewEditTimeoutSeconds: Int = 40
    static let reviewEditWarningThresholdSeconds = 10

    static func applyAtLaunch() {
        UIApplication.shared.isIdleTimerDisabled = true
    }
}