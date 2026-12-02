import SwiftUI

/// Whether sound is flowing, as the face shows it.
enum FaceMood: String, Codable, Hashable, Sendable {
    /// Not running: eyes closed (the app also dims the face).
    case off
    /// Running, no audio arriving: eyes open, speaker grille on the phone.
    case on
    /// Audio arriving: happy eyes, level bars on the phone.
    case playing
}

/// The face's geometry in the icon's 100-unit space.
enum FaceGeometry {
    /// The face's extent: screen x 14–86, y 18–72; phone (with its stroke)
    /// down to y 81.5. Two units of margin keep the round corners whole.
    static let crop = CGRect(x: 12, y: 16, width: 76, height: 67.5)
    static let screen = CGRect(x: 14, y: 18, width: 72, height: 54)
    static let phone = CGRect(x: 31, y: 64, width: 38, height: 16)
    static let barX: [CGFloat] = [38.5, 43, 47.5, 52, 56.5, 61]
    static let restingBars: [CGFloat] = [3, 7, 10, 6, 9, 4]
}

/// The app icon's face: a screen with eyes, and the docked phone as its mouth.
/// Built from shapes (not Canvas) so it also renders in the Live Activity.
/// Geometry is the icon's 100-unit space, as in ios/tools/make-app-icon.swift.
struct FaceGlyph: View {
    var mood: FaceMood
    /// Colour of the screen (the face).
    var face: Color
    /// Colour of the eyes; the background behind the face, so they read as cut-outs.
    var eyes: Color
    /// Colour of the docked phone (the mouth).
    var phone: Color = .white
    /// Heights of the six level bars, in icon units (used while playing).
    var barHeights: [CGFloat] = FaceGeometry.restingBars

    var body: some View {
        ZStack {
            IconPath { $0.addRoundedRect(in: FaceGeometry.screen, cornerSize: CGSize(width: 7, height: 7)) }
                .fill(face)
            eyeShapes
            IconPath { $0.addRoundedRect(in: FaceGeometry.phone, cornerSize: CGSize(width: 5, height: 5)) }
                .fill(phone)
            IconPath(lineWidth: 3) { $0.addRoundedRect(in: FaceGeometry.phone, cornerSize: CGSize(width: 5, height: 5)) }
                .fill(face)
            mouthDetail
        }
        .aspectRatio(FaceGeometry.crop.width / FaceGeometry.crop.height, contentMode: .fit)
    }

    @ViewBuilder
    private var eyeShapes: some View {
        switch mood {
        case .off:
            IconPath(lineWidth: 4) { path in
                for x: CGFloat in [31, 60] {
                    path.move(to: CGPoint(x: x, y: 38))
                    path.addLine(to: CGPoint(x: x + 9, y: 38))
                }
            }
            .fill(eyes)
        case .on:
            IconPath { path in
                for x: CGFloat in [32, 61] {
                    path.addRoundedRect(in: CGRect(x: x, y: 33, width: 7, height: 12), cornerSize: CGSize(width: 3.5, height: 3.5))
                }
            }
            .fill(eyes)
        case .playing:
            IconPath(lineWidth: 4) { path in
                for cx: CGFloat in [35.5, 64.5] {
                    path.move(to: CGPoint(x: cx - 5, y: 43))
                    path.addQuadCurve(to: CGPoint(x: cx + 5, y: 43), control: CGPoint(x: cx, y: 34))
                }
            }
            .fill(eyes)
        }
    }

    @ViewBuilder
    private var mouthDetail: some View {
        switch mood {
        case .off:
            EmptyView()
        case .on:
            IconPath { path in
                for x: CGFloat in [40, 45, 50, 55, 60] {
                    path.addEllipse(in: CGRect(x: x - 1.5, y: 70.5, width: 3, height: 3))
                }
            }
            .fill(Color.omiInk)
        case .playing:
            let heights = barHeights
            IconPath { path in
                for (x, height) in zip(FaceGeometry.barX, heights) {
                    path.addRoundedRect(in: CGRect(x: x - 1.3, y: 72 - height / 2, width: 2.6, height: height),
                                        cornerSize: CGSize(width: 1.3, height: 1.3))
                }
            }
            .fill(Color.omiInk)
        }
    }
}

/// A path drawn in icon units and scaled to fill the view. Strokes are turned
/// into fills before scaling, so line widths scale with the face.
private struct IconPath: Shape {
    var lineWidth: CGFloat?
    let build: @Sendable (inout Path) -> Void

    init(lineWidth: CGFloat? = nil, _ build: @escaping @Sendable (inout Path) -> Void) {
        self.lineWidth = lineWidth
        self.build = build
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        build(&path)
        if let lineWidth {
            path = path.strokedPath(StrokeStyle(lineWidth: lineWidth, lineCap: .round))
        }
        let crop = FaceGeometry.crop
        let scale = rect.width / crop.width
        let transform = CGAffineTransform(translationX: -crop.minX, y: -crop.minY)
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        return path.applying(transform)
    }
}
