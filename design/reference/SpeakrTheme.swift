// Speakr tokens for the Mac app. Reference only: this file sits outside
// Sources/, so SwiftPM does not compile it, and it has never been built.
// Move it into Sources/Speakr/ in the tokens phase and fix what does not
// compile. Source of truth: design/tokens.json.

import AppKit
import SwiftUI

enum SpeakrTheme {
    // MARK: Color roles

    enum Palette {
        static let surface = dynamic(light: 0xF6F5FB, dark: 0x15141F)
        static let raised = dynamic(light: 0xFFFFFF, dark: 0x1E1C2C)
        static let text = dynamic(light: 0x1D1B2E, dark: 0xF1EFFB)
        static let textSecondary = dynamic(light: 0x625E7C, dark: 0xA7A2C9)
        static let line = dynamic(light: 0xE4E1F2, dark: 0x2F2C45)
        static let hairline = dynamic(
            light: 0x1D1B2E, lightAlpha: 0.07,
            dark: 0xFFFFFF, darkAlpha: 0.10
        )
        /// Reading only: progress, word underline, selection, the mark.
        static let accent = dynamic(light: 0x6B5CE7, dark: 0x9A8CFF)
        /// Accent-colored text on a raised surface.
        static let accentText = dynamic(light: 0x5646D8, dark: 0x9A8CFF)
        static let onAccent = dynamic(light: 0xFFFFFF, dark: 0x15141F)
        static let sentenceTint = dynamic(
            light: 0x6B5CE7, lightAlpha: 0.18,
            dark: 0x9A8CFF, darkAlpha: 0.26
        )
        static let success = dynamic(light: 0x1D7A46, dark: 0x6FD39C)
        static let warning = dynamic(light: 0x8A5200, dark: 0xFFD38A)
        static let error = dynamic(light: 0xB3261E, dark: 0xFF9C9C)
        // Focus rings stay the system accent: use Color.accentColor.
    }

    // MARK: Finish

    /// Play/pause, primary buttons and action pills only.
    static func accentFill(_ scheme: ColorScheme) -> LinearGradient {
        let stops: [Color] = scheme == .dark
            ? [Color(hex: 0xB3A7FF), Color(hex: 0x8D7EFA)]
            : [Color(hex: 0x7667F5), Color(hex: 0x5646D8)]
        return LinearGradient(colors: stops, startPoint: .top, endPoint: .bottom)
    }

    /// Shadow under an accentFill control. Radius is about half the CSS blur.
    static func accentGlow(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(hex: 0x9A8CFF, alpha: 0.35)
            : Color(hex: 0x6B5CE7, alpha: 0.45)
    }
    static let accentGlowRadius: CGFloat = 7
    static let accentGlowY: CGFloat = 5

    static func playerShadow(_ scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(hex: 0x0F0A28, alpha: 0.40)
            : Color(hex: 0x281E5A, alpha: 0.17)
    }
    static let playerShadowRadius: CGFloat = 16
    static let playerShadowY: CGFloat = 16

    // MARK: Type (11 is the floor)

    enum Typography {
        static let title = Font.system(size: 17, weight: .semibold)
        static let body = Font.system(size: 13, weight: .regular)
        static let bodyStrong = Font.system(size: 13, weight: .semibold)
        static let label = Font.system(size: 12, weight: .semibold)
        static let caption = Font.system(size: 11, weight: .regular)
    }

    // MARK: Scales

    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
    }

    enum Radius {
        static let control: CGFloat = 8
        static let card: CGFloat = 14
    }

    enum IconSize {
        static let small: CGFloat = 16
        static let regular: CGFloat = 20
    }

    enum Motion {
        static let control: Double = 0.15
        static let player: Double = 0.25
    }

    enum Player {
        static let width: CGFloat = 360
        static let padding: CGFloat = 16
        static let playButton: CGFloat = 36
        static let minTarget: CGFloat = 28
        static let progressHeight: CGFloat = 4
        static let disabledOpacity: Double = 0.35
        static let actionPillHeight: CGFloat = 28
    }
}

// MARK: Helpers

private func dynamic(
    light: UInt32, lightAlpha: CGFloat = 1,
    dark: UInt32, darkAlpha: CGFloat = 1
) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        return NSColor(hex: isDark ? dark : light, alpha: isDark ? darkAlpha : lightAlpha)
    })
}

private extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}

private extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}
