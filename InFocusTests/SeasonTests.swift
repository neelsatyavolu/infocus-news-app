import Testing
import Foundation
@testable import InFocus

/// The Portal's season gate (`GET /api/public/seasons`) and this device's season store.
@MainActor
struct SeasonTests {
    nonisolated static let portalReply = """
    { "data": {
      "seasons": [
        { "id": "halloween",    "start": "10-15", "end": "10-31" },
        { "id": "thanksgiving", "start": "11-01", "end": "11-30" },
        { "id": "christmas",    "start": "11-29", "end": "12-31" }
      ],
      "priority": ["christmas", "thanksgiving", "halloween"]
    } }
    """

    nonisolated static let gate = try! JSONDecoder().decode(Envelope<SeasonGate>.self, from: Data(portalReply.utf8)).data

    nonisolated static let pacific: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return calendar
    }()

    static func day(_ month: Int, _ day: Int, year: Int = 2026, hour: Int = 12, minute: Int = 0,
                    calendar: Calendar = pacific) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func season(_ month: Int, _ day: Int, year: Int = 2026) -> Holiday? {
        Self.gate.season(on: Self.day(month, day, year: year), calendar: Self.pacific)
    }

    // MARK: Decoding

    @Test func decodesThePortalReply() {
        #expect(Self.gate.seasons.map(\.id) == ["halloween", "thanksgiving", "christmas"])
        #expect(Self.gate.seasons[2] == SeasonGate.Window(id: "christmas", start: "11-29", end: "12-31"))
        #expect(Self.gate.priority == ["christmas", "thanksgiving", "halloween"])
    }

    @Test func decodesWithExtraFieldsAndNoPriority() throws {
        let json = #"{ "seasons": [{ "id": "halloween", "start": "10-15", "end": "10-31", "label": "Halloween" }], "v": 2 }"#
        let gate = try JSONDecoder().decode(SeasonGate.self, from: Data(json.utf8))
        #expect(gate.priority.isEmpty)
        #expect(gate.season(on: Self.day(10, 20), calendar: Self.pacific) == .halloween)
    }

    // MARK: Windows (inclusive, device-local)

    @Test func halloweenEdges() {
        #expect(season(10, 14) == nil)
        #expect(season(10, 15) == .halloween)
        #expect(season(10, 31) == .halloween)
        #expect(season(11, 1) == .thanksgiving)
    }

    @Test func christmasEndsWithTheYear() {
        #expect(season(12, 31) == .christmas)
        #expect(season(1, 1, year: 2027) == nil)
        #expect(Self.gate.season(on: Self.day(12, 31, hour: 23, minute: 59), calendar: Self.pacific) == .christmas)
        #expect(Self.gate.season(on: Self.day(1, 1, year: 2027, hour: 0, minute: 0), calendar: Self.pacific) == nil)
    }

    @Test func christmasWinsTheOverlap() {
        #expect(season(11, 28) == .thanksgiving)
        #expect(season(11, 29) == .christmas)
        #expect(season(11, 30) == .christmas)
        #expect(season(12, 1) == .christmas)
    }

    @Test func usesTheDevicesLocalDay() {
        // 11:30 PM Oct 14 in California is already Oct 15 in UTC.
        let lateOct14 = Self.day(10, 14, hour: 23, minute: 30)
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        #expect(Self.gate.season(on: lateOct14, calendar: Self.pacific) == nil)
        #expect(Self.gate.season(on: lateOct14, calendar: utc) == .halloween)
    }

    @Test func unknownIdsAreIgnored() throws {
        let json = """
        { "seasons": [
            { "id": "snowday", "start": "12-01", "end": "12-31" },
            { "id": "christmas", "start": "11-29", "end": "12-31" },
            { "id": "valentines", "start": "02-01", "end": "02-14" }
          ],
          "priority": ["snowday", "valentines", "christmas"] }
        """
        let gate = try JSONDecoder().decode(SeasonGate.self, from: Data(json.utf8))
        #expect(gate.season(on: Self.day(12, 25), calendar: Self.pacific) == .christmas)
        #expect(gate.season(on: Self.day(2, 2), calendar: Self.pacific) == nil)
    }

    @Test func onlyListedSeasonsTurnOn() throws {
        let json = #"{ "seasons": [{ "id": "halloween", "start": "10-15", "end": "10-31" }], "priority": ["christmas", "halloween"] }"#
        let gate = try JSONDecoder().decode(SeasonGate.self, from: Data(json.utf8))
        #expect(gate.season(on: Self.day(12, 25), calendar: Self.pacific) == nil)
        #expect(gate.season(on: Self.day(10, 31), calendar: Self.pacific) == .halloween)
    }

    @Test func badDatesAreSkipped() throws {
        let json = #"{ "seasons": [{ "id": "christmas", "start": "Dec 1", "end": "12-31" }, { "id": "halloween", "start": "10-15", "end": "13-01" }], "priority": [] }"#
        let gate = try JSONDecoder().decode(SeasonGate.self, from: Data(json.utf8))
        #expect(gate.season(on: Self.day(12, 25), calendar: Self.pacific) == nil)
        #expect(gate.season(on: Self.day(10, 20), calendar: Self.pacific) == nil)
    }

    @Test func windowsCanWrapTheNewYear() throws {
        let json = #"{ "seasons": [{ "id": "christmas", "start": "12-20", "end": "01-05" }], "priority": ["christmas"] }"#
        let gate = try JSONDecoder().decode(SeasonGate.self, from: Data(json.utf8))
        #expect(gate.season(on: Self.day(12, 19), calendar: Self.pacific) == nil)
        #expect(gate.season(on: Self.day(12, 31), calendar: Self.pacific) == .christmas)
        #expect(gate.season(on: Self.day(1, 5, year: 2027), calendar: Self.pacific) == .christmas)
        #expect(gate.season(on: Self.day(1, 6, year: 2027), calendar: Self.pacific) == nil)
    }

    // MARK: Store: fetching and caching

    private func defaults() -> UserDefaults {
        let name = "SeasonTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func store(_ defaults: UserDefaults, on date: Date, override: SeasonOverride? = nil,
                       fetch: @escaping @Sendable () async throws -> SeasonGate) -> SeasonStore {
        SeasonStore(defaults: defaults, calendar: Self.pacific, clock: { date }, fetch: fetch,
                    override: override, applyPalette: false)
    }

    @Test func noCacheAndNoPortalMeansNoSeason() async {
        let store = store(defaults(), on: Self.day(12, 25)) { throw APIError.server(status: 404, message: nil) }
        #expect(store.active == nil)
        await store.load()
        #expect(store.inSeason == nil)
        #expect(store.active == nil)
    }

    @Test func turnsOnFromTheReplyAndCachesIt() async {
        let defaults = defaults()
        let first = store(defaults, on: Self.day(12, 25)) { Self.gate }
        #expect(first.active == nil)
        await first.load()
        #expect(first.active == .christmas)

        // Next launch, offline: the cached reply still turns it on, before and after the failed fetch.
        let second = store(defaults, on: Self.day(12, 26)) { throw APIError.offline }
        #expect(second.active == .christmas)
        await second.load()
        #expect(second.active == .christmas)
    }

    @Test func aNewReplyReplacesTheCache() async {
        let defaults = defaults()
        await store(defaults, on: Self.day(12, 25)) { Self.gate }.load()
        let empty = SeasonGate(seasons: [], priority: [])
        let store = store(defaults, on: Self.day(12, 25)) { empty }
        #expect(store.active == .christmas)
        await store.load()
        #expect(store.active == nil)
        #expect(self.store(defaults, on: Self.day(12, 25)) { throw APIError.offline }.active == nil)
    }

    @Test func refreshFollowsTheClock() async {
        let defaults = defaults()
        let clock = Clock(Self.day(10, 31, hour: 23, minute: 59))
        let store = SeasonStore(defaults: defaults, calendar: Self.pacific, clock: { clock.now },
                                fetch: { Self.gate }, override: nil, applyPalette: false)
        await store.load()
        #expect(store.active == .halloween)
        clock.now = Self.day(11, 1, hour: 0, minute: 0)
        store.refresh()
        #expect(store.active == .thanksgiving)
    }

    @Test func themeSwitchTurnsItOffOnThisDevice() async {
        let defaults = defaults()
        let store = store(defaults, on: Self.day(11, 20)) { Self.gate }
        await store.load()
        store.themeOff = true
        #expect(store.inSeason == .thanksgiving)
        #expect(store.active == nil)
        #expect(self.store(defaults, on: Self.day(11, 20)) { Self.gate }.themeOff)
        store.themeOff = false
        #expect(store.active == .thanksgiving)
    }

    @Test func launchOverrideBeatsTheGate() async {
        let forced = store(defaults(), on: Self.day(3, 1), override: .season(.halloween)) { throw APIError.offline }
        #expect(forced.active == .halloween)
        let off = store(defaults(), on: Self.day(12, 25), override: .off) { Self.gate }
        await off.load()
        #expect(off.active == nil)
    }

    @Test func parsesTheLaunchArgument() {
        #expect(SeasonOverride(argument: "christmas") == .season(.christmas))
        #expect(SeasonOverride(argument: "off") == .off)
        #expect(SeasonOverride(argument: "easter") == nil)
        #expect(SeasonOverride(argument: nil) == nil)
    }

    @Test func nextMidnightIsTheStartOfTomorrow() {
        let midnight = SeasonStore.nextMidnight(after: Self.day(11, 28, hour: 21), calendar: Self.pacific)
        #expect(midnight == Self.day(11, 29, hour: 0))
    }
}

/// A clock a test can move.
private final class Clock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}
