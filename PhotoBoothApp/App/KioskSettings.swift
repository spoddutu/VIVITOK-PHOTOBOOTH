import UIKit

/// Kiosk defaults. Operators should enable Guided Access or Single App Mode separately.
enum KioskSettings {
    static func applyAtLaunch() {
        UIApplication.shared.isIdleTimerDisabled = true
    }
}