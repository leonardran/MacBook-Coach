import AppKit

struct ActionOutcome {
    let title: String
    let message: String
    var state: CoachState = .good
    var sound: CoachAlert.Sound = .soft
}

/// Eén 1-klik actie. Nieuwe actie toevoegen = dit protocol implementeren en
/// het aan `CoachActions.all` hangen; menu en uitvoering regelen zichzelf.
protocol CoachAction {
    var id: String { get }
    var menuTitle: String { get }
    var detail: String { get }
    func perform(_ engine: CoachEngine) -> ActionOutcome
}

enum CoachActions {
    static let all: [CoachAction] = [
        FocusModeAction(),
        TidyFoldersAction(),
        CleanClipboardAction(),
        CheckupAction(),
        SetGoalAction(),
        WhatsAppAction(),
        OpenThingAction(),
        CloseAppsAction()
    ]

    static func action(id: String) -> CoachAction? {
        all.first { $0.id == id }
    }

    /// Voert een actie uit en toont het resultaat als coach-melding.
    static func run(id: String, engine: CoachEngine = .shared) {
        guard let action = action(id: id) else { return }
        let outcome = action.perform(engine)
        engine.say(outcome.message, flash: outcome.state, seconds: 14)
        CoachAlert.show(
            title: outcome.title,
            message: outcome.message,
            state: outcome.state,
            sound: outcome.sound
        )
    }

    // MARK: - Doel instellen

    /// Vraagt om het hoofddoel. Geeft `true` als er echt een doel gezet is.
    @discardableResult
    static func promptForGoal() -> Bool {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = L.t("Wat is je ene doel vandaag?")
        alert.informativeText = L.t("Eén zin. Hij blijft in de menubalk staan tot je hem afvinkt.")
        alert.alertStyle = .informational
        alert.addButton(withTitle: L.t("Zet doel"))
        alert.addButton(withTitle: L.t("Annuleren"))

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.placeholderString = L.t("Bijvoorbeeld: offerte afmaken")
        field.stringValue = CoachEngine.shared.goal
        field.font = CoachFont.mono(12)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return false }

        let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        CoachEngine.shared.setGoal(text)
        CoachAlert.show(
            title: L.t("DOEL GEZET"),
            message: text,
            state: .good,
            sound: .soft
        )
        return true
    }

    // MARK: - Eigen duur

    /// Vraagt om een duur in minuten: het getal staat klaar, typen en Enter.
    /// Een waarde buiten het bereik valt terug binnen het bereik. `nil` als
    /// je annuleert of geen getal typt.
    static func promptMinutes(
        _ title: String,
        _ question: String,
        value: Int,
        range: ClosedRange<Int>,
        start: (Int) -> Void
    ) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = L.f("%@ (%d–%d min)", question, range.lowerBound, range.upperBound)
        alert.alertStyle = .informational
        alert.addButton(withTitle: L.t("Start"))
        alert.addButton(withTitle: L.t("Annuleren"))

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 84, height: 24))
        field.stringValue = "\(value)"
        field.font = CoachFont.mono(12)
        field.alignment = .right
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        DispatchQueue.main.async { field.selectText(nil) }

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        guard let minutes = CoachEngine.minutes(from: field.stringValue, in: range) else {
            NSSound.beep()
            return
        }
        start(minutes)
    }

    // MARK: - Klembord, selectie of link naar de lijst

    /// Zet gekopieerde tekst (bijv. huiswerk uit Magister) als taken op de lijst.
    @discardableResult
    static func importClipboard(into engine: CoachEngine = .shared) -> TodoImport.Result? {
        guard let text = NSPasteboard.general.string(forType: .string) else {
            report(TodoImport.Result(), source: L.t("het klembord"), engine: engine, emptyClipboard: true)
            return nil
        }
        return importText(text, into: engine, source: L.t("het klembord"))
    }

    @discardableResult
    static func importText(
        _ text: String,
        into engine: CoachEngine = .shared,
        source: String? = nil
    ) -> TodoImport.Result {
        let result = engine.importTodos(text)
        report(result, source: source ?? L.t("de tekst"), engine: engine)
        return result
    }

    /// Meldt wat er van de import terechtkwam (ook voor het Services-menu).
    static func report(
        _ result: TodoImport.Result,
        source: String,
        engine: CoachEngine = .shared,
        emptyClipboard: Bool = false
    ) {
        if result.added > 0 {
            let tasks = result.added == 1 ? L.t("1 taak") : L.f("%d taken", result.added)
            let message = L.f("%@ van %@ op de lijst.", tasks, source)
            engine.say(message, flash: .good, seconds: 8)
            CoachAlert.show(title: L.t("OP DE LIJST"), message: message, state: .good, sound: .good)
            return
        }
        if result.duplicates > 0 {
            let message = L.t("Stond er al. Niet dubbel gezet.")
            engine.say(message)
            CoachAlert.show(title: L.t("AL OP DE LIJST"), message: message, state: .good, sound: .soft)
            return
        }
        let message: String
        if emptyClipboard {
            message = L.t("Klembord is leeg. Kopieer je huiswerk uit Magister of een andere app.")
        } else if source == L.t("het klembord") {
            message = L.t("Geen taak in de tekst. Kopieer je huiswerk uit Magister of een andere app.")
        } else {
            message = L.t("Er stond geen taak in om op de lijst te zetten.")
        }
        engine.say(L.t("Geen taak gevonden. Kopieer je huiswerk of selecteer het."))
        CoachAlert.show(title: L.t("GEEN TAAK GEZIEN"), message: message, state: .idle, sound: .soft)
    }

    // MARK: - Taak op de daglijst

    /// Vraagt om een regel voor de lijst van vandaag. Een tijd mag, hoeft niet.
    @discardableResult
    static func promptForTodo() -> Bool {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = L.t("Wat wil je nog doen vandaag?")
        alert.informativeText = L.t("Een tijd mag erbij (zoals 09:30), maar hoeft niet.")
        alert.alertStyle = .informational
        alert.addButton(withTitle: L.t("Op de lijst"))
        alert.addButton(withTitle: L.t("Annuleren"))

        let box = NSView(frame: NSRect(x: 0, y: 0, width: 320, height: 56))

        let title = NSTextField(frame: NSRect(x: 0, y: 32, width: 320, height: 24))
        title.placeholderString = L.t("Bijvoorbeeld: offerte afmaken")
        title.font = CoachFont.mono(12)

        let time = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        time.placeholderString = L.t("Tijd, bijvoorbeeld 09:30 (mag leeg)")
        time.font = CoachFont.mono(12)

        box.addSubview(title)
        box.addSubview(time)
        alert.accessoryView = box
        alert.window.initialFirstResponder = title

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn else { return false }

        let text = title.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        CoachEngine.shared.addTodo(text, timeText: time.stringValue)
        return true
    }
}
