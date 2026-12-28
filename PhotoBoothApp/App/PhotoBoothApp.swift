import SwiftUI

@main
struct PhotoBoothApp: App {
    @UIApplicationDelegateAdaptor(BoothAppDelegate.self) private var appDelegate

    init() {
        KioskSettings.applyAtLaunch()
    }

    var body: some Scene {
        WindowGroup {
            BoothRootView()
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
    }
}

/// Booth supports landscape (stand mount) and portrait; Info.plist lists all iPad orientations.
final class BoothAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        [.portrait, .landscapeLeft, .landscapeRight]
    }
}