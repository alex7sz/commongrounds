import SwiftUI
import UIKit
import CoreText

// MARK: - Palette

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension Color {
    /// Adapts automatically to the device's light/dark setting.
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }
}

enum Palette {
    // Surfaces
    static let cream = Color.dyn(0xFFFFFF, 0x121212)      // page canvas
    static let surface = Color.dyn(0xFFFFFF, 0x1C1C1E)    // cards, header, fields
    static let sand = Color.dyn(0xF2F2F2, 0x2C2C2E)       // chips, soft fills
    static let line = Color.dyn(0xE2E2E2, 0x3A3A3C)
    // Text
    static let ink = Color.dyn(0x222222, 0xF5F5F5)
    static let muted = Color.dyn(0x6B6B6B, 0xA3A3A8)
    // Brand color: used sparingly, for actions and the active tab (like Airbnb's red)
    static let primary = Color.dyn(0x1B8A5A, 0x25A06A)
    static let onPrimary = Color.white
    // Accents (same in both modes)
    static let sun = Color(hex: 0xE0A83A)
    static let terracotta = Color(hex: 0xC8643C)   // rust
    static let moss = Color(hex: 0x7FAE7A)         // sage
    static let sky = Color(hex: 0x4F8A9A)
    static let plum = Color(hex: 0x8A5A6B)

    static let avatarTints: [Color] = [terracotta, sky, plum, Color(hex: 0x4E8B5F), sun, Color(hex: 0x6B7FA6)]
    static let gradients: [(Color, Color)] = [
        (Color(hex: 0x1C4A36), Color(hex: 0x6FA27A)),
        (Color(hex: 0xE0A83A), Color(hex: 0xC8643C)),
        (Color(hex: 0x3E6B7A), Color(hex: 0x8DB58A)),
        (Color(hex: 0x6B4A3A), Color(hex: 0xC8643C)),
        (Color(hex: 0xB8C46A), Color(hex: 0x6FA27A)),
        (Color(hex: 0x2F5D50), Color(hex: 0xA8D5A2)),
    ]
}

// MARK: - Typography (Geist, bundled)

extension Font {
    static func app(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .heavy, .black: name = "Geist-ExtraBold"
        case .bold: name = "Geist-Bold"
        case .semibold: name = "Geist-SemiBold"
        case .medium: name = "Geist-Medium"
        default: name = "Geist-Regular"
        }
        return .custom(name, size: size)
    }
}

enum AppFonts {
    static func register() {
        for n in ["Regular", "Medium", "SemiBold", "Bold", "ExtraBold"] {
            if let url = Bundle.main.url(forResource: "Geist-\(n)", withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}


// MARK: - Shape and type scale (use these instead of loose numbers)

enum Radius {
    /// Big cards, photos and maps: events, offers, requests, community cards.
    static let card: CGFloat = 24
    /// Compact cards, buttons and tiles.
    static let compact: CGFloat = 16
    /// Text fields, search bars and small controls. Chips and pills are always capsules.
    static let field: CGFloat = 14
}

extension Font {
    /// Page title on detail and create screens.
    static let screenTitle = Font.app(26, .heavy)
    /// Section heading inside a screen.
    static let sectionTitle = Font.app(18, .bold)
    /// Title of a card.
    static let cardTitle = Font.app(17, .bold)
    /// Small caption above a form field.
    static let fieldLabel = Font.app(13, .bold)
}
