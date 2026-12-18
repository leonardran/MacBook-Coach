import AppKit

/// De daglijst in het paneel: per regel een vinkje, de tekst, een tijd en een
/// kruisje om de regel weg te halen. Onderaan zet je iets nieuws neer.
final class TodayListView: NSView, NSTextFieldDelegate {
    var onToggle: ((String) -> Void)?
    var onDelete: ((String) -> Void)?
    var onRename: ((String, String) -> Void)?
    var onRetime: ((String, String) -> Void)?
    var onAdd: ((String, String) -> Void)?
    /// Zet het klembord (bijv. huiswerk uit Magister) als taken op de lijst.
    var onImportClipboard: (() -> Void)?
    /// Plakken van meerdere regels in het invulveld: alle regels als taken.
    var onImportText: ((String) -> Void)?

    private let countLabel = PixelText.label("", size: 9.5, color: CoachPalette.muted)
    private let pasteButton = PixelButton(title: L.t("PLAK"), target: nil, action: nil)
    private let rowsScroll = NSScrollView()
    private let rowsDocument = TodoRowsDocument()
    private let emptyLabel = PixelText.label(
        L.t("Nog niets op de lijst. Zet hieronder je eerste taak."),
        size: 9.5,
        color: CoachPalette.muted
    )
    private let addTitle = NSTextField()
    private let addTime = NSTextField()
    private let addButton = PixelButton(title: "+", target: nil, action: nil)

    private var rows: [TodoRowView] = []
    /// Alles wat er in de lijst staat, van boven naar beneden: koppen en regels.
    private var lines: [Line] = []
    private var signature = ""
    /// Niet herbouwen terwijl je in een regel typt: dat zou het veld onder je
    /// vingers weghalen.
    private var editing = false
    private var scrollHeight: NSLayoutConstraint!

    private let rowHeight: CGFloat = 24
    private let rowGap: CGFloat = 6
    private let headingHeight: CGFloat = 15
    private let headingGap: CGFloat = 3

    private struct Line {
        let view: NSView
        let height: CGFloat
        let gap: CGFloat
    }
    /// Hoeveel regels je ziet voordat de lijst zelf gaat scrollen. `nil` = alle
    /// regels, voor in het paneel dat zelf al scrolt.
    private let visibleRows: Int?

    init(visibleRows: Int? = 5) {
        self.visibleRows = visibleRows
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        build()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    // MARK: - Opbouw

    private func build() {
        let header = NSView()
        header.translatesAutoresizingMaskIntoConstraints = false
        let title = PixelText.label(L.t("CHECKLIST"), size: 10, color: CoachPalette.muted)
        header.addSubview(title)
        header.addSubview(countLabel)

        pasteButton.target = self
        pasteButton.action = #selector(pasteTapped)
        pasteButton.fontSize = 9.5
        pasteButton.titleColor = CoachPalette.ink
        pasteButton.fillColor = CoachPalette.panel
        pasteButton.borderColor = CoachPalette.grid
        pasteButton.toolTip = L.t("Zet gekopieerde tekst (bijv. huiswerk uit Magister) als taken op de lijst")
        pasteButton.widthAnchor.constraint(equalToConstant: 46).isActive = true
        pasteButton.heightAnchor.constraint(equalToConstant: 18).isActive = true
        header.addSubview(pasteButton)

        rowsScroll.translatesAutoresizingMaskIntoConstraints = false
        rowsScroll.drawsBackground = false
        rowsScroll.borderType = .noBorder
        rowsScroll.hasVerticalScroller = false
        rowsScroll.autohidesScrollers = true
        rowsScroll.documentView = rowsDocument
        rowsDocument.frame = NSRect(x: 0, y: 0, width: 300, height: 1)

        emptyLabel.maximumNumberOfLines = 2
        emptyLabel.lineBreakMode = .byWordWrapping

        configureField(addTitle, size: 11)
        addTitle.placeholderString = L.t("Wat wil je doen? (morgen: …)")
        addTitle.target = self
        addTitle.action = #selector(addTapped)
        addTitle.delegate = self
        addTitle.setContentHuggingPriority(.defaultLow, for: .horizontal)

        configureField(addTime, size: 10.5)
        addTime.placeholderString = "--:--"
        addTime.alignment = .center
        addTime.target = self
        addTime.action = #selector(addTapped)
        addTime.widthAnchor.constraint(equalToConstant: 46).isActive = true

        addButton.target = self
        addButton.action = #selector(addTapped)
        addButton.fontSize = 12
        addButton.titleColor = .white
        addButton.fillColor = CoachPalette.red
        addButton.borderColor = CoachPalette.redDark
        addButton.widthAnchor.constraint(equalToConstant: 26).isActive = true
        addButton.heightAnchor.constraint(equalToConstant: 24).isActive = true

        let addRow = NSStackView(views: [addTitle, addTime, addButton])
        addRow.orientation = .horizontal
        addRow.alignment = .centerY
        addRow.spacing = 6
        addRow.translatesAutoresizingMaskIntoConstraints = false

        let stack = NSStackView(views: [header, rowsScroll, emptyLabel, addRow])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 8
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),

            title.leadingAnchor.constraint(equalTo: header.leadingAnchor),
            title.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            pasteButton.trailingAnchor.constraint(equalTo: header.trailingAnchor),
            pasteButton.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            countLabel.trailingAnchor.constraint(equalTo: pasteButton.leadingAnchor, constant: -8),
            countLabel.centerYAnchor.constraint(equalTo: header.centerYAnchor),
            countLabel.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: 8),
            header.heightAnchor.constraint(equalToConstant: 18)
        ])

        scrollHeight = rowsScroll.heightAnchor.constraint(equalToConstant: 0)
        scrollHeight.isActive = true

        for row in [header, rowsScroll, emptyLabel, addRow] {
            row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }

    private func configureField(_ field: NSTextField, size: CGFloat) {
        field.translatesAutoresizingMaskIntoConstraints = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = CoachFont.mono(size)
        field.lineBreakMode = .byTruncatingTail
        field.cell?.wraps = false
        field.cell?.isScrollable = true
    }

    // MARK: - Tijden en regels

    override func layout() {
        super.layout()
        layoutRows()
    }

    private func layoutRows() {
        let width = rowsScroll.contentView.bounds.width
        guard width > 1 else { return }
        var y: CGFloat = 0
        for line in lines {
            line.view.frame = NSRect(x: 0, y: y, width: width, height: line.height)
            y += line.height + line.gap
        }
        rowsDocument.frame = NSRect(x: 0, y: 0, width: width, height: max(1, y))
    }

    // MARK: - Verversen

    func render(_ todos: TodayTodos) {
        guard !editing else { return }

        let sections = todos.sections()
        let items = sections.flatMap(\.items)
        countLabel.stringValue = todos.summary
        countLabel.textColor = todos.doneCount > 0 && todos.openCount == 0
            ? CoachPalette.green
            : CoachPalette.muted

        let next = sections.map { section in
            section.title + "¶" + section.items
                .map { "\($0.id)|\($0.done)|\($0.title)|\($0.minutes ?? -1)" }
                .joined(separator: "§")
        }.joined(separator: "¦")

        if next != signature {
            signature = next
            rebuild(sections)
        } else {
            for row in rows {
                if let item = items.first(where: { $0.id == row.id }) { row.update(item) }
            }
        }
        updateHeights()
    }

    /// Koppen ("VANDAAG", "MORGEN") boven de regels van die dag.
    private func rebuild(_ sections: [TodayTodos.Section]) {
        for line in lines {
            line.view.removeFromSuperview()
        }
        lines = []
        rows = []

        let showHeadings = sections.count > 1
        for section in sections {
            if showHeadings {
                let heading = PixelText.label(section.title, size: 9.5, weight: .bold, color: CoachPalette.muted)
                rowsDocument.addSubview(heading)
                lines.append(Line(view: heading, height: headingHeight, gap: headingGap))
            }
            for item in section.items {
                let row = TodoRowView(item: item)
                row.onToggle = { [weak self] in self?.onToggle?(item.id) }
                row.onDelete = { [weak self] in self?.onDelete?(item.id) }
                row.onCommitTitle = { [weak self] text in self?.onRename?(item.id, text) }
                row.onCommitTime = { [weak self] text in self?.onRetime?(item.id, text) }
                row.onEditing = { [weak self] busy in self?.editing = busy }
                rowsDocument.addSubview(row)
                rows.append(row)
                lines.append(Line(view: row, height: rowHeight, gap: rowGap))
            }
        }
        needsLayout = true
        layoutRows()
    }

    private func updateHeights() {
        let empty = lines.isEmpty
        rowsScroll.isHidden = empty
        emptyLabel.isHidden = !empty

        let full = lines.reduce(CGFloat(0)) { $0 + $1.height + $1.gap } - (lines.last?.gap ?? 0)
        // Ruimte voor `visibleRows` regels, plus de koppen die erbij horen:
        // anders valt de groep van morgen net buiten beeld.
        let headings = lines
            .filter { $0.height != rowHeight }
            .reduce(CGFloat(0)) { $0 + $1.height + $1.gap }
        let cap = visibleRows.map { CGFloat($0) * (rowHeight + rowGap) - rowGap + headings }
        let height = max(0, cap.map { min(full, $0) } ?? full)
        if abs(scrollHeight.constant - height) > 0.5 {
            scrollHeight.constant = height
            needsLayout = true
        }
        rowsScroll.hasVerticalScroller = cap.map { full > $0 } ?? false
        rowsScroll.scrollerStyle = .legacy
    }

    // MARK: - Acties

    @objc private func pasteTapped() {
        DispatchQueue.main.async { [weak self] in self?.onImportClipboard?() }
    }

    /// Een geplakte huiswerktekst (meerdere regels) komt als losse taken op de
    /// lijst; één regel plak je gewoon in het veld om hem nog aan te passen.
    private func importPastedLines() -> Bool {
        let text = addTitle.stringValue
        guard text.contains(where: { $0.isNewline }) else { return false }
        addTitle.stringValue = ""
        addTime.stringValue = ""
        DispatchQueue.main.async { [weak self] in self?.onImportText?(text) }
        return true
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, field === addTitle else { return }
        if field.stringValue.contains(where: { $0.isNewline }) {
            DispatchQueue.main.async { [weak self] in _ = self?.importPastedLines() }
        }
    }

    @objc private func addTapped() {
        if importPastedLines() { return }
        let title = addTitle.stringValue
        let time = addTime.stringValue
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        addTitle.stringValue = ""
        addTime.stringValue = ""
        DispatchQueue.main.async { [weak self] in
            self?.onAdd?(title, time)
            if let self { self.window?.makeFirstResponder(self.addTitle) }
        }
    }
}

/// Een omgekeerd document: regel 0 staat bovenaan de lijst.
private final class TodoRowsDocument: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Eén regel

/// Eén regel op de daglijst. Tekst en tijd zijn hier meteen te bewerken: Enter
/// of ergens anders klikken bewaart wat je typt.
private final class TodoRowView: NSView, NSTextFieldDelegate {
    let id: String

    var onToggle: (() -> Void)?
    var onDelete: (() -> Void)?
    var onCommitTitle: ((String) -> Void)?
    var onCommitTime: ((String) -> Void)?
    var onEditing: ((Bool) -> Void)?

    private let check = PixelButton(title: "", target: nil, action: nil)
    private let titleField = NSTextField()
    private let timeField = NSTextField()

    init(item: TodoItem) {
        id = item.id
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = true

        check.target = self
        check.action = #selector(checkTapped)
        check.fontSize = 11
        check.titleColor = .white
        check.widthAnchor.constraint(equalToConstant: 20).isActive = true
        check.heightAnchor.constraint(equalToConstant: 20).isActive = true

        configure(titleField, size: 11.5)
        titleField.placeholderString = L.t("Wat ga je doen?")
        titleField.setContentHuggingPriority(.defaultLow, for: .horizontal)

        configure(timeField, size: 10.5)
        timeField.placeholderString = "--:--"
        timeField.alignment = .center
        timeField.widthAnchor.constraint(equalToConstant: 46).isActive = true

        let remove = PixelButton(title: "×", target: self, action: #selector(deleteTapped))
        remove.fontSize = 12.5
        remove.fillColor = CoachPalette.paper
        remove.borderColor = CoachPalette.grid
        remove.widthAnchor.constraint(equalToConstant: 18).isActive = true
        remove.heightAnchor.constraint(equalToConstant: 18).isActive = true

        let row = NSStackView(views: [check, titleField, timeField, remove])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 6
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor),
            row.trailingAnchor.constraint(equalTo: trailingAnchor),
            row.topAnchor.constraint(equalTo: topAnchor),
            row.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])

        update(item)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    private func configure(_ field: NSTextField, size: CGFloat) {
        field.translatesAutoresizingMaskIntoConstraints = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = CoachFont.mono(size)
        field.lineBreakMode = .byTruncatingTail
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.delegate = self
    }

    func update(_ item: TodoItem) {
        check.title = item.done ? "✓" : ""
        check.fillColor = item.done ? CoachPalette.green : CoachPalette.panel
        check.borderColor = item.done ? CoachPalette.ink : CoachPalette.grid

        let attributes: [NSAttributedString.Key: Any] = [
            .font: CoachFont.mono(11.5),
            .foregroundColor: item.done ? CoachPalette.muted : CoachPalette.ink,
            .strikethroughStyle: item.done ? NSUnderlineStyle.single.rawValue : 0
        ]
        titleField.attributedStringValue = NSAttributedString(string: item.title, attributes: attributes)

        let time = item.minutes.map(TodayTodos.clock) ?? ""
        if timeField.stringValue != time { timeField.stringValue = time }
        timeField.textColor = item.minutes == nil ? CoachPalette.muted : CoachPalette.ink
    }

    // MARK: - Klikken

    @objc private func checkTapped() {
        // Pas na deze klik: de lijst mag zichzelf herbouwen zonder deze knop
        // onder de cursor vandaan te trekken.
        DispatchQueue.main.async { [weak self] in self?.onToggle?() }
    }

    @objc private func deleteTapped() {
        DispatchQueue.main.async { [weak self] in self?.onDelete?() }
    }

    // MARK: - Typen

    func controlTextDidBeginEditing(_ notification: Notification) {
        onEditing?(true)
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        onEditing?(false)
        guard let field = notification.object as? NSTextField else { return }
        if field === titleField {
            let text = titleField.stringValue
            DispatchQueue.main.async { [weak self] in self?.onCommitTitle?(text) }
        } else if field === timeField {
            let text = timeField.stringValue
            DispatchQueue.main.async { [weak self] in self?.onCommitTime?(text) }
        }
    }
}
