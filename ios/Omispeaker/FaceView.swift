import SwiftUI

/// The face on the main screen: `FaceGlyph`, with the level bars bouncing
/// while playing and the whole face dimmed when off.
struct FaceView: View {
    var mood: FaceMood
    /// Colour of the screen (the face).
    var face: Color
    /// Colour of the eyes; the page background, so they read as cut-outs.
    var eyes: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let animate = mood == .playing && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !animate)) { timeline in
            FaceGlyph(mood: mood, face: face, eyes: eyes,
                      barHeights: animate ? Self.bars(at: timeline.date.timeIntervalSinceReferenceDate) : FaceGeometry.restingBars)
        }
        .opacity(mood == .off ? 0.4 : 1)
        .animation(.easeInOut(duration: 0.25), value: mood)
        .accessibilityHidden(true)
    }

    /// Each bar bounces at its own rate so it reads as a level meter.
    private static func bars(at time: TimeInterval) -> [CGFloat] {
        FaceGeometry.restingBars.enumerated().map { i, resting in
            let wave = 0.5 + 0.5 * sin(time * (5 + Double(i) * 1.7) + Double(i) * 1.3)
            return max(2.6, 10 * (0.25 + 0.75 * wave) * (0.6 + resting / 25))
        }
    }
}

#Preview {
    HStack {
        FaceView(mood: .off, face: .omiInk, eyes: .omiYellow)
        FaceView(mood: .on, face: .omiInk, eyes: .omiYellow)
        FaceView(mood: .playing, face: .omiInk, eyes: .omiYellow)
    }
    .padding()
    .background(Color.omiYellow)
}
