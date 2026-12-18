import AppKit

/// Het hart van de app: status, Pomodoro-timer, dagcijfers en het doel.
/// Alle UI leest hieruit en ververst via `onChange`.
final class CoachEngine {
    static let shared = CoachEngine()

    enum Phase: String {
        case idle
        case working
        case breaking
    }

    private(set) var settings: Settings
    private(set) var today: TodayStats
    /// Wat er vandaag nog op de lijst staat.
    private(set) var todos: TodayTodos
    /// Geplande appjes (WhatsApp): op een tijd vandaag de deur uit.
    private(set) var plans: PlannedMessages

    private(set) var phase: Phase = .idle
    private(set) var remaining: Int = 0
    private(set) var phaseTotal: Int = 0

    private(set) var state: CoachState = .idle
    private(set) var coachLine: String = ""

    /// Wordt aangeroepen bij elke zichtbare verandering (1x per seconde).
    var onChange: (() -> Void)?
    /// Telt hoe vaak de instellingen veranderd zijn: het instellingenvenster
    /// kijkt hiermee of zijn velden nog kloppen.
    private(set) var settingsRevision = 0

    private var ticker: Timer?
    private var triggerCenter: TriggerCenter?
    private var focusBlocker: FocusBlocker?
    private var stateOverride: (state: CoachState, until: Date)?
    private var secondsSinceSave = 0
    private var started = false

    private init() {
        settings = Settings.load()
        today = TodayStats.load()
        todos = TodayTodos.load()
        plans = PlannedMessages.load()
        if settings.focusMinutes < 1 { settings.focusMinutes = 25 }
        if settings.breakMinutes < 1 { settings.breakMinutes = 5 }
        L.current = settings.language
        coachLine = CoachLines.line(for: .idle)
    }

    // MARK: - Levensloop

    func start() {
        guard !started else { return }
        started = true
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer

        let triggers = TriggerCenter(engine: self)
        triggers.start()
        triggerCenter = triggers

        let blocker = FocusBlocker(engine: self)
        blocker.start()
        focusBlocker = blocker

        refreshState()
        notify()
    }

    private func tick() {
        var visualChange = false

        if phase != .idle {
            remaining = max(0, remaining - 1)
            if phase == .working { today.focusSeconds += 1 }
            visualChange = true

            if remaining == 0 {
                finishPhase()
            }
            secondsSinceSave += 1
            if secondsSinceSave >= 20 { today.save(); secondsSinceSave = 0 }
        }

        // Nieuwe dag? Cijfers op nul, doel blijft staan.
        if today.day != TodayStats.todayKey() {
            today = TodayStats()
            today.save()
            visualChange = true
        }

        // Nieuwe dag op de lijst: afgevinkte regels weg, de rest schuift mee.
        if todos.day != TodayStats.todayKey() {
            todos.rollOver()
            todos.save()
            visualChange = true
        }
        // Nieuwe dag: de geplande appjes van gisteren vervallen.
        if plans.day != TodayStats.todayKey() {
            plans.rollOver()
            plans.save()
            visualChange = true
        }
        clearTodayPrefixFromTodos()
        deliverPlannedMessages(now: Date())

        let previous = state
        refreshState()
        if phase != .idle || previous != state { visualChange = true }
        if visualChange { notify() }
    }

    private func finishPhase() {
        switch phase {
        case .working:
            phase = .idle
            remaining = 0
            flash(.good, seconds: 15)
            coachLine = CoachLines.line(for: .focusFinished)
            CoachAlert.show(
                title: L.t("SESSIE KLAAR"),
                message: L.t("Timer op nul. Ga staan, drink water, kom terug."),
                state: .good,
                sound: .good
            )
        case .breaking:
            phase = .idle
            remaining = 0
            flash(.good, seconds: 10)
            coachLine = L.t("Pauze voorbij. Weer aan de bak.")
            CoachAlert.show(
                title: L.t("PAUZE VOORBIJ"),
                message: L.t("Stretch klaar? Focus-modus staat voor je klaar."),
                state: .good,
                sound: .good
            )
        case .idle:
            break
        }
    }

    // MARK: - Acties op de timer

    /// Leest een duur in minuten uit een veld, met de grenzen eromheen.
    /// `nil` als er geen getal staat.
    static func minutes(from text: String, in range: ClosedRange<Int>) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let value = Int(trimmed) else { return nil }
        return min(range.upperBound, max(range.lowerBound, value))
    }

    func startFocus(minutes: Int? = nil) {
        let minutes = max(1, minutes ?? settings.focusMinutes)
        phase = .working
        phaseTotal = minutes * 60
        remaining = phaseTotal
        clearOverride()
        coachLine = CoachLines.line(for: .focusStarted)
        refreshState()
        notify()
    }

    func startBreak(minutes: Int? = nil) {
        let minutes = max(1, minutes ?? settings.breakMinutes)
        phase = .breaking
        phaseTotal = minutes * 60
        remaining = phaseTotal
        today.breaks += 1
        today.save()
        clearOverride()
        coachLine = CoachLines.line(for: .breakStarted)
        refreshState()
        notify()
    }

    /// "Taak klaar": sessie stoppen en de taak aftellen.
    func completeTask() {
        phase = .idle
        remaining = 0
        today.completedTasks += 1
        today.save()
        flash(.good, seconds: 20)
        coachLine = CoachLines.line(for: .taskDone)
        refreshState()
        notify()
    }

    func stopTimer() {
        phase = .idle
        remaining = 0
        clearOverride()
        refreshState()
        notify()
    }

    // MARK: - Doel

    func setGoal(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        settings.goal = trimmed
        settings.goalSetAt = Date()
        settings.save()
        coachLine = CoachLines.line(for: .goalSet)
        flash(.good, seconds: 6)
        notify()
    }

    func completeGoal() {
        guard !settings.goal.isEmpty else { return }
        settings.goal = ""
        settings.goalSetAt = nil
        today.completedTasks += 1
        today.save()
        settings.save()
        coachLine = CoachLines.line(for: .goalDone)
        flash(.good, seconds: 20)
        notify()
    }

    var goal: String { settings.goal }

    // MARK: - Daglijst

    /// "morgen: Wiskunde leren" of "wo 17 dec: Wiskunde leren" zet hem op die
    /// dag; anders gewoon vandaag.
    func addTodo(_ title: String, timeText: String = "") {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let minutes = TodayTodos.parse(timeText)
        if let draft = TodoImport.parse(trimmed).first, let day = draft.day {
            todos.items.append(TodoItem(
                title: draft.title,
                minutes: minutes ?? draft.minutes,
                day: day
            ))
        } else {
            todos.items.append(TodoItem(title: trimmed, minutes: minutes))
        }
        todos.save()
        notify()
    }

    func toggleTodo(id: String) {
        guard let index = todos.items.firstIndex(where: { $0.id == id }) else { return }
        todos.items[index].done.toggle()
        todos.save()

        if todos.items[index].done {
            if todos.todayOpenCount == 0 {
                coachLine = L.t("Lijst leeg. Kijk eens aan, een echte werkdag.")
                flash(.good, seconds: 12)
            } else {
                coachLine = CoachLines.line(for: .taskDone)
                flash(.good, seconds: 6)
            }
        } else {
            notify()
        }
    }

    func renameTodo(id: String, title: String) {
        guard let index = todos.items.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            todos.items.remove(at: index)
        } else {
            todos.items[index].title = trimmed
        }
        todos.save()
        notify()
    }

    /// Leeg tekstveld = geen tijd. Onleesbare tekst laat de tijd staan zoals
    /// hij was; het veld springt dan terug.
    func retimeTodo(id: String, timeText: String) {
        guard let index = todos.items.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = timeText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            todos.items[index].minutes = nil
        } else if let minutes = TodayTodos.parse(trimmed) {
            todos.items[index].minutes = minutes
        } else {
            return
        }
        todos.save()
        notify()
    }

    func removeTodo(id: String) {
        guard let index = todos.items.firstIndex(where: { $0.id == id }) else { return }
        todos.items.remove(at: index)
        todos.save()
        notify()
    }

    func clearDoneTodos() {
        guard todos.doneCount > 0 else { return }
        todos.removeDone()
        todos.save()
        notify()
    }

    /// Zet gekopieerde huiswerktekst (Magister, notitie, selectie) als taken
    /// op de lijst. Wat er al op staat (ook afgevinkt) wordt overgeslagen.
    @discardableResult
    func importTodos(_ text: String) -> TodoImport.Result {
        importDrafts(TodoImport.parse(text))
    }

    /// Haalt oude datum-voorvoegsels uit de titels ("wo 17 dec: Wiskunde") en
    /// zet de dag op de regel, zodat hij onder MORGEN (of onder die dag) komt.
    @discardableResult
    func clearTodayPrefixFromTodos(now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let changed = todos.migrateTitles(now: now, calendar: calendar)
        if changed {
            todos.save()
            notify()
        }
        return changed
    }

    @discardableResult
    func importDrafts(_ drafts: [TodoImport.Draft]) -> TodoImport.Result {
        if todos.migrateTitles() {
            todos.save()
        }
        let (items, result) = TodoImport.merge(drafts, into: todos.items)
        if result.added > 0 {
            todos.items = items
            todos.save()
            notify()
        }
        return result
    }

    var openTodoCount: Int { todos.openCount }
    var todayOpenTodoCount: Int { todos.todayOpenCount }

    /// Laat de blokkade-waker kijken of er een afleidende app opgestart is.
    func sweepBlockingApps() {
        focusBlocker?.sweep()
    }

    /// De coach heeft net een app tegengehouden.
    func recordBlockedApp() {
        today.blocked += 1
        today.save()
        notify()
    }

    /// De coach heeft net tabbladen van tegengehouden websites gesloten.
    func recordBlockedTabs(_ count: Int) {
        guard count > 0 else { return }
        today.blocked += count
        today.save()
        notify()
    }

    // MARK: - Geplande appjes

    /// Zet een appje op de planning (vandaag, op een tijd).
    func planMessage(to recipient: String, text: String, minutes: Int) {
        let name = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !message.isEmpty else { return }
        plans.add(recipient: name, text: message, minutes: minutes)
        plans.save()
        notify()
    }

    func removePlan(id: String) {
        plans.remove(id: id)
        plans.save()
        notify()
    }

    /// Kijkt of er een gepland appje af moet: het gaat de deur uit en de coach
    /// zegt er iets van. Draait elke seconde, ook zonder timer.
    private func deliverPlannedMessages(now: Date = Date()) {
        let due = plans.due(now: now)
        guard !due.isEmpty else { return }
        for message in due {
            plans.markSent(id: message.id)
        }
        plans.save()
        for message in due {
            sendPlan(message)
        }
    }

    private func sendPlan(_ message: PlannedMessage) {
        let name = message.recipient
        let text = message.text
        WhatsApp.send(to: name, text: text) { [weak self] result in
            let extra: String
            if result.autoSent {
                extra = L.t("Verstuurd via WhatsApp.")
            } else if let hint = result.hint {
                extra = hint
            } else {
                extra = L.t("Open WhatsApp en druk op Enter.")
            }
            let title = result.autoSent ? L.t("APPJE VERSTUURD") : L.t("APPJE")
            self?.say(L.f("Appje naar %@. %@", name, extra), flash: .good, seconds: 10)
            CoachAlert.show(
                title: title,
                message: "\(name): \(text)\n\(extra)",
                state: .good,
                sound: .soft
            )
        }
    }

    // MARK: - Instellingen

    func updateSettings(_ mutate: (inout Settings) -> Void) {
        var copy = settings
        mutate(&copy)
        if copy.focusMinutes < 1 { copy.focusMinutes = 25 }
        if copy.breakMinutes < 1 { copy.breakMinutes = 5 }
        if copy.dailyGoalMinutes < 10 { copy.dailyGoalMinutes = 10 }
        let languageChanged = copy.language != settings.language
        settings = copy
        L.current = settings.language
        if languageChanged, stateOverride == nil {
            coachLine = CoachLines.line(for: state)
        }
        settings.save()
        settingsRevision += 1
        if phase == .idle { remaining = 0 }
        notify()
    }

    func reloadSettings() {
        let loaded = Settings.load()
        let languageChanged = loaded.language != settings.language
        settings = loaded
        L.current = settings.language
        if languageChanged, stateOverride == nil {
            coachLine = CoachLines.line(for: state)
        }
        settingsRevision += 1
        notify()
    }

    // MARK: - Status

    /// 0...100: focus-minuten van vandaag tegen het dagdoel.
    var productivityPercent: Int {
        let target = max(1, settings.dailyGoalMinutes) * 60
        let ratio = min(1.0, Double(today.focusSeconds) / Double(target))
        return Int((ratio * 100).rounded())
    }

    var productivityFraction: Double {
        let target = max(1, settings.dailyGoalMinutes) * 60
        return min(1.0, Double(today.focusSeconds) / Double(target))
    }

    /// Wat er in de menubalk komt: doel en/of de lopende timer.
    var menuBarTitle: String {
        var parts: [String] = []
        if !settings.goal.isEmpty {
            parts.append(shortGoal)
        }
        if phase != .idle {
            parts.append(TodayStats.clock(remaining))
        }
        return parts.joined(separator: "  ")
    }

    private var shortGoal: String {
        let goal = settings.goal
        if goal.count <= 24 { return goal }
        return String(goal.prefix(22)) + "…"
    }

    var phaseLabel: String {
        switch phase {
        case .idle: return L.t("TIMER GEPAUZEERD")
        case .working: return L.t("FOCUS-SESSIE")
        case .breaking: return L.t("PAUZE")
        }
    }

    // MARK: - Flits (tijdelijke stand, bv. ALARM of GOED BEZIG)

    func flash(_ state: CoachState, seconds: Int = 12) {
        stateOverride = (state, Date().addingTimeInterval(TimeInterval(seconds)))
        refreshState()
        notify()
    }

    private func clearOverride() {
        stateOverride = nil
    }

    /// Laat de coach iets zeggen zonder de stand te veranderen.
    func say(_ line: String, flash state: CoachState? = nil, seconds: Int = 12) {
        coachLine = line
        if let state { self.flash(state, seconds: seconds) }
        else { notify() }
    }

    private func refreshState() {
        var next: CoachState
        if let override = stateOverride, override.until > Date() {
            next = override.state
        } else {
            stateOverride = nil
            switch phase {
            case .working: next = .focus
            case .breaking: next = .pause
            case .idle: next = .idle
            }
        }

        if next != state {
            state = next
            if stateOverride == nil || coachLine.isEmpty {
                coachLine = CoachLines.line(for: next)
            }
        }
    }

    // MARK: - Opslaan

    func notify() {
        onChange?()
    }

    func persistNow() {
        today.save()
        settings.save()
        plans.save()
    }
}
