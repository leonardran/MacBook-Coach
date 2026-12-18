import AppKit

/// Controleert batterij, geheugen en open apps, en biedt aan om de zwaarste
/// app af te sluiten.
struct CheckupAction: CoachAction {
    let id = "checkup"
    let menuTitle = L.t("MacBook check-up")
    let detail = L.t("Batterij, geheugen en open apps — en ruimt zware apps op")

    func perform(_ engine: CoachEngine) -> ActionOutcome {
        var lines: [String] = []

        if let battery = BatteryReader.read() {
            let state = battery.onAC
                ? (battery.charging ? L.t("aan de stroom, laden") : L.t("aan de stroom"))
                : L.t("op accu")
            lines.append(L.f("Batterij: %d%% (%@)", battery.percent, state))
        } else {
            lines.append(L.t("Batterij: geen accu gevonden (Mac met alleen stroom?)"))
        }

        if let memory = MemoryStatus.read() {
            lines.append(L.f(
                "Geheugen: %.1f GB vrij van %.0f GB",
                memory.freeGB,
                memory.totalGB
            ))
        }

        let apps = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
        lines.append(L.f("Apps open: %d", apps.count))

        if engine.settings.countBrowserTabs {
            let tabs = BrowserTabs.count()
            if tabs.browsers.isEmpty {
                lines.append(L.t("Tabbladen: geen ondersteunde browser open"))
            } else if tabs.denied {
                lines.append(L.t("Tabbladen: geen toestemming (Privacy > Automatisering)"))
            } else {
                lines.append(L.f("Tabbladen: %d in %@", tabs.count, tabs.browsers.joined(separator: ", ")))
            }
        } else {
            lines.append(L.t("Tabbladen: telt niet mee (aan te zetten in Instellingen)"))
        }

        let heavy = ProcessMemory.heaviestApps(
            minMB: engine.settings.heavyAppThresholdMB,
            limit: 3
        )
        for usage in heavy {
            lines.append(L.f("Zwaar: %@ — %d MB", usage.name, usage.rssMB))
        }

        let summary = lines.joined(separator: "\n")
        let heaviest = heavy.first
        let closed = askToCloseHeaviest(heaviest, summary: summary)

        let message: String
        if let closed {
            message = L.f("Check-up klaar. %@ afgesloten. %@", closed, lines.first ?? "")
        } else if let heaviest {
            message = L.f("Check-up klaar. Zwaarste app: %@ (%d MB) blijft open.", heaviest.name, heaviest.rssMB)
        } else {
            message = L.f("Check-up klaar. %@", lines.first ?? "")
        }

        return ActionOutcome(
            title: L.t("CHECK-UP"),
            message: message,
            state: heavy.isEmpty ? .good : .alarm,
            sound: .soft
        )
    }

    /// Toont de check-up en vraagt of de zwaarste app dicht mag.
    /// Geeft de naam terug als er iets afgesloten is.
    private func askToCloseHeaviest(_ heaviest: AppUsage?, summary: String) -> String? {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = L.t("MacBook check-up")
        alert.informativeText = summary
        alert.alertStyle = .informational

        if let heaviest, heaviest.isRegular || heaviest.bundleID != nil {
            alert.addButton(withTitle: L.f("Sluit %@", heaviest.name))
            alert.addButton(withTitle: L.t("Laat maar"))
        } else {
            alert.addButton(withTitle: L.t("Top"))
        }

        let response = alert.runModal()
        guard response == .alertFirstButtonReturn, let heaviest else { return nil }

        guard let app = NSRunningApplication(processIdentifier: heaviest.pid) else { return nil }
        if app.terminate() { return app.localizedName ?? heaviest.name }
        return nil
    }
}
