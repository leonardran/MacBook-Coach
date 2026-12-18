import AppKit
import SwiftUI

/// Het Liquid Glass-dashboard in het vaste paneel: dezelfde gegevens als het
/// pixel-paneel, maar met de ontwerptaal van Apple.
final class GlassDashboardController: NSViewController, DashboardPresenting {
    private let engine: CoachEngine
    private let model: GlassDashboardModel
    var onOpenSettings: (() -> Void)?

    var minWidth: CGFloat { GlassDashboardController.minWidth }
    var maxWidth: CGFloat { GlassDashboardController.maxWidth }

    static let minWidth: CGFloat = 340
    static let maxWidth: CGFloat = 620
    /// De eerste maat: iets breder dan pixel, want glas leest luchtiger.
    static let defaultWidth: CGFloat = 380

    private var width: CGFloat = GlassDashboardController.defaultWidth
    private var hosting: NSHostingView<GlassDashboard>?

    init(engine: CoachEngine) {
        self.engine = engine
        self.model = GlassDashboardModel(engine: engine)
        super.init(nibName: nil, bundle: nil)
        model.openSettings = { [weak self] in self?.onOpenSettings?() }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    override func loadView() {
        let root = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 640))
        root.wantsLayer = true
        // Glas laat het bureaublad erdoor: geen eigen papierkleur.
        root.layer?.backgroundColor = NSColor.clear.cgColor

        let host = NSHostingView(rootView: GlassDashboard(model: model))
        host.translatesAutoresizingMaskIntoConstraints = false
        host.sizingOptions = []
        root.addSubview(host)
        NSLayoutConstraint.activate([
            host.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            host.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            host.topAnchor.constraint(equalTo: root.topAnchor),
            host.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        hosting = host
        view = root
    }

    /// Breedte komt van het paneel (slepen aan de rand). Een breedte die je
    /// zelf koos blijft staan; alleen als er nog niets gekozen is komt het
    /// paneel met de standaardmaat, want glas past niet in de smalle
    /// pixelkolom.
    var respectsPanelWidth = false

    func setWidth(_ value: CGFloat) {
        guard respectsPanelWidth else { return }
        let clamped = min(maxWidth, max(minWidth, value.rounded()))
        guard abs(clamped - width) > 0.5 else { return }
        width = clamped
        updatePreferredSize()
    }

    func refresh() {
        model.refresh()
        updatePreferredSize()
    }

    /// De hoogte volgt de inhoud van de SwiftUI-stapel.
    func updatePreferredSize() {
        guard let host = hosting else { return }
        host.layoutSubtreeIfNeeded()
        let height = host.fittingSize.height
        guard height > 1 else { return }
        let target = NSSize(width: width, height: height.rounded(.up))
        // Alleen de hoogte doorgeven: het paneel zet zelf zijn breedte, en
        // preferredContentSize-forceren zou het slepen ongedaan maken.
        if abs(preferredContentSize.height - target.height) > 0.5
            || abs(preferredContentSize.width - width) > 0.5 {
            preferredContentSize = NSSize(width: width, height: target.height)
        }
    }
}
