import AppIntents

/// Switches the speaker on or off from the Live Activity: tapping its face,
/// as on the main screen.
///
/// Runs in the app's process, which iOS wakes (or launches) in the background
/// if needed. Being an audio-playback intent is what lets it start audio from
/// there, which an app in the background normally may not do.
struct SetSpeakerEnabledIntent: AudioPlaybackIntent, LiveActivityIntent {
    static let title: LocalizedStringResource = "Turn Omispeaker On or Off"
    static let isDiscoverable = false

    @Parameter(title: "On")
    var enabled: Bool

    init() {}

    init(enabled: Bool) {
        self.enabled = enabled
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await SpeakerSwitch.handler?(enabled)
        return .result()
    }
}

/// Set by the app at launch. Stays nil in the widget extension, which only
/// draws the button; iOS runs the intent in the app.
@MainActor
enum SpeakerSwitch {
    static var handler: ((Bool) async -> Void)?
}
