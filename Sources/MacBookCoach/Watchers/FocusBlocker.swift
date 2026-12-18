import AppKit

/// Houdt afleidende apps en websites tegen zolang er een focus-sessie loopt:
/// start er een app op of staat er een tabblad van een tegengehouden site open,
/// dan sluit de coach hem meteen en zegt er iets van.
///
/// macOS heeft geen publieke API om een app te verbieden; dit is de sterkste
/// variant zonder hulp van buitenaf (een MDM-profiel of Screen Time).
final class FocusBlocker {
    private let engine: CoachEngine
    private var observer: NSObjectProtocol?
    private var started = false
    private var lastAction: [String: Date] = [:]
    private var strikes = 0

    private var lastTabSweep = Date.distantPast
    private var sweepingTabs = false
    private var tabStrikes = 0

    /// Per app hooguit één ingreep per zoveel seconden (tegen herstart-lussen).
    private let cooldown: TimeInterval = 8
    /// Hoe vaak de coach de browsertabbladen nakijkt (AppleScript kost tijd).
    private let tabInterval: TimeInterval = 6

    init(engine: CoachEngine) {
        self.engine = engine
    }

    func start() {
        guard !started else { return }
        started = true

        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else { return }
            self?.handle(app)
        }
    }

    deinit {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
    }

    /// Elke twee seconden: vangt apps die zich al hadden verstopt en kijkt of er
    /// een tabblad van een tegengehouden website openstaat.
    func sweep(now: Date = Date()) {
        guard isActive else {
            strikes = 0
            tabStrikes = 0
            return
        }
        for app in NSWorkspace.shared.runningApplications {
            handle(app, now: now)
        }
        sweepTabs(now: now)
    }

    var isActive: Bool {
        engine.phase == .working && engine.settings.blockDistractingApps
    }

    /// De beslisregel, los van AppKit zodat hij te testen is.
    /// `true` = deze app mag nu dicht.
    func shouldBlock(
        bundleID: String?,
        phase: CoachEngine.Phase,
        settings: Settings,
        now: Date = Date()
    ) -> Bool {
        guard phase == .working,
              settings.blockDistractingApps,
              let bundleID,
              settings.distractionBundleIDs.contains(bundleID)
        else { return false }

        if let last = lastAction[bundleID], now.timeIntervalSince(last) < cooldown {
            return false
        }
        return true
    }

    /// Onthouden dat er net is ingegrepen (tegen herstart-lussen).
    func noteBlocked(bundleID: String, now: Date = Date()) {
        lastAction[bundleID] = now
    }

    private func handle(_ app: NSRunningApplication, now: Date = Date()) {
        guard let bundle = app.bundleIdentifier,
              !app.isTerminated,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              shouldBlock(
                bundleID: bundle,
                phase: engine.phase,
                settings: engine.settings,
                now: now
              )
        else { return }

        noteBlocked(bundleID: bundle, now: now)
        strikes += 1
        engine.recordBlockedApp()

        let name = app.localizedName ?? bundle

        let line: String
        if strikes == 1 {
            line = L.f("%@ dicht. Focus loopt nog.", name)
        } else if strikes < 4 {
            line = L.f("%@ weer dicht. Blijf van die knop af.", name)
        } else {
            line = L.t("Nog een keer en ik ga harder fluiten. Aan het werk.")
        }

        engine.say(line, flash: .alarm, seconds: 12)

        // De coach sluit hem zelf: vraagt netjes en forceert als de app
        // weigert of blijft hangen (Edge en Chrome doen dat graag).
        let engine = self.engine
        AppCloser.close(app) { closed in
            let message: String
            if closed {
                message = L.f("%@ is gesloten. Je focus-sessie loopt nog.", name)
            } else {
                message = L.f("%@ wil niet dicht. Ik blijf het proberen.", name)
            }
            CoachAlert.show(
                title: L.t("TEGENGEHOUDEN"),
                message: message,
                state: .alarm,
                sound: .alarm
            )
            if !closed {
                engine.say(L.f("%@ wil niet dicht. Ik blijf het proberen.", name), flash: .alarm, seconds: 12)
            }
        }
    }

    // MARK: - Websites

    /// Sluit tabbladen van tegengehouden websites. AppleScript kan even duren,
    /// dus het nakijken gebeurt buiten de hoofdthread.
    private func sweepTabs(now: Date) {
        let blocked = BlockRules.clean(engine.settings.blockedURLs)
        guard !blocked.isEmpty,
              !sweepingTabs,
              now.timeIntervalSince(lastTabSweep) >= tabInterval
        else { return }

        lastTabSweep = now
        sweepingTabs = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = BrowserTabs.closeBlocked(domains: blocked)
            DispatchQueue.main.async {
                self?.sweepingTabs = false
                guard let self, result.closed > 0 else { return }
                self.reportClosedTabs(result)
            }
        }
    }

    private func reportClosedTabs(_ result: BrowserTabs.ClosedResult) {
        guard isActive else { return }
        tabStrikes += 1
        engine.recordBlockedTabs(result.closed)

        let what = result.closed == 1 ? L.t("1 tabblad") : L.f("%d tabbladen", result.closed)
        let line: String
        if tabStrikes == 1 {
            line = L.f("%@ dicht. Focus loopt nog.", what)
        } else if tabStrikes < 4 {
            line = L.f("%@ weer dicht. Terug naar je taak.", what)
        } else {
            line = L.t("Blijft die site open? Ik blijf sluiten. Aan het werk.")
        }

        engine.say(line, flash: .alarm, seconds: 12)
        CoachAlert.show(
            title: L.t("WEBSITE DICHT"),
            message: L.f("%@ van een tegengehouden site gesloten. Je focus-sessie loopt nog.", what),
            state: .alarm,
            sound: .alarm
        )
    }
}
