import AppKit

/// Beheert het menubalk-icoon, het vaste dashboard-paneel en het menu met de
/// 1-klik acties.
final class StatusItemController: NSObject {
    private let engine: CoachEngine
    private let statusItem: NSStatusItem
    private let panel: CoachPanelController
    private let roaming: RoamingCoach
    private var settingsWindow: SettingsPresenting?
    private var lastRenderedState: CoachState?

    init(engine: CoachEngine) {
        self.engine = engine
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.panel = CoachPanelController(engine: engine)
        self.roaming = RoamingCoach(engine: engine)
        super.init()

        panel.onOpenSettings = { [weak self] in self?.openSettings() }
        panel.onClose = { [weak self] in self?.panelVisibilityChanged() }

        configureButton()
        engine.onChange = { [weak self] in self?.refresh() }
        roaming.setWalking(engine.settings.roamingCoach)
        if engine.settings.showPanel { panel.show() }
        refresh()
    }

    private func configureButton() {
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(buttonClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.imagePosition = .imageLeft
        button.imageScaling = .scaleProportionallyDown
        button.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
    }

    // MARK: - Verversen

    func refresh() {
        if lastRenderedState != engine.state {
            statusItem.button?.image = SpriteLibrary.statusImage(for: engine.state)
            lastRenderedState = engine.state
        }

        let title = engine.menuBarTitle
        if statusItem.button?.title != title {
            statusItem.button?.title = title
        }
        statusItem.button?.toolTip = "\(engine.state.title) — \(engine.coachLine)"
        statusItem.length = NSStatusItem.variableLength

        // Ook als de schakelaar in het instellingenvenster of via een reset
        // omging: de coach op je scherm volgt de instellingen meteen.
        let walking = engine.settings.roamingCoach
        if roaming.isWalking != walking { roaming.setWalking(walking) }

        settingsWindow?.syncIfNeeded()
        if panel.isVisible { panel.refresh() }
    }

    // MARK: - Klikken

    @objc private func buttonClicked(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        let wantsMenu = event?.type == .rightMouseUp
            || event?.modifierFlags.contains(.option) == true
        if wantsMenu {
            showMenu()
        } else {
            togglePanel()
        }
    }

    /// Het paneel aan of uit. Rechtsklik of option-klik op het icoon geeft het
    /// volledige menu.
    @objc private func togglePanel() {
        if panel.isVisible {
            panel.hide()
        } else {
            NSApp.activate(ignoringOtherApps: true)
            panel.show()
        }
        panelVisibilityChanged()
    }

    private func panelVisibilityChanged() {
        let visible = panel.isVisible
        guard engine.settings.showPanel != visible else { return }
        engine.updateSettings { $0.showPanel = visible }
    }

    private func showMenu() {
        guard let button = statusItem.button else { return }
        let menu = buildMenu()
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    }

    // MARK: - Menu

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        let accent = CoachPalette.accent(for: engine.state)

        menu.addItem(labelItem(
            "MACBOOK COACH · \(engine.state.title)",
            size: 11,
            weight: .bold,
            color: accent
        ))

        let line = NSMenuItem(title: engine.coachLine, action: nil, keyEquivalent: "")
        line.isEnabled = false
        menu.addItem(line)

        menu.addItem(.separator())

        menu.addItem(item(
            panel.isVisible ? L.t("Paneel verbergen") : L.t("Paneel tonen"),
            #selector(togglePanel),
            key: "d"
        ))

        menu.addItem(.separator())
        menu.addItem(sectionTitle(L.t("TIMER")))
        menu.addItem(item(
            L.f("Focus starten (%d min)", engine.settings.focusMinutes),
            #selector(startFocus),
            key: "f",
            modifiers: []
        ))
        menu.addItem(item(L.t("Focus met eigen duur…"), #selector(startFocusCustom)))
        menu.addItem(item(
            L.f("Pauze (%d min)", engine.settings.breakMinutes),
            #selector(startBreak),
            key: "p",
            modifiers: []
        ))
        menu.addItem(item(L.t("Pauze met eigen duur…"), #selector(startBreakCustom)))
        menu.addItem(item(L.t("Taak klaar"), #selector(taskDone), key: "k", modifiers: []))
        if engine.phase != .idle {
            menu.addItem(item(
                L.f("Timer stoppen (%@ te gaan)", TodayStats.clock(engine.remaining)),
                #selector(stopTimer),
                key: "s",
                modifiers: []
            ))
        }

        menu.addItem(.separator())
        menu.addItem(sectionTitle(L.t("DOEL & LIJST")))
        if !engine.goal.isEmpty {
            let goalItem = NSMenuItem(title: engine.goal, action: nil, keyEquivalent: "")
            goalItem.isEnabled = false
            menu.addItem(goalItem)
            menu.addItem(item(L.t("Doel afvinken"), #selector(completeGoal)))
        }
        menu.addItem(item(
            engine.goal.isEmpty ? L.t("Snel doel instellen…") : L.t("Doel wijzigen…"),
            #selector(setGoal)
        ))

        let today = L.f(
            "Vandaag %d%% · %@ van %@ focus",
            engine.productivityPercent,
            TodayStats.duration(engine.today.focusSeconds),
            TodayStats.duration(engine.settings.dailyGoalMinutes * 60)
        )
        menu.addItem(labelItem(today, size: 10, color: accent))

        let open = engine.openTodoCount
        let done = engine.todos.doneCount
        let listTitle: String
        if engine.todos.items.isEmpty {
            listTitle = L.t("Lijst van vandaag is leeg")
        } else if done > 0 {
            listTitle = L.f("%d open · %d klaar", open, done)
        } else {
            listTitle = L.f("%d op de lijst van vandaag", open)
        }
        menu.addItem(labelItem(listTitle, size: 10, color: CoachPalette.muted))
        // De lijst zelf staat ook in het menu: afvinken kan hier, naast de timer.
        for todo in engine.todos.sortedItems.prefix(8) {
            let time = todo.minutes.map { "\(TodayTodos.clock($0))  " } ?? ""
            let entry = item(time + todo.title, #selector(toggleTodoFromMenu(_:)))
            entry.representedObject = todo.id
            entry.state = todo.done ? .on : .off
            menu.addItem(entry)
        }
        menu.addItem(item(L.t("Nieuwe taak op de lijst…"), #selector(addTodo), key: "t"))
        menu.addItem(item(L.t("Klembord op de lijst"), #selector(importClipboard), key: "v"))
        switch MagisterService.shared.state {
        case .loggedIn:
            menu.addItem(item(L.t("Huiswerk voor morgen ophalen"), #selector(fetchMagister), key: "m"))
        case .loggingIn:
            let busy = item(L.t("Magister: bezig met inloggen…"), #selector(loginMagister), key: "m")
            busy.isEnabled = false
            menu.addItem(busy)
        default:
            menu.addItem(item(L.t("Magister koppelen…"), #selector(loginMagister), key: "m"))
        }
        if done > 0 {
            menu.addItem(item(L.t("Afgevinkte taken wissen"), #selector(clearDoneTodos)))
        }

        menu.addItem(.separator())
        menu.addItem(sectionTitle(L.t("1-KLIK ACTIES")))
        for action in CoachActions.all where action.id != "goal" {
            // Doel instellen staat al bij DOEL & LIJST.
            let entry = item(action.menuTitle, #selector(runAction(_:)))
            entry.representedObject = action.id
            entry.toolTip = action.detail
            menu.addItem(entry)
        }

        menu.addItem(.separator())
        menu.addItem(sectionTitle(L.t("COACH")))
        menu.addItem(toggleItem(
            L.t("Coach loopt over je scherm"),
            on: engine.settings.roamingCoach,
            action: #selector(toggleRoaming)
        ))
        menu.addItem(blockingItem())
        if MagisterService.shared.state.isLoggedIn {
            menu.addItem(item(L.t("Magister loskoppelen"), #selector(logoutMagister)))
        }

        menu.addItem(.separator())
        menu.addItem(item(L.t("Sprites-map openen"), #selector(openSprites)))
        menu.addItem(item(L.t("Sprites herladen"), #selector(reloadSprites)))
        // De stand komt uit de cache: het menu opent meteen, ook als de
        // bronmap nog nagelopen moet worden.
        let update = UpdateService.quickStatus()
        menu.addItem(item(update.menuTitle, #selector(updateApp)))
        // Thema wisselen kan hier, zonder eerst naar de instellingen te gaan.
        let themeRoot = item(L.f("Thema: %@", engine.settings.theme.title), #selector(noop))
        let themeMenu = NSMenu(title: L.t("Thema"))
        themeMenu.autoenablesItems = false
        for theme in AppTheme.allCases {
            let entry = item(theme.title, #selector(chooseTheme(_:)))
            entry.representedObject = theme.rawValue
            entry.state = engine.settings.theme == theme ? .on : .off
            entry.toolTip = theme.subtitle
            themeMenu.addItem(entry)
        }
        themeRoot.submenu = themeMenu
        menu.addItem(themeRoot)

        // Taal wisselen kan hier ook, zonder eerst naar de instellingen te gaan.
        let languageRoot = item(L.f("Taal: %@", engine.settings.language.title), #selector(noop))
        let languageMenu = NSMenu(title: L.t("Taal"))
        languageMenu.autoenablesItems = false
        for language in AppLanguage.allCases {
            let entry = item(language.title, #selector(chooseLanguage(_:)))
            entry.representedObject = language.rawValue
            entry.state = engine.settings.language == language ? .on : .off
            languageMenu.addItem(entry)
        }
        languageRoot.submenu = languageMenu
        menu.addItem(languageRoot)

        menu.addItem(item(L.t("Instellingen…"), #selector(openSettingsMenu), key: ","))

        menu.addItem(.separator())
        menu.addItem(item(L.t("MacBook Coach afsluiten"), #selector(quit)))
        return menu
    }

    private func item(
        _ title: String,
        _ action: Selector,
        key: String = "",
        modifiers: NSEvent.ModifierFlags = .command
    ) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: action, keyEquivalent: key)
        if !key.isEmpty { entry.keyEquivalentModifierMask = modifiers }
        entry.target = self
        return entry
    }

    /// Uitgegrijsde regel in de eigen pixel-letter, voor stand en tellingen.
    private func labelItem(
        _ title: String,
        size: CGFloat = 10,
        weight: NSFont.Weight = .regular,
        color: NSColor = CoachPalette.muted
    ) -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        entry.attributedTitle = NSAttributedString(
            string: title,
            attributes: [
                .font: CoachFont.mono(size, weight),
                .foregroundColor: color
            ]
        )
        entry.isEnabled = false
        return entry
    }

    private func sectionTitle(_ title: String) -> NSMenuItem {
        labelItem(title, size: 9.5, weight: .bold, color: CoachPalette.muted)
    }

    private func toggleItem(_ title: String, on: Bool, action: Selector) -> NSMenuItem {
        let entry = item(title, action)
        entry.state = on ? .on : .off
        return entry
    }

    /// Submenu met vinkjes voor wat de coach tegenhoudt tijdens focus: dezelfde
    /// apps en websites als in Instellingen, maar dan vanuit het menu waar je
    /// ook de timer start.
    private func blockingItem() -> NSMenuItem {
        let settings = engine.settings
        let root = NSMenuItem(title: L.t("Tegenhouden tijdens focus"), action: nil, keyEquivalent: "")
        root.state = settings.blockDistractingApps ? .on : .off
        root.toolTip = L.t("Vink aan wat dicht moet tijdens een focus-sessie")

        let submenu = NSMenu()
        submenu.autoenablesItems = false
        submenu.addItem(toggleItem(
            L.t("Tegenhouden tijdens focus"),
            on: settings.blockDistractingApps,
            action: #selector(toggleBlocking)
        ))
        submenu.addItem(.separator())

        submenu.addItem(sectionTitle(L.t("APPS")))
        var apps = BlockListEditor.knownApps.map { (name: $0.name, key: $0.bundleID) }
        for id in settings.distractionBundleIDs where !apps.contains(where: { $0.key == id }) {
            apps.append((name: BlockListEditor.appName(for: id), key: id))
        }
        for app in apps {
            let entry = toggleItem(
                app.name,
                on: settings.distractionBundleIDs.contains(app.key),
                action: #selector(toggleBlockedApp(_:))
            )
            entry.representedObject = app.key
            entry.toolTip = app.key
            submenu.addItem(entry)
        }

        submenu.addItem(.separator())
        submenu.addItem(sectionTitle(L.t("WEBSITES")))
        var sites = BlockListEditor.knownSites
        for site in BlockRules.clean(settings.blockedURLs) where !sites.contains(site) {
            sites.append(site)
        }
        for site in sites {
            let entry = toggleItem(
                site,
                on: settings.blockedURLs.contains(site),
                action: #selector(toggleBlockedSite(_:))
            )
            entry.representedObject = site
            entry.toolTip = L.f("Tabbladen van %@ dicht tijdens focus", site)
            submenu.addItem(entry)
        }

        submenu.addItem(.separator())
        submenu.addItem(item(L.t("Meer in Instellingen…"), #selector(openSettingsMenu)))

        root.submenu = submenu
        return root
    }

    // MARK: - Menu-acties

    @objc private func startFocus() {
        engine.startFocus()
    }

    @objc private func startBreak() {
        engine.startBreak()
    }

    @objc private func startFocusCustom() {
        let current = engine.phase == .working ? max(1, engine.phaseTotal / 60) : engine.settings.focusMinutes
        CoachActions.promptMinutes(
            L.t("Focus-duur"),
            L.t("Hoeveel minuten focus?"),
            value: current,
            range: 1...240
        ) { [weak self] minutes in
            self?.engine.startFocus(minutes: minutes)
        }
    }

    @objc private func startBreakCustom() {
        let current = engine.phase == .breaking ? max(1, engine.phaseTotal / 60) : engine.settings.breakMinutes
        CoachActions.promptMinutes(
            L.t("Pauzeduur"),
            L.t("Hoeveel minuten pauze?"),
            value: current,
            range: 1...60
        ) { [weak self] minutes in
            self?.engine.startBreak(minutes: minutes)
        }
    }

    @objc private func taskDone() {
        engine.completeTask()
        CoachAlert.show(
            title: L.t("TAAK KLAAR"),
            message: engine.coachLine,
            state: .good,
            sound: .good
        )
    }

    @objc private func stopTimer() {
        engine.stopTimer()
    }

    @objc private func completeGoal() {
        engine.completeGoal()
        CoachAlert.show(
            title: L.t("DOEL AFGEVINKT"),
            message: L.t("Mooi. Nieuwe dag, nieuw doel."),
            state: .good,
            sound: .good
        )
    }

    @objc private func setGoal() {
        CoachActions.promptForGoal()
    }

    @objc private func addTodo() {
        if panel.isVisible { NSApp.activate(ignoringOtherApps: true) }
        CoachActions.promptForTodo()
    }

    @objc private func importClipboard() {
        CoachActions.importClipboard(into: engine)
    }

    @objc private func fetchMagister() {
        MagisterService.shared.fetchTomorrow(manual: true)
    }

    @objc private func loginMagister() {
        MagisterService.shared.login(manualFetch: true)
    }

    @objc private func logoutMagister() {
        MagisterService.shared.logout()
    }

    @objc private func clearDoneTodos() {
        engine.clearDoneTodos()
    }

    @objc private func toggleTodoFromMenu(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        engine.toggleTodo(id: id)
    }

    /// Eén app aan- of uitvinken in het submenu.
    @objc private func toggleBlockedApp(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        let on = sender.state != .on
        engine.updateSettings { settings in
            settings.distractionBundleIDs = BlockRules.toggledApp(
                id, in: settings.distractionBundleIDs, on: on
            )
        }
    }

    /// Eén website aan- of uitvinken in het submenu.
    @objc private func toggleBlockedSite(_ sender: NSMenuItem) {
        guard let site = sender.representedObject as? String else { return }
        let on = sender.state != .on
        engine.updateSettings { settings in
            settings.blockedURLs = BlockRules.toggledSite(site, in: settings.blockedURLs, on: on)
        }
    }

    @objc private func runAction(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        CoachActions.run(id: id, engine: engine)
    }

    @objc private func openSprites() {
        Paths.ensure()
        NSWorkspace.shared.open(Paths.spritesDir)
    }

    @objc private func reloadSprites() {
        SpriteLibrary.clearCache()
        lastRenderedState = nil
        refresh()
        engine.say(L.t("Sprites herladen. Laat je beste werk zien."), flash: .good, seconds: 6)
    }

    @objc private func openSettingsMenu() {
        openSettings()
    }

    @objc private func noop() {}

    @objc private func chooseTheme(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let theme = AppTheme(rawValue: raw)
        else { return }
        engine.updateSettings { $0.theme = theme }
        engine.say(L.f("Thema: %@.", theme.title), flash: .good, seconds: 5)
    }

    @objc private func chooseLanguage(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let language = AppLanguage(rawValue: raw)
        else { return }
        engine.updateSettings { $0.language = language }
        engine.say(L.f("Taal: %@.", language.title), flash: .good, seconds: 5)
    }

    @objc private func toggleRoaming() {
        let next = !engine.settings.roamingCoach
        engine.updateSettings { $0.roamingCoach = next }
        if next {
            roaming.say(L.t("Ik loop mee. Let op je scherm."), seconds: 4)
        }
    }

    @objc private func toggleBlocking() {
        let next = !engine.settings.blockDistractingApps
        engine.updateSettings { $0.blockDistractingApps = next }
        engine.say(
            next ? L.t("Tegenhouden staat aan tijdens focus.") : L.t("Ik hou niets meer tegen. Jij je zin."),
            flash: .idle,
            seconds: 8
        )
    }

    @objc private func updateApp() {
        switch SelfUpdater.start(engine: engine) {
        case .success:
            break
        case .failure(let failure):
            let message: String
            switch failure {
            case .noSource:
                message = L.t("Geen bronmap bekend. Installeer via het installer-bestand.")
            case .notInstalled:
                message = L.t("Dit is geen geïnstalleerde app, ik kan mezelf niet vervangen.")
            case .launchFailed(let reason):
                message = L.f("Bijwerken startte niet: %@", reason)
            }
            engine.say(message, flash: .alarm, seconds: 14)
            CoachAlert.show(
                title: L.t("BIJWERKEN MISLUKT"),
                message: message,
                state: .alarm,
                sound: .alarm
            )
        }
    }

    func openSettings() {
        // Dichtgeklikt en daarna van thema gewisseld? Dan het venster van
        // het nieuwe thema openen. Staat het nog open, dan blijft het zoals
        // het is (je invoer niet kwijt).
        if let current = settingsWindow, !current.isVisible, current.theme != engine.settings.theme {
            settingsWindow = nil
        }
        if settingsWindow == nil {
            settingsWindow = ThemeLibrary.makeSettingsController(engine: engine)
        }
        settingsWindow?.present()
    }

    @objc private func quit() {
        engine.persistNow()
        NSApp.terminate(nil)
    }
}
