import SwiftUI
import CoreText

// MARK: - Hex colors

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

// MARK: - Palette (Day = white + blue, Night = black + purple)

struct Palette: Equatable {
    let isNight: Bool
    let background: Color
    let card: Color
    let text: Color
    let muted: Color
    let primary: Color
    let glow: Color
    let border: Color
    let water: Color
    /// Floating tab bar fill.
    let tabBar: Color
    /// Hairline dividers inside list cards.
    let divider: Color
    /// Light accent for active labels (#c084fc at night).
    let accentText: Color
    /// Pill-tab track and the selected pill.
    let pillTrack: Color
    let pillSelected: Color
    let pillSelectedText: Color
    let protein = Color(hex: 0x4DA8E8)
    let carbs = Color(hex: 0xF2B33D)
    let fat = Color(hex: 0xF0507A)
    let warning = Color(hex: 0xF2B33D)
    let success = Color(hex: 0x34C98B)

    var calories: Color { primary }

    var gradient: LinearGradient {
        LinearGradient(colors: [primary, glow], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Strength of glows — night mode glows harder.
    var glowOpacity: Double { isNight ? 0.55 : 0.28 }

    static let day = Palette(
        isNight: false,
        background: Color(hex: 0xF4F5F9),
        card: Color(hex: 0xFFFFFF),
        text: Color(hex: 0x1B2236),
        muted: Color(hex: 0x6B7590),
        primary: Color(hex: 0x3B7BF0),
        glow: Color(hex: 0x5BB8F5),
        border: Color(hex: 0x1B2236, opacity: 0.12),
        water: Color(hex: 0x3B7BF0),
        tabBar: Color(hex: 0xFFFFFF),
        divider: Color(hex: 0x1B2236, opacity: 0.06),
        accentText: Color(hex: 0x3B7BF0),
        pillTrack: Color(hex: 0xE6E8EF),
        pillSelected: Color(hex: 0xFFFFFF),
        pillSelectedText: Color(hex: 0x1B2236)
    )

    static let night = Palette(
        isNight: true,
        background: Color(hex: 0x000000),
        card: Color(hex: 0x121017),
        text: Color(hex: 0xF5F3F7),
        muted: Color(hex: 0xA59FB0),
        primary: Color(hex: 0xA855F7),
        glow: Color(hex: 0xD063E8),
        border: Color(hex: 0xFFFFFF, opacity: 0.14),
        water: Color(hex: 0x5DB6F0),
        tabBar: Color(hex: 0x17141E),
        divider: Color(hex: 0xFFFFFF, opacity: 0.05),
        accentText: Color(hex: 0xC084FC),
        pillTrack: Color(hex: 0x121017),
        pillSelected: Color(hex: 0xF5F3F7),
        pillSelectedText: Color(hex: 0x121017)
    )
}

private struct PaletteKey: EnvironmentKey {
    static let defaultValue: Palette = .night
}

extension EnvironmentValues {
    var palette: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

// MARK: - Strength rank colors

enum RankColors {
    static let iron = Color(hex: 0x7A7F8A)
    static let bronze = Color(hex: 0xB8743A)
    static let silver = Color(hex: 0xC9CDD3)
    static let gold = Color(hex: 0xF2C84B)
    static let platinum = Color(hex: 0x8EE0DA)
    static let diamond = Color(hex: 0x7B5CF0)
}

// MARK: - Fonts (Sora for headings & numbers, Outfit for body)

enum OmniFonts {
    static func register() {
        for name in ["Sora", "Outfit"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}

extension Font {
    /// Sora — headings and big numbers.
    static func sora(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font {
        .custom("Sora", size: size).weight(weight)
    }
    /// Outfit — body copy.
    static func outfit(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .custom("Outfit", size: size).weight(weight)
    }
}

enum Radius {
    static let card: CGFloat = 24
    static let small: CGFloat = 18
}

/// Layout rhythm for the cleaned-up design.
enum Space {
    /// Gap between sections on a screen.
    static let section: CGFloat = 24
    /// Inner card padding.
    static let card: CGFloat = 20
    /// Side margin of every screen.
    static let screen: CGFloat = 20
    /// Room left under scrolling content for the floating tab bar.
    static let tabBarClearance: CGFloat = 116
}
