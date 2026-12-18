import AppKit

/// De blokkeerlijst in Instellingen: links apps, rechts websites, elk met een
/// vinkje. Aangevinkt = de coach houdt het tegen tijdens een focus-sessie.
/// Onderaan vul je een app-ID of een website-URL in en druk je op +.
final class BlockListEditor: NSView {
    /// Apps die je uit de lijst kunt aanvinken (naam + bundle-ID).
    static let knownApps: [(name: String, bundleID: String)] = [
        ("Chrome", "com.google.Chrome"),
        ("Safari", "com.apple.Safari"),
        ("Edge", "com.microsoft.edgemac"),
        ("Brave", "com.brave.Browser"),
        ("Firefox", "org.mozilla.firefox"),
        ("Steam", "com.valvesoftware.steam"),
        ("Epic Games", "com.epicgames.EpicGamesLauncher"),
        ("Discord", "com.hnc.Discord"),
        ("Twitch", "tv.twitch.Twitch"),
        ("WeChat", "com.tencent.xinWeChat"),
        ("Netflix", "com.netflix.Netflix")
    ]

    /// Websites die je uit de lijst kunt aanvinken (domeinen).
    static let knownSites: [String] = [
        "youtube.com",
        "netflix.com",
        "twitch.tv",
        "instagram.com",
        "tiktok.com",
        "x.com",
        "reddit.com"
    ]

    private let apps: BlockCheckColumn
    private let sites: BlockCheckColumn
    private let appField = NSTextField()
    private let siteField = NSTextField()
    private let addButton = PixelButton(title: "+", target: nil, action: nil)

    /// Wordt geroepen als er iets aan- of uitgevinkt of toegevoegd wordt.
    var onChange: (() -> Void)?

    /// Zelfde breedte als de kolommen erboven, zodat elk veld onder zijn lijst
    /// staat: links een app, rechts een website.
    private var columnWidth: CGFloat
    private var appsWidth: NSLayoutConstraint?
    private var sitesWidth: NSLayoutConstraint?
    private var appFieldWidth: NSLayoutConstraint?
    private var siteFieldWidth: NSLayoutConstraint?

    /// `columnWidth` per kolom; `visibleRows` = hoeveel regels je ziet voordat
    /// de lijst zelf scrolt (`nil` = alle regels, voor in het paneel dat zelf
    /// al scrolt).
    init(columnWidth: CGFloat = 166, visibleRows: Int? = 5) {
        self.columnWidth = columnWidth
        self.apps = BlockCheckColumn(title: L.t("APPS"), visibleRows: visibleRows)
        self.sites = BlockCheckColumn(title: L.t("WEBSITES (URL)"), visibleRows: visibleRows)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    // MARK: - Opbouw

    private func build() {
        configure(appField, placeholder: L.t("App-ID"))
        configure(siteField, placeholder: L.t("Website-URL"))
        appField.toolTip = L.t("Bundle-ID van een app, bijvoorbeeld com.google.Chrome (of gewoon Chrome)")
        siteField.toolTip = L.t("Website, bijvoorbeeld youtube.com of https://www.youtube.com")
        for field in [appField, siteField] {
            field.target = self
            field.action = #selector(addTapped)
        }

        addButton.target = self
        addButton.action = #selector(addTapped)
        addButton.fontSize = 13
        addButton.titleColor = .white
        addButton.fillColor = CoachPalette.red
        addButton.borderColor = CoachPalette.redDark
        addButton.toolTip = L.t("Toevoegen aan de lijst en meteen aanzetten")
        addButton.widthAnchor.constraint(equalToConstant: 28).isActive = true
        addButton.heightAnchor.constraint(equalToConstant: 24).isActive = true

        let columns = NSStackView(views: [apps, sites])
        columns.orientation = .horizontal
        columns.alignment = .top
        columns.spacing = 8
        columns.translatesAutoresizingMaskIntoConstraints = false

        let addRow = NSStackView(views: [appField, siteField, addButton])
        addRow.orientation = .horizontal
        addRow.alignment = .centerY
        addRow.spacing = 8
        addRow.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [columns, addRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        appsWidth = apps.widthAnchor.constraint(equalToConstant: columnWidth)
        sitesWidth = sites.widthAnchor.constraint(equalToConstant: columnWidth)
        // Twee velden, twee sprongen van 8 en het plusje van 28.
        appFieldWidth = appField.widthAnchor.constraint(equalToConstant: columnWidth - 18)
        siteFieldWidth = siteField.widthAnchor.constraint(equalToConstant: columnWidth - 18)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            addRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
            columns.widthAnchor.constraint(equalTo: stack.widthAnchor),
            appsWidth, sitesWidth, appFieldWidth, siteFieldWidth
        ].compactMap { $0 })

        apps.onChange = { [weak self] in self?.onChange?() }
        sites.onChange = { [weak self] in self?.onChange?() }
    }

    /// Andere breedte per kolom (als het paneel breder of smaller wordt).
    func setColumnWidth(_ value: CGFloat) {
        let clamped = max(120, value)
        guard abs(columnWidth - clamped) > 0.5 else { return }
        columnWidth = clamped
        appsWidth?.constant = clamped
        sitesWidth?.constant = clamped
        appFieldWidth?.constant = clamped - 18
        siteFieldWidth?.constant = clamped - 18
        needsLayout = true
    }

    private func configure(_ field: NSTextField, placeholder: String) {
        field.translatesAutoresizingMaskIntoConstraints = false
        field.font = CoachFont.mono(10.5)
        field.placeholderString = placeholder
        field.lineBreakMode = .byTruncatingTail
        field.cell?.isScrollable = true
    }

    // MARK: - Vullen en uitlezen

    func load(bundleIDs: [String], urls: [String]) {
        var appItems: [(label: String, key: String)] = Self.knownApps.map { ($0.name, $0.bundleID) }
        for id in bundleIDs where !appItems.contains(where: { $0.key == id }) {
            appItems.append((id, id))
        }
        apps.load(appItems, ticked: Set(bundleIDs))

        let cleaned = BlockRules.clean(urls)
        var siteItems: [(label: String, key: String)] = Self.knownSites.map { ($0, $0) }
        for site in cleaned where !siteItems.contains(where: { $0.key == site }) {
            siteItems.append((site, site))
        }
        sites.load(siteItems, ticked: Set(cleaned))
    }

    /// Alleen de aangevinkte apps.
    var bundleIDs: [String] { apps.tickedKeys }
    /// Alleen de aangevinkte websites.
    var urls: [String] { sites.tickedKeys }

    // MARK: - Toevoegen

    @objc private func addTapped() {
        let appText = appField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let siteText = siteField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        var added = false

        if !appText.isEmpty, let bundle = Self.bundleID(from: appText) {
            apps.add(label: Self.appName(for: bundle), key: bundle)
            appField.stringValue = ""
            added = true
        }
        if !siteText.isEmpty, let domain = BlockRules.domain(from: siteText) {
            sites.add(label: domain, key: domain)
            siteField.stringValue = ""
            added = true
        }
        if !added && (!appText.isEmpty || !siteText.isEmpty) {
            NSSound.beep()
        }
        if added { onChange?() }
    }

    /// "Chrome", "chrome" of "com.google.Chrome" → het bundle-ID. Een naam van
    /// een app in je Programmamap (zoals "Slack") wordt daar opgezocht.
    /// `nil` als het geen app-ID of app lijkt.
    static func bundleID(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        if let known = knownApps.first(where: {
            $0.bundleID.lowercased() == lower || $0.name.lowercased() == lower
        }) {
            return known.bundleID
        }
        // Een bundle-ID heeft een punt en geen spaties.
        if trimmed.contains("."), !trimmed.contains(" ") { return trimmed }
        return installedBundleID(named: trimmed)
    }

    /// Zoekt een app in de Programmamappen op naam en geeft het bundle-ID terug.
    static func installedBundleID(named name: String) -> String? {
        let fm = FileManager.default
        let folders = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        ]
        let wanted = name.lowercased().replacingOccurrences(of: ".app", with: "")
        guard !wanted.isEmpty, !wanted.contains("/") else { return nil }

        for folder in folders {
            guard let items = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            else { continue }
            for item in items where item.pathExtension.lowercased() == "app" {
                let appName = item.deletingPathExtension().lastPathComponent.lowercased()
                guard appName == wanted, let bundle = Bundle(url: item) else { continue }
                if let id = bundle.bundleIdentifier { return id }
            }
        }
        return nil
    }

    static func appName(for bundleID: String) -> String {
        knownApps.first(where: { $0.bundleID == bundleID })?.name ?? bundleID
    }
}

// MARK: - Eén kolom met vinkjes

/// Een kop, daaronder een lijst met vinkjes (scrollbaar als `visibleRows`
/// meegegeven is, anders zo hoog als de regels samen).
private final class BlockCheckColumn: NSView {
    private let scroll = NSScrollView()
    private let document = BlockListDocument()
    private var items: [(label: String, key: String)] = []
    private var ticked: Set<String> = []
    private var boxes: [NSButton] = []

    private let rowHeight: CGFloat = 20
    private let visibleRows: Int?
    private var scrollHeight: NSLayoutConstraint!

    /// Wordt geroepen als er een vinkje omgaat.
    var onChange: (() -> Void)?

    init(title: String, visibleRows: Int? = 5) {
        self.visibleRows = visibleRows
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false

        let label = PixelText.label(title, size: 9.5, weight: .bold, color: CoachPalette.muted)

        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.borderType = .bezelBorder
        scroll.hasVerticalScroller = visibleRows != nil
        scroll.autohidesScrollers = true
        scroll.documentView = document
        document.frame = NSRect(x: 0, y: 0, width: 170, height: 1)

        let stack = NSStackView(views: [label, scroll])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        scrollHeight = scroll.heightAnchor.constraint(equalToConstant: 110)
        scrollHeight.isActive = true

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            scroll.widthAnchor.constraint(equalTo: stack.widthAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    var tickedKeys: [String] {
        items.filter { ticked.contains($0.key) }.map(\.key)
    }

    func load(_ items: [(label: String, key: String)], ticked: Set<String>) {
        self.items = items
        self.ticked = ticked
        rebuild()
    }

    /// Zet een regel erbij (of vinkt hem aan als hij er al stond).
    func add(label: String, key: String) {
        if let index = items.firstIndex(where: { $0.key == key }) {
            ticked.insert(key)
            boxes[index].state = .on
            return
        }
        items.append((label, key))
        ticked.insert(key)
        rebuild()
    }

    private func rebuild() {
        for box in boxes { box.removeFromSuperview() }
        boxes = []
        for (index, item) in items.enumerated() {
            let box = NSButton(checkboxWithTitle: item.label, target: self, action: #selector(boxTapped(_:)))
            box.font = CoachFont.mono(10.5)
            box.lineBreakMode = .byTruncatingTail
            box.state = ticked.contains(item.key) ? .on : .off
            box.tag = index
            document.addSubview(box)
            boxes.append(box)
        }
        needsLayout = true
        layoutRows()
    }

    override func layout() {
        super.layout()
        layoutRows()
    }

    private func layoutRows() {
        let visible = scroll.contentView.bounds.width
        let width = visible > 1 ? visible : 170
        let content = CGFloat(max(items.count, 1)) * rowHeight + 4
        // Vijf regels hoog als hij scrollt; anders zo hoog als de regels samen.
        let cap = visibleRows.map { CGFloat($0) * rowHeight + 12 }
        let height = cap.map { min(content + 2, $0) } ?? (content + 2)
        if abs(scrollHeight.constant - height) > 0.5 {
            scrollHeight.constant = height
            needsLayout = true
        }
        scroll.hasVerticalScroller = cap.map { content + 2 > $0 } ?? false
        let target = NSRect(x: 0, y: 0, width: width, height: content)
        if document.frame != target { document.frame = target }
        for (index, box) in boxes.enumerated() {
            box.frame = NSRect(
                x: 2,
                y: 4 + CGFloat(index) * rowHeight,
                width: max(60, width - 4),
                height: rowHeight
            )
        }
    }

    @objc private func boxTapped(_ sender: NSButton) {
        guard sender.tag >= 0, sender.tag < items.count else { return }
        let key = items[sender.tag].key
        if sender.state == .on { ticked.insert(key) } else { ticked.remove(key) }
        onChange?()
    }
}

/// Een omgekeerd document: regel 0 staat bovenaan de lijst.
private final class BlockListDocument: NSView {
    override var isFlipped: Bool { true }
}
