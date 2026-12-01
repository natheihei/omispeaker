import SwiftUI

/// What the main screen shows: the face's mood plus the single most important
/// message. The face only says whether sound is flowing; the message carries
/// anything that needs attention.
struct SpeakerStatus {
    var mood: FaceView.Mood
    /// SF Symbol shown before the title when something needs attention.
    var icon: String?
    var title: Text
    var detail: String
    var showsResume = false

    @MainActor
    static func of(_ c: SpeakerController) -> SpeakerStatus {
        if !c.isEnabled {
            return .init(mood: .off, title: Text("Off"), detail: "Tap to turn on.")
        }
        if !c.isRunning && !c.isPluggedIn {
            return .init(mood: .off, icon: "powerplug.fill", title: Text("Plug in to start"),
                         detail: "Omispeaker plays only while this iPhone is charging.")
        }
        if let error = c.startError {
            return .init(mood: .on, icon: "exclamationmark.triangle.fill", title: Text("Can't start audio"), detail: error)
        }
        switch c.interruption {
        case .active:
            return .init(mood: .on, icon: "phone.fill", title: Text("Interrupted"),
                         detail: "Playback resumes when the call or alarm ends.")
        case .endedWithoutResume:
            return .init(mood: .on, icon: "pause.fill", title: Text("Paused"),
                         detail: "Another app is playing audio.", showsResume: true)
        case .none:
            break
        }

        let playing = c.isRunning && c.stats.isPlaying
        let mood: FaceView.Mood = playing ? .playing : .on

        if let deadline = c.unplugDeadline, deadline > .now {
            let countdown = Text(timerInterval: Date.now...deadline, countsDown: true)
            return .init(mood: mood, icon: "battery.25percent", title: Text("Stopping in \(countdown)"),
                         detail: "Plug in to keep playing.")
        }
        if c.phoneAddresses.isEmpty {
            return .init(mood: mood, icon: "wifi.slash", title: Text("Not on Wi-Fi"),
                         detail: "Join the same Wi-Fi network as your computer.")
        }
        if let problem = c.receiverStatus.problem {
            return .init(mood: mood, icon: "exclamationmark.triangle.fill", title: Text("Not receiving"), detail: problem)
        }
        if playing {
            return .init(mood: .playing, title: Text("Playing"),
                         detail: "From \(c.receiverStatus.sender ?? "your computer")")
        }
        return .init(mood: .on, title: Text("Waiting for audio"),
                     detail: "Choose \u{201C}Omispeaker\u{201D} as the output on your computer.")
    }
}
