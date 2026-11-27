import SwiftUI
import UIKit
import os

/// The season's brand colors, from the Portal's `:root.halloween`, `:root.thanksgiving` and
/// `:root.christmas` (app/globals.css). Each swaps the three brand roles; Ink, Soft White,
/// surfaces and Lexend stay. `SeasonStore` sets the active season; Brand's colors read it every
/// time they resolve.
enum SeasonPalette {
    /// A brand color for dark and light appearance.
    struct Tone: Sendable {
        let dark: UInt32
        let light: UInt32

        init(dark: UInt32, light: UInt32) {
            self.dark = dark
            self.light = light
        }

        init(_ both: UInt32) {
            self.init(dark: both, light: both)
        }
    }

    /// The three roles a season swaps (Brand.fill, Brand.green, Brand.recordRed).
    struct Roles: Sendable {
        /// Buttons and active states.
        let fill: Tone
        let fillPressed: Tone
        /// Text, links, icons and small marks.
        let mark: Tone
        /// The LIVE dot.
        let live: Tone
    }

    private static let state = OSAllocatedUnfairLock<Holiday?>(initialState: nil)

    static var active: Holiday? { state.withLock { $0 } }

    static func set(_ season: Holiday?) {
        state.withLock { $0 = season }
    }

    static func roles(for season: Holiday) -> Roles {
        switch season {
        case .halloween:
            // Pumpkin on dark, Deep Pumpkin fills, Witch Purple for the LIVE dot.
            Roles(fill: Tone(0xB4440A), fillPressed: Tone(dark: 0xC24E10, light: 0x8F3507),
                  mark: Tone(dark: 0xFF7A1A, light: 0xB4440A), live: Tone(0x9B5CFF))
        case .thanksgiving:
            // Harvest Gold on dark, Maple fills, Cranberry for the LIVE dot.
            Roles(fill: Tone(0xA4471C), fillPressed: Tone(dark: 0xB55322, light: 0x8A3B14),
                  mark: Tone(dark: 0xF2A93B, light: 0x9A4A10), live: Tone(0xC23A52))
        case .christmas:
            // Holly Green on dark, Deep Holly fills, Scarlet for the LIVE dot.
            Roles(fill: Tone(0x0A6B3C), fillPressed: Tone(dark: 0x0D7C46, light: 0x08552F),
                  mark: Tone(dark: 0x23A05C, light: 0x0A6B3C), live: Tone(dark: 0xD42B2B, light: 0xC42020))
        }
    }
}

extension Color {
    /// `normal` most of the year; the active season's `role` while one is on.
    static func seasonal(_ normal: SeasonPalette.Tone, alpha: Double = 1,
                         _ role: @escaping @Sendable (SeasonPalette.Roles) -> SeasonPalette.Tone) -> Color {
        Color(uiColor: UIColor { traits in
            let tone = SeasonPalette.active.map { role(SeasonPalette.roles(for: $0)) } ?? normal
            return UIColor(hex: traits.userInterfaceStyle == .dark ? tone.dark : tone.light, alpha: alpha)
        })
    }
}
