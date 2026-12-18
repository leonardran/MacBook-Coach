import AppKit

/// Instellingenvenster: duur van de timer, dagdoel, opruimgedrag,
/// waarschuwingen en de lijst met afleidende apps.
final class SettingsWindowController: NSWindowController, SettingsPresenting {
    private let engine: CoachEngine

    /// Dit venster is de pixel-variant; het glazen venster heeft zijn eigen
    /// controller.
    var theme: AppTheme { .pixel }
    var isVisible: Bool { window?.isVisible == true }
    func closeWindow() { close() }

    private var focusField: NSTextField!
    private var breakField: NSTextField!
    private var dailyField: NSTextField!
    private var distractionField: NSTextField!
    private var batteryField: NSTextField!
    private var streakField: NSTextField!
    private var shortcutField: NSTextField!
    private let blockList = BlockListEditor()

    private var tidyDownloadsBox: NSButton!
    private var tidyDesktopBox: NSButton!
    private var tidyDocumentsBox: NSButton!
    private var tidyPicturesBox: NSButton!
    private var tidyMusicBox: NSButton!
    private var tidyMoviesBox: NSButton!
    private var tabsBox: NSButton!
    private var quitAppsBox: NSButton!
    private var blockBox: NSButton!
    private var roamingBox: NSButton!
    private var themeNoteLabel: NSTextField!
    private let themePicker = NSSegmentedControl(labels: AppTheme.allCases.map(\.title), trackingMode: .selectOne, target: nil, action: nil)
    private let languagePicker = NSSegmentedControl(labels: AppLanguage.allCases.map(\.title), trackingMode: .selectOne, target: nil, action: nil)
    private var languageNoteLabel: NSTextField!
    private var soundBox: NSButton!

    private var spritesLabel: NSTextField!
    private var versionLabel: NSTextField!
    private var magisterStatusLabel: NSTextField!
    private var magisterLoginButton: PixelButton!
    private var magisterFetchButton: PixelButton!
    private var magisterAutoBox: NSButton!

    private let contentWidth: CGFloat = 620
    private var updateObserver: NSObjectProtocol?
    private var magisterObserver: NSObjectProtocol?
    private var loadedRevision = -1
    private var loadedLanguage: AppLanguage = .dutch

    init(engine: CoachEngine) {
        self.engine = engine
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 580, height: 560),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = L.t("MacBook Coach — Instellingen")
        window.isReleasedWhenClosed = false
        super.init(window: window)
        buildUI()
        loadValues()
        updateObserver = NotificationCenter.default.addObserver(
            forName: UpdateService.didChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshVersionLabel()
        }
        magisterObserver = NotificationCenter.default.addObserver(
            forName: MagisterService.didChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.refreshMagister()
        }
    }

    deinit {
        if let updateObserver {
            NotificationCenter.default.removeObserver(updateObserver)
        }
        if let magisterObserver {
            NotificationCenter.default.removeObserver(magisterObserver)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    /// Toont het venster met de stand van nu: ook wat er via het menu is
    /// veranderd staat hier meteen goed. Staat het venster al open, dan
    /// blijven je invulvelden staan en komt het alleen naar voren.
    func present() {
        if window?.isVisible != true { loadValues() }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    /// Als er via het menu iets aan de instellingen veranderde terwijl dit
    /// venster openstaat, kloppen de velden hier meteen weer. Ben je zelf in
    /// dit venster aan het typen, dan blijft je invoer staan.
    func syncIfNeeded() {
        guard window?.isVisible == true,
              window?.isKeyWindow == false,
              loadedRevision != engine.settingsRevision
        else { return }
        if loadedLanguage != engine.settings.language {
            rebuildUI()
        } else {
            loadValues()
        }
    }

    // MARK: - UI

    private func buildUI() {
        guard let window else { return }

        let root = NSView(frame: NSRect(x: 0, y: 0, width: contentWidth, height: 560))
        root.wantsLayer = true
        root.layer?.backgroundColor = CoachPalette.paper.cgColor

        focusField = numberField("25")
        breakField = numberField("5")
        dailyField = numberField("180")
        distractionField = numberField("90")
        batteryField = numberField("20")
        streakField = numberField("45")
        shortcutField = textField("")

        tidyDownloadsBox = checkbox(L.t("Downloads opruimen"), #selector(toggleChanged))
        tidyDesktopBox = checkbox(L.t("Bureaublad opruimen"), #selector(toggleChanged))
        tidyDocumentsBox = checkbox(L.t("Documenten opruimen"), #selector(toggleChanged))
        tidyPicturesBox = checkbox(L.t("Afbeeldingen opruimen"), #selector(toggleChanged))
        tidyMusicBox = checkbox(L.t("Muziek opruimen"), #selector(toggleChanged))
        tidyMoviesBox = checkbox(L.t("Films opruimen"), #selector(toggleChanged))
        tabsBox = checkbox(L.t("Tabbladen tellen bij check-up (vraagt toestemming)"), #selector(toggleChanged))
        quitAppsBox = checkbox(L.t("Focus-modus sluit apps echt af (anders verbergen)"), #selector(toggleChanged))
        blockBox = checkbox(L.t("Tijdens focus afleidende apps meteen weer sluiten"), #selector(toggleChanged))
        roamingBox = checkbox(L.t("Coach loopt over je scherm"), #selector(toggleChanged))
        soundBox = checkbox(L.t("Geluid bij waarschuwingen"), #selector(toggleChanged))

        spritesLabel = PixelText.label("", size: 10, color: CoachPalette.muted)
        spritesLabel.lineBreakMode = .byTruncatingTail
        versionLabel = PixelText.label("", size: 10, color: CoachPalette.muted)
        versionLabel.lineBreakMode = .byTruncatingMiddle

        magisterStatusLabel = PixelText.label(L.t("Niet gekoppeld"), size: 10.5, color: CoachPalette.muted)
        magisterStatusLabel.lineBreakMode = .byTruncatingTail
        magisterStatusLabel.widthAnchor.constraint(equalToConstant: 350).isActive = true
        magisterLoginButton = PixelButton(title: L.t("INLOGGEN"), target: self, action: #selector(magisterLoginTapped))
        magisterLoginButton.fontSize = 10.5
        magisterLoginButton.widthAnchor.constraint(equalToConstant: 140).isActive = true
        magisterLoginButton.heightAnchor.constraint(equalToConstant: 26).isActive = true
        magisterFetchButton = PixelButton(title: L.t("NU OPHALEN"), target: self, action: #selector(magisterFetchTapped))
        magisterFetchButton.fontSize = 10.5
        magisterFetchButton.widthAnchor.constraint(equalToConstant: 140).isActive = true
        magisterFetchButton.heightAnchor.constraint(equalToConstant: 26).isActive = true
        magisterAutoBox = checkbox(L.t("Huiswerk voor morgen automatisch ophalen"), #selector(toggleChanged))

        themePicker.selectedSegment = 0
        themePicker.target = self
        themePicker.action = #selector(themePicked)
        themePicker.segmentStyle = .rounded
        themeNoteLabel = PixelText.wrapping(L.t("Pixel is het oude dashboard. Liquid Glass is de nieuwe variant in SwiftUI met de ontwerptaal van Apple; het venster past zich even aan de nieuwe maat aan."), size: 10, color: CoachPalette.muted)
        themeNoteLabel.maximumNumberOfLines = 3
        themeNoteLabel.preferredMaxLayoutWidth = 360

        languagePicker.target = self
        languagePicker.action = #selector(languagePicked)
        languagePicker.segmentStyle = .rounded
        languageNoteLabel = PixelText.wrapping(L.t("De app wisselt meteen van taal: dashboard, menu, meldingen en dit venster."), size: 10, color: CoachPalette.muted)
        languageNoteLabel.maximumNumberOfLines = 2
        languageNoteLabel.preferredMaxLayoutWidth = 360

        let empty = NSGridCell.emptyContentView
        var sectionRows: [Int] = []
        var rows: [[NSView]] = []
        func section(_ title: String) {
            sectionRows.append(rows.count)
            rows.append([caption(title, section: true), empty])
        }

        section(L.t("TIMER"))
        rows.append([caption(L.t("Focusduur (minuten)")), focusField])
        rows.append([caption(L.t("Pauzeduur (minuten)")), breakField])
        rows.append([caption(L.t("Dagdoel (focusminuten)")), dailyField])
        section(L.t("OPRUIMEN & CHECK-UP"))
        let tidyLeft = NSStackView(views: [tidyDownloadsBox, tidyDocumentsBox, tidyMusicBox])
        let tidyRight = NSStackView(views: [tidyDesktopBox, tidyPicturesBox, tidyMoviesBox])
        for column in [tidyLeft, tidyRight] {
            column.orientation = .vertical
            column.alignment = .leading
            column.spacing = 4
            column.translatesAutoresizingMaskIntoConstraints = false
        }
        let tidyGrid = NSStackView(views: [tidyLeft, tidyRight])
        tidyGrid.orientation = .horizontal
        tidyGrid.alignment = .top
        tidyGrid.spacing = 14
        tidyGrid.translatesAutoresizingMaskIntoConstraints = false
        tidyGrid.toolTip = L.t("Losse bestanden in deze mappen gaan naar Afbeeldingen, Video's, Documenten en Audio. De eerste keer vraagt macOS om toegang.")
        rows.append([empty, tidyGrid])
        rows.append([empty, tabsBox])
        section(L.t("FOCUS-MODUS"))
        rows.append([empty, quitAppsBox])
        rows.append([empty, blockBox])
        rows.append([empty, roamingBox])
        rows.append([caption(L.t("Niet Storen-shortcut")), shortcutField])
        rows.append([caption(L.t("Tegenhouden tijdens focus")), blockList])
        // Aan- en uitvinken in de lijst geldt meteen: je hoeft niet op OPSLAAN
        // te wachten en een dichtgeklikt venster gooit het niet weg.
        blockList.onChange = { [weak self] in self?.applyBlockList() }
        section(L.t("WAARSCHUWINGEN"))
        rows.append([caption(L.t("Afleiding na (sec)")), distractionField])
        rows.append([caption(L.t("Batterij onder (%)")), batteryField])
        rows.append([caption(L.t("Pauze na (min)")), streakField])
        rows.append([empty, soundBox])
        section(L.t("MAGISTER"))
        rows.append([caption(L.t("Magister")), magisterStatusLabel])
        let magisterButtons = NSStackView(views: [magisterLoginButton, magisterFetchButton])
        magisterButtons.orientation = .horizontal
        magisterButtons.alignment = .centerY
        magisterButtons.spacing = 8
        magisterButtons.translatesAutoresizingMaskIntoConstraints = false
        rows.append([empty, magisterButtons])
        rows.append([empty, magisterAutoBox])
        section(L.t("WEERGAVE"))
        let themeLabels = NSStackView(views: [caption(L.t("Thema")), themePicker])
        themeLabels.orientation = .vertical
        themeLabels.alignment = .leading
        themeLabels.spacing = 4
        themeLabels.translatesAutoresizingMaskIntoConstraints = false
        rows.append([empty, themeLabels])
        rows.append([empty, themeNoteLabel])
        let languageLabels = NSStackView(views: [caption(L.t("Taal")), languagePicker])
        languageLabels.orientation = .vertical
        languageLabels.alignment = .leading
        languageLabels.spacing = 4
        languageLabels.translatesAutoresizingMaskIntoConstraints = false
        rows.append([empty, languageLabels])
        rows.append([empty, languageNoteLabel])
        section(L.t("SPRITES"))
        rows.append([empty, spritesLabel])
        rows.append([empty, versionLabel])

        let grid = NSGridView(views: rows)
        grid.translatesAutoresizingMaskIntoConstraints = false
        grid.rowSpacing = 6
        grid.columnSpacing = 14
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .leading
        for row in sectionRows {
            grid.mergeCells(
                inHorizontalRange: NSRange(location: 0, length: 2),
                verticalRange: NSRange(location: row, length: 1)
            )
            grid.cell(atColumnIndex: 0, rowIndex: row).xPlacement = .leading
        }

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.addArrangedSubview(header())
        stack.addArrangedSubview(grid)
        stack.addArrangedSubview(PixelText.divider())
        stack.addArrangedSubview(buttonRow())

        let scroll = NSScrollView()
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        root.addSubview(scroll)

        let document = FlippedSettingsView()
        document.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = document
        document.addSubview(stack)

        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: root.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: root.bottomAnchor),

            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),

            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: document.topAnchor, constant: 20),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor, constant: -20),
            grid.widthAnchor.constraint(equalToConstant: contentWidth - 40)
        ])

        window.contentView = root
        root.layoutSubtreeIfNeeded()
        let wanted = stack.fittingSize.height + 40
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame.height ?? 820
        let height = min(wanted, max(480, visible - 80))
        window.setContentSize(NSSize(width: contentWidth, height: height))
        window.minSize = NSSize(width: contentWidth, height: 480)
        window.center()
    }

    /// Kop van het venster: de coach (uit de sprite-sheet, of je eigen
    /// hero.png) naast de titel.
    private func header() -> NSView {
        let title = PixelText.label(L.t("JE COACH"), size: 17, weight: .bold)
        let sub = PixelText.label(L.t("Hij kijkt mee. Jij doet het werk."), size: 10, color: CoachPalette.muted)
        let text = NSStackView(views: [title, sub])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 4

        let row = NSStackView()
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 14

        if let hero = SpriteLibrary.image(named: "hero") {
            let height: CGFloat = 84
            let width = height * hero.size.width / max(1, hero.size.height)
            let view = NSImageView(frame: .zero)
            view.image = hero
            view.imageScaling = .scaleProportionallyUpOrDown
            view.translatesAutoresizingMaskIntoConstraints = false
            view.widthAnchor.constraint(equalToConstant: width).isActive = true
            view.heightAnchor.constraint(equalToConstant: height).isActive = true
            row.addArrangedSubview(view)
        }
        row.addArrangedSubview(text)
        return row
    }

    private func buttonRow() -> NSView {
        let save = PixelButton(title: L.t("OPSLAAN"), target: self, action: #selector(save))
        save.fillColor = CoachPalette.red
        save.borderColor = CoachPalette.redDark
        save.titleColor = .white
        save.widthAnchor.constraint(equalToConstant: 120).isActive = true

        let sprites = PixelButton(title: L.t("SPRITES-MAP"), target: self, action: #selector(openSprites))
        sprites.widthAnchor.constraint(equalToConstant: 130).isActive = true

        let cancel = PixelButton(title: L.t("ANNULEREN"), target: self, action: #selector(cancel))
        cancel.widthAnchor.constraint(equalToConstant: 120).isActive = true

        let row = NSStackView(views: [sprites, cancel, save])
        row.orientation = .horizontal
        row.spacing = 10
        row.translatesAutoresizingMaskIntoConstraints = false
        return row
    }

    private func caption(_ text: String, section: Bool = false) -> NSTextField {
        if section {
            let label = PixelText.label(text, size: 9.5, weight: .bold, color: CoachPalette.red)
            return label
        }
        return PixelText.label(text, size: 11, color: CoachPalette.ink)
    }

    private func numberField(_ value: String) -> NSTextField {
        let field = NSNumberField()
        field.stringValue = value
        field.font = CoachFont.mono(12)
        field.alignment = .right
        field.translatesAutoresizingMaskIntoConstraints = false
        field.widthAnchor.constraint(equalToConstant: 78).isActive = true
        return field
    }

    private func textField(_ value: String) -> NSTextField {
        let field = NSTextField(string: value)
        field.font = CoachFont.mono(12)
        field.translatesAutoresizingMaskIntoConstraints = false
        field.placeholderString = L.t("bijv. Focus aan")
        field.widthAnchor.constraint(equalToConstant: 300).isActive = true
        return field
    }

    private func checkbox(_ title: String, _ action: Selector) -> NSButton {
        let button = NSButton(checkboxWithTitle: title, target: self, action: action)
        button.font = CoachFont.mono(11)
        button.translatesAutoresizingMaskIntoConstraints = false
        return button
    }

    @objc private func toggleChanged() {}

    /// Wisselen van thema gebeurt meteen (ook zonder Opslaan), zodat je het
    /// verschil ziet terwijl je het instellingenvenster openhoudt.
    @objc private func themePicked() {
        let index = themePicker.selectedSegment
        guard AppTheme.allCases.indices.contains(index) else { return }
        let theme = AppTheme.allCases[index]
        // Dit venster blijft het pixelvenster (leesbaar op papier); het
        // glazen venster komt bij de volgende keer openen. Alleen het
        // dashboard wisselt meteen.
        ThemeLibrary.apply(.pixel, to: window)
        engine.updateSettings { $0.theme = theme }
        loadedRevision = engine.settingsRevision
    }

    /// Wisselen van taal geldt meteen: dit venster bouwt zichzelf opnieuw op
    /// in de nieuwe taal, zodat je meteen ziet wat er verandert.
    @objc private func languagePicked() {
        let index = languagePicker.selectedSegment
        guard AppLanguage.allCases.indices.contains(index) else { return }
        let language = AppLanguage.allCases[index]
        guard language != engine.settings.language else { return }
        engine.updateSettings { $0.language = language }
        rebuildUI()
    }

    private func rebuildUI() {
        window?.contentView = nil
        window?.title = L.t("MacBook Coach — Instellingen")
        buildUI()
        loadValues()
    }

    // MARK: - Waarden

    private func loadValues() {
        let settings = engine.settings
        focusField.stringValue = "\(settings.focusMinutes)"
        breakField.stringValue = "\(settings.breakMinutes)"
        dailyField.stringValue = "\(settings.dailyGoalMinutes)"
        distractionField.stringValue = "\(settings.distractionWarnSeconds)"
        batteryField.stringValue = "\(settings.batteryWarnPercent)"
        streakField.stringValue = "\(settings.streakWarnMinutes)"
        shortcutField.stringValue = settings.doNotDisturbShortcutName
        blockList.load(bundleIDs: settings.distractionBundleIDs, urls: settings.blockedURLs)

        tidyDownloadsBox.state = settings.tidyDownloads ? .on : .off
        tidyDesktopBox.state = settings.tidyDesktop ? .on : .off
        tidyDocumentsBox.state = settings.tidyDocuments ? .on : .off
        tidyPicturesBox.state = settings.tidyPictures ? .on : .off
        tidyMusicBox.state = settings.tidyMusic ? .on : .off
        tidyMoviesBox.state = settings.tidyMovies ? .on : .off
        tabsBox.state = settings.countBrowserTabs ? .on : .off
        quitAppsBox.state = settings.focusQuitsApps ? .on : .off
        blockBox.state = settings.blockDistractingApps ? .on : .off
        roamingBox.state = settings.roamingCoach ? .on : .off
        soundBox.state = settings.soundEnabled ? .on : .off
        magisterAutoBox.state = settings.magisterAutoFetch ? .on : .off
        themePicker.selectedSegment = AppTheme.allCases.firstIndex(of: settings.theme) ?? 0
        languagePicker.selectedSegment = AppLanguage.allCases.firstIndex(of: settings.language) ?? 0

        let found = SpriteLibrary.availableCustomSprites()
        spritesLabel.stringValue = found.isEmpty
            ? L.t("Eigen sprites: geen — de ingebouwde coach is in gebruik.")
            : L.f("Eigen sprites: %@", found.joined(separator: ", "))

        refreshVersionLabel()
        refreshMagister()
        loadedRevision = engine.settingsRevision
        loadedLanguage = settings.language
    }

    private func refreshMagister() {
        guard magisterStatusLabel != nil else { return }
        let service = MagisterService.shared
        switch service.state {
        case .loggedOut:
            if let error = service.lastError {
                magisterStatusLabel.stringValue = L.f("Niet gekoppeld — %@", error)
            } else {
                magisterStatusLabel.stringValue = L.t("Niet gekoppeld")
            }
            magisterStatusLabel.textColor = CoachPalette.muted
            magisterLoginButton.title = L.t("INLOGGEN")
            magisterLoginButton.isEnabled = true
            magisterFetchButton.isEnabled = false
        case .loggingIn:
            magisterStatusLabel.stringValue = L.t("Bezig met inloggen in Magister…")
            magisterStatusLabel.textColor = CoachPalette.muted
            magisterLoginButton.title = L.t("INLOGGEN")
            magisterLoginButton.isEnabled = false
            magisterFetchButton.isEnabled = false
        case .loggedIn(let name):
            var line = name.isEmpty ? L.t("Gekoppeld") : L.f("Gekoppeld als %@", name)
            if let date = service.lastFetch {
                line += L.f(" · opgehaald %@", clock(date))
            }
            if let error = service.lastError {
                line += L.f(" · %@", error)
            }
            magisterStatusLabel.stringValue = line
            magisterStatusLabel.textColor = service.lastError == nil ? CoachPalette.ink : CoachPalette.muted
            magisterLoginButton.title = L.t("LOSKOPPELEN")
            magisterLoginButton.isEnabled = true
            magisterFetchButton.isEnabled = !service.isBusy
        case .failed(let message):
            magisterStatusLabel.stringValue = L.f("Niet gekoppeld — %@", message)
            magisterStatusLabel.textColor = CoachPalette.muted
            magisterLoginButton.title = L.t("INLOGGEN")
            magisterLoginButton.isEnabled = true
            magisterFetchButton.isEnabled = false
        }
    }

    private func clock(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    @objc private func magisterLoginTapped() {
        let service = MagisterService.shared
        if service.state.isLoggedIn {
            service.logout()
        } else {
            service.login(manualFetch: false)
        }
        refreshMagister()
    }

    @objc private func magisterFetchTapped() {
        MagisterService.shared.fetchTomorrow(manual: true)
        refreshMagister()
    }

    /// Versie en bron: uit de cache, zodat het venster meteen opent; de
    /// achtergrondcontrole laat de regel vanzelf bijwerken.
    private func refreshVersionLabel() {
        let info = InstallInfo.load()
        let update = UpdateService.quickStatus()
        let version = info?.version ?? update.version ?? L.t("onbekend")
        if let source = update.sourcePath {
            versionLabel.stringValue = update.available
                ? L.f("Versie %@ · nieuwere bron gevonden — bijwerken kan", version)
                : L.f("Versie %@ · bron: %@", version, source)
        } else {
            versionLabel.stringValue = L.f("Versie %@ · bijwerken via het installer-bestand", version)
        }
    }

    /// De vinklijst geldt meteen: wat je aan- of uitvinkt is vanaf dat moment
    /// wat de coach tegenhoudt (en wat hij laat staan).
    private func applyBlockList() {
        engine.updateSettings { settings in
            settings.distractionBundleIDs = blockList.bundleIDs
            settings.blockedURLs = blockList.urls
        }
        loadedRevision = engine.settingsRevision
    }

    @objc private func save() {
        let magisterWasOn = engine.settings.magisterAutoFetch
        engine.updateSettings { settings in
            settings.focusMinutes = intValue(focusField, fallback: settings.focusMinutes)
            settings.breakMinutes = intValue(breakField, fallback: settings.breakMinutes)
            settings.dailyGoalMinutes = intValue(dailyField, fallback: settings.dailyGoalMinutes)
            settings.distractionWarnSeconds = intValue(distractionField, fallback: settings.distractionWarnSeconds)
            settings.batteryWarnPercent = intValue(batteryField, fallback: settings.batteryWarnPercent)
            settings.streakWarnMinutes = intValue(streakField, fallback: settings.streakWarnMinutes)
            settings.doNotDisturbShortcutName = shortcutField.stringValue.trimmingCharacters(in: .whitespaces)
            // Ook een lege lijst telt: dan houdt de coach niets tegen.
            settings.distractionBundleIDs = blockList.bundleIDs
            settings.blockedURLs = blockList.urls
            settings.tidyDownloads = tidyDownloadsBox.state == .on
            settings.tidyDesktop = tidyDesktopBox.state == .on
            settings.tidyDocuments = tidyDocumentsBox.state == .on
            settings.tidyPictures = tidyPicturesBox.state == .on
            settings.tidyMusic = tidyMusicBox.state == .on
            settings.tidyMovies = tidyMoviesBox.state == .on
            settings.countBrowserTabs = tabsBox.state == .on
            settings.focusQuitsApps = quitAppsBox.state == .on
            settings.blockDistractingApps = blockBox.state == .on
            settings.roamingCoach = roamingBox.state == .on
            settings.soundEnabled = soundBox.state == .on
            settings.magisterAutoFetch = magisterAutoBox.state == .on
            settings.language = AppLanguage.allCases[
                min(max(languagePicker.selectedSegment, 0), AppLanguage.allCases.count - 1)
            ]
        }
        if magisterWasOn != engine.settings.magisterAutoFetch {
            MagisterService.shared.autoFetchSettingChanged()
        }

        engine.say(L.t("Instellingen opgeslagen. Nu uitvoeren."), flash: .good, seconds: 6)
        close()
    }

    @objc private func cancel() {
        close()
    }

    @objc private func openSprites() {
        Paths.ensure()
        NSWorkspace.shared.open(Paths.spritesDir)
    }

    private func intValue(_ field: NSTextField, fallback: Int) -> Int {
        Int(field.stringValue.trimmingCharacters(in: .whitespaces)) ?? fallback
    }
}

/// Alleen cijfers accepteren in de getalvelden.
private final class NSNumberField: NSTextField {
    override func textDidEndEditing(_ notification: Notification) {
        stringValue = stringValue.filter(\.isNumber)
        super.textDidEndEditing(notification)
    }
}

/// Scroll-document dat bovenaan begint (NSView is standaard niet omgekeerd).
private final class FlippedSettingsView: NSView {
    override var isFlipped: Bool { true }
}
