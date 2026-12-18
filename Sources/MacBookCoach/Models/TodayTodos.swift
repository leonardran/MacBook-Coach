import Foundation

/// Eén regel op de lijst: wat je nog wilt doen, met een tijd als je die
/// erbij zet, en de dag waarvoor hij is.
struct TodoItem: Codable {
    var id: String
    var title: String
    /// Minuten na middernacht. `nil` = geen tijd.
    var minutes: Int?
    var done: Bool
    /// De dag waarvoor hij is (`yyyy-MM-dd`). `nil` = vandaag.
    var day: String?

    init(
        id: String = UUID().uuidString,
        title: String,
        minutes: Int? = nil,
        done: Bool = false,
        day: String? = nil
    ) {
        self.id = id
        self.title = title
        self.minutes = minutes
        self.done = done
        self.day = day
    }

    private enum CodingKeys: String, CodingKey {
        case id, title, minutes, done, day
    }

    /// Verdraagzaam bij het lezen: een oud todos.json mag de app niet breken.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        minutes = (try? c.decodeIfPresent(Int.self, forKey: .minutes)) ?? nil
        done = (try? c.decode(Bool.self, forKey: .done)) ?? false
        day = (try? c.decodeIfPresent(String.self, forKey: .day)) ?? nil
    }
}

/// De checklist: vandaag, morgen en verder vooruit. Wat je niet afvinkt
/// schuift mee naar de volgende dag, wat je afvinkt is klaar en verdwijnt.
struct TodayTodos: Codable {
    /// De dag van de lijst (`yyyy-MM-dd`).
    var day: String = TodayStats.todayKey()
    var items: [TodoItem] = []

    /// Een groep op de checklist: vandaag, morgen of een dag verder vooruit.
    struct Section {
        let title: String
        let isToday: Bool
        let items: [TodoItem]
    }

    init() {}

    private enum CodingKeys: String, CodingKey {
        case day, items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = (try? c.decode(String.self, forKey: .day)) ?? TodayStats.todayKey()
        items = (try? c.decode([TodoItem].self, forKey: .items)) ?? []
    }

    // MARK: - Bewaren

    static func load() -> TodayTodos {
        guard let data = try? Data(contentsOf: Paths.todosFile),
              var todos = try? JSONDecoder().decode(TodayTodos.self, from: data)
        else { return TodayTodos() }
        var changed = todos.migrateTitles()
        if todos.day != TodayStats.todayKey() {
            todos.rollOver()
            changed = true
        }
        if changed { todos.save() }
        return todos
    }

    func save() {
        Paths.ensure()
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: Paths.todosFile, options: .atomic)
    }

    /// Nieuwe dag: afgevinkte regels weg, de rest schuift mee. Wat voor
    /// vandaag (of eerder) stond is nu vandaag; morgen blijft morgen.
    mutating func rollOver(day: String = TodayStats.todayKey()) {
        self.day = day
        items = items.filter { !$0.done }
        for index in items.indices {
            if let due = items[index].day, due <= day {
                items[index].day = nil
            }
        }
    }

    /// Alleen de afgevinkte regels wissen, de rest blijft staan waar het staat.
    mutating func removeDone() {
        items = items.filter { !$0.done }
    }

    /// Oude regels hebben de datum in de titel ("wo 17 dec: Wiskunde").
    /// Die datum gaat naar `day` en de titel wordt weer gewoon.
    mutating func migrateTitles(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let today = calendar.startOfDay(for: now)
        var changed = false

        let todayPrefix = TodoImport.shortDate(today, calendar: calendar) + ":"
        for index in items.indices {
            let title = items[index].title
            guard title.lowercased().hasPrefix(todayPrefix) else { continue }
            let rest = String(title.dropFirst(todayPrefix.count))
                .trimmingCharacters(in: .whitespaces)
            guard !rest.isEmpty else { continue }
            items[index].title = rest
            changed = true
        }

        for offset in 1...21 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let prefix = TodoImport.shortDate(date, calendar: calendar) + ":"
            for index in items.indices where items[index].day == nil {
                let title = items[index].title
                guard title.lowercased().hasPrefix(prefix) else { continue }
                let rest = String(title.dropFirst(prefix.count))
                    .trimmingCharacters(in: .whitespaces)
                guard !rest.isEmpty else { continue }
                items[index].title = rest
                items[index].day = TodayTodos.dayKey(date, calendar: calendar)
                changed = true
            }
        }
        return changed
    }

    // MARK: - Overzicht

    /// Op tijd gesorteerd, en wat geen tijd heeft daarachter: de lijst leest
    /// als een dagplanning.
    var sortedItems: [TodoItem] {
        let timed = items.enumerated()
            .filter { $0.element.minutes != nil }
            .sorted { left, right in
                let a = left.element.minutes ?? 0
                let b = right.element.minutes ?? 0
                return a == b ? left.offset < right.offset : a < b
            }
            .map(\.element)
        return timed + items.filter { $0.minutes == nil }
    }

    /// De checklist in groepen: vandaag, morgen en dan per dag verder
    /// vooruit. Lege groepen vallen weg.
    func sections(today: String? = nil) -> [Section] {
        let current = today ?? day
        let sorted = sortedItems
        var result: [Section] = []

        let todayItems = sorted.filter { ($0.day ?? current) <= current }
        if !todayItems.isEmpty {
            result.append(Section(title: L.t("VANDAAG"), isToday: true, items: todayItems))
        }

        let futureDays = Array(Set(sorted.compactMap(\.day).filter { $0 > current })).sorted()
        for key in futureDays {
            let group = sorted.filter { $0.day == key }
            guard !group.isEmpty else { continue }
            result.append(Section(title: sectionTitle(for: key, today: current), isToday: false, items: group))
        }
        return result
    }

    /// "MORGEN" of "ZA 19 DEC" als kop boven een groep.
    func sectionTitle(for key: String, today: String? = nil) -> String {
        let current = today ?? day
        guard let date = Self.date(from: key, calendar: Self.dayCalendar),
              let todayDate = Self.date(from: current, calendar: Self.dayCalendar)
        else { return key.uppercased() }
        if let tomorrow = Self.dayCalendar.date(byAdding: .day, value: 1, to: todayDate),
           Self.dayKey(tomorrow, calendar: Self.dayCalendar) == key {
            return L.t("MORGEN")
        }
        return TodoImport.shortDate(date, calendar: Self.dayCalendar, locale: L.current.locale).uppercased()
    }

    /// Een kalender die alleen met hele dagen rekent (geen zomertijd-gedoe).
    private static let dayCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    var openCount: Int { items.filter { !$0.done }.count }
    var doneCount: Int { items.count - openCount }

    /// Nog open voor vandaag: dat is wat telt voor "lijst leeg".
    var todayOpenCount: Int {
        items.filter { !$0.done && ($0.day ?? day) <= day }.count
    }

    /// "2/5 klaar" voor de kop van de lijst.
    var summary: String {
        guard !items.isEmpty else { return "" }
        return L.f("%d/%d klaar", doneCount, items.count)
    }

    // MARK: - Dagen

    /// "2026-12-16"
    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: key)
    }

    // MARK: - Tijden

    /// "09:30"
    static func clock(_ minutes: Int) -> String {
        let clamped = min(max(minutes, 0), 24 * 60 - 1)
        return String(format: "%02d:%02d", clamped / 60, clamped % 60)
    }

    /// Leest "9:30", "09.30", "930", "9u30" of "9". `nil` als het geen tijd is.
    /// Leeg betekent: geen tijd.
    static func parse(_ text: String) -> Int? {
        let cleaned = text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "u", with: ":")
            .replacingOccurrences(of: ".", with: ":")
            .replacingOccurrences(of: ",", with: ":")
        guard !cleaned.isEmpty else { return nil }

        let parts = cleaned.split(separator: ":", omittingEmptySubsequences: false)
        switch parts.count {
        case 1:
            let digits = parts[0].filter(\.isNumber)
            guard !digits.isEmpty else { return nil }
            switch digits.count {
            case 1, 2:
                return time(hour: Int(digits), minute: 0)
            case 3:
                return time(hour: Int(digits.prefix(1)), minute: Int(digits.suffix(2)))
            case 4:
                return time(hour: Int(digits.prefix(2)), minute: Int(digits.suffix(2)))
            default:
                return nil
            }
        case 2:
            return time(hour: Int(parts[0].filter(\.isNumber)), minute: Int(parts[1].filter(\.isNumber)))
        default:
            return nil
        }
    }

    private static func time(hour: Int?, minute: Int?) -> Int? {
        guard let hour, let minute, hour >= 0, hour < 24, minute >= 0, minute < 60 else { return nil }
        return hour * 60 + minute
    }
}
