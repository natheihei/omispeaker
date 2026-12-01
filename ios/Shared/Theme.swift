import SwiftUI
import UIKit

extension Color {
    /// The app icon's colours. Light mode is an ink face on yellow; dark mode swaps them.
    static let omiYellow = Color(red: 1, green: 210 / 255, blue: 63 / 255)
    static let omiInk = Color(red: 20 / 255, green: 22 / 255, blue: 28 / 255)

    /// Page colour that follows light/dark mode by itself, for places without a
    /// colour-scheme environment to read (Live Activity backgrounds).
    static let omiPaper = Color(UIColor { $0.userInterfaceStyle == .dark ? .omiInk : .omiYellow })
    /// Foreground counterpart of `omiPaper`.
    static let omiForeground = Color(UIColor { $0.userInterfaceStyle == .dark ? .omiYellow : .omiInk })
}

private extension UIColor {
    static let omiYellow = UIColor(red: 1, green: 210 / 255, blue: 63 / 255, alpha: 1)
    static let omiInk = UIColor(red: 20 / 255, green: 22 / 255, blue: 28 / 255, alpha: 1)
}

/// App colours for the current light/dark mode, taken from the icon.
struct Theme {
    /// Page background: yellow in light mode, ink in dark.
    let paper: Color
    /// Main foreground and accent: ink in light mode, yellow in dark.
    let ink: Color
    /// Grouped-list card background.
    let card: Color
    /// Row text.
    let label: Color
    /// Section headers and footers.
    let caption: Color
    let separator: Color

    init(_ scheme: ColorScheme) {
        if scheme == .dark {
            paper = .omiInk
            ink = .omiYellow
            card = Color(red: 34 / 255, green: 38 / 255, blue: 46 / 255)
            label = Color(red: 236 / 255, green: 238 / 255, blue: 242 / 255)
            caption = .omiYellow.opacity(0.7)
            separator = .white.opacity(0.08)
        } else {
            paper = .omiYellow
            ink = .omiInk
            card = .white.opacity(0.72)
            label = .omiInk
            caption = .omiInk.opacity(0.62)
            separator = .omiInk.opacity(0.12)
        }
    }
}
