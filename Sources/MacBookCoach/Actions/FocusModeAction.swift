import AppKit

/// Zet afleidende apps weg, probeert Niet Storen aan te zetten en start de
/// focus-timer.
struct FocusModeAction: CoachAction {
    let id = "focus"
    let menuTitle = L.t("Focus-modus aan")
    let detail = L.t("Sluit afleidende apps, zet Niet Storen aan en start de timer")

    func perform(_ engine: CoachEngine) -> ActionOutcome {
        let settings = engine.settings
        var handled: [String] = []

        for app in NSWorkspace.shared.runningApplications {
            guard let bundle = app.bundleIdentifier,
                  settings.distractionBundleIDs.contains(bundle),
                  app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
                  !app.isTerminated
            else { continue }

            let name = app.localizedName ?? bundle
            if settings.focusQuitsApps {
                // De coach sluit zelf af: vraagt netjes en forceert als de app
                // blijft hangen (Edge en Chrome negeren een quit bij het starten).
                AppCloser.close(app)
                handled.append(name)
            } else if !app.isHidden {
                if app.hide() { handled.append(name) }
            }
        }

        let dndStatus: String
        switch DoNotDisturb.enable(shortcutName: settings.doNotDisturbShortcutName) {
        case .on:
            dndStatus = L.t("Niet Storen staat aan.")
        case .legacy:
            dndStatus = L.t("Niet Storen via de klassieke methode gezet (controleer het; met een Shortcut is het betrouwbaar).")
        case .failed(let reason):
            dndStatus = L.f("Niet Storen: %@", reason)
        case .unsupported:
            dndStatus = L.t("Niet Storen kon niet automatisch aan (stel een Shortcut in bij Instellingen).")
        }

        engine.startFocus()

        let appsPart: String
        if handled.isEmpty {
            appsPart = L.t("Geen afleidende apps open.")
        } else {
            appsPart = L.f(
                "%@: %@.",
                settings.focusQuitsApps ? L.t("Gesloten") : L.t("Weggezet"),
                handled.joined(separator: ", ")
            )
        }

        return ActionOutcome(
            title: L.t("FOCUS-MODUS AAN"),
            message: L.f("%@ %@ Timer loopt.", appsPart, dndStatus),
            state: .focus,
            sound: .alarm
        )
    }
}
