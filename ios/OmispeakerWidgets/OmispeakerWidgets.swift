import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct OmispeakerWidgets: WidgetBundle {
    var body: some Widget {
        SpeakerLiveActivity()
    }
}

/// Lock Screen card and expanded island show the face and the status line;
/// the face is the on/off switch, as on the main screen. Anything more (the
/// address, what to do) is one tap away in the app. StandBy shows the minimal face bubble,
/// and the Lock Screen card enlarged when it's tapped. Compact and minimal
/// views can't have buttons, so they only show the status.
struct SpeakerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SpeakerActivityAttributes.self) { context in
            LockScreenCard(state: context.state)
                .activityBackgroundTint(.omiPaper)
                .activitySystemActionForegroundColor(.omiForeground)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    ExpandedIsland(state: state)
                }
            } compactLeading: {
                IslandFace(mood: state.mood)
                    .frame(width: 24)
            } compactTrailing: {
                CompactTrailing(state: state)
            } minimal: {
                IslandFace(mood: state.mood)
                    .frame(width: 22)
            }
            .keylineTint(.omiYellow)
        }
    }
}

/// The face as a button that flips the speaker's switch.
private struct FaceSwitch<Face: View>: View {
    var state: SpeakerActivityAttributes.ContentState
    @ViewBuilder var face: Face

    var body: some View {
        Button(intent: SetSpeakerEnabledIntent(enabled: !state.enabled)) {
            face
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state.enabled ? "Turn Omispeaker off" : "Turn Omispeaker on")
    }
}

/// Title line: attention icon, then the title or the unplugged countdown.
/// (The app's `StatusTitle` puts the timer inside one Text; here it needs a
/// bounded width.)
private struct TitleLine: View {
    var state: SpeakerActivityAttributes.ContentState
    var iconColor: Color?

    var body: some View {
        HStack(spacing: 6) {
            if let icon = state.icon {
                Image(systemName: icon)
                    .foregroundStyle(iconColor.map(AnyShapeStyle.init) ?? AnyShapeStyle(.foreground))
            }
            if let stopsAt = state.stopsAt {
                Text("Stopping in")
                // A live timer claims all the width it's offered, which would
                // push the centred group to the left; give it just enough for
                // "0:00" (the grace period is 2 minutes).
                Text("0:00")
                    .hidden()
                    .overlay(alignment: .leading) {
                        Text(timerInterval: Date.now...max(.now, stopsAt), countsDown: true)
                    }
            } else {
                Text(state.title)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
    }
}

/// Lock Screen (and enlarged StandBy) presentation: face and status line.
private struct LockScreenCard: View {
    var state: SpeakerActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            FaceSwitch(state: state) {
                // On the paper background a see-through face reads as dimmed,
                // as on the main screen.
                FaceGlyph(mood: state.mood, face: .omiForeground, eyes: .omiPaper)
                    .opacity(state.mood == .off ? 0.4 : 1)
            }
            .frame(width: 64)
            TitleLine(state: state)
                .font(.title3.weight(.semibold))
            if state.mood == .playing, state.stopsAt == nil {
                LevelBars(color: .omiForeground)
                    .frame(width: 24, height: 18)
            }
        }
        // Centred as one group, so it balances whatever the title's length.
        .frame(maxWidth: .infinity)
        .foregroundStyle(Color.omiForeground)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

/// Expanded island (long-press): the Lock Screen card on the island's black.
private struct ExpandedIsland: View {
    var state: SpeakerActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 14) {
            FaceSwitch(state: state) {
                IslandFace(mood: state.mood)
            }
            .frame(width: 58)
            TitleLine(state: state, iconColor: .orange)
                .font(.headline)
            if state.mood == .playing, state.stopsAt == nil {
                LevelBars(color: .omiYellow)
                    .frame(width: 24, height: 18)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }
}

/// The face on the island's black: yellow screen, black eye cut-outs. Off, it
/// uses solid darker colours: a see-through face turns muddy on black.
private struct IslandFace: View {
    var mood: FaceMood

    var body: some View {
        if mood == .off {
            FaceGlyph(mood: mood, face: Color(red: 0.42, green: 0.35, blue: 0.11), eyes: .black,
                      phone: Color(white: 0.6))
        } else {
            FaceGlyph(mood: mood, face: .omiYellow, eyes: .black)
        }
    }
}

/// Right side of the compact island: countdown, attention icon, level bars,
/// "Off" or "Waiting".
private struct CompactTrailing: View {
    var state: SpeakerActivityAttributes.ContentState

    var body: some View {
        if let stopsAt = state.stopsAt {
            Text(timerInterval: Date.now...max(.now, stopsAt), countsDown: true)
                .monospacedDigit()
                .font(.caption.weight(.semibold))
                .foregroundStyle(.orange)
                .frame(maxWidth: 44)
        } else if let icon = state.icon {
            Image(systemName: icon)
                .foregroundStyle(.orange)
        } else if state.mood == .playing {
            LevelBars(color: .omiYellow)
                .frame(width: 20, height: 14)
        } else {
            Text(state.enabled ? "Waiting" : "Off")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.omiYellow.opacity(state.enabled ? 1 : 0.6))
        }
    }
}

private struct LevelBars: View {
    var color: Color

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array([0.35, 0.7, 1, 0.55, 0.8].enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(color)
                    .frame(width: 2.5)
                    .frame(maxHeight: .infinity)
                    .scaleEffect(y: level)
            }
        }
    }
}

#Preview("Lock Screen", as: .content, using: SpeakerActivityAttributes()) {
    SpeakerLiveActivity()
} contentStates: {
    SpeakerActivityAttributes.ContentState(enabled: true, mood: .playing, title: "Playing")
    SpeakerActivityAttributes.ContentState(enabled: false, mood: .off, title: "Off")
}
