import ActivityKit
import SwiftUI

/// The Live Activity shown while the phone is docked: Dynamic Island, Lock
/// Screen and StandBy. Shared by the app (which starts and updates it) and the
/// widget extension (which draws it).
struct SpeakerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// The user's switch; tapping the face sets the opposite.
        var enabled: Bool
        var mood: FaceMood
        var title: String
        /// SF Symbol shown when something needs attention.
        var icon: String?
        /// While unplugged: when playback stops. The title becomes a countdown.
        var stopsAt: Date?
    }
}

enum StatusTitle {
    /// The status line, with a live countdown when `stopsAt` is set. The system
    /// ticks the countdown itself, so the app doesn't need to update it.
    static func text(_ title: String, stopsAt: Date?) -> Text {
        guard let stopsAt else { return Text(title) }
        let now = Date.now
        let countdown = Text(timerInterval: now...max(now, stopsAt), countsDown: true)
        return Text("Stopping in \(countdown)")
    }
}
