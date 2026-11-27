import Foundation

/// The seasons this app knows how to wear (`Season` is a show season). Others the Portal lists are ignored.
enum Holiday: String, CaseIterable, Sendable {
    case christmas, thanksgiving, halloween
}

/// The Portal's season gate, `GET /api/public/seasons`: which seasons are on and when.
/// `start`/`end` are inclusive `MM-DD` days in the device's local time; when several are in
/// window the first one in `priority` wins (Christmas beats Thanksgiving on Nov 29–30).
struct SeasonGate: Codable, Equatable, Sendable {
    struct Window: Codable, Equatable, Sendable {
        let id: String
        let start: String
        let end: String
    }

    let seasons: [Window]
    let priority: [String]

    init(seasons: [Window], priority: [String]) {
        self.seasons = seasons
        self.priority = priority
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        seasons = try container.decode([Window].self, forKey: .seasons)
        priority = try container.decodeIfPresent([String].self, forKey: .priority) ?? []
    }

    /// The season to show on `date`, or nil.
    func season(on date: Date, calendar: Calendar) -> Holiday? {
        let today = MonthDay(month: calendar.component(.month, from: date), day: calendar.component(.day, from: date))
        let open = seasons.filter { window in
            guard Holiday(rawValue: window.id) != nil,
                  let start = MonthDay(window.start), let end = MonthDay(window.end) else { return false }
            return start <= end ? (start <= today && today <= end) : (today >= start || today <= end)
        }
        let rank = { (id: String) in priority.firstIndex(of: id) ?? priority.count }
        return open.min { rank($0.id) < rank($1.id) }.flatMap { Holiday(rawValue: $0.id) }
    }
}

/// A day of the year, `MM-DD`.
private struct MonthDay: Comparable {
    let month: Int
    let day: Int

    init(month: Int, day: Int) {
        self.month = month
        self.day = day
    }

    init?(_ text: String) {
        let parts = text.split(separator: "-")
        guard parts.count == 2, parts.allSatisfy({ $0.count == 2 }),
              let month = Int(parts[0]), let day = Int(parts[1]),
              (1...12).contains(month), (1...31).contains(day) else { return nil }
        self.init(month: month, day: day)
    }

    static func < (lhs: MonthDay, rhs: MonthDay) -> Bool {
        (lhs.month, lhs.day) < (rhs.month, rhs.day)
    }
}

/// DEBUG launch argument `-InFocusSeason christmas|thanksgiving|halloween|off`.
enum SeasonOverride: Equatable, Sendable {
    case season(Holiday)
    case off

    init?(argument: String?) {
        guard let argument else { return nil }
        if argument == "off" {
            self = .off
        } else if let season = Holiday(rawValue: argument) {
            self = .season(season)
        } else {
            return nil
        }
    }

    static var launch: SeasonOverride? {
        #if DEBUG
        SeasonOverride(argument: UserDefaults.standard.string(forKey: "InFocusSeason"))
        #else
        nil
        #endif
    }
}
