import SwiftUI
import UIKit

@main
struct PureMeterCamApp: App {
    init() {
        UIApplication.shared.isIdleTimerDisabled = true
        HapticManager.shared.prepare()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}
