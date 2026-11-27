import SwiftUI

/// The season's logos (`Wordmark<Season>`, `Mark<Season>`, rendered from the InFocus
/// Halloween / Thanksgiving / Christmas 2026 Packages by scripts/make-assets.swift).
/// Read when a view draws; the app redraws from the root when the season changes.
enum SeasonArt {
    static var wordmark: String { "Wordmark" + suffix }
    static var mark: String { "Mark" + suffix }

    private static var suffix: String { SeasonPalette.active?.rawValue.capitalized ?? "" }
}
