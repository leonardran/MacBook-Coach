import AppKit

/// Het dashboard als vast paneel: het blijft op je scherm staan als je ergens
/// anders klikt, hangt boven de andere vensters en volgt je naar elke ruimte.
final class CoachPanelController: NSWindowController, NSWindowDelegate {
    private let engine: CoachEngine
    /// Het dashboard van het gekozen thema; wisselt live mee.
    private(set) var dashboard: (NSViewController & DashboardPresenting)
    /// Meldt dat het paneel dichtging (de rode knop), zodat de stand bewaard
    /// blijft en het menu-balkmenu het weer kan openen.
    var onClose: (() -> Void)?
    /// Vraagt het instellingenvenster (de knop in beide dashboards).
    var onOpenSettings: (() -> Void)?

    private static let frameName = "CoachPanel"
    private static let widthKey = "CoachPanelWidth"
    private var panelWidth: CGFloat = 348
    /// Bezig met zelf de maat zetten: dan niet als gebruiker-sleep zien.
    private var fitting = false
    private var shownTheme: AppTheme?
    private var shownLanguage: AppLanguage?

    init(engine: CoachEngine) {
        self.engine = engine
        dashboard = ThemeLibrary.makeViewController(engine: engine)
        if let saved = UserDefaults.standard.object(forKey: Self.widthKey) as? Double {
            panelWidth = Self.clampWidth(CGFloat(saved))
        }

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: panelWidth, height: 560),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init(window: panel)

        panel.title = "MacBook Coach"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = CoachPalette.paper
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isReleasedWhenClosed = false
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.delegate = self
        if let glass = dashboard as? GlassDashboardController {
            panelWidth = max(panelWidth, GlassDashboardController.defaultWidth)
            glass.respectsPanelWidth = true
            panel.contentMinSize = NSSize(width: glass.minWidth, height: 320)
        }
        panel.contentMaxSize = NSSize(width: dashboard.maxWidth, height: 4000)
        attach()
        shownTheme = engine.settings.theme
        shownLanguage = engine.settings.language
        ThemeLibrary.apply(engine.settings.theme, to: panel)

        if UserDefaults.standard.string(forKey: "NSWindow Frame \(Self.frameName)") != nil {
            panel.setFrameAutosaveName(Self.frameName)
        } else {
            place(panel, topRightOf: NSScreen.main ?? NSScreen.screens.first)
            panel.setFrameAutosaveName(Self.frameName)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    var isVisible: Bool { window?.isVisible ?? false }

    // MARK: - Tonen en verbergen

    func show() {
        guard let panel = window else { return }
        guard let screen = panel.screen ?? NSScreen.main ?? NSScreen.screens.first else { return }
        // Buiten beeld (scherm eraf, resolutie anders)? Zet hem weer netjes neer.
        if !screen.visibleFrame.intersects(panel.frame) {
            place(panel, topRightOf: screen)
        }
        refresh()
        panel.orderFrontRegardless()
    }

    func hide() {
        window?.orderOut(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onClose?()
    }

    /// Slepen aan de rand: de breedte wordt onthouden, de hoogte volgt de
    /// inhoud (de bovenkant blijft staan).
    func windowDidResize(_ notification: Notification) {
        guard !fitting, let panel = window else { return }
        let contentWidth = panel.contentRect(forFrameRect: panel.frame).width
        let width = Self.clampWidth(contentWidth)
        if abs(width - panelWidth) > 0.5 {
            panelWidth = width
            UserDefaults.standard.set(Double(width), forKey: Self.widthKey)
            applyWidth()
        }
        resizeToFitContent()
    }

    private static func clampWidth(_ width: CGFloat) -> CGFloat {
        min(DashboardViewController.maxWidth, max(DashboardViewController.minWidth, width.rounded()))
    }

    private func applyWidth() {
        if let pixel = dashboard as? DashboardViewController {
            pixel.width = panelWidth
        } else if let glass = dashboard as? GlassDashboardController {
            glass.setWidth(panelWidth)
        }
    }

    // MARK: - Thema

    /// Wisselt het dashboard als het thema of de taal in de instellingen
    /// veranderde. De lijst en de timer staan in de engine, dus er gaat niets
    /// verloren.
    func applyThemeIfNeeded() {
        let theme = engine.settings.theme
        let language = engine.settings.language
        guard theme != shownTheme || language != shownLanguage else { return }
        shownTheme = theme
        shownLanguage = language

        if let panel = window {
            ThemeLibrary.apply(theme, to: panel)
            panel.contentMaxSize = NSSize(width: DashboardViewController.maxWidth, height: 4000)
        }
        // De pixel-schermen bouwen hun teksten bij het maken: bij een nieuwe
        // taal of thema komen ze opnieuw, zodat alle teksten kloppen.
        dashboard = ThemeLibrary.makeViewController(engine: engine)
        if let glass = dashboard as? GlassDashboardController, let panel = window {
            glass.respectsPanelWidth = true
            if panelWidth < GlassDashboardController.defaultWidth {
                panelWidth = GlassDashboardController.defaultWidth
            }
            panel.contentMinSize = NSSize(width: glass.minWidth, height: 320)
        } else if let panel = window {
            panel.contentMinSize = NSSize(width: dashboard.minWidth, height: 200)
        }
        attach()
        refresh()
    }

    /// Koppel het (nieuwe) dashboard aan het paneel en de callbacks.
    private func attach() {
        dashboard.onOpenSettings = { [weak self] in self?.onOpenSettings?() }
        applyWidth()
        if let panel = window {
            panel.contentViewController = dashboard
        }
    }

    // MARK: - Verversen

    func refresh() {
        applyThemeIfNeeded()
        applyWidth()
        dashboard.refresh()
        resizeToFitContent()
    }

    /// Het paneel groeit mee met de lijst en de gekozen breedte: de bovenkant
    /// blijft staan, de onderkant schuift op.
    private func resizeToFitContent() {
        guard let panel = window else { return }
        let size = dashboard.preferredContentSize
        guard size.height > 1, size.width > 1 else { return }

        let target = panel.frameRect(forContentRect: NSRect(origin: .zero, size: size)).size
        guard abs(panel.frame.height - target.height) > 0.5
                || abs(panel.frame.width - target.width) > 0.5
        else { return }

        var frame = panel.frame
        let top = frame.maxY
        frame.size = target
        frame.origin.y = top - target.height
        fitting = true
        panel.setFrame(frame, display: true)
        fitting = false
    }

    private func place(_ panel: NSWindow, topRightOf screen: NSScreen?) {
        guard let screen else { return }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(
            x: visible.maxX - size.width - 18,
            y: visible.maxY - size.height - 18
        ))
    }
}
