import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusController: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        Paths.ensure()
        statusController = StatusItemController(engine: .shared)
        CoachEngine.shared.start()
        MagisterService.shared.start()
        NSApp.servicesProvider = self
    }

    func applicationWillTerminate(_ notification: Notification) {
        CoachEngine.shared.persistNow()
    }

    // MARK: - Van buitenaf op de lijst zetten

    /// `macbookcoach://add?title=…&time=…`, `macbookcoach://import?text=…`
    /// of `macbookcoach://import` (het klembord).
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            guard let link = TodoImport.link(url) else { continue }
            switch link {
            case .add(let title, let time):
                let result = CoachEngine.shared.importDrafts([
                    TodoImport.Draft(title: title, minutes: TodayTodos.parse(time))
                ])
                CoachActions.report(result, source: L.t("de link"), engine: .shared)
            case .importText(let text):
                CoachActions.importText(text, into: .shared, source: L.t("de link"))
            case .importClipboard:
                CoachActions.importClipboard(into: .shared)
            }
        }
    }

    /// "Zet op de lijst van MacBook Coach" in het Services-menu: tekst
    /// selecteren in Magister of een andere app en hierheen sturen.
    @objc func importFromService(
        _ pasteboard: NSPasteboard,
        userData: String?,
        error: AutoreleasingUnsafeMutablePointer<NSString>
    ) {
        guard let text = pasteboard.string(forType: .string),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else {
            error.pointee = L.t("Geen tekst geselecteerd.") as NSString
            return
        }
        let result = CoachEngine.shared.importTodos(text)
        CoachActions.report(result, source: L.t("je selectie"), engine: .shared)
    }
}
