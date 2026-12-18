import AppKit

/// Waarschuwing met geluid: een pixel-bord rechtsboven in het scherm dat
/// na een paar seconden weer weggaat (klik = sluiten).
enum CoachAlert {
    enum Sound {
        case alarm
        case good
        case soft

        var systemName: String? {
            switch self {
            case .alarm: return "Sosumi"
            case .good: return "Glass"
            case .soft: return "Tink"
            }
        }
    }

    private static var current: NSWindow?

    static func show(title: String, message: String, state: CoachState, sound: Sound) {
        playSound(sound)
        present(title: title, message: message, state: state)
    }

    static func playSound(_ sound: Sound) {
        guard CoachEngine.shared.settings.soundEnabled else { return }
        guard let name = sound.systemName, let audio = NSSound(named: name) else {
            NSSound.beep()
            return
        }
        audio.play()
    }

    static func present(title: String, message: String, state: CoachState) {
        current?.orderOut(nil)
        current = nil

        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let size = NSSize(width: 404, height: 108)
        let visible = screen.visibleFrame
        let origin = NSPoint(
            x: visible.maxX - size.width - 18,
            y: visible.maxY - size.height - 18
        )

        let window = NSWindow(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.isMovableByWindowBackground = false
        window.ignoresMouseEvents = false

        let view = CoachAlertView(frame: NSRect(origin: .zero, size: size))
        view.title = title
        view.message = message
        view.state = state
        window.contentView = view

        view.onDismiss = { [weak window] in
            guard let window else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.18
                window.animator().alphaValue = 0
            } completionHandler: {
                window.orderOut(nil)
            }
        }

        window.alphaValue = 0
        window.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            window.animator().alphaValue = 1
        }
        current = window

        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak window] in
            guard let window, window.isVisible else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                window.animator().alphaValue = 0
            } completionHandler: {
                window.orderOut(nil)
            }
        }
    }
}

final class CoachAlertView: NSView {
    var title: String = "" { didSet { needsDisplay = true } }
    var message: String = "" { didSet { needsDisplay = true } }
    var state: CoachState = .alarm { didSet { needsDisplay = true } }
    var onDismiss: (() -> Void)?
    private var sprite: NSImage?
    private var pulse: CGFloat = 1

    override func draw(_ dirtyRect: NSRect) {
        // Bij een alarm fluit de coach (het fluitje uit de sprite-sheet).
        sprite = state == .alarm
            ? (SpriteLibrary.namedArt("tweet", height: 84) ?? SpriteLibrary.art(for: state, height: 84))
            : SpriteLibrary.art(for: state, height: 84)

        CoachPalette.paper.setFill()
        bounds.fill()

        CoachPalette.ink.setStroke()
        let border = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
        border.lineWidth = 2
        border.stroke()

        // Accentbalk links, in de kleur van de stand.
        CoachPalette.accent(for: state).setFill()
        NSRect(x: 3, y: 3, width: 8, height: bounds.height - 6).fill()

        if let sprite {
            let side: CGFloat = 84
            let aspect = sprite.size.height > 0 ? sprite.size.width / sprite.size.height : 1
            let rect = NSRect(
                x: 20 + (side - side * aspect) / 2,
                y: (bounds.height - side) / 2,
                width: side * aspect,
                height: side
            )
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.imageInterpolation = .high
            NSGraphicsContext.current?.shouldAntialias = false
            sprite.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
        }

        let textX: CGFloat = 104
        let width = bounds.width - textX - 14

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: CoachFont.mono(14, .bold),
            .foregroundColor: CoachPalette.ink
        ]
        (title as NSString).draw(
            in: NSRect(x: textX, y: bounds.height - 40, width: width, height: 20),
            withAttributes: titleAttrs
        )

        let messageAttrs: [NSAttributedString.Key: Any] = [
            .font: CoachFont.mono(11),
            .foregroundColor: CoachPalette.muted
        ]
        (message as NSString).draw(
            in: NSRect(x: textX, y: 22, width: width, height: 40),
            withAttributes: messageAttrs
        )

        CoachPalette.ink.withAlphaComponent(0.35).setFill()
        NSRect(x: textX, y: bounds.height - 46, width: 40, height: 2).fill()
    }

    override func mouseDown(with event: NSEvent) {
        onDismiss?()
    }
}
