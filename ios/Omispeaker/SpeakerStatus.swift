import SwiftUI

/// What the main screen (and the Live Activity) shows: the face's mood plus
/// the single most important message. The face only says whether sound is
/// flowing; the message carries anything that needs attention.
struct SpeakerStatus {
    var mood: FaceMood
    /// SF Symbol shown before the title when something needs attention.
    var icon: String?
    var titleString: String
    var detail: String
    /// While unplugged: when playback stops. The title becomes a countdown.
    var stopsAt: Date?
    var showsResume = false

    var title: Text { StatusTitle.text(titleString, stopsAt: stopsAt) }

    func activityState(address: String?) -> SpeakerActivityAttributes.ContentState {
        .init(mood: mood, title: titleString, icon: icon, stopsAt: stopsAt, address: address)
    }

    @MainActor
    static func of(_ c: SpeakerController) -> SpeakerStatus {
        if !c.isEnabled {
            return .init(mood: .off, titleString: "Off", detail: "Tap to turn on.")
        }
        if !c.isRunning && !c.isPluggedIn {
            return .init(mood: .off, icon: "powerplug.fill", titleString: "Plug in to start",
                         detail: "Omispeaker plays only while this iPhone is charging.")
        }
        if let error = c.startError {
            return .init(mood: .on, icon: "exclamationmark.triangle.fill", titleString: "Can't start audio", detail: error)
        }
        switch c.interruption {
        case .active:
            return .init(mood: .on, icon: "phone.fill", titleString: "Interrupted",
                         detail: "Playback resumes when the call or alarm ends.")
        case .endedWithoutResume:
            return .init(mood: .on, icon: "pause.fill", titleString: "Paused",
                         detail: "Another app is playing audio.", showsResume: true)
        case .none:
            break
        }

        let playing = c.isRunning && c.stats.isPlaying
        let mood: FaceMood = playing ? .playing : .on

        if let deadline = c.unplugDeadline, deadline > .now {
            return .init(mood: mood, icon: "battery.25percent", titleString: "Stopping",
                         detail: "Plug in to keep playing.", stopsAt: deadline)
        }
        if c.phoneAddresses.isEmpty {
            return .init(mood: mood, icon: "wifi.slash", titleString: "Not on Wi-Fi",
                         detail: "Join the same Wi-Fi network as your computer.")
        }
        if let problem = c.receiverStatus.problem {
            return .init(mood: mood, icon: "exclamationmark.triangle.fill", titleString: "Not receiving", detail: problem)
        }
        if playing {
            return .init(mood: .playing, titleString: "Playing",
                         detail: "From \(c.receiverStatus.sender ?? "your computer")")
        }
        return .init(mood: .on, titleString: "Waiting for audio",
                     detail: "Choose \u{201C}Omispeaker\u{201D} as the output on your computer.")
    }
}
