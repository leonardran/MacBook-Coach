import AppKit

/// Opent iets in één klik: een app, een map (Downloads, Bureaublad, …) of een
/// website. Je typt gewoon de naam of het adres, bijvoorbeeld "Edge",
/// "Downloads" of "magister.net".
struct OpenThingAction: CoachAction {
    let id = "open"
    let menuTitle = L.t("Openen…")
    let detail = L.t("Open een app, map of website (typ de naam of het adres)")

    func perform(_ engine: CoachEngine) -> ActionOutcome {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = L.t("Wat wil je openen?")
        alert.informativeText = L.t("Een app (Edge), een map (Downloads) of een website (magister.net).")
        alert.alertStyle = .informational
        alert.addButton(withTitle: L.t("Open"))
        alert.addButton(withTitle: L.t("Annuleren"))

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.placeholderString = L.t("App, map of website")
        field.font = CoachFont.mono(12)
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        guard alert.runModal() == .alertFirstButtonReturn else {
            return ActionOutcome(title: L.t("OPENEN"), message: L.t("Niets geopend."), state: .idle, sound: .soft)
        }

        guard let target = OpenThing.parse(field.stringValue) else {
            NSSound.beep()
            return ActionOutcome(
                title: L.t("OPENEN"),
                message: L.t("Ik weet niet wat ik moet openen. Typ een app, map of website."),
                state: .alarm,
                sound: .alarm
            )
        }
        return target.open()
    }
}
