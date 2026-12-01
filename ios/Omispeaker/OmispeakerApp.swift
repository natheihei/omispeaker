import SwiftUI

@main
struct OmispeakerApp: App {
    @State private var controller = SpeakerController()

    var body: some Scene {
        WindowGroup {
            ContentView(controller: controller)
        }
    }
}
