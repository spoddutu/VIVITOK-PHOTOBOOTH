import UIKit

/// Kiosk defaults. Operators should enable Guided Access or Single App Mode separately.
enum KioskSettings {
    /// Review/edit screen timeout (requirements: 30–45 s). Operators can change for events.
    static var reviewEditTimeoutSeconds: Int = 40
    static let reviewEditWarningThresholdSeconds = 10
    static let feedbackAutoResetSeconds: Int = 12
    static let defaultAdminPIN = "1234"
    static var autoCaptureEnabled = true
    static var handPoseTriggerEnabled = false
    static var voiceCommandsEnabled = true
    static var maxPrintCopies = 3
    static let printDebounceSeconds: TimeInterval = 2
    /// Optional Kodak AirPrint URL (e.g. ipp://...) saved when operators bind a printer in admin.
    static var kodakPrinterURLString = ""

    private static let activeEventIdKey = "kiosk.activeEventId"

    static var activeEventId: String {
        get {
            UserDefaults.standard.string(forKey: activeEventIdKey) ?? EventManifest.bundledSampleId
        }
        set {
            UserDefaults.standard.set(newValue, forKey: activeEventIdKey)
        }
    }

    static func applyAtLaunch() {
        UIApplication.shared.isIdleTimerDisabled = true
        AdminPinStore.ensureDefaultPinInstalled()
        BoothContentSeeder.seedIfNeeded()
    }
}