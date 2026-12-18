import AppKit

/// Kleuren en letters van de app: harde randen, geen afronding, veel
/// monospace. Alles what donkerder in donkere modus.
enum CoachPalette {
    static func dynamic(_ light: NSColor, _ dark: NSColor) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return isDark ? dark : light
        }
    }

    static let ink = dynamic(
        NSColor(srgbRed: 0.10, green: 0.13, blue: 0.18, alpha: 1),
        NSColor(srgbRed: 0.90, green: 0.92, blue: 0.95, alpha: 1)
    )
    static let paper = dynamic(
        NSColor(srgbRed: 0.965, green: 0.957, blue: 0.933, alpha: 1),
        NSColor(srgbRed: 0.13, green: 0.14, blue: 0.17, alpha: 1)
    )
    static let panel = dynamic(
        NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 1),
        NSColor(srgbRed: 0.18, green: 0.19, blue: 0.23, alpha: 1)
    )
    static let grid = dynamic(
        NSColor(srgbRed: 0.90, green: 0.89, blue: 0.85, alpha: 1),
        NSColor(srgbRed: 0.26, green: 0.27, blue: 0.31, alpha: 1)
    )
    static let muted = dynamic(
        NSColor(srgbRed: 0.42, green: 0.45, blue: 0.50, alpha: 1),
        NSColor(srgbRed: 0.62, green: 0.65, blue: 0.70, alpha: 1)
    )
    static let red = NSColor(srgbRed: 0.84, green: 0.15, blue: 0.25, alpha: 1)
    static let redDark = NSColor(srgbRed: 0.63, green: 0.09, blue: 0.17, alpha: 1)
    static let yellow = NSColor(srgbRed: 1.00, green: 0.82, blue: 0.40, alpha: 1)
    static let green = NSColor(srgbRed: 0.16, green: 0.72, blue: 0.45, alpha: 1)
    static let blue = NSColor(srgbRed: 0.18, green: 0.42, blue: 0.87, alpha: 1)

    static func accent(for state: CoachState) -> NSColor {
        switch state {
        case .idle: return muted
        case .focus: return red
        case .alarm: return redDark
        case .pause: return blue
        case .good: return green
        }
    }
}

enum CoachFont {
    /// Modern lettertype overal: SF van macOS, geen pixel-monospace meer.
    static func mono(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        NSFont.systemFont(ofSize: size, weight: weight)
    }

    static func monoDigits(_ size: CGFloat) -> NSFont {
        NSFont.monospacedDigitSystemFont(ofSize: size, weight: .bold)
    }
}

// MARK: - Pixel-art weergave

/// Tekent het coach-plaatje met harde pixels, op elke grootte.
final class PixelArtView: NSView {
    var image: NSImage? {
        didSet {
            updateAspect()
            needsDisplay = true
            // Het dashboard ververst elke seconde; dat is meteen het moment om
            // de animatie weer op te starten als het popover net open is.
            if looksAround, idleTimer == nil { startLooking() }
        }
    }

    /// Laat de coach een beetje rondkijken zolang hij in beeld is.
    var looksAround = false {
        didSet { looksAround ? startLooking() : stopLooking() }
    }

    private var idleTimer: Timer?
    private var lookX: CGFloat = 0
    private var lookTarget: CGFloat = 0
    private var lookUntil = Date.distantPast

    /// Hoogte staat vast; de breedte volgt de verhouding van het plaatje, zodat
    /// de coach (staand, 165x240) niet wordt platgedrukt in een vierkant.
    private let fixedHeight: CGFloat
    private var widthConstraint: NSLayoutConstraint?

    init(height: CGFloat) {
        fixedHeight = height
        super.init(frame: NSRect(x: 0, y: 0, width: height, height: height))
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: height).isActive = true
        let width = widthAnchor.constraint(equalToConstant: height)
        width.isActive = true
        widthConstraint = width
    }

    convenience init(size: CGFloat) {
        self.init(height: size)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    override var isFlipped: Bool { false }

    /// De breedte die bij de hoogte en de verhouding van het plaatje hoort.
    var contentWidth: CGFloat { widthConstraint?.constant ?? fixedHeight }

    private func updateAspect() {
        guard let widthConstraint else { return }
        let aspect: CGFloat
        if let image, image.size.height > 0 {
            aspect = image.size.width / image.size.height
        } else {
            aspect = 1
        }
        widthConstraint.constant = max(8, min(fixedHeight, (fixedHeight * aspect).rounded()))
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopLooking() } else if looksAround { startLooking() }
    }

    // MARK: - Rondkijken

    private func startLooking() {
        guard looksAround, window != nil, idleTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 12.0, repeats: true) { [weak self] _ in
            self?.lookTick()
        }
        RunLoop.main.add(timer, forMode: .common)
        idleTimer = timer
    }

    private func stopLooking() {
        idleTimer?.invalidate()
        idleTimer = nil
        lookX = 0
        needsDisplay = true
    }

    private func lookTick() {
        guard let window, window.isVisible else {
            stopLooking()
            return
        }
        let now = Date()
        if now >= lookUntil {
            lookUntil = now.addingTimeInterval(Double.random(in: 0.8...2.2))
            lookTarget = [-2.5, -1, 0, 0, 0, 1, 2.5].randomElement() ?? 0
        }
        let delta = lookTarget - lookX
        lookX += abs(delta) < 0.06 ? delta : delta * 0.3
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image else { return }
        NSGraphicsContext.saveGraphicsState()
        // Grote tekening (de coach) verkleinen = vloeiend; pixel-art blijft hard.
        let shrinking = image.size.height > bounds.height + 1
        NSGraphicsContext.current?.imageInterpolation = shrinking ? .high : .none
        NSGraphicsContext.current?.shouldAntialias = false
        let offset = bounds.offsetBy(dx: lookX, dy: 0)
        image.draw(in: offset, from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
    }
}

// MARK: - Pixel-knop

/// Knop met vierkante hoeken, dikke rand en monospace-label — past bij de
/// pixel-art look en werkt zonder eigen NSButton-tekenlogica.
final class PixelButton: NSButton {
    private var pressed = false

    var fillColor: NSColor = CoachPalette.panel { didSet { needsDisplay = true } }
    var borderColor: NSColor = CoachPalette.ink { didSet { needsDisplay = true } }
    var titleColor: NSColor = CoachPalette.ink { didSet { needsDisplay = true } }
    var fontSize: CGFloat = 11.5 { didSet { needsDisplay = true } }
    var cornerAccent: NSColor? { didSet { needsDisplay = true } }

    convenience init(title: String, target: AnyObject?, action: Selector?) {
        self.init(frame: .zero)
        self.title = title
        self.target = target
        self.action = action
        configure()
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configure()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    private func configure() {
        translatesAutoresizingMaskIntoConstraints = false
        setButtonType(.momentaryChange)
        isBordered = false
        bezelStyle = .smallSquare
        focusRingType = .none
        let defaultHeight = heightAnchor.constraint(equalToConstant: 30)
        defaultHeight.priority = .defaultLow + 1
        defaultHeight.isActive = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds
        (pressed ? borderColor.blended(withFraction: 0.15, of: fillColor) ?? fillColor : fillColor).setFill()
        rect.fill()

        borderColor.setStroke()
        let path = NSBezierPath(rect: rect.insetBy(dx: 1, dy: 1))
        path.lineWidth = 2
        path.stroke()

        if let accent = cornerAccent {
            accent.setFill()
            NSRect(x: rect.minX, y: rect.maxY - 5, width: rect.width, height: 4).fill()
        }

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: CoachFont.mono(fontSize, .bold),
            .foregroundColor: titleColor,
            .paragraphStyle: paragraph
        ]
        let text = title as NSString
        let height = text.size(withAttributes: attributes).height
        let textRect = NSRect(
            x: 6,
            y: (rect.height - height) / 2 + (pressed ? -0.5 : 0),
            width: rect.width - 12,
            height: height
        )
        text.draw(in: textRect, withAttributes: attributes)
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        pressed = true
        needsDisplay = true

        while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            let point = convert(next.locationInWindow, from: nil)
            pressed = bounds.contains(point)
            needsDisplay = true
            if next.type == .leftMouseUp {
                if pressed { sendAction(action, to: target) }
                break
            }
        }
        pressed = false
        needsDisplay = true
    }

    override var isEnabled: Bool {
        didSet {
            alphaValue = isEnabled ? 1.0 : 0.45
            needsDisplay = true
        }
    }
}

// MARK: - Voortgangsbalk in blokjes

final class PixelProgressBar: NSView {
    var fraction: Double = 0 {
        didSet { needsDisplay = true }
    }
    var fillColor: NSColor = CoachPalette.red {
        didSet { needsDisplay = true }
    }
    private let segments = 24

    init(height: CGFloat = 16) {
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is niet gebruikt") }

    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds
        CoachPalette.panel.setFill()
        rect.fill()

        let gap: CGFloat = 2
        let inset: CGFloat = 2
        let available = rect.width - inset * 2
        let segmentWidth = (available - gap * CGFloat(segments - 1)) / CGFloat(segments)
        let filled = Int((fraction.clamped() * Double(segments)).rounded(.up))

        for index in 0..<segments {
            let x = inset + CGFloat(index) * (segmentWidth + gap)
            let block = NSRect(x: x, y: inset, width: segmentWidth, height: rect.height - inset * 2)
            if index < filled {
                fillColor.setFill()
            } else {
                CoachPalette.grid.setFill()
            }
            block.fill()
        }

        CoachPalette.ink.setStroke()
        let border = NSBezierPath(rect: rect.insetBy(dx: 1, dy: 1))
        border.lineWidth = 2
        border.stroke()
    }
}

extension Double {
    func clamped(min lower: Double = 0, max upper: Double = 1) -> Double {
        Swift.min(upper, Swift.max(lower, self))
    }
}

// MARK: - Tekst-helpers

enum PixelText {
    static func label(_ text: String, size: CGFloat = 12, weight: NSFont.Weight = .regular, color: NSColor = CoachPalette.ink) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.translatesAutoresizingMaskIntoConstraints = false
        field.font = CoachFont.mono(size, weight)
        field.textColor = color
        field.lineBreakMode = .byTruncatingTail
        field.maximumNumberOfLines = 1
        return field
    }

    static func wrapping(_ text: String, size: CGFloat = 11, color: NSColor = CoachPalette.muted) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.translatesAutoresizingMaskIntoConstraints = false
        field.font = CoachFont.mono(size)
        field.textColor = color
        field.maximumNumberOfLines = 3
        field.preferredMaxLayoutWidth = 200
        return field
    }

    static func divider() -> NSBox {
        let box = NSBox()
        box.translatesAutoresizingMaskIntoConstraints = false
        box.boxType = .custom
        box.isTransparent = false
        box.fillColor = CoachPalette.grid
        box.heightAnchor.constraint(equalToConstant: 2).isActive = true
        return box
    }
}
