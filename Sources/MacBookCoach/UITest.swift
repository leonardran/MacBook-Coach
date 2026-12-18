import AppKit

/// Rendert de schermen naar PNG's zonder de menubalk-app te starten:
/// `MacBookCoach --uitest [map]`. Handig om layout na te kijken.
enum UITest {
    static func run(directory: String?) {
        let folder = URL(fileURLWithPath: directory ?? NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let engine = CoachEngine.shared
        let dashboard = DashboardViewController(engine: engine)

        // 1. Ruststand
        render(view: dashboard.view, size: dashboard.preferredContentSize, to: folder, name: "dashboard-idle")

        // 2. Lopende focus-sessie met doel en een gevulde daglijst (beide
        //    worden daarna weer leeggemaakt).
        engine.startFocus(minutes: 25)
        engine.updateSettings { $0.goal = "Factuur afmaken voor de club" }
        engine.addTodo("Offerte afmaken", timeText: "09:30")
        engine.addTodo("Rekening checken", timeText: "14:30")
        engine.addTodo("Bellen met de club")
        engine.addTodo("morgen: Biologie hoofdstuk 3 leren", timeText: "09:30")
        dashboard.refresh()
        dashboard.updatePreferredSize()
        render(view: dashboard.view, size: dashboard.preferredContentSize, to: folder, name: "dashboard-focus")

        // Het onderste deel van het paneel: de opties die je ook in het menu
        // hebt (eigen duur, lijst-acties, 1-klik acties, coach, vinklijst).
        if let scroll = Self.scrollView(in: dashboard.view) {
            let height = scroll.documentView?.frame.height ?? 0
            let maxY = max(0, height - scroll.contentView.bounds.height)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: maxY))
            scroll.reflectScrolledClipView(scroll.contentView)
            render(view: dashboard.view, size: dashboard.preferredContentSize, to: folder, name: "dashboard-onderkant")
            scroll.contentView.scroll(to: .zero)
            scroll.reflectScrolledClipView(scroll.contentView)
        }

        // Eén taak afvinken laat de "goed bezig"-flits zien; pas daarna renderen
        // zodat de focus-afbeelding hierboven echt de focusstand toont.
        let todoIDs = engine.todos.items.map(\.id)
        if let first = todoIDs.first { engine.toggleTodo(id: first) }
        dashboard.refresh()
        dashboard.updatePreferredSize()
        render(view: dashboard.view, size: dashboard.preferredContentSize, to: folder, name: "dashboard-taak-klaar")

        // Kleine stand en de smalste breedte.
        dashboard.setCompact(true)
        dashboard.updatePreferredSize()
        render(view: dashboard.view, size: dashboard.preferredContentSize, to: folder, name: "dashboard-klein")
        dashboard.setCompact(false)
        dashboard.updatePreferredSize()

        let narrow = DashboardViewController(engine: engine)
        narrow.width = DashboardViewController.minWidth
        _ = narrow.view
        narrow.updatePreferredSize()
        render(view: narrow.view, size: narrow.preferredContentSize, to: folder, name: "dashboard-smaller")

        // De checklist apart, met vandaag en morgen onder elkaar.
        let checklist = TodayListView(visibleRows: 14)
        checklist.render(engine.todos)
        render(
            view: checklist,
            size: NSSize(width: 320, height: checklist.fittingSize.height),
            to: folder,
            name: "checklist"
        )

        for id in todoIDs { engine.removeTodo(id: id) }
        engine.stopTimer()
        engine.updateSettings { $0.goal = "" }

        // 3. Instellingen, boven- en onderkant (het venster scrolt).
        let settings = SettingsWindowController(engine: engine)
        if let window = settings.window, let content = window.contentView {
            render(view: content, size: content.frame.size, to: folder, name: "instellingen")
            if let scroll = Self.scrollView(in: content) {
                let height = scroll.documentView?.frame.height ?? 0
                let maxY = max(0, height - scroll.contentView.bounds.height)
                scroll.contentView.scroll(to: NSPoint(x: 0, y: maxY))
                scroll.reflectScrolledClipView(scroll.contentView)
                content.layoutSubtreeIfNeeded()
                render(view: content, size: content.frame.size, to: folder, name: "instellingen-onder")
            }
        }

        // 4. Melding met geluid
        let hud = CoachAlertView(frame: NSRect(x: 0, y: 0, width: 404, height: 108))
        hud.title = "BATTERIJ 18%"
        hud.message = "Zoek een stekker. Ik fluit niet voor niets."
        hud.state = .alarm
        render(view: hud, size: hud.frame.size, to: folder, name: "melding")

        // 5. De coach die over je scherm loopt (met tekstballon), in een
        //    stappose: schuin om de voeten en een stukje van de grond.
        let walker = RoamingCoachView(frame: NSRect(x: 0, y: 0, width: 240, height: 172))
        walker.spriteHeight = 104
        walker.spriteSide = 104
        walker.sprite = SpriteLibrary.art(for: .focus, height: 104)
        walker.legSplit = CoachState.focus.legSplit
        walker.legGap = CoachState.focus.legGap
        walker.phase = .pi / 2
        walker.bubble = "Nog 18 minuten. Ik kijk mee."
        render(view: walker, size: walker.frame.size, to: folder, name: "coach-loopt")

        let walkerAlarm = RoamingCoachView(frame: NSRect(x: 0, y: 0, width: 240, height: 172))
        walkerAlarm.spriteHeight = 104
        walkerAlarm.spriteSide = 104
        walkerAlarm.sprite = SpriteLibrary.art(for: .alarm, height: 104)
        walkerAlarm.facingRight = false
        walkerAlarm.legSplit = CoachState.alarm.legSplit
        walkerAlarm.legGap = CoachState.alarm.legGap
        walkerAlarm.phase = -.pi / 2
        walkerAlarm.bubble = "Chrome weer dicht. Aan het werk."
        render(view: walkerAlarm, size: walkerAlarm.frame.size, to: folder, name: "coach-blokkeert")

        // 6. De alert met het fluitje
        let alert = CoachAlertView(frame: NSRect(x: 0, y: 0, width: 404, height: 108))
        alert.title = "TEGENGEHOUDEN"
        alert.message = "Chrome is gesloten. Je focus-sessie loopt nog."
        alert.state = .alarm
        render(view: alert, size: alert.frame.size, to: folder, name: "melding-alarm")

        for (i, phase) in [0.0, Double.pi / 4, Double.pi / 2, 3 * Double.pi / 4, Double.pi, 5 * Double.pi / 4, 3 * Double.pi / 2, 7 * Double.pi / 4].enumerated() {
            let frame = RoamingCoachView(frame: NSRect(x: 0, y: 0, width: 240, height: 240))
            frame.spriteHeight = 208
            frame.spriteSide = 208
            frame.sprite = SpriteLibrary.art(for: .focus, height: 208)
            frame.legSplit = CoachState.focus.legSplit
            frame.legGap = CoachState.focus.legGap
            frame.phase = CGFloat(phase)
            render(view: frame, size: frame.frame.size, to: folder, name: "walk-focus-\(i)")
        }
        // 7. Liquid Glass naast het pixel-dashboard, met dezelfde gegevens.
        //    De settings worden hierna teruggezet, zodat het testen van de app
        //    je eigen keuze niet verandert.
        let previousTheme = engine.settings.theme
        let previousGoal = engine.goal
        engine.startFocus(minutes: 25)
        engine.updateSettings { $0.goal = "Factuur afmaken voor de club"; $0.theme = .glass }
        engine.addTodo("Offerte afmaken", timeText: "09:30")
        engine.addTodo("Rekening checken", timeText: "14:30")
        engine.addTodo("morgen: Biologie hoofdstuk 3 leren", timeText: "09:30")
        let glass = GlassDashboardController(engine: engine)
        glass.loadView()
        glass.refresh()
        // Een layout-pass zodat SwiftUI de hoogte berekent voordat we kijken.
        glass.view.layoutSubtreeIfNeeded()
        glass.refresh()
        // SwiftUI moet even kunnen uitrekenen en tekenen voordat we kijken.
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        glass.view.layoutSubtreeIfNeeded()
        let glassSize = glass.preferredContentSize.height > 10
            ? glass.preferredContentSize
            : NSSize(width: GlassDashboardController.defaultWidth, height: 900)
        render(view: glass.view, size: glassSize, to: folder, name: "glass-focus")
        for item in engine.todos.items { engine.removeTodo(id: item.id) }
        engine.stopTimer()
        engine.updateSettings { $0.goal = previousGoal; $0.theme = previousTheme }

        print("UI-beelden geschreven naar \(folder.path)")
    }

    /// De eerste scrollview in een view (het paneel zelf).
    private static func scrollView(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView { return scroll }
        for sub in view.subviews {
            if let found = scrollView(in: sub) { return found }
        }
        return nil
    }

    static func renderPublic(view: NSView, size: NSSize, to folder: URL, name: String) {
        render(view: view, size: size, to: folder, name: name)
    }

    private static func render(view: NSView, size: NSSize, to folder: URL, name: String) {
        let target = NSSize(width: max(1, size.width), height: max(1, size.height))
        view.frame = NSRect(origin: .zero, size: target)
        view.layoutSubtreeIfNeeded()

        let bounds = view.bounds
        guard let rep = view.bitmapImageRepForCachingDisplay(in: bounds) else { return }
        view.cacheDisplay(in: bounds, to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else { return }
        let url = folder.appendingPathComponent("\(name).png")
        try? png.write(to: url)
        print("  \(url.lastPathComponent)  \(Int(bounds.width))x\(Int(bounds.height))")
    }
}

/// Het Liquid Glass-paneel renderen zoals het echt is: met een draaiende run
/// loop, want een losse view krijgt van SwiftUI nooit een layout-pass.
/// `MacBookCoach --glas [map]`
enum GlassPreview {
    /// Zelfde weg als `UITest.render`, maar bereikbaar vanuit dit enum.
    private static func render(view: NSView, size: NSSize, to folder: URL, name: String) {
        UITest.renderPublic(view: view, size: size, to: folder, name: name)
    }

    static func run(directory: String?) {
        let folder = URL(fileURLWithPath: directory ?? NSTemporaryDirectory())
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let engine = CoachEngine.shared
        let previousTheme = engine.settings.theme
        let previousGoal = engine.goal
        engine.updateSettings { $0.goal = "Factuur afmaken voor de club"; $0.theme = .glass }
        engine.startFocus(minutes: 25)
        engine.addTodo("Offerte afmaken", timeText: "09:30")
        engine.addTodo("Rekening checken", timeText: "14:30")

        let panel = CoachPanelController(engine: engine)
        panel.show()
        // Hoger dan het scherm: zo zien we de hele inhoud in één beeld.
        panel.window?.setFrame(NSRect(x: 60, y: 40, width: 380, height: 1150), display: true)
        RunLoop.main.run(until: Date().addingTimeInterval(2.0))
        panel.refresh()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))

        if let view = panel.window?.contentView {
            render(view: view, size: view.bounds.size, to: folder, name: "glas-paneel")
        }

        // Ook in donkere modus: daar moet glas juist laten zien dat het werkt.
        panel.window?.appearance = NSAppearance(named: .darkAqua)
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        if let view = panel.window?.contentView {
            render(view: view, size: view.bounds.size, to: folder, name: "glas-paneel-donker")
        }
        panel.window?.appearance = nil

        // Wisselt het thema ook echt in het draaiende paneel, heen en terug?
        let glassKind = type(of: panel.dashboard)
        engine.updateSettings { $0.theme = .pixel }
        panel.refresh()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        let pixelKind = type(of: panel.dashboard)
        engine.updateSettings { $0.theme = .glass }
        panel.refresh()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        let backKind = type(of: panel.dashboard)
        let ok = glassKind != pixelKind && backKind != pixelKind
        print("  thema wisselt heen en terug: \(ok ? "ja" : "NEE")")

        for item in engine.todos.items { engine.removeTodo(id: item.id) }
        engine.stopTimer()
        engine.updateSettings { $0.goal = previousGoal; $0.theme = previousTheme }
        print("Glas-beeld geschreven naar \(folder.path)")
    }
}
