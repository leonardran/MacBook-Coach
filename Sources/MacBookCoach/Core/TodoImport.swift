import Foundation

/// Leest gekopieerde huiswerktekst (uit Magister, Somtoday, een notitie of een
/// appje van een klasgenoot) en maakt er regels voor de daglijst van.
enum TodoImport {
    struct Draft: Equatable {
        var title: String
        var minutes: Int?
        /// De dag waarvoor hij is (`yyyy-MM-dd`). `nil` = vandaag.
        var day: String? = nil
    }

    struct Result: Equatable {
        var added: Int = 0
        var duplicates: Int = 0
        var isEmpty: Bool { added == 0 && duplicates == 0 }
    }

    // MARK: - Van tekst naar regels

    /// Eén taak per regel. Herkent vakken, datums ("maandag 13 januari",
    /// "morgen", "13-01-2025"), tijden ("09:30") en opsommingstekens.
    static func parse(
        _ raw: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [Draft] {
        let cleaned = ClipboardService.cleanText(raw)
        guard !cleaned.isEmpty else { return [] }

        let lines = cleaned
            .split(separator: "\n", omittingEmptySubsequences: false)
            .flatMap { line in
                line.split(separator: "•").map { $0.trimmingCharacters(in: .whitespaces) }
            }

        var subject: String?
        var date: Date?
        var minutes: Int?
        var entries: [Entry] = []
        var seen = Set<String>()

        func addTask(_ rawTitle: String, due: Date?, subject: String?, minutes: Int?) {
            var title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { return }
            if let subject, !startsWith(subject, title) {
                title = "\(subject): \(title)"
            }
            let key = normalizedKey(title)
            guard !key.isEmpty, !seen.contains(key) else { return }
            seen.insert(key)
            entries.append(Entry(title: title, minutes: minutes, due: due))
        }

        for rawLine in lines {
            let line = stripBullet(rawLine)
            guard !line.isEmpty else { continue }
            let lower = line.lowercased()

            // "Huiswerk voor morgen:" of "Huiswerk: maandag 13 januari" is een kop.
            if isHeaderLine(line) {
                if let found = dateMatches(in: line, now: now, calendar: calendar, numeric: true).first {
                    date = found.date
                }
                subject = nil
                minutes = nil
                continue
            }

            // "Inleveren: maandag 13 januari" hoort bij de vorige taak.
            if let due = dueDate(in: line, now: now, calendar: calendar) {
                if due.remainder.isEmpty {
                    if let last = entries.indices.last {
                        entries[last].due = due.date
                    } else {
                        date = due.date
                    }
                } else {
                    addTask(due.remainder, due: due.date, subject: subject, minutes: nil)
                }
                continue
            }

            // "Toets: maandag 13 januari" is een taak met een datum erachter.
            if let found = titledDate(in: line, now: now, calendar: calendar) {
                addTask(found.title, due: found.date, subject: subject, minutes: minutes)
                continue
            }

            // Een datumregel ("maandag 13 januari", "morgen", "13-01").
            if let day = dateOnly(line, now: now, calendar: calendar) {
                date = day
                subject = nil
                minutes = nil
                continue
            }

            // Een tijdsregel ("09:30").
            if let time = timeOnly(line) {
                minutes = time
                continue
            }

            // Een vakregel ("Wiskunde", "Vak: Wiskunde").
            if let name = subjectOnly(line) {
                subject = name
                continue
            }

            if isJunk(lower) { continue }

            // Datum en tijd vooraan de regel ("12 jan: ...", "09:30 ...").
            var title = line
            var taskDue = date
            var taskMinutes = minutes

            if let found = leadingDate(in: title, now: now, calendar: calendar) {
                taskDue = found.date
                title = found.rest
            }
            if let found = leadingTime(in: title) {
                taskMinutes = found.minutes
                title = found.rest
            } else if let found = trailingTime(in: title) {
                taskMinutes = found.minutes
                title = found.rest
            }

            // "Wiskunde: § 4.2 opdracht 12" → vak onthouden voor regels eronder.
            if let inline = inlineSubject(in: title) {
                subject = inline
            }

            addTask(title, due: taskDue, subject: subject, minutes: taskMinutes)
        }

        let today = calendar.startOfDay(for: now)
        // De datum gaat niet in de titel maar in `day`: dan zet de checklist
        // hem onder MORGEN (of onder die dag). De titel blijft gewoon.
        return entries.compactMap { entry in
            let day = entry.due.map { calendar.startOfDay(for: $0) }
            let key = day.flatMap { $0 == today ? nil : TodayTodos.dayKey($0, calendar: calendar) }
            return entry.title.isEmpty ? nil : Draft(title: entry.title, minutes: entry.minutes, day: key)
        }
    }

    // MARK: - Samenvoegen met de lijst

    /// Voegt nieuwe regels toe aan de bestaande lijst en slaat titels over die
    /// er al op staan (ook afgevinkte).
    static func merge(_ drafts: [Draft], into items: [TodoItem]) -> ([TodoItem], Result) {
        var result = Result()
        var merged = items
        var seen = Set(items.map { normalizedKey($0.title) })

        for draft in drafts {
            let key = normalizedKey(draft.title)
            guard !key.isEmpty else { continue }
            if seen.contains(key) {
                result.duplicates += 1
                continue
            }
            seen.insert(key)
            merged.append(TodoItem(title: draft.title, minutes: draft.minutes, day: draft.day))
            result.added += 1
        }
        return (merged, result)
    }

    static func normalizedKey(_ title: String) -> String {
        title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    /// Zet een vak ervoor en de dag erbij (voor huiswerk uit Magister).
    static func withContext(
        _ drafts: [Draft],
        subject: String?,
        date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [Draft] {
        let today = calendar.startOfDay(for: now)
        let day = calendar.startOfDay(for: date)
        let key = day == today ? nil : TodayTodos.dayKey(day, calendar: calendar)
        return drafts.map { draft in
            var title = draft.title
            if let subject, !subject.trimmingCharacters(in: .whitespaces).isEmpty,
               !startsWith(subject, title) {
                title = "\(subject): \(title)"
            }
            return Draft(title: title, minutes: draft.minutes, day: draft.day ?? key)
        }
    }

    // MARK: - Links (macbookcoach://…)

    enum Link {
        case add(title: String, time: String)
        case importText(String)
        case importClipboard
    }

    /// Leest een `macbookcoach://`-link:
    /// - `macbookcoach://add?title=Wiskunde%20%C2%A74.2&time=09:30`
    /// - `macbookcoach://import?text=...`
    /// - `macbookcoach://import` (het klembord)
    static func link(_ url: URL) -> Link? {
        guard url.scheme?.lowercased() == "macbookcoach" else { return nil }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let host = (components?.host ?? url.host ?? "").lowercased()
        let path = (components?.path ?? url.path)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .lowercased()
        let route = host.isEmpty ? path : host
        let items = components?.queryItems ?? []

        func value(_ names: String...) -> String? {
            for name in names {
                if let item = items.first(where: { $0.name.lowercased() == name }),
                   let found = item.value,
                   !found.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return found
                }
            }
            return nil
        }

        switch route {
        case "add", "toevoegen", "todo":
            if let text = value("text", "tekst") { return .importText(text) }
            guard let title = value("title", "titel", "taak")?.trimmingCharacters(in: .whitespacesAndNewlines)
            else { return nil }
            let time = value("time", "tijd") ?? ""
            if title.contains(where: { $0.isNewline }) { return .importText(title) }
            return .add(title: title, time: time)
        case "import", "importeer", "paste", "plak":
            if let text = value("text", "tekst") { return .importText(text) }
            return .importClipboard
        case "clipboard", "klembord":
            return .importClipboard
        default:
            return nil
        }
    }

    // MARK: - Interne types

    private struct Entry {
        var title: String
        var minutes: Int?
        var due: Date?
    }

    private struct DateMatch {
        let date: Date
        let range: NSRange
    }

    // MARK: - Regels opschonen

    private static func stripBullet(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"^(?:[-–—•*·▪◦‣►▶→>]+|\[\s*[xX]?\s*\]|\d{1,2}[.)]|[a-zA-Z][.)])\s+"#
        if let range = firstRange(pattern, in: text) {
            text.removeSubrange(range)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let junk: Set<String> = [
        "magister", "magister 6", "magister to do", "magister to-do", "magister todo",
        "huiswerk", "huiswerk & toetsen", "huiswerk en toetsen", "huiswerk en toets",
        "mijn huiswerk", "alle huiswerk", "huiswerkoverzicht", "huiswerk overzicht",
        "toetsen", "toets", "toetsen & huiswerk", "toetsen en huiswerk",
        "agenda", "rooster", "cijfers", "berichten", "aanwezigheid", "profiel",
        "uitloggen", "inloggen", "dashboard", "home", "start", "overzicht",
        "deze week", "volgende week", "weekoverzicht", "week", "maand", "jaar",
        "geen huiswerk", "geen huiswerk gepland", "geen toetsen", "niets gepland", "niets",
        "bekijk alles", "bekijk meer", "meer tonen", "sluiten", "annuleren", "opslaan",
        "terug", "volgende", "vorige", "laden", "laden...", "zoeken", "filter",
        "vak", "vakken", "docent", "docenten", "les", "lessen", "lokaal", "tijd",
        "terug naar overzicht", "bekijk details", "toon details", "meer laden",
        "laad meer", "spring naar inhoud", "naar inhoud", "overslaan", "menu",
        "instellingen", "help", "contact", "privacy", "voorwaarden"
    ]

    private static func startsWithHeaderWord(_ lower: String) -> Bool {
        for word in ["huiswerk", "toetsen", "opdrachten", "planning", "agenda", "week"] {
            if lower.hasPrefix(word) { return true }
        }
        return false
    }

    private static func isHeaderLine(_ line: String) -> Bool {
        let lower = line.lowercased()
        guard startsWithHeaderWord(lower) else { return false }
        if line.hasSuffix(":") { return true }
        let word = ["huiswerk", "toetsen", "opdrachten", "planning", "agenda", "week"]
            .first { lower.hasPrefix($0) } ?? ""
        let rest = lower.dropFirst(word.count).trimmingCharacters(in: .whitespaces)
        if rest.hasPrefix(":") { return true }
        return rest.hasPrefix("voor ") || rest.hasPrefix("van ") || rest.hasPrefix("tot ")
    }

    private static func isJunk(_ lower: String) -> Bool {
        var text = lower.trimmingCharacters(in: .whitespacesAndNewlines)
        while text.hasSuffix(":") || text.hasSuffix(".") {
            text = String(text.dropLast()).trimmingCharacters(in: .whitespaces)
        }
        text = text.replacingOccurrences(of: #"\s*\(\d+\)$"#, with: "", options: .regularExpression)
        if junk.contains(text) { return true }
        for prefix in ["geen huiswerk", "geen toetsen", "niets gepland"] {
            if text == prefix || text.hasPrefix(prefix + " ") { return true }
        }
        let classPattern = #"^(?:week\s*\d+|(?:havo|vwo|vmbo|mavo|tl|kader|basis)\s*\S*\d\S*|klas\s*\S*\d\S*|leerjaar\s*\d+)$"#
        if text.range(of: classPattern, options: .regularExpression) != nil { return true }
        return false
    }

    // MARK: - Vakken

    private static let subjects: Set<String> = [
        "aardrijkskunde", "algemene natuurwetenschappen", "anw", "arabisch",
        "bedrijfseconomie", "beeldende vorming", "bewegen", "bewegingsonderwijs",
        "biologie", "burgerschap", "chinees", "ckv", "culturele en kunstzinnige vorming",
        "dans", "drama", "duits", "economie", "engels", "filosofie", "frans",
        "geschiedenis", "godsdienst", "grieks", "informatica", "italiaans",
        "joodse godsdienst", "kcv", "kunst", "kunst algemeen", "kunstgeschiedenis",
        "kv1", "kv2", "kv3", "latijn", "levensbeschouwing", "lichamelijke opvoeding",
        "lo", "maatschappijleer", "maatschappijwetenschappen", "management en organisatie",
        "m&o", "mens en maatschappij", "mens en natuur", "mentor", "mentoraat",
        "mentorles", "muziek", "nask", "nask1", "nask2", "na/sk",
        "natuur leven en technologie", "natuur leven technologie", "natuurkunde",
        "nederlands", "nlt", "o&o", "pools", "profielwerkstuk", "project", "pws",
        "rekenen", "russisch", "scheikunde", "slc", "spaans", "spelling", "sport",
        "stage", "taal", "techniek", "tekenen", "turks", "wiskunde", "wiskunde a",
        "wiskunde b", "wiskunde c", "wiskunde d", "wiskunde a/b", "wiskunde b/d",
        "wiskunde ac", "wiskunde ab", "grieks en latijn", "klassieke talen",
        "science", "science & technology", "technologie", "onderzoeken", "ontwerpen",
        "programmeren", "software development", "applicatieontwikkeling",
        "netwerkbeheer", "vormgeving", "beeld en media", "media", "filosofie en ethiek",
        "maatschappij", "politiek", "rechten", "psychologie", "godsdienst en levensbeschouwing"
    ]

    private static let subjectKeysByLength: [String] = subjects.sorted { $0.count > $1.count }

    private static func subjectKey(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: ":", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    private static func subjectOnly(_ line: String) -> String? {
        var name = line.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasSuffix(":") || name.hasSuffix(".") {
            name = String(name.dropLast()).trimmingCharacters(in: .whitespaces)
        }
        let lower = name.lowercased()
        for prefix in ["vak:", "vak :", "vak -", "vak "] {
            if lower.hasPrefix(prefix) {
                name = String(name.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                while name.hasSuffix(":") || name.hasSuffix(".") {
                    name = String(name.dropLast()).trimmingCharacters(in: .whitespaces)
                }
                break
            }
        }
        guard !name.isEmpty, name.count <= 40 else { return nil }
        guard !name.contains(where: { $0.isNumber }) else { return nil }
        guard subjects.contains(subjectKey(name)) else { return nil }
        return name
    }

    private static func inlineSubject(in line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        for key in subjectKeysByLength {
            guard lower.hasPrefix(key) else { continue }
            let index = lower.index(lower.startIndex, offsetBy: key.count)
            guard index < lower.endIndex else { return nil }
            let next = lower[index]
            guard next == ":" || next.isWhitespace || next == "-" || next == "&" else { continue }
            return String(trimmed.prefix(key.count))
        }
        return nil
    }

    private static func startsWith(_ subject: String, _ title: String) -> Bool {
        let key = normalizedKey(subject)
        let text = normalizedKey(title)
        guard !key.isEmpty else { return true }
        if text == key { return true }
        guard text.hasPrefix(key) else { return false }
        let index = text.index(text.startIndex, offsetBy: key.count)
        let next = text[index]
        return !(next.isLetter || next.isNumber)
    }

    // MARK: - Datums

    private static let dayMonthPattern =
        #"(?<!\d)(\d{1,2})\s+(januari|februari|maart|april|mei|juni|juli|augustus|september|oktober|november|december|jan|feb|mrt|mar|apr|jun|jul|aug|sep|sept|okt|nov|dec)\.?(?:\s+(\d{4}|\d{2})(?!\s*:))?(?!\d)"#

    private static let numericDatePattern =
        #"(?<!\d)(\d{1,2})[-/](\d{1,2})(?:[-/](\d{2,4}))?(?!\d)"#

    private static let relativePattern =
        #"\b(overmorgen|eergisteren|gisteren|vanavond|vanochtend|morgenvroeg|morgen|vandaag)\b"#

    private static let relativeDaysPattern =
        #"\bover\s+(\d{1,2})\s+(dag|dagen|week|weken)\b"#

    private static let weekdayPattern =
        #"\b(maandag|dinsdag|woensdag|donderdag|vrijdag|zaterdag|zondag|ma|di|wo|do|vr|za|zo)\b\.?"#

    private static let duePrefixPattern =
        #"^(?:inleveren|inleverdatum|deadline|uiterlijk|datum|af\s+voor|klaar\s+voor)\b"#

    private static let monthNumbers: [String: Int] = [
        "januari": 1, "jan": 1, "februari": 2, "feb": 2, "maart": 3, "mrt": 3, "mar": 3,
        "april": 4, "apr": 4, "mei": 5, "juni": 6, "jun": 6, "juli": 7, "jul": 7,
        "augustus": 8, "aug": 8, "september": 9, "sep": 9, "sept": 9,
        "oktober": 10, "okt": 10, "november": 11, "nov": 11, "december": 12, "dec": 12
    ]

    private static let weekdayNumbers: [String: Int] = [
        "zondag": 1, "maandag": 2, "dinsdag": 3, "woensdag": 4, "donderdag": 5,
        "vrijdag": 6, "zaterdag": 7, "zo": 1, "ma": 2, "di": 3, "wo": 4, "do": 5,
        "vr": 6, "za": 7
    ]

    private static let relativeWords: Set<String> = [
        "vandaag", "vanavond", "vanochtend", "morgen", "morgenvroeg", "overmorgen",
        "gisteren", "eergisteren", "over"
    ]

    private static let fillerWords: Set<String> = [
        "op", "de", "het", "een", "en", "tot", "van", "voor", "naar", "om", "uur",
        "datum", "deadline", "inleveren", "inleverdatum", "uiterlijk", "week",
        "weeknummer", "dag", "deze", "volgende", "komende", "aanstaande", "eind",
        "begin", "rond", "circa"
    ]

    private static func dateMatches(
        in text: String,
        now: Date,
        calendar: Calendar,
        numeric: Bool
    ) -> [DateMatch] {
        var result: [DateMatch] = []
        let today = calendar.startOfDay(for: now)

        for m in matches(dayMonthPattern, in: text) {
            guard let day = intGroup(m, 1, text),
                  let monthName = group(m, 2, text),
                  let month = monthNumbers[monthName.lowercased()] else { continue }
            var year = calendar.component(.year, from: now)
            var explicitYear = false
            if let y = intGroup(m, 3, text) {
                year = normalizeYear(y)
                explicitYear = true
            }
            if let date = makeDate(
                year: year, month: month, day: day,
                now: today, calendar: calendar, explicitYear: explicitYear
            ) {
                result.append(DateMatch(date: date, range: m.range))
            }
        }

        if numeric {
            for m in matches(numericDatePattern, in: text) {
                guard let day = intGroup(m, 1, text),
                      let month = intGroup(m, 2, text) else { continue }
                var year = calendar.component(.year, from: now)
                var explicitYear = false
                if let y = intGroup(m, 3, text) {
                    year = normalizeYear(y)
                    explicitYear = true
                }
                if let date = makeDate(
                    year: year, month: month, day: day,
                    now: today, calendar: calendar, explicitYear: explicitYear
                ) {
                    result.append(DateMatch(date: date, range: m.range))
                }
            }
        }

        for m in matches(relativePattern, in: text) {
            guard let word = group(m, 1, text)?.lowercased() else { continue }
            let offset: Int
            switch word {
            case "overmorgen": offset = 2
            case "morgen", "morgenvroeg": offset = 1
            case "gisteren": offset = -1
            case "eergisteren": offset = -2
            default: offset = 0
            }
            if let date = calendar.date(byAdding: .day, value: offset, to: today) {
                result.append(DateMatch(date: calendar.startOfDay(for: date), range: m.range))
            }
        }

        for m in matches(relativeDaysPattern, in: text) {
            guard let count = intGroup(m, 1, text),
                  let unit = group(m, 2, text)?.lowercased() else { continue }
            let days = unit.hasPrefix("week") ? count * 7 : count
            if let date = calendar.date(byAdding: .day, value: days, to: today) {
                result.append(DateMatch(date: calendar.startOfDay(for: date), range: m.range))
            }
        }

        return result.sorted { $0.range.location < $1.range.location }
    }

    private static func normalizeYear(_ year: Int) -> Int {
        year < 100 ? year + 2000 : year
    }

    private static func makeDate(
        year: Int,
        month: Int,
        day: Int,
        now: Date,
        calendar: Calendar,
        explicitYear: Bool
    ) -> Date? {
        func build(_ y: Int) -> Date? {
            var components = DateComponents()
            components.year = y
            components.month = month
            components.day = day
            guard let date = calendar.date(from: components),
                  calendar.component(.year, from: date) == y,
                  calendar.component(.month, from: date) == month,
                  calendar.component(.day, from: date) == day
            else { return nil }
            return calendar.startOfDay(for: date)
        }

        if explicitYear { return build(year) }
        guard var date = build(year) else { return nil }
        let cutoff = calendar.date(byAdding: .day, value: -30, to: now) ?? now
        if date < cutoff, let next = build(year + 1) {
            date = next
        }
        return date
    }

    private static func nextWeekday(_ weekday: Int, from now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        let current = calendar.component(.weekday, from: today)
        let delta = (weekday - current + 7) % 7
        return calendar.date(byAdding: .day, value: delta, to: today) ?? today
    }

    private static func dateOnly(_ line: String, now: Date, calendar: Calendar) -> Date? {
        let candidates = dateMatches(in: line, now: now, calendar: calendar, numeric: true)
        for candidate in candidates {
            let rest = removing(candidate.range, from: line)
            if isFiller(rest) { return candidate.date }
        }

        for m in matches(weekdayPattern, in: line) {
            guard let word = group(m, 1, line)?.lowercased(),
                  let weekday = weekdayNumbers[word] else { continue }
            let rest = removing(m.range, from: line)
            if isFiller(rest) {
                return nextWeekday(weekday, from: now, calendar: calendar)
            }
        }
        return nil
    }

    private static func isFiller(_ text: String) -> Bool {
        let lower = text.lowercased()
            .replacingOccurrences(of: #"t\s*/\s*m"#, with: " ", options: .regularExpression)
        let tokens = lower
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
        for token in tokens {
            if token.allSatisfy({ $0.isNumber }) { return false }
            if fillerWords.contains(token) { continue }
            if relativeWords.contains(token) { continue }
            if weekdayNumbers[token] != nil { continue }
            if monthNumbers[token] != nil { continue }
            return false
        }
        return true
    }

    private static func dueDate(
        in line: String,
        now: Date,
        calendar: Calendar
    ) -> (date: Date, remainder: String)? {
        guard let prefix = firstRange(duePrefixPattern, in: line) else { return nil }
        let rest = String(line[prefix.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        let candidates = dateMatches(in: rest, now: now, calendar: calendar, numeric: true)
        guard let candidate = candidates.first else { return nil }

        var remainder = removing(candidate.range, from: rest)
        remainder = tidyRemainder(remainder)
        if isFiller(remainder) { remainder = "" }
        return (candidate.date, remainder)
    }

    private static func leadingDate(
        in line: String,
        now: Date,
        calendar: Calendar
    ) -> (date: Date, rest: String)? {
        let candidates = dateMatches(in: line, now: now, calendar: calendar, numeric: true)
        let weekdayOnly = #"^(?:(?:maandag|dinsdag|woensdag|donderdag|vrijdag|zaterdag|zondag|ma|di|wo|do|vr|za|zo)\.?)?$"#
        for candidate in candidates {
            guard let range = Range(candidate.range, in: line) else { continue }
            let before = String(line[..<range.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard before.range(of: weekdayOnly, options: [.regularExpression, .caseInsensitive]) != nil
            else { continue }
            let after = String(line[range.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let first = after.first, ":-–—|".contains(first) else { continue }
            let rest = after.dropFirst().trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rest.isEmpty else { continue }
            return (candidate.date, rest)
        }
        return nil
    }

    /// "Toets: maandag 13 januari" of "Verslag: 16-01-2026".
    private static func titledDate(
        in line: String,
        now: Date,
        calendar: Calendar
    ) -> (title: String, date: Date)? {
        guard let colon = line.firstIndex(of: ":") else { return nil }
        let head = String(line[..<colon]).trimmingCharacters(in: .whitespacesAndNewlines)
        let tail = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !head.isEmpty, head.count <= 40, head.split(separator: " ").count <= 5 else { return nil }
        guard let date = dateOnly(tail, now: now, calendar: calendar) else { return nil }
        return (head, date)
    }

    private static func tidyRemainder(_ text: String) -> String {
        let edges = CharacterSet(charactersIn: " \t\n:-–—.,;|")
        var value = text.trimmingCharacters(in: edges)
        let leading = ["op", "voor", "om", "de", "het", "in", "te", "van"]
        let trailing = ["op", "voor", "om", "de", "het", "in", "te", "van"]
        var changed = true
        while changed {
            changed = false
            let lower = value.lowercased()
            for word in leading {
                if lower == word {
                    value = ""
                    changed = true
                    break
                }
                if lower.hasPrefix(word + " ") {
                    value = String(value.dropFirst(word.count)).trimmingCharacters(in: edges)
                    changed = true
                    break
                }
            }
            if changed { continue }
            let lowerTail = value.lowercased()
            for word in trailing where lowerTail.hasSuffix(" " + word) {
                value = String(value.dropLast(word.count)).trimmingCharacters(in: edges)
                changed = true
                break
            }
            if changed { continue }
            let trimmed = value.trimmingCharacters(in: edges)
            if trimmed != value {
                value = trimmed
                changed = true
            }
        }
        return value
    }

    static func shortDate(
        _ date: Date,
        calendar: Calendar,
        locale: Locale = Locale(identifier: "nl_NL")
    ) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEE d MMM"
        return formatter.string(from: date)
            .lowercased()
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Tijden

    private static let timeOnlyPattern = #"^(?:om\s+)?(\d{1,2})\s*[:.u]\s*(\d{2})(?:\s*uur)?$"#
    private static let hourOnlyPattern = #"^(\d{1,2})\s*uur$"#
    private static let leadingTimePattern =
        #"^(?:om\s+)?(\d{1,2})\s*[:.u]\s*(\d{2})(?:\s*uur)?\s*[-–—:|]?\s+(.+)$"#
    private static let trailingTimePattern =
        #"^(.+?)\s+om\s+(\d{1,2})\s*[:.]\s*(\d{2})(?:\s*uur)?$"#

    private static func clockTime(hour: Int, minute: Int) -> Int? {
        guard hour >= 0, hour < 24, minute >= 0, minute < 60 else { return nil }
        return hour * 60 + minute
    }

    private static func timeOnly(_ line: String) -> Int? {
        if let m = firstMatch(timeOnlyPattern, in: line),
           let hour = intGroup(m, 1, line),
           let minute = intGroup(m, 2, line) {
            return clockTime(hour: hour, minute: minute)
        }
        if let m = firstMatch(hourOnlyPattern, in: line),
           let hour = intGroup(m, 1, line) {
            return clockTime(hour: hour, minute: 0)
        }
        return nil
    }

    private static func leadingTime(in line: String) -> (minutes: Int, rest: String)? {
        guard let m = firstMatch(leadingTimePattern, in: line),
              let hour = intGroup(m, 1, line),
              let minute = intGroup(m, 2, line),
              let minutes = clockTime(hour: hour, minute: minute),
              let rest = group(m, 3, line)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rest.isEmpty
        else { return nil }
        return (minutes, rest)
    }

    private static func trailingTime(in line: String) -> (minutes: Int, rest: String)? {
        guard let m = firstMatch(trailingTimePattern, in: line),
              let hour = intGroup(m, 2, line),
              let minute = intGroup(m, 3, line),
              let minutes = clockTime(hour: hour, minute: minute),
              let rest = group(m, 1, line)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rest.isEmpty
        else { return nil }
        return (minutes, rest)
    }

    // MARK: - Regex-hulpjes

    private static func matches(_ pattern: String, in text: String) -> [NSTextCheckingResult] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: range)
    }

    private static func firstMatch(_ pattern: String, in text: String) -> NSTextCheckingResult? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, range: range)
    }

    private static func firstRange(_ pattern: String, in text: String) -> Range<String.Index>? {
        guard let match = firstMatch(pattern, in: text) else { return nil }
        return Range(match.range, in: text)
    }

    private static func group(_ match: NSTextCheckingResult, _ index: Int, _ text: String) -> String? {
        guard match.numberOfRanges > index else { return nil }
        let range = match.range(at: index)
        guard range.location != NSNotFound, let found = Range(range, in: text) else { return nil }
        return String(text[found])
    }

    private static func intGroup(_ match: NSTextCheckingResult, _ index: Int, _ text: String) -> Int? {
        guard let value = group(match, index, text) else { return nil }
        return Int(value)
    }

    private static func removing(_ range: NSRange, from text: String) -> String {
        guard let found = Range(range, in: text) else { return text }
        return String(text[..<found.lowerBound]) + String(text[found.upperBound...])
    }
}
