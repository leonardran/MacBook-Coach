import AppKit

/// Het dashboard in het vaste paneel: stand, coach-opmerking, productiviteit,
/// timer, het doel en de lijst van vandaag.
final class DashboardViewController: NSViewController, DashboardPresenting {
    private let engine: CoachEngine
    var onOpenSettings: (() -> Void)?
    var minWidth: CGFloat { DashboardViewController.minWidth }
    var maxWidth: CGFloat { DashboardViewController.maxWidth }

    /// Smaller dan dit past de knoppenrij niet meer; breder heeft geen zin.
    static let minWidth: CGFloat = 336
    static let maxWidth: CGFloat = 560
    /// Breedte van het paneel: smaller of breder slepen past de tekst eromheen aan.
    var width: CGFloat = 348 {
        didSet {
            width = min(Self.maxWidth, max(Self.minWidth, width.rounded()))
            guard width != oldValue else { return }
            updatePreferredSize()
        }
    }
    private let inset: CGFloat = 16

    private let spriteView = PixelArtView(height: 92)
    private var mainStack: NSStackView?
    /// Het paneel scrolt als de inhoud niet op het scherm past.
    private let scroll = NSScrollView()
    private let document = DashboardDocument()
    private var headerText: NSStackView?

    private let stateLabel = PixelText.label("IDLE", size: 17, weight: .bold)
    private let coachLabel = PixelText.wrapping("", size: 11)
    private let percentLabel = PixelText.label("0%", size: 14, weight: .bold)
    private let progressBar = PixelProgressBar()
    private let detailLabel = PixelText.wrapping("", size: 10, color: CoachPalette.muted)
    private let phaseLabel = PixelText.label(L.t("TIMER GEPAUZEERD"), size: 10, color: CoachPalette.muted)
    private let timeLabel = NSTextField(labelWithString: "--:--")
    private let streakLabel = PixelText.wrapping("", size: 10, color: CoachPalette.muted)
    private let goalLabel = PixelText.wrapping(L.t("Nog geen doel voor vandaag."), size: 12)
    private let goalButton = PixelButton(title: L.t("INSTELLEN →"), target: nil, action: nil)
    private let todoList = TodayListView()
    private let updateRow = NSStackView()
    private let updateLabel = PixelText.wrapping(L.t("Er staat een nieuwere versie in je bronmap."), size: 10, color: CoachPalette.muted)
    private let updateButton = PixelButton(title: L.t("↑ BIJWERKEN"), target: nil, action: nil)
    private let primaryButton = PixelButton(title: "", target: nil, action: nil)
    private let taskButton = PixelButton(title: L.t("TAAK KLAAR"), target: nil, action: nil)
    private let breakButton = PixelButton(title: L.f("PAUZE (%d MIN)", 5), target: nil, action: nil)
    private let settingsButton = PixelButton(title: L.t("INSTELLINGEN"), target: nil, action: nil)
    private let compactButton = PixelButton(title: L.t("KLEIN"), target: nil, action: nil)
    private let compactButtonWidth: CGFloat = 54
    private let hintLabel = PixelText.label(
        L.t("Alles staat hier; rechtsklik op het icoon geeft hetzelfde menu."),
        size: 9.5,
        color: CoachPalette.muted
    )
    /// De opties uit het menu-balkmenu, hier in het paneel zelf.
    private var panelMenu: PanelMenuView?

    /// De delen die wegklappen in de kleine stand.
    private var compactHidden: [NSView] = []
    private var updateAvailable = false
    private var updateCanUpdate = false
    private static let compactKey = "CoachPanelCompact"
    /// Kleine stand: alleen kop, timer en knoppen; de rest klapt weg.
    private(set) var isCompact = false

    init(engine: CoachEngine) {
        self.engine = engine
        self.isCompact = UserDefaults.standard.bool(forKey: Self.compactKey)
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 520))
        root.wantsLayer = true
        root.layer?.backgroundColor = CoachPalette.paper.cgColor

        // Het paneel scrolt als de inhoud niet op het scherm past.
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = document
        root.addSubview(scroll)
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: root.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.distribution = .fill
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        mainStack = stack

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: inset),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -inset),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: inset),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -inset)
        ])
        document.frame = NSRect(x: 0, y: 0, width: width, height: 520)

        // MARK: kop

        let headerText = NSStackView(views: [stateLabel, coachLabel])
        headerText.orientation = .vertical
        headerText.alignment = .leading
        headerText.spacing = 6
        headerText.translatesAutoresizingMaskIntoConstraints = false
        headerText.setContentHuggingPriority(.defaultLow, for: .horizontal)
        self.headerText = headerText

        compactButton.target = self
        compactButton.action = #selector(compactTapped)
        compactButton.fontSize = 9
        compactButton.titleColor = CoachPalette.ink
        compactButton.fillColor = CoachPalette.panel
        compactButton.borderColor = CoachPalette.grid
        compactButton.widthAnchor.constraint(equalToConstant: compactButtonWidth).isActive = true
        compactButton.heightAnchor.constraint(equalToConstant: 22).isActive = true
        compactButton.toolTip = L.t("Maak het paneel klein of weer groot")

        let header = NSStackView(views: [spriteView, headerText, compactButton])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 14
        addRow(header, to: stack)
        // Zolang je het dashboard open hebt, kijkt de coach wat rond.
        spriteView.looksAround = true

        // MARK: productiviteit

        // Vaste breedte: een lange regel duwt anders het hele paneel breder.
        detailLabel.preferredMaxLayoutWidth = width - inset * 2
        detailLabel.maximumNumberOfLines = 2

        let progressTitle = PixelText.label(L.t("PRODUCTIVITEIT"), size: 10, color: CoachPalette.muted)
        let productivity = NSStackView(views: [
            labelRow(progressTitle, percentLabel),
            progressBar,
            detailLabel
        ])
        productivity.orientation = .vertical
        productivity.alignment = .leading
        productivity.spacing = 8
        addRow(productivity, to: stack)
        for subview in productivity.arrangedSubviews {
            subview.widthAnchor.constraint(equalTo: productivity.widthAnchor).isActive = true
        }
        compactHidden.append(productivity)
        let topDivider = PixelText.divider()
        addRow(topDivider, to: stack)
        compactHidden.append(topDivider)

        // MARK: timer

        streakLabel.preferredMaxLayoutWidth = width - inset * 2
        streakLabel.maximumNumberOfLines = 2

        timeLabel.translatesAutoresizingMaskIntoConstraints = false
        timeLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 34, weight: .bold)
        timeLabel.textColor = CoachPalette.ink
        timeLabel.alignment = .left

        let timer = NSStackView(views: [phaseLabel, timeLabel, streakLabel])
        timer.orientation = .vertical
        timer.alignment = .leading
        timer.spacing = 4
        addRow(timer, to: stack)
        // Zonder deze klem duwt een lange coach-zin het hele paneel breder.
        for subview in timer.arrangedSubviews {
            subview.widthAnchor.constraint(equalTo: timer.widthAnchor).isActive = true
        }

        primaryButton.target = self
        primaryButton.action = #selector(primaryTapped)
        primaryButton.titleColor = .white
        primaryButton.fillColor = CoachPalette.red
        primaryButton.borderColor = CoachPalette.redDark
        primaryButton.fontSize = 12.5
        primaryButton.heightAnchor.constraint(equalToConstant: 34).isActive = true
        addRow(primaryButton, to: stack)

        // MARK: knoppen

        taskButton.target = self
        taskButton.action = #selector(taskTapped)
        breakButton.target = self
        breakButton.action = #selector(breakTapped)
        settingsButton.target = self
        settingsButton.action = #selector(settingsTapped)
        for button in [taskButton, breakButton, settingsButton] {
            button.fontSize = 10.5
        }

        let buttons = NSStackView(views: [taskButton, breakButton, settingsButton])
        buttons.orientation = .horizontal
        buttons.distribution = .fillEqually
        buttons.spacing = 8
        addRow(buttons, to: stack)

        // MARK: bijwerken

        // De bijwerk-knop staat bovenaan, onder de knoppen: je hoeft het
        // paneel niet te scrollen om de nieuwe versie op te halen. Ook in de
        // kleine stand blijft hij staan.
        updateLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)
        updateButton.target = self
        updateButton.action = #selector(updateTapped)
        updateButton.fontSize = 10.5
        updateButton.widthAnchor.constraint(equalToConstant: 104).isActive = true
        updateButton.heightAnchor.constraint(equalToConstant: 26).isActive = true

        updateRow.orientation = .horizontal
        updateRow.alignment = .centerY
        updateRow.spacing = 10
        updateRow.addArrangedSubview(updateLabel)
        updateRow.addArrangedSubview(updateButton)
        addRow(updateRow, to: stack)

        let buttonsDivider = PixelText.divider()
        addRow(buttonsDivider, to: stack)
        compactHidden.append(buttonsDivider)

        // MARK: doel

        let goalTitle = PixelText.label(L.t("DOEL VANDAAG"), size: 10, color: CoachPalette.muted)

        goalButton.target = self
        goalButton.action = #selector(goalTapped)
        goalButton.fontSize = 10.5
        goalButton.widthAnchor.constraint(equalToConstant: 96).isActive = true
        goalButton.heightAnchor.constraint(equalToConstant: 26).isActive = true
        goalLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        let goalRow = NSStackView(views: [goalLabel, goalButton])
        goalRow.orientation = .horizontal
        goalRow.alignment = .centerY
        goalRow.spacing = 10

        let goal = NSStackView(views: [goalTitle, goalRow])
        goal.orientation = .vertical
        goal.alignment = .leading
        goal.spacing = 8
        addRow(goal, to: stack)
        for subview in goal.arrangedSubviews {
            subview.widthAnchor.constraint(equalTo: goal.widthAnchor).isActive = true
        }
        compactHidden.append(goal)

        // MARK: daglijst

        todoList.onAdd = { [weak self] title, time in
            self?.engine.addTodo(title, timeText: time)
        }
        todoList.onToggle = { [weak self] id in
            self?.engine.toggleTodo(id: id)
        }
        todoList.onDelete = { [weak self] id in
            self?.engine.removeTodo(id: id)
        }
        todoList.onRename = { [weak self] id, title in
            self?.engine.renameTodo(id: id, title: title)
        }
        todoList.onRetime = { [weak self] id, time in
            self?.engine.retimeTodo(id: id, timeText: time)
        }
        todoList.onImportClipboard = { [weak self] in
            guard let self else { return }
            CoachActions.importClipboard(into: self.engine)
        }
        todoList.onImportText = { [weak self] text in
            guard let self else { return }
            CoachActions.importText(text, into: self.engine, source: L.t("de tekst"))
        }
        addRow(todoList, to: stack)
        compactHidden.append(todoList)
        let bottomDivider = PixelText.divider()
        addRow(bottomDivider, to: stack)
        compactHidden.append(bottomDivider)

        // De opties die je ook in het menu-balkmenu hebt (eigen duur, de
        // lijst-acties, de 1-klik acties, de coach-schakelaars en wat je
        // tegenhoudt), hier in het paneel zelf.
        let menu = PanelMenuView(engine: engine)
        menu.onOpenSettings = { [weak self] in self?.onOpenSettings?() }
        menu.updateWidth(width - inset * 2)
        addRow(menu, to: stack)
        compactHidden.append(menu)
        panelMenu = menu

        addRow(hintLabel, to: stack)
        compactHidden.append(hintLabel)

        view = root
        root.layoutSubtreeIfNeeded()
        preferredContentSize = NSSize(width: width, height: stack.fittingSize.height + inset * 2)
        applyCompact()

        refresh()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        refresh()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        updateWrapWidths(width: width)
    }

    /// Wrapping-labels krijgen de breedte die er echt is, zodat de tekst
    /// meewrapt als het paneel smaller of breder is.
    private func updateWrapWidths(width panelWidth: CGFloat) {
        guard isViewLoaded else { return }
        let available = max(120, panelWidth - inset * 2)
        setMaxWidth(detailLabel, available)
        setMaxWidth(streakLabel, available)
        setMaxWidth(goalLabel, max(80, available - 96 - 10))
        setMaxWidth(updateLabel, max(80, available - 104 - 10))
        // Ook de KLEIN/GROOT-knop rechts in de kop houdt ruimte over.
        setMaxWidth(
            coachLabel,
            max(80, available - spriteView.contentWidth - 14 - compactButtonWidth - 14)
        )
        panelMenu?.updateWidth(available)
    }

    private func setMaxWidth(_ label: NSTextField, _ maxWidth: CGFloat) {
        guard abs(label.preferredMaxLayoutWidth - maxWidth) > 0.5 else { return }
        label.preferredMaxLayoutWidth = maxWidth
        label.invalidateIntrinsicContentSize()
    }

    // MARK: - Layout-helpers

    private func addRow(_ rowView: NSView, to stack: NSStackView) {
        stack.addArrangedSubview(rowView)
        rowView.translatesAutoresizingMaskIntoConstraints = false
        rowView.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    private func labelRow(_ left: NSView, _ right: NSView) -> NSView {
        let container = NSView()
        container.translatesAutoresizingMaskIntoConstraints = false
        left.translatesAutoresizingMaskIntoConstraints = false
        right.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(left)
        container.addSubview(right)
        NSLayoutConstraint.activate([
            left.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            left.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            right.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            right.centerYAnchor.constraint(equalTo: container.centerYAnchor),
            left.trailingAnchor.constraint(lessThanOrEqualTo: right.leadingAnchor, constant: -8),
            container.heightAnchor.constraint(equalToConstant: 18)
        ])
        return container
    }

    // MARK: - Verversen

    func refresh() {
        guard isViewLoaded else { return }
        let state = engine.state
        let accent = CoachPalette.accent(for: state)

        stateLabel.stringValue = state.title
        stateLabel.textColor = accent
        coachLabel.stringValue = engine.coachLine
        spriteView.image = SpriteLibrary.art(for: state, height: 92)

        percentLabel.stringValue = "\(engine.productivityPercent)%"
        percentLabel.textColor = accent
        progressBar.fraction = engine.productivityFraction
        progressBar.fillColor = accent

        let target = TodayStats.duration(engine.settings.dailyGoalMinutes * 60)
        var detail = L.f(
            "%@ van %@ focus  ·  %d taken  ·  %d pauzes",
            TodayStats.duration(engine.today.focusSeconds),
            target,
            engine.today.completedTasks,
            engine.today.breaks
        )
        if engine.today.blocked > 0 {
            detail += L.f("  ·  %d tegengehouden", engine.today.blocked)
        }
        detailLabel.stringValue = detail

        phaseLabel.stringValue = engine.phaseLabel
        if engine.phase == .idle {
            timeLabel.stringValue = TodayStats.clock(engine.settings.focusMinutes * 60)
            timeLabel.textColor = CoachPalette.muted
        } else {
            timeLabel.stringValue = TodayStats.clock(engine.remaining)
            timeLabel.textColor = accent
        }

        switch engine.phase {
        case .idle:
            primaryButton.title = L.f("▶  START FOCUS (%d MIN)", engine.settings.focusMinutes)
            streakLabel.stringValue = L.t("Druk op start. Ik tel mee.")
        case .working:
            primaryButton.title = L.t("■  STOP FOCUS")
            streakLabel.stringValue = engine.settings.blockDistractingApps
                ? L.t("Afleidende apps worden tegengehouden zolang dit loopt.")
                : L.f("Sessie van %d minuten loopt.", engine.phaseTotal / 60)
        case .breaking:
            primaryButton.title = L.t("✓  PAUZE KLAAR — WEER AAN DE BAK")
            streakLabel.stringValue = L.f("Pauze van %d minuten loopt.", engine.phaseTotal / 60)
        }

        primaryButton.fillColor = engine.phase == .idle ? CoachPalette.red : CoachPalette.ink
        primaryButton.borderColor = engine.phase == .idle ? CoachPalette.redDark : CoachPalette.ink

        let goal = engine.goal
        if goal.isEmpty {
            goalLabel.stringValue = L.t("Nog geen doel voor vandaag. Zet er één neer in de menubalk.")
            goalLabel.textColor = CoachPalette.muted
            goalButton.title = L.t("INSTELLEN →")
            goalButton.fillColor = CoachPalette.panel
            goalButton.titleColor = CoachPalette.ink
        } else {
            goalLabel.stringValue = goal
            goalLabel.textColor = CoachPalette.ink
            goalButton.title = L.t("AFVINKEN ✓")
            goalButton.fillColor = CoachPalette.yellow
            goalButton.titleColor = CoachPalette.ink
        }
        goalButton.borderColor = CoachPalette.ink

        todoList.render(engine.todos)
        panelMenu?.refresh()

        breakButton.title = L.f("PAUZE (%d MIN)", engine.settings.breakMinutes)

        let update = UpdateService.quickStatus()
        updateAvailable = update.available
        updateCanUpdate = update.canUpdate
        // De knop staat er altijd als de bron bekend is: ook zonder nieuwere
        // bron kun je opnieuw bouwen en herstarten om de nieuwste versie te halen.
        updateLabel.stringValue = update.buttonLine
        updateButton.title = update.buttonTitle
        updateRow.isHidden = !updateCanUpdate

        if view.window != nil { updatePreferredSize() }
    }

    // MARK: - Kleine stand

    /// Kleine stand: alleen de kop, de timer en de knoppen blijven staan.
    /// De vinkjes, het doel en de lijst klappen weg; het paneel krimpt mee.
    private func applyCompact() {
        compactButton.title = isCompact ? L.t("GROOT") : L.t("KLEIN")
        for content in compactHidden where content !== updateRow {
            content.isHidden = isCompact
        }
        updateRow.isHidden = !updateCanUpdate
        updatePreferredSize()
    }

    @objc private func compactTapped() {
        isCompact.toggle()
        UserDefaults.standard.set(isCompact, forKey: Self.compactKey)
        applyCompact()
        engine.notify()
    }

    /// Voor de UI-test: de kleine stand aan of uit zetten.
    func setCompact(_ compact: Bool) {
        guard isCompact != compact else { return }
        compactTapped()
    }

    /// Laat het paneel meegroeien als het doel of de lijst langer wordt.
    func updatePreferredSize() {
        guard let stack = mainStack else { return }
        updateWrapWidths(width: width)
        view.layoutSubtreeIfNeeded()
        let content = stack.fittingSize.height + inset * 2
        if abs(document.frame.height - content) > 0.5 || abs(document.frame.width - width) > 0.5 {
            document.frame = NSRect(x: 0, y: 0, width: width, height: content)
        }
        // Niet hoger dan wat er op het scherm past: de rest scrolt.
        let height = min(content, maxContentHeight)
        if abs(preferredContentSize.height - height) > 0.5
            || abs(preferredContentSize.width - width) > 0.5 {
            preferredContentSize = NSSize(width: width, height: height)
        }
    }

    /// Hoe hoog het paneel mag worden: het venster eromheen (titelbalk en
    /// randen) gaat eraf, de rest is voor de inhoud.
    private var maxContentHeight: CGFloat {
        let visible = NSScreen.main?.visibleFrame.height ?? 820
        return max(320, visible - 70)
    }

    // MARK: - Acties

    @objc private func primaryTapped() {
        switch engine.phase {
        case .idle, .breaking: engine.startFocus()
        case .working: engine.stopTimer()
        }
    }

    @objc private func taskTapped() {
        engine.completeTask()
    }

    @objc private func breakTapped() {
        engine.startBreak()
    }

    @objc private func settingsTapped() {
        onOpenSettings?()
    }

    @objc private func goalTapped() {
        if engine.goal.isEmpty {
            CoachActions.promptForGoal()
        } else {
            engine.completeGoal()
            CoachAlert.show(
                title: L.t("DOEL AFGEVINKT"),
                message: L.t("Mooi. Nieuwe dag, nieuw doel."),
                state: .good,
                sound: .good
            )
        }
    }

    @objc private func updateTapped() {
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
}

/// Een omgekeerd document: de inhoud begint bovenaan en groeit naar beneden.
private final class DashboardDocument: NSView {
    override var isFlipped: Bool { true }
}
