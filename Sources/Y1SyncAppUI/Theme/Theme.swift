import SwiftUI

// MARK: - Palette

/// The whole colour set for one appearance. Deliberately small: paper, ink,
/// one accent, and three status colours. Views read it from the environment
/// (`@Environment(\.palette)`), so day/night is a single swap at the root.
///
/// Every text/background pair was checked against WCAG AA (4.5:1).
struct Palette: Sendable, Equatable {
    /// Window background.
    var paper: Color
    /// Inside of boxes and buttons.
    var card: Color
    /// Text, pixel borders, selected tab/row fill.
    var ink: Color
    /// Secondary text.
    var inkSoft: Color
    /// Faint separators and the shade inside buttons.
    var line: Color
    /// The one accent — primary button, progress, focus.
    var accent: Color
    var accentShade: Color
    var onAccent: Color
    var good: Color
    var warn: Color
    var bad: Color
    var isNight: Bool
    /// Hairline border around cards, fields and buttons.
    var hairline: Color
    /// The dot grid printed on the paper only (never on cards or lists).
    var dot: Color
    /// Soft drop shadow under cards.
    var shadow: Color
    /// The sidebar: a calm solid shade beside the dotted paper.
    var sidebar: Color
    /// Selected sidebar row (cloud-blue tint) and its icon colour.
    var selection: Color
    var selectionIcon: Color

    static let day = Palette(
        paper: Color(hex: 0xF3EFE6), card: .white, ink: Color(hex: 0x1A1A1A),
        inkSoft: Color(hex: 0x5A554B), line: Color(hex: 0xD6D0C4),
        accent: Color(hex: 0x2D6CDF), accentShade: Color(hex: 0x1D4AA0), onAccent: .white,
        good: Color(hex: 0x2F7D3B), warn: Color(hex: 0xB04E14), bad: Color(hex: 0xC42B2B),
        isNight: false,
        hairline: Color(hex: 0x1A1A1A, opacity: 0.14),
        dot: Color(hex: 0x1A1A1A, opacity: 0.12),
        shadow: Color(hex: 0x1A1A1A, opacity: 0.06),
        sidebar: Color(hex: 0xEAE5DA),
        selection: Color(hex: 0x7CC6F2, opacity: 0.38),
        selectionIcon: Color(hex: 0x1F6596))

    static let night = Palette(
        paper: Color(hex: 0x16151A), card: Color(hex: 0x211F26), ink: Color(hex: 0xECE8DE),
        inkSoft: Color(hex: 0xA9A39A), line: Color(hex: 0x3A3742),
        accent: Color(hex: 0x6E9BFF), accentShade: Color(hex: 0x4A6FD0), onAccent: Color(hex: 0x0E0D12),
        good: Color(hex: 0x7FD18B), warn: Color(hex: 0xF2A65A), bad: Color(hex: 0xFF7A7A),
        isNight: true,
        hairline: Color(hex: 0xECE8DE, opacity: 0.14),
        dot: Color(hex: 0xECE8DE, opacity: 0.10),
        shadow: Color.black.opacity(0.35),
        sidebar: Color(hex: 0x0F0E12),
        selection: Color(hex: 0x7CC6F2, opacity: 0.20),
        selectionIcon: Color(hex: 0x7CC6F2))
}

// MARK: - Sticker tones

/// Die-cut sticker colours. The same in day and night: a sticker is a
/// printed object with its own white edge, so it reads on either paper.
enum StickerTone: Sendable {
    /// Player connected, synced, "N improved".
    case lime
    /// Not connected.
    case ink
    /// Plan ready.
    case sky
    /// Stopped, undo available.
    case butter
    /// Read back (every copy checked on the player).
    case lavender
    /// Remembered merges.
    case pink

    var background: Color {
        switch self {
        case .lime: Color(hex: 0xD5FF65)
        case .ink: Color(hex: 0x1A1A1A)
        case .sky: Color(hex: 0x9ED8F7)
        case .butter: Color(hex: 0xFFE27A)
        case .lavender: Color(hex: 0xDCD3FA)
        case .pink: Color(hex: 0xFFB3D1)
        }
    }

    var text: Color { self == .ink ? .white : Color(hex: 0x1A1A1A) }

    static let edge = Color.white
    static let outline = Color(hex: 0x1A1A1A)
    /// Primary action fill (the icon's cloud sky blue) and its dark ink text,
    /// the same in day and night. Lime stays for status stickers only.
    static let action = Color(hex: 0x7CC6F2)
    static let actionHover = Color(hex: 0x92D2F6)
    static let actionPressed = Color(hex: 0x66B6E6)
    /// Edge and lip under the primary button.
    static let actionEdge = Color(hex: 0x2F7FB4)
    static let onAction = Color(hex: 0x11161D)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

// MARK: - Metrics

enum Pixel {
    /// Inner inset of framed content (was the pixel border width).
    static let unit: CGFloat = 3
    static let gap: CGFloat = 16
    /// Corner radius of cards (boxes, dialogs, panels).
    static let cardRadius: CGFloat = 13
    /// Corner radius of controls (buttons, fields, tags, list rows).
    static let controlRadius: CGFloat = 9
    /// Hairline border width.
    static let hairline: CGFloat = 1
    /// Dot grid on the paper: spacing and dot radius.
    static let dotSpacing: CGFloat = 18
    static let dotRadius: CGFloat = 1
}

// MARK: - Environment

private struct PaletteKey: EnvironmentKey {
    static let defaultValue: Palette = .day
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

/// Picks the day or night palette from the effective appearance.
private struct ThemeRoot: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.environment(\.palette, scheme == .dark ? .night : .day)
    }
}

extension View {
    /// Apply once at the root of a window or sheet.
    func themed() -> some View { modifier(ThemeRoot()) }
}

// MARK: - Fonts

extension Font {
    /// Chrome text (titles, tabs, buttons, numbers). The pixel face was hard to
    /// read at any size, so this is the system font; the pixel look stays in the
    /// borders and corners.
    static func pixel(_ size: CGFloat, bold: Bool = false) -> Font {
        .system(size: size < 18 ? size + 1 : size, weight: bold ? .bold : .semibold)
    }
}

// MARK: - Appearance override

/// Follow macOS, or force day / night.
enum Appearance: String, CaseIterable {
    case auto, day, night

    static let storageKey = "appearance"

    var colorScheme: ColorScheme? {
        switch self {
        case .auto: nil
        case .day: .light
        case .night: .dark
        }
    }

    var next: Appearance {
        switch self {
        case .auto: .day
        case .day: .night
        case .night: .auto
        }
    }

    var title: String {
        switch self {
        case .auto: "Auto"
        case .day: "Day"
        case .night: "Night"
        }
    }
}
