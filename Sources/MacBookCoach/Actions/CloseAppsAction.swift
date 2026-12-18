import AppKit

/// Sluit alle andere open apps af in één klik: handig als je wilt beginnen.
/// De coach blijft zelf open en vraagt eerst of het goed is; afsluiten doet
/// hij zelf (eerst netjes, anders hard).
struct CloseAppsAction: CoachAction {
    let id = "close-apps"
    let menuTitle = L.t("Andere apps sluiten…")
    let detail = L.t("Sluit alle andere open apps af (vraagt eerst)")

    func perform(_ engine: CoachEngine) -> ActionOutcome {
        let me = ProcessInfo.processInfo.processIdentifier
        let apps = NSWorkspace.shared.runningApplications.filter { app in
            app.activationPolicy == .regular
                && app.processIdentifier != me
                && !app.isTerminated
                && app.bundleIdentifier != "com.apple.finder"
        }
        guard !apps.isEmpty else {
            return ActionOutcome(
                title: L.t("APPS SLUITEN"),
                message: L.t("Er staan geen andere apps open."),
                state: .idle,
                sound: .soft
            )
        }

        let names = apps.compactMap(\.localizedName).sorted()
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = L.t("Andere apps sluiten?")
        alert.informativeText = L.f("%@. De coach blijft open.", Self.list(names))
        alert.alertStyle = .warning
        alert.addButton(withTitle: L.t("Sluit ze"))
        alert.addButton(withTitle: L.t("Annuleren"))
        guard alert.runModal() == .alertFirstButtonReturn else {
            return ActionOutcome(
                title: L.t("APPS SLUITEN"),
                message: L.t("Niets gesloten."),
                state: .idle,
                sound: .soft
            )
        }

        return Self.close(apps)
    }

    /// Sluit deze apps en geeft de melding terug. Los te roepen zonder vraag.
    static func close(_ apps: [NSRunningApplication]) -> ActionOutcome {
        for app in apps { AppCloser.close(app) }
        let names = apps.compactMap(\.localizedName).sorted()
        guard !names.isEmpty else {
            return ActionOutcome(
                title: L.t("APPS SLUITEN"),
                message: L.t("Dicht. De coach blijft open."),
                state: .good,
                sound: .good
            )
        }
        return ActionOutcome(
            title: L.t("APPS SLUITEN"),
            message: L.f("Dicht: %@.", list(names)),
            state: .good,
            sound: .good
        )
    }

    /// "3 apps: Safari, Edge, Discord" of met meer dan drie: "en 2 meer".
    private static func list(_ names: [String]) -> String {
        let count = names.count
        let prefix = count == 1 ? L.t("1 app: ") : L.f("%d apps: ", count)
        guard count > 3 else { return prefix + names.joined(separator: ", ") }
        return prefix + names.prefix(3).joined(separator: ", ")
            + L.f(" en %d meer", count - 3)
    }
}
