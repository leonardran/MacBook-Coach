import AppKit

/// De opties uit het menu-balkmenu, hier in het paneel zelf: focus of pauze
/// met een eigen duur, de lijst-acties (Magister, afgevinkte taken wissen),
/// de 1-klik acties, de coach-schakelaars en de vinklijst van wat de coach
/// tegenhoudt. Zo hoef je voor niets het paneel uit.
final class PanelMenuView: NSView {
    let engine: CoachEngine
    /// Opent het instellingenvenster.
    var onOpenSettings: (() -> Void)?

    private let focusCustomButton = PixelButton(title: L.t("FOCUS MET EIGEN DUUR…"), target: nil, action: nil)
    private let breakCustomButton = PixelButton(title: L.t("PAUZE MET EIGEN DUUR…"), target: nil, action: nil)
    private let magisterButton = PixelButton(title: L.t("HUISWERK OPHALEN"), target: nil, action: nil)
    private let clearDoneButton = PixelButton(title: L.t("AFGEVINKT WISSEN"), target: nil, action: nil)
    private let roamingCheck = NSButton(checkboxWithTitle: L.t("Coach loopt over je scherm"), target: nil, action: nil)
    private let blockingCheck = NSButton(checkboxWithTitle: L.t("Tegenhouden tijdens focus"), target: nil, action: nil)
    private let blockList = BlockListEditor(columnWidth: 154, visibleRows: nil)
    private var actionButtons: [PixelButton] = []
    private var actionIDs: [String] = []
    /// Welke stand van de vinklijst er nu staat, zodat hij niet elke seconde
    /// opnieuw opgebouwd wordt.
    private var shownBlocks = ""

    init(engine: CoachEngine) {
        self.engine = engine
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    // MARK: - Opbouw

    private func build() {
        // Eigen duur: hetzelfde als in het menu, maar dan als knoppen hier.
        focusCustomButton.target = self
        focusCustomButton.action = #selector(focusCustomTapped)
        breakCustomButton.target = self
        breakCustomButton.action = #selector(breakCustomTapped)
        for button in [focusCustomButton, breakCustomButton] {
            button.fontSize = 9.5
            button.heightAnchor.constraint(equalToConstant: 26).isActive = true
        }
        let customRow = pair(focusCustomButton, breakCustomButton)

        // Lijst-acties.
        magisterButton.target = self
        magisterButton.action = #selector(magisterTapped)
        clearDoneButton.target = self
        clearDoneButton.action = #selector(clearDoneTapped)
        for button in [magisterButton, clearDoneButton] {
            button.fontSize = 9.5
            button.heightAnchor.constraint(equalToConstant: 26).isActive = true
        }
        clearDoneButton.toolTip = L.t("Haalt alle afgevinkte regels van de lijst")
        let listRow = pair(magisterButton, clearDoneButton)

        // 1-klik acties, twee per rij.
        let actionsTitle = PixelText.label(L.t("ACTIES"), size: 10, color: CoachPalette.muted)
        let actions = CoachActions.all.filter { $0.id != "goal" }
        for (index, action) in actions.enumerated() {
            let button = PixelButton(
                title: action.menuTitle.uppercased(),
                target: self,
                action: #selector(actionTapped(_:))
            )
            button.fontSize = 9.5
            button.heightAnchor.constraint(equalToConstant: 28).isActive = true
            button.toolTip = action.detail
            button.tag = index
            actionButtons.append(button)
            actionIDs.append(action.id)
        }
        var actionRows: [NSView] = []
        var index = 0
        while index < actionButtons.count {
            if index + 1 < actionButtons.count {
                actionRows.append(pair(actionButtons[index], actionButtons[index + 1]))
            } else {
                actionRows.append(actionButtons[index])
            }
            index += 2
        }

        // Coach: de schakelaars en wat je tegenhoudt.
        let coachTitle = PixelText.label(L.t("COACH"), size: 10, color: CoachPalette.muted)
        roamingCheck.target = self
        roamingCheck.action = #selector(roamingTapped)
        blockingCheck.target = self
        blockingCheck.action = #selector(blockingTapped)
        for box in [roamingCheck, blockingCheck] {
            box.font = CoachFont.mono(11)
            box.translatesAutoresizingMaskIntoConstraints = false
            box.heightAnchor.constraint(equalToConstant: 20).isActive = true
        }
        blockList.onChange = { [weak self] in self?.blockListChanged() }

        var rows: [NSView] = [customRow, listRow, PixelText.divider(), actionsTitle]
        rows += actionRows
        rows += [
            PixelText.divider(),
            coachTitle,
            roamingCheck,
            blockingCheck,
            blockList
        ]

        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        // De vinklijst houdt zijn eigen breedte (twee kolommen); die past
        // `updateWidth` aan als het paneel smaller of breder wordt.
        for row in rows where row !== blockList {
            row.translatesAutoresizingMaskIntoConstraints = false
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }

    private func pair(_ left: NSView, _ right: NSView) -> NSStackView {
        let row = NSStackView(views: [left, right])
        row.orientation = .horizontal
        row.distribution = .fillEqually
        row.spacing = 8
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    /// Breedte die het paneel voor de inhoud heeft: de twee kolommen van de
    /// vinklijst groeien mee.
    func updateWidth(_ available: CGFloat) {
        let column = max(120, ((available - 8) / 2).rounded(.down))
        blockList.setColumnWidth(column)
    }

    // MARK: - Verversen

    func refresh() {
        let settings = engine.settings
        roamingCheck.state = settings.roamingCoach ? .on : .off
        blockingCheck.state = settings.blockDistractingApps ? .on : .off

        switch MagisterService.shared.state {
        case .loggedIn:
            magisterButton.title = L.t("HUISWERK OPHALEN")
            magisterButton.isEnabled = true
        case .loggingIn:
            magisterButton.title = L.t("MAGISTER: BEZIG…")
            magisterButton.isEnabled = false
        default:
            magisterButton.title = L.t("MAGISTER KOPPELEN…")
            magisterButton.isEnabled = true
        }

        clearDoneButton.isHidden = engine.todos.doneCount == 0
        syncBlockList()
    }

    /// De vinklijst volgt de instellingen: verandert er iets in het menu of in
    /// Instellingen, dan komt het hier mee; anders blijft staan wat je koos.
    private func syncBlockList() {
        let settings = engine.settings
        let signature = blockSignature(settings.distractionBundleIDs, settings.blockedURLs)
        guard signature != shownBlocks else { return }
        shownBlocks = signature
        blockList.load(bundleIDs: settings.distractionBundleIDs, urls: settings.blockedURLs)
    }

    private func blockSignature(_ apps: [String], _ urls: [String]) -> String {
        apps.sorted().joined(separator: ",")
            + "|" + BlockRules.clean(urls).sorted().joined(separator: ",")
    }

    private func blockListChanged() {
        let apps = blockList.bundleIDs
        let urls = blockList.urls
        shownBlocks = blockSignature(apps, urls)
        engine.updateSettings { settings in
            settings.distractionBundleIDs = apps
            settings.blockedURLs = urls
        }
    }

    // MARK: - Acties

    @objc private func focusCustomTapped() {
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

    @objc private func breakCustomTapped() {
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

    @objc private func magisterTapped() {
        switch MagisterService.shared.state {
        case .loggedIn:
            MagisterService.shared.fetchTomorrow(manual: true)
        case .loggingIn:
            break
        default:
            MagisterService.shared.login(manualFetch: true)
        }
    }

    @objc private func clearDoneTapped() {
        engine.clearDoneTodos()
    }

    @objc private func actionTapped(_ sender: PixelButton) {
        let index = sender.tag
        guard index >= 0, index < actionButtons.count, index < actionIDs.count else { return }
        CoachActions.run(id: actionIDs[index], engine: engine)
    }

    @objc private func roamingTapped() {
        let next = roamingCheck.state == .on
        engine.updateSettings { $0.roamingCoach = next }
    }

    @objc private func blockingTapped() {
        let next = blockingCheck.state == .on
        engine.updateSettings { $0.blockDistractingApps = next }
        engine.say(
            next ? L.t("Tegenhouden staat aan tijdens focus.") : L.t("Ik hou niets meer tegen. Jij je zin."),
            flash: .idle,
            seconds: 8
        )
    }
}
