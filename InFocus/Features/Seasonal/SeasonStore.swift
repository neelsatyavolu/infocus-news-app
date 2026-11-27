import Foundation
import Observation

/// Which season this device wears today. Only seasons the Portal lists turn on: the last good
/// reply is kept in UserDefaults and used when the Portal can't be reached; with no reply ever,
/// there's no season. Each device can turn the theme off (Settings → Appearance).
/// Setting `active` also flips `SeasonPalette`, which Brand's colors read.
@MainActor @Observable
final class SeasonStore {
    static let shared = SeasonStore()

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let clock: () -> Date
    private let fetch: @Sendable () async throws -> SeasonGate
    private let override: SeasonOverride?
    private let applyPalette: Bool
    private var gate: SeasonGate?

    /// What the Portal says today (or the launch override).
    private(set) var inSeason: Holiday?
    /// What the app shows: `inSeason`, unless this device turned the theme off.
    private(set) var active: Holiday?

    var themeOff: Bool {
        didSet {
            defaults.set(themeOff, forKey: Keys.themeOff)
            refresh()
        }
    }

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current, clock: @escaping () -> Date = Date.init,
         fetch: @escaping @Sendable () async throws -> SeasonGate = { try await PortalClient.shared.seasons() },
         override: SeasonOverride? = .launch, applyPalette: Bool = true) {
        self.defaults = defaults
        self.calendar = calendar
        self.clock = clock
        self.fetch = fetch
        self.override = override
        self.applyPalette = applyPalette
        themeOff = defaults.bool(forKey: Keys.themeOff)
        gate = defaults.data(forKey: Keys.gate).flatMap { try? JSONDecoder().decode(SeasonGate.self, from: $0) }
        refresh()
    }

    /// Asks the Portal again; keeps the cached reply when it can't.
    func load() async {
        do {
            let fresh = try await fetch()
            gate = fresh
            if let data = try? JSONEncoder().encode(fresh) { defaults.set(data, forKey: Keys.gate) }
        } catch {
            // Offline, not deployed yet (404) or a bad reply: the cached reply (or none) stands.
        }
        refresh()
    }

    /// Re-reads the date. Call on becoming active, at local midnight and when the clock changes.
    func refresh() {
        switch override {
        case .season(let season): inSeason = season
        case .off: inSeason = nil
        case nil: inSeason = gate?.season(on: clock(), calendar: calendar)
        }
        let shown = themeOff ? nil : inSeason
        if shown != active { active = shown }
        if applyPalette { SeasonPalette.set(shown) }
    }

    /// The next local midnight after `now`, when a season can start or end.
    nonisolated static func nextMidnight(after now: Date, calendar: Calendar = .current) -> Date {
        calendar.nextDate(after: now, matching: DateComponents(hour: 0, minute: 0, second: 0),
                          matchingPolicy: .nextTime) ?? now.addingTimeInterval(86_400)
    }

    enum Keys {
        static let gate = "season.gate"
        static let themeOff = "season.themeOff"
    }
}
