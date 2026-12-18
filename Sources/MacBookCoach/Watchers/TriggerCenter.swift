import AppKit

/// Waakt over afleiding, batterij en te lang doorwerken.
final class TriggerCenter {
    private let engine: CoachEngine
    private var timer: Timer?
    private var started = false

    private var frontmostBundleID: String?
    private var distractingSince: Date?
    private var clearSince: Date?
    private var warnedThisEpisode = false
    private var batteryWarned = false
    private var lastBatteryCheck = Date.distantPast
    private var streakSeconds = 0
    private var lastStreakWarning: Date?

    init(engine: CoachEngine) {
        self.engine = engine
    }

    func start() {
        guard !started else { return }
        started = true
        frontmostBundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(appActivated(_:)),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )

        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func appActivated(_ note: Notification) {
        let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
        frontmostBundleID = app?.bundleIdentifier
        evaluateDistraction(now: Date())
    }

    private func tick() {
        let now = Date()
        engine.sweepBlockingApps()
        evaluateDistraction(now: now)
        evaluateStreak(now: now)
        evaluateBattery(now: now)
    }

    // MARK: - Afleiding

    private var isDistractingNow: Bool {
        guard let bundle = frontmostBundleID else { return false }
        return engine.settings.distractionBundleIDs.contains(bundle)
    }

    private func evaluateDistraction(now: Date) {
        guard engine.phase == .working, engine.settings.distractionWarnSeconds > 0 else {
            distractingSince = nil
            clearSince = nil
            warnedThisEpisode = false
            return
        }

        guard isDistractingNow else {
            // Pas na een halve minuut netjes werken mag je opnieuw gewaarschuwd worden.
            if clearSince == nil { clearSince = now }
            if let since = clearSince, now.timeIntervalSince(since) > 30 {
                warnedThisEpisode = false
            }
            distractingSince = nil
            return
        }

        clearSince = nil
        if distractingSince == nil { distractingSince = now }
        guard let since = distractingSince else { return }

        let elapsed = now.timeIntervalSince(since)
        guard elapsed >= TimeInterval(engine.settings.distractionWarnSeconds), !warnedThisEpisode else { return }

        warnedThisEpisode = true
        let minutes = max(1, Int(elapsed) / 60)
        let name = NSWorkspace.shared.frontmostApplication?.localizedName ?? L.t("die app")
        engine.say(
            L.f("%@ (%@, %d min)", CoachLines.line(for: .distraction), name, minutes),
            flash: .alarm,
            seconds: 25
        )
        CoachAlert.show(
            title: L.t("AFLEIDING GESPOT"),
            message: L.f("Je zit %d minuut/minuten in %@. Terug naar je taak.", minutes, name),
            state: .alarm,
            sound: .alarm
        )
    }

    // MARK: - Te lang doorwerken

    private func evaluateStreak(now: Date) {
        switch engine.phase {
        case .working:
            streakSeconds += 2
        case .breaking, .idle:
            streakSeconds = 0
        }

        let limit = max(5, engine.settings.streakWarnMinutes) * 60
        guard streakSeconds >= limit else { return }

        if let last = lastStreakWarning, now.timeIntervalSince(last) < 600 { return }
        lastStreakWarning = now
        streakSeconds = 0

        engine.say(CoachLines.line(for: .longStreak), flash: .alarm, seconds: 25)
        CoachAlert.show(
            title: L.f("%d MIN ZONDER PAUZE", engine.settings.streakWarnMinutes),
            message: L.t("Rug recht, even staan, water. Dan weer door."),
            state: .alarm,
            sound: .alarm
        )
    }

    // MARK: - Batterij

    private func evaluateBattery(now: Date) {
        guard now.timeIntervalSince(lastBatteryCheck) >= 60 else { return }
        lastBatteryCheck = now

        guard engine.settings.batteryWarnPercent > 0,
              let battery = BatteryReader.read()
        else { return }

        guard !battery.charging, !battery.onAC else {
            batteryWarned = false
            return
        }

        guard battery.percent <= engine.settings.batteryWarnPercent, !batteryWarned else { return }

        batteryWarned = true
        engine.say(CoachLines.line(for: .lowBattery), flash: .alarm, seconds: 25)
        CoachAlert.show(
            title: L.f("BATTERIJ %d%%", battery.percent),
            message: L.t("Zoek een stekker. Ik fluit niet voor niets."),
            state: .alarm,
            sound: .alarm
        )
    }
}
