import UIKit

/// Kiosk defaults. Operators should enable Guided Access or Single App Mode separately.
enum KioskSettings {
  /// Review/edit screen timeout. Operators can change in Admin (30–90 s).
  static var reviewEditTimeoutSeconds: Int = 40
  static let reviewEditWarningThresholdSeconds = 10
  static var reviewEditTimeoutEnabled = true
  /// Per-slot Adjust / Filters / Crop after capture. Stickers and retake stay available when off.
  static var postCaptureEditEnabled = true
  static var feedbackAutoResetSeconds: Int = 30
  /// 0 = no idle timeout (guest stays until they choose an action).
  static var roundCompleteIdleTimeoutSeconds: Int = 0
  static var printShareIdleTimeoutSeconds: Int = 0

  static let sessionTimeoutSecondsRange = 30 ... 90
  static let postRoundIdleTimeoutSecondsRange = 0 ... 90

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
  private static let reviewEditTimeoutEnabledKey = "kiosk.reviewEditTimeoutEnabled"
  private static let postCaptureEditEnabledKey = "kiosk.postCaptureEditEnabled"
  private static let reviewEditTimeoutSecondsKey = "kiosk.reviewEditTimeoutSeconds"
  private static let feedbackAutoResetSecondsKey = "kiosk.feedbackAutoResetSeconds"
  private static let roundCompleteIdleTimeoutSecondsKey = "kiosk.roundCompleteIdleTimeoutSeconds"
  private static let printShareIdleTimeoutSecondsKey = "kiosk.printShareIdleTimeoutSeconds"

  static func bindMaxPrintsPerSession(_ value: Int) {
    maxPrintsPerSession = max(0, value)
    UserDefaults.standard.set(maxPrintsPerSession, forKey: maxPrintsPerSessionKey)
  }

  static func bindReviewEditTimeoutEnabled(_ value: Bool) {
    reviewEditTimeoutEnabled = value
    UserDefaults.standard.set(value, forKey: reviewEditTimeoutEnabledKey)
  }

  static func bindPostCaptureEditEnabled(_ value: Bool) {
    postCaptureEditEnabled = value
    UserDefaults.standard.set(value, forKey: postCaptureEditEnabledKey)
  }

  static func bindReviewEditTimeoutSeconds(_ value: Int) {
    reviewEditTimeoutSeconds = min(sessionTimeoutSecondsRange.upperBound, max(sessionTimeoutSecondsRange.lowerBound, value))
    UserDefaults.standard.set(reviewEditTimeoutSeconds, forKey: reviewEditTimeoutSecondsKey)
  }

  static func bindFeedbackAutoResetSeconds(_ value: Int) {
    feedbackAutoResetSeconds = min(sessionTimeoutSecondsRange.upperBound, max(sessionTimeoutSecondsRange.lowerBound, value))
    UserDefaults.standard.set(feedbackAutoResetSeconds, forKey: feedbackAutoResetSecondsKey)
  }

  static func bindRoundCompleteIdleTimeoutSeconds(_ value: Int) {
    roundCompleteIdleTimeoutSeconds = min(
      postRoundIdleTimeoutSecondsRange.upperBound,
      max(postRoundIdleTimeoutSecondsRange.lowerBound, value)
    )
    UserDefaults.standard.set(roundCompleteIdleTimeoutSeconds, forKey: roundCompleteIdleTimeoutSecondsKey)
  }

  static func bindPrintShareIdleTimeoutSeconds(_ value: Int) {
    printShareIdleTimeoutSeconds = min(
      postRoundIdleTimeoutSecondsRange.upperBound,
      max(postRoundIdleTimeoutSecondsRange.lowerBound, value)
    )
    UserDefaults.standard.set(printShareIdleTimeoutSeconds, forKey: printShareIdleTimeoutSecondsKey)
  }

  static func loadPersistedPrintLimits() {
    if UserDefaults.standard.object(forKey: maxPrintsPerSessionKey) != nil {
      maxPrintsPerSession = UserDefaults.standard.integer(forKey: maxPrintsPerSessionKey)
    }
  }

  static func loadPersistedSessionTimeouts() {
    if UserDefaults.standard.object(forKey: reviewEditTimeoutEnabledKey) != nil {
      reviewEditTimeoutEnabled = UserDefaults.standard.bool(forKey: reviewEditTimeoutEnabledKey)
    }
    if UserDefaults.standard.object(forKey: postCaptureEditEnabledKey) != nil {
      postCaptureEditEnabled = UserDefaults.standard.bool(forKey: postCaptureEditEnabledKey)
    }
    if UserDefaults.standard.object(forKey: reviewEditTimeoutSecondsKey) != nil {
      bindReviewEditTimeoutSeconds(UserDefaults.standard.integer(forKey: reviewEditTimeoutSecondsKey))
    }
    if UserDefaults.standard.object(forKey: feedbackAutoResetSecondsKey) != nil {
      bindFeedbackAutoResetSeconds(UserDefaults.standard.integer(forKey: feedbackAutoResetSecondsKey))
    }
    if UserDefaults.standard.object(forKey: roundCompleteIdleTimeoutSecondsKey) != nil {
      bindRoundCompleteIdleTimeoutSeconds(UserDefaults.standard.integer(forKey: roundCompleteIdleTimeoutSecondsKey))
    }
    if UserDefaults.standard.object(forKey: printShareIdleTimeoutSecondsKey) != nil {
      bindPrintShareIdleTimeoutSeconds(UserDefaults.standard.integer(forKey: printShareIdleTimeoutSecondsKey))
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
    loadPersistedSessionTimeouts()
    UIApplication.shared.isIdleTimerDisabled = true
    AdminPinStore.ensureDefaultPinInstalled()
    BoothContentPaths.prepareLibraryAtLaunch()
    BoothContentSeeder.seedIfNeeded()
  }
}