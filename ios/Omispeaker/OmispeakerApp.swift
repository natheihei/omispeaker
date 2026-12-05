import SwiftUI
import UIKit

@main
struct OmispeakerApp: App {
    @State private var controller: SpeakerController
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Created here rather than lazily so the Live Activity's switch works
        // even when iOS launches the app in the background just to run it.
        let controller = SpeakerController()
        _controller = State(initialValue: controller)
        SpeakerSwitch.handler = { enabled in
            await controller.setEnabledFromActivity(enabled)
        }
    }

    /// Speaker on and app in front: keep the screen on so the face stays
    /// visible. Otherwise the phone auto-locks as usual.
    private var keepsScreenOn: Bool {
        scenePhase == .active && controller.isRunning
    }

    var body: some Scene {
        WindowGroup {
            ContentView(controller: controller)
                .onChange(of: keepsScreenOn, initial: true) { _, keepOn in
                    UIApplication.shared.isIdleTimerDisabled = keepOn
                }
        }
    }
}
