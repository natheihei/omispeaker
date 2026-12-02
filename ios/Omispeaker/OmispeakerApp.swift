import SwiftUI

@main
struct OmispeakerApp: App {
    @State private var controller: SpeakerController

    init() {
        // Created here rather than lazily so the Live Activity's switch works
        // even when iOS launches the app in the background just to run it.
        let controller = SpeakerController()
        _controller = State(initialValue: controller)
        SpeakerSwitch.handler = { enabled in
            await controller.setEnabledFromActivity(enabled)
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView(controller: controller)
        }
    }
}
