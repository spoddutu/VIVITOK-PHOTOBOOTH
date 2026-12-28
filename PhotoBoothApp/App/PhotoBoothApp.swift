import SwiftUI

@main
struct PhotoBoothApp: App {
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