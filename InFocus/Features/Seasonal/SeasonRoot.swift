import SwiftUI
import UIKit

extension View {
    /// The season at the app's root: asks the Portal on launch and on coming back, re-reads the
    /// date at local midnight and when the clock changes, and redraws everything in the season's
    /// colors when it starts, ends or is turned off.
    func seasonalTheme(_ season: SeasonStore) -> some View { modifier(SeasonRoot(season: season)) }
}

private struct SeasonRoot: ViewModifier {
    let season: SeasonStore
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            // Brand's colors and SeasonArt read the season when they draw, so a new identity redraws them all.
            .id(season.active)
            .environment(season)
            .task { await refreshAtMidnight() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
                season.refresh()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await season.load() } }
            }
            .onChange(of: season.active) { _, _ in redrawUIKit() }
    }

    private func refreshAtMidnight() async {
        while !Task.isCancelled {
            let midnight = SeasonStore.nextMidnight(after: Date())
            try? await Task.sleep(for: .seconds(max(1, midnight.timeIntervalSinceNow + 1)))
            season.refresh()
        }
    }

    /// UIKit pieces (tab bar, switches) that resolved a Brand color before the change pick up the new one.
    private func redrawUIKit() {
        for scene in UIApplication.shared.connectedScenes {
            for window in (scene as? UIWindowScene)?.windows ?? [] {
                window.tintAdjustmentMode = .dimmed
                window.tintAdjustmentMode = .automatic
                window.setNeedsLayout()
            }
        }
    }
}
