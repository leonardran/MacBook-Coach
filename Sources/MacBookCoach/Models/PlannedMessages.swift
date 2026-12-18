import Foundation

/// Een gepland appje: op een tijd vandaag stuurt de coach een WhatsApp-bericht
/// naar iemand, bijvoorbeeld om 12:00 "Kom je naar school".
struct PlannedMessage: Codable, Identifiable {
    var id: String
    /// Naam of (telefoon)nummer van de ontvanger.
    var recipient: String
    var text: String
    /// Minuten na middernacht (12:00 = 720).
    var minutes: Int
    /// De dag waarop het gepland is ("2026-12-16").
    var day: String
    /// `true` = de coach heeft het appje verstuurd.
    var sent: Bool

    init(
        id: String = UUID().uuidString,
        recipient: String,
        text: String,
        minutes: Int,
        day: String = TodayStats.todayKey(),
        sent: Bool = false
    ) {
        self.id = id
        self.recipient = recipient
        self.text = text
        self.minutes = minutes
        self.day = day
        self.sent = sent
    }

    private enum CodingKeys: String, CodingKey {
        case id, recipient, text, minutes, day, sent
    }

    /// Verdraagzaam bij het lezen: een oud messages.json mag de app niet breken.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        recipient = (try? c.decode(String.self, forKey: .recipient)) ?? ""
        text = (try? c.decode(String.self, forKey: .text)) ?? ""
        minutes = (try? c.decode(Int.self, forKey: .minutes)) ?? 0
        day = (try? c.decode(String.self, forKey: .day)) ?? TodayStats.todayKey()
        sent = (try? c.decode(Bool.self, forKey: .sent)) ?? false
    }

    /// "12:00 Maaren: Kom je naar school" voor de coach-zin.
    var line: String {
        "\(TodayTodos.clock(minutes)) \(recipient): \(text)"
    }
}

/// De geplande appjes van vandaag. Een appje van een eerdere dag gaat niet
/// meer af; bij een nieuwe dag vervalt de planning.
struct PlannedMessages: Codable {
    var day: String = TodayStats.todayKey()
    var items: [PlannedMessage] = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case day, items
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = (try? c.decode(String.self, forKey: .day)) ?? TodayStats.todayKey()
        items = (try? c.decode([PlannedMessage].self, forKey: .items)) ?? []
    }

    static func load() -> PlannedMessages {
        guard let data = try? Data(contentsOf: Paths.messagesFile),
              var plans = try? JSONDecoder().decode(PlannedMessages.self, from: data)
        else { return PlannedMessages() }
        if plans.day != TodayStats.todayKey() {
            plans.rollOver()
            plans.save()
        }
        return plans
    }

    func save() {
        Paths.ensure()
        guard let data = try? JSONEncoder().encode(self) else { return }
        try? data.write(to: Paths.messagesFile, options: .atomic)
    }

    /// Nieuwe dag: de planning van gisteren vervalt (die appjes zijn niet meer
    /// van vandaag).
    mutating func rollOver(day: String = TodayStats.todayKey()) {
        self.day = day
        items = items.filter { $0.day == day }
    }

    /// Zet een appje op de planning voor `day` (standaard vandaag).
    mutating func add(
        recipient: String,
        text: String,
        minutes: Int,
        day: String = TodayStats.todayKey()
    ) {
        items.append(PlannedMessage(recipient: recipient, text: text, minutes: minutes, day: day))
    }

    /// De appjes van vandaag die nu (of eerder vandaag) de deur uit moeten en
    /// nog niet verstuurd zijn. Op tijd gesorteerd.
    func due(now: Date = Date(), calendar: Calendar = .current) -> [PlannedMessage] {
        let key = TodayStats.todayKey(now)
        let parts = calendar.dateComponents([.hour, .minute], from: now)
        let current = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        return items
            .filter { !$0.sent && $0.day == key && $0.minutes <= current }
            .sorted { $0.minutes < $1.minutes }
    }

    mutating func markSent(id: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].sent = true
    }

    mutating func remove(id: String) {
        items.removeAll { $0.id == id }
    }

    /// Hoeveel appjes er vandaag nog op de planning staan.
    var openCount: Int {
        let today = TodayStats.todayKey()
        return items.filter { !$0.sent && $0.day == today }.count
    }
}
