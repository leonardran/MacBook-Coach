import AppKit

/// De coach loopt over je scherm. Een klik-door venster dat altijd bovenop
/// staat, nooit de focus pakt en bij een stand- of meldingwissel iets zegt.
final class RoamingCoach {
    private let engine: CoachEngine
    private var panel: NSPanel?
    private var view: RoamingCoachView?

    private var timer: Timer?
    private var direction: CGFloat = 1
    private var x: CGFloat = 0
    private var phase: CGFloat = 0
    private var idleUntil = Date.distantPast
    private var bubbleUntil = Date.distantPast
    private var lastState: CoachState?
    private var lastSpontaneous = Date()
    private var currentScreen: NSScreen?

    private let size = NSSize(width: 240, height: 172)
    private let spriteSide: CGFloat = 104
    private let speed: CGFloat = 50

    init(engine: CoachEngine) {
        self.engine = engine
    }

    var isWalking: Bool { timer != nil }

    // MARK: - Aanzetten en stoppen

    func setWalking(_ walking: Bool) {
        if walking { start() } else { stop() }
    }

    func start() {
        guard timer == nil else { return }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        currentScreen = screen
        let frame = screen.visibleFrame
        x = frame.minX + 24
        direction = 1

        let panel = makePanel()
        self.panel = panel
        panel.orderFrontRegardless()

        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.step()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        step()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        panel?.orderOut(nil)
    }

    /// Even iets zeggen: de coach blijft staan tot de bel weg is.
    func say(_ text: String, seconds: TimeInterval = 4.5) {
        guard isWalking, !text.isEmpty else { return }
        bubbleUntil = Date().addingTimeInterval(seconds)
        view?.bubble = text
        idleUntil = bubbleUntil
    }

    // MARK: - Venster

    private func makePanel() -> NSPanel {
        if let panel { return panel }

        let panel = NSPanel(
            contentRect: NSRect(x: x, y: 0, width: size.width, height: size.height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.animationBehavior = .none

        let view = RoamingCoachView(frame: NSRect(origin: .zero, size: size))
        view.spriteSide = spriteSide
        view.spriteHeight = spriteSide
        panel.contentView = view
        self.view = view
        return panel
    }

    // MARK: - Lopen

    private func step() {
        guard let panel, let view else { return }

        let screen = panel.screen ?? currentScreen ?? NSScreen.main
        if let screen { currentScreen = screen }
        guard let visible = currentScreen?.visibleFrame else { return }

        let now = Date()
        let minX = visible.minX + 6
        let maxX = max(minX, visible.maxX - size.width - 6)

        // Praten of niksen: even stilstaan. De benen zakken dan netjes terug.
        let standing = now < idleUntil
        if standing {
            let rest = (phase / .pi).rounded() * .pi
            if abs(phase - rest) > 0.01 { phase += (rest - phase) * 0.25 }
        } else {
            x += direction * speed / 30
            phase += 0.19
            if x <= minX { x = minX; direction = 1 }
            if x >= maxX { x = maxX; direction = -1 }
            // Af en toe een gedachte.
            if Int.random(in: 0..<900) == 0 {
                idleUntil = now.addingTimeInterval(1.6)
            }
            if now.timeIntervalSince(lastSpontaneous) > 95 {
                lastSpontaneous = now
                say(CoachLines.line(for: engine.state), seconds: 5)
            }
        }
        x = min(max(x, minX), maxX)

        if let walking = SpriteLibrary.walkingArt(for: engine.state, height: spriteSide) {
            view.sprite = walking.image
            view.legSplit = walking.legs
            view.legGap = walking.gap
        }
        view.facingRight = direction > 0
        view.phase = phase
        view.bubble = now < bubbleUntil ? engine.coachLine : ""

        if engine.state != lastState {
            lastState = engine.state
            if now >= bubbleUntil {
                say(engine.coachLine, seconds: 4.5)
                view.bubble = engine.coachLine
            }
        }

        panel.setFrameOrigin(NSPoint(x: x, y: visible.minY - 2))
        view.needsDisplay = true
    }
}

/// Tekent de coach, zijn schaduw en een tekstballon. Tijdens het lopen tilt
/// zijn lijf om de heupen, zakt het mee met elke stap en komen de benen om de
/// beurt van de grond.
final class RoamingCoachView: NSView {
    var sprite: NSImage? { didSet { needsDisplay = true } }
    var facingRight = true { didSet { needsDisplay = true } }
    /// Fase van de loopcyclus, in radialen (`sin(phase)` = stap).
    var phase: CGFloat = 0 { didSet { needsDisplay = true } }
    /// Welk deel van het plaatje de benen zijn (0 = aan elkaar / zittend).
    var legSplit: CGFloat = 0 { didSet { needsDisplay = true } }
    /// Waar de kier tussen de benen zit (deel van de breedte).
    var legGap: CGFloat = 0.5 { didSet { needsDisplay = true } }
    var bubble: String = "" { didSet { needsDisplay = true } }
    var spriteSide: CGFloat = 104
    var spriteHeight: CGFloat = 104

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        guard let sprite else { return }

        let groundY: CGFloat = 6
        let H = spriteHeight
        let source = sprite.size
        guard source.height > 0 else { return }
        let W = H * (source.width / source.height)
        let centerX = bounds.midX

        // Loopcyclus: sin(phase) > 0 = ene been omhoog, < 0 = het andere.
        let s = sin(phase)
        let lift = abs(s)

        // 1. Schaduw op de grond: kleiner als hij een been optilt.
        let shadowWidth = W * (0.60 - 0.12 * lift)
        CoachPalette.ink.withAlphaComponent(0.22).setFill()
        NSBezierPath(ovalIn: NSRect(
            x: centerX - shadowWidth / 2,
            y: groundY - 5,
            width: shadowWidth,
            height: 10
        )).fill()

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.imageInterpolation = .high
        NSGraphicsContext.current?.shouldAntialias = false
        // Naar links lopen is het hele plaatje spiegelen: benen, lijf en
        // zwaai samen. Alleen het lijf spiegelen liet de benen los.
        if !facingRight, let cg = NSGraphicsContext.current?.cgContext {
            cg.translateBy(x: centerX * 2, y: 0)
            cg.scaleBy(x: -1, y: 1)
        }

        let legsFraction = min(max(legSplit, 0), 0.45)
        let gapX = min(max(legGap, 0.2), 0.8)
        let legsHeight = H * legsFraction
        let srcW = source.width, srcH = source.height
        let leftWidth = W * gapX
        let rightWidth = W - leftWidth

        // 2. De benen: elk been om de beurt omhoog als hij een stap zet. De
        //    knip zit precies in de kier tussen de benen van het plaatje,
        //    anders hangt er een stuk van het ene been aan het andere en lijkt
        //    zijn been los te raken.
        if legsFraction > 0.01 {
            let maxLift = H * 0.07
            let leftLift = max(0, s) * maxLift
            let rightLift = max(0, -s) * maxLift

            sprite.draw(
                in: NSRect(x: centerX - W / 2, y: groundY + leftLift, width: leftWidth, height: legsHeight),
                from: NSRect(x: 0, y: 0, width: srcW * gapX, height: srcH * legsFraction),
                operation: .sourceOver, fraction: 1
            )
            sprite.draw(
                in: NSRect(
                    x: centerX - W / 2 + leftWidth,
                    y: groundY + rightLift,
                    width: rightWidth,
                    height: legsHeight
                ),
                from: NSRect(
                    x: srcW * gapX, y: 0, width: srcW * (1 - gapX), height: srcH * legsFraction
                ),
                operation: .sourceOver, fraction: 1
            )
        }

        // 3. Het lijf: leunt om de heupen naar de kant waar hij op staat en
        //    veert mee met elke stap. Een stukje overlap verbergt de naad.
        let overlap = min(0.05, legsFraction)
        let bodyY = legsFraction - overlap
        let bodySource = NSRect(
            x: 0,
            y: srcH * bodyY,
            width: srcW,
            height: srcH * (1 - bodyY)
        )
        let bodyHeight = H * (1 - bodyY) + H * overlap
        let pivotY = groundY + legsHeight + lift * 0.025 * H
        let lean = -s * 0.10
        let sway = -s * 0.016 * W

        if let cg = NSGraphicsContext.current?.cgContext {
            cg.saveGState()
            cg.translateBy(x: centerX + sway, y: pivotY)
            // Schuine kanteling: de onderkant blijft op de heup, de bovenkant
            // leunt (geen kier bij de heup zoals bij draaien).
            cg.concatenate(CGAffineTransform(a: 1, b: 0, c: lean, d: 1, tx: 0, ty: 0))
            sprite.draw(
                in: NSRect(x: -W / 2, y: -H * overlap, width: W, height: bodyHeight),
                from: bodySource,
                operation: .sourceOver,
                fraction: 1
            )
            cg.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()

        guard !bubble.isEmpty else { return }
        drawBubble(bubble)
    }

    private func drawBubble(_ text: String) {
        let box = NSRect(x: 8, y: spriteHeight + 22, width: bounds.width - 16, height: 38)

        CoachPalette.paper.setFill()
        box.fill()
        CoachPalette.ink.setStroke()
        let border = NSBezierPath(rect: box.insetBy(dx: 1, dy: 1))
        border.lineWidth = 2
        border.stroke()

        // Staartje naar de coach, midden onder de ballon.
        let tailX = bounds.midX
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: tailX - 8, y: box.minY + 2))
        tail.line(to: NSPoint(x: tailX, y: box.minY - 9))
        tail.line(to: NSPoint(x: tailX + 8, y: box.minY + 2))
        tail.close()
        CoachPalette.paper.setFill()
        tail.fill()
        CoachPalette.ink.setStroke()
        tail.lineWidth = 2
        tail.stroke()

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.alignment = .left
        let attributes: [NSAttributedString.Key: Any] = [
            .font: CoachFont.mono(9.5, .bold),
            .foregroundColor: CoachPalette.ink,
            .paragraphStyle: paragraph
        ]
        (text as NSString).draw(
            in: box.insetBy(dx: 8, dy: 7),
            withAttributes: attributes
        )
    }
}
