import AppKit

/// Regelt welk dashboard er in het paneel staat: het pixel-paneel of de
/// Liquid Glass-variant. Eén ingang voor de app, het menu en de instellingen.
enum ThemeLibrary {
    /// Een nieuwe presentatie van het dashboard voor dit thema.
    static func makeViewController(engine: CoachEngine) -> NSViewController & DashboardPresenting {
        switch engine.settings.theme {
        case .pixel:
            return DashboardViewController(engine: engine)
        case .glass:
            return GlassDashboardController(engine: engine)
        }
    }

    /// Instellingen in dezelfde stijl als het dashboard: Liquid Glass bij het
    /// glas-thema, het pixelvenster bij Pixel.
    static func makeSettingsController(engine: CoachEngine) -> SettingsPresenting {
        switch engine.settings.theme {
        case .pixel:
            return SettingsWindowController(engine: engine)
        case .glass:
            return GlassSettingsController(engine: engine)
        }
    }

    /// Het venster meteen de juiste achtergrond geven (glas heeft geen papier).
    static func apply(_ theme: AppTheme, to window: NSWindow?) {
        guard let window else { return }
        switch theme {
        case .pixel:
            window.backgroundColor = CoachPalette.paper
            window.titlebarAppearsTransparent = true
        case .glass:
            window.backgroundColor = .clear
            window.isOpaque = false
            window.titlebarAppearsTransparent = true
        }
    }

    static var currentTitle: String {
        CoachEngine.shared.settings.theme.title
    }
}

/// Wat het paneel van een dashboard verwacht, zodat beide thema's hetzelfde
/// kunnen: verversen, meegroeien en de knoppen naar buiten doorgeven.
protocol DashboardPresenting: AnyObject {
    var onOpenSettings: (() -> Void)? { get set }
    var preferredContentSize: NSSize { get set }
    func refresh()
    func updatePreferredSize()
    /// Breedte die het paneel mag aannemen; glas heeft een eigen maat.
    var minWidth: CGFloat { get }
    var maxWidth: CGFloat { get }
}

/// Wat het instellingenvenster van een thema verwacht: tonen, bijwerken en
/// sluiten, zodat pixel en Liquid Glass hetzelfde kunnen.
protocol SettingsPresenting: AnyObject {
    var theme: AppTheme { get }
    var isVisible: Bool { get }
    func present()
    func syncIfNeeded()
    func closeWindow()
}
