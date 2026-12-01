import ActivityKit
import SwiftUI
import WidgetKit

@main
struct OmispeakerWidgets: WidgetBundle {
    var body: some Widget {
        SpeakerLiveActivity()
    }
}

/// Slim by design: one line everywhere. In StandBy iOS shows the minimal face
/// bubble, and the Lock Screen strip enlarged if it's tapped.
struct SpeakerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SpeakerActivityAttributes.self) { context in
            LockScreenStrip(state: context.state)
                .activityBackgroundTint(.omiPaper)
                .activitySystemActionForegroundColor(.omiForeground)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 10) {
                        IslandFace(mood: state.mood)
                            .frame(width: 30)
                        HStack(spacing: 6) {
                            if let icon = state.icon {
                                Image(systemName: icon).foregroundStyle(.orange)
                            }
                            StatusTitle.text(state.title, stopsAt: state.stopsAt)
                                .monospacedDigit()
                        }
                        .font(.headline)
                        .lineLimit(1)
                        Spacer(minLength: 8)
                        if let address = state.address {
                            Text(address)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 4)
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

/// The face on the island's black: yellow screen, black eye cut-outs.
private struct IslandFace: View {
    var mood: FaceMood

    var body: some View {
        FaceGlyph(mood: mood, face: .omiYellow, eyes: .black)
    }
}

/// Right side of the compact island: countdown, attention icon, level bars or "Waiting".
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
            LevelBars()
                .frame(width: 20, height: 14)
        } else {
            Text("Waiting")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.omiYellow)
        }
    }
}

private struct LevelBars: View {
    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array([0.35, 0.7, 1, 0.55, 0.8].enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(Color.omiYellow)
                    .frame(width: 2.5)
                    .frame(maxHeight: .infinity)
                    .scaleEffect(y: level)
            }
        }
    }
}

/// Lock Screen (and enlarged StandBy) presentation: one line.
private struct LockScreenStrip: View {
    var state: SpeakerActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 12) {
            FaceGlyph(mood: state.mood, face: .omiForeground, eyes: .omiPaper)
                .frame(width: 34)
            HStack(spacing: 6) {
                if let icon = state.icon {
                    Image(systemName: icon)
                }
                StatusTitle.text(state.title, stopsAt: state.stopsAt)
                    .monospacedDigit()
            }
            .font(.headline)
            .lineLimit(1)
            Spacer(minLength: 8)
            if let address = state.address {
                Text(address)
                    .font(.subheadline.monospaced())
                    .opacity(0.75)
            }
        }
        .foregroundStyle(Color.omiForeground)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

#Preview("Lock Screen", as: .content, using: SpeakerActivityAttributes()) {
    SpeakerLiveActivity()
} contentStates: {
    SpeakerActivityAttributes.ContentState(mood: .playing, title: "Playing", address: "192.168.86.28")
    SpeakerActivityAttributes.ContentState(mood: .on, title: "Waiting for audio", address: "192.168.86.28")
}
