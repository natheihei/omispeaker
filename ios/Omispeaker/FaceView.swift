import SwiftUI

/// The app icon's face: a screen with eyes, and the docked phone as its mouth.
/// Uses the same 100-unit geometry as tools/make-app-icon.swift.
struct FaceView: View {
    enum Mood {
        /// Not running: eyes closed, dimmed.
        case off
        /// Running, no audio arriving: eyes open, speaker grille on the phone.
        case on
        /// Audio arriving: happy eyes, level bars moving on the phone.
        case playing
    }

    var mood: Mood
    /// Colour of the screen (the face).
    var face: Color
    /// Colour of the eyes; the page background, so they read as cut-outs.
    var eyes: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The face's extent in icon units: screen x 14–86, y 18–72; phone (with its
    /// stroke) down to y 81.5. Two units of margin keep the round corners whole.
    private static let crop = CGRect(x: 12, y: 16, width: 76, height: 67.5)

    private static let bars:[(x: CGFloat, height: CGFloat)] = [(38.5, 3), (43, 7), (47.5, 10), (52, 6), (56.5, 9), (61, 4)]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: mood != .playing || reduceMotion)) { timeline in
            Canvas { context, size in
                // Crop the icon's 100x100 tile tightly to the face, so the view's
                // frame matches what's drawn and it centres honestly in layouts.
                let scale = size.width / Self.crop.width
                context.scaleBy(x: scale, y: scale)
                context.translateBy(x: -Self.crop.minX, y: -Self.crop.minY)
                draw(in: context, time: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        .aspectRatio(Self.crop.width / Self.crop.height, contentMode: .fit)
        .opacity(mood == .off ? 0.4 : 1)
        .animation(.easeInOut(duration: 0.25), value: mood)
        .accessibilityHidden(true)
    }

    private func draw(in context: GraphicsContext, time: TimeInterval) {
        let round = StrokeStyle(lineWidth: 4, lineCap: .round)

        context.fill(Path(roundedRect: CGRect(x: 14, y: 18, width: 72, height: 54), cornerRadius: 7), with: .color(face))

        switch mood {
        case .off:
            var lids = Path()
            for x: CGFloat in [31, 60] {
                lids.move(to: CGPoint(x: x, y: 38))
                lids.addLine(to: CGPoint(x: x + 9, y: 38))
            }
            context.stroke(lids, with: .color(eyes), style: round)
        case .on:
            for x: CGFloat in [32, 61] {
                context.fill(Path(roundedRect: CGRect(x: x, y: 33, width: 7, height: 12), cornerRadius: 3.5), with: .color(eyes))
            }
        case .playing:
            var smile = Path()
            for cx: CGFloat in [35.5, 64.5] {
                smile.move(to: CGPoint(x: cx - 5, y: 43))
                smile.addQuadCurve(to: CGPoint(x: cx + 5, y: 43), control: CGPoint(x: cx, y: 34))
            }
            context.stroke(smile, with: .color(eyes), style: round)
        }

        let phone = Path(roundedRect: CGRect(x: 31, y: 64, width: 38, height: 16), cornerRadius: 5)
        context.fill(phone, with: .color(.white))
        context.stroke(phone, with: .color(face), lineWidth: 3)

        switch mood {
        case .off:
            break
        case .on:
            for x: CGFloat in [40, 45, 50, 55, 60] {
                context.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: 70.5, width: 3, height: 3)), with: .color(.omiInk))
            }
        case .playing:
            let animate = !reduceMotion
            for (i, bar) in Self.bars.enumerated() {
                var height = bar.height
                if animate {
                    // Each bar bounces at its own rate so it reads as a level meter.
                    let wave = 0.5 + 0.5 * sin(time * (5 + Double(i) * 1.7) + Double(i) * 1.3)
                    height = max(2.6, 10 * (0.25 + 0.75 * wave) * (0.6 + bar.height / 25))
                }
                let rect = CGRect(x: bar.x - 1.3, y: 72 - height / 2, width: 2.6, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: 1.3), with: .color(.omiInk))
            }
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
