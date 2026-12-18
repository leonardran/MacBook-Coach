import Foundation

/// Wat er vandaag gepresteerd is. Wordt bij middernacht automatisch gereset.
struct TodayStats: Codable {
    var day: String = TodayStats.todayKey()
    var focusSeconds: Int = 0
    var completedTasks: Int = 0
    var breaks: Int = 0
    /// Hoe vaak de coach een afleidende app heeft tegengehouden.
    var blocked: Int = 0

    init() {}

    private enum CodingKeys: String, CodingKey {
        case day, focusSeconds, completedTasks, breaks, blocked
    }

    /// Verdraagzaam bij het lezen: een oude stats.json mag de app niet breken.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = (try? c.decode(String.self, forKey: .day)) ?? TodayStats.todayKey()
        focusSeconds = (try? c.decode(Int.self, forKey: .focusSeconds)) ?? 0
        completedTasks = (try? c.decode(Int.self, forKey: .completedTasks)) ?? 0
        breaks = (try? c.decode(Int.self, forKey: .breaks)) ?? 0
        blocked = (try? c.decode(Int.self, forKey: .blocked)) ?? 0
    }

    static func todayKey(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    static func load() -> TodayStats {
        guard let data = try? Data(contentsOf: Paths.statsFile),
              let stats = try? JSONDecoder().decode(TodayStats.self, from: data)
        else { return TodayStats() }
        return stats.day == todayKey() ? stats : TodayStats()
    }

    func save() {
        Paths.ensure()
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: Paths.statsFile, options: .atomic)
    }

    /// "1u 05m" of "42m" — voor het dashboard.
    static func duration(_ seconds: Int) -> String {
        let minutes = max(0, seconds) / 60
        if minutes < 60 { return L.f("%dm", minutes) }
        return L.f("%du %02dm", minutes / 60, minutes % 60)
    }

    static func clock(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}
