import AppKit
import Contacts

/// Plant een appje via WhatsApp: op een tijd vandaag (of meteen) stuurt de
/// coach een bericht naar iemand, bijvoorbeeld om 12:00 "Kom je naar school".
/// Staat de tijd er niet bij, dan gaat het appje meteen de deur uit.
struct WhatsAppAction: CoachAction {
    let id = "whatsapp"
    let menuTitle = L.t("Appje plannen…")
    let detail = L.t("Stuur vandaag om een tijd een WhatsApp-bericht (of meteen)")

    func perform(_ engine: CoachEngine) -> ActionOutcome {
        NSApp.activate(ignoringOtherApps: true)
        if let names = ContactsLookup.namesIfAuthorized() {
            return Self.present(engine: engine, names: names)
        }
        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
            ContactsLookup.choices { names in
                _ = WhatsAppAction.present(engine: engine, names: names)
            }
            return ActionOutcome(
                title: L.t("APPJE"),
                message: L.t("Contacten openen voor de namen…"),
                state: .idle,
                sound: .soft
            )
        }
        return Self.present(engine: engine, names: [])
    }

    private static func present(engine: CoachEngine, names: [String]) -> ActionOutcome {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = L.t("Appje plannen")
        alert.informativeText = L.t("Wie, hoe laat en wat? Kies een naam uit Contacten of typ een nummer. Laat de tijd leeg; dan gaat het appje meteen de deur uit.")
        alert.alertStyle = .informational
        alert.addButton(withTitle: L.t("Plan het appje"))
        alert.addButton(withTitle: L.t("Annuleren"))

        let box = NSView(frame: NSRect(x: 0, y: 0, width: 360, height: 98))

        let to = NSComboBox(frame: NSRect(x: 0, y: 68, width: 360, height: 26))
        to.placeholderString = L.t("Aan, naam of nummer")
        to.font = CoachFont.mono(12)
        to.addItems(withObjectValues: names)
        to.completes = true
        to.numberOfVisibleItems = 8
        to.hasVerticalScroller = true
        to.toolTip = names.isEmpty
            ? L.t("Typ een naam of nummer; geef toegang tot Contacten voor een kieslijst.")
            : L.t("Kies een naam uit Contacten of typ een nummer")

        let when = NSTextField(frame: NSRect(x: 0, y: 34, width: 360, height: 24))
        when.placeholderString = L.t("Tijd, bijvoorbeeld 12:00 (mag leeg)")
        when.font = CoachFont.mono(12)

        let text = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        text.placeholderString = L.t("Tekst")
        text.font = CoachFont.mono(12)

        box.addSubview(to)
        box.addSubview(when)
        box.addSubview(text)
        alert.accessoryView = box
        alert.window.initialFirstResponder = to

        guard alert.runModal() == .alertFirstButtonReturn else {
            return ActionOutcome(title: L.t("APPJE"), message: L.t("Niets gepland."), state: .idle, sound: .soft)
        }

        let recipient = to.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let message = text.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let timeText = when.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !recipient.isEmpty, !message.isEmpty else {
            NSSound.beep()
            return ActionOutcome(
                title: L.t("APPJE"),
                message: L.t("Vul in naar wie en wat er in het appje staat."),
                state: .alarm,
                sound: .alarm
            )
        }

        if timeText.isEmpty {
            return sendNow(to: recipient, text: message, engine: engine)
        }
        guard let minutes = TodayTodos.parse(timeText) else {
            NSSound.beep()
            return ActionOutcome(
                title: L.t("APPJE"),
                message: L.t("Geen tijd gelezen. Typ bijvoorbeeld 12:00."),
                state: .alarm,
                sound: .alarm
            )
        }
        engine.planMessage(to: recipient, text: message, minutes: minutes)
        return ActionOutcome(
            title: L.t("APPJE GEKLOPT"),
            message: L.f("%@ naar %@: %@", TodayTodos.clock(minutes), recipient, message),
            state: .good,
            sound: .good
        )
    }

    private static func sendNow(to recipient: String, text: String, engine: CoachEngine) -> ActionOutcome {
        WhatsApp.send(to: recipient, text: text) { result in
            let extra: String
            if result.autoSent {
                extra = L.t("Verstuurd via WhatsApp.")
            } else if let hint = result.hint {
                extra = hint
            } else {
                extra = L.t("Open WhatsApp en druk op Enter.")
            }
            let title = result.autoSent ? L.t("APPJE VERSTUURD") : L.t("APPJE")
            engine.say(L.f("Appje naar %@. %@", recipient, extra), flash: .good, seconds: 10)
            CoachAlert.show(
                title: title,
                message: L.f("Naar %@: %@", recipient, extra),
                state: .good,
                sound: .soft
            )
        }
        return ActionOutcome(
            title: L.t("APPJE"),
            message: L.f("WhatsApp openen voor %@…", recipient),
            state: .good,
            sound: .soft
        )
    }
}
