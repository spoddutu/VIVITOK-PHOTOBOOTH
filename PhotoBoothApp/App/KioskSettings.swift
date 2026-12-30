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
    /// Shown on attract when the active event manifest has no `rentalContactInfo`.
    static let defaultRentalContactInfo = "VIVITOK Photobooth Rentals\nQuestions? Ask your event host."
    static var maxPrintCopies = 3
    /// Total physical sheets allowed per guest session (across all print actions).
    static var maxPrintsPerSession = 2
    static let printDebounceSeconds: TimeInterval = 2

    private static let maxPrintsPerSessionKey = "kiosk.maxPrintsPerSession"

    static func bindMaxPrintsPerSession(_ value: Int) {
        maxPrintsPerSession = max(0, value)
        UserDefaults.standard.set(maxPrintsPerSession, forKey: maxPrintsPerSessionKey)
    }

    static func loadPersistedPrintLimits() {
        if UserDefaults.standard.object(forKey: maxPrintsPerSessionKey) != nil {
            maxPrintsPerSession = UserDefaults.standard.integer(forKey: maxPrintsPerSessionKey)
        }
    }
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
        loadPersistedPrintLimits()
        UIApplication.shared.isIdleTimerDisabled = true
        AdminPinStore.ensureDefaultPinInstalled()
        BoothContentPaths.prepareLibraryAtLaunch()
        BoothContentSeeder.seedIfNeeded()
    }
}