import AppKit

/// Levert de plaatjes: eerst eigen bestanden uit de Sprites-map, dan de
/// ingebakken coach uit de sprite-sheet (in de app-bundel), en anders de
/// ingebouwde pixel-coach.
enum SpriteLibrary {
    private static var cache: [String: NSImage] = [:]
    private static var scaledCache: [String: NSImage] = [:]

    static func clearCache() {
        cache.removeAll()
        scaledCache.removeAll()
    }

    /// Vierkant, 18x18 punten, klaar voor de menubalk: het hoofd van de coach.
    static func statusImage(for state: CoachState) -> NSImage {
        let key = "status-\(state.rawValue)"
        if let cached = scaledCache[key] { return cached }

        // Eigen bestand (idle.png) gaat voor; anders het ingebakken hoofd uit
        // de sprite-sheet; anders de ingebouwde pixel-coach.
        let raw = userImage(named: state.spriteName)
            ?? bundledImage(named: "\(state.spriteName)-hoofd")
            ?? BuiltinSprites.image(BuiltinSprites.grid(for: state))
        let result: NSImage
        if let raw {
            result = square(raw, side: 18, fill: userImage(named: state.spriteName) != nil)
        } else {
            result = NSImage(size: NSSize(width: 18, height: 18))
        }
        scaledCache[key] = result
        return result
    }

    /// De coach als staand plaatje, `height` punten hoog en in de goede
    /// verhouding — voor het dashboard, de melding en de coach over je scherm.
    /// `nil` als er niets te vinden is.
    static func art(for state: CoachState, height: CGFloat) -> NSImage? {
        matching(named: state.spriteName, height: height)
    }

    /// Een los plaatje uit de sprite-sheet (bijv. `tweet`) op hoogte.
    static func namedArt(_ name: String, height: CGFloat) -> NSImage? {
        matching(named: name, height: height)
    }

    /// Waarmee hij loopt: bij een pauze staat hij op (het zittende plaatje
    /// loopt niet), anders het plaatje van de stand. `legs` vertelt welk deel
    /// benen zijn en `gap` waar de kier tussen de benen zit; bij een eigen
    /// (niet-ingebakken) plaatje weten we dat niet, dus dan alleen meewiebelen.
    static func walkingArt(
        for state: CoachState, height: CGFloat
    ) -> (image: NSImage, legs: CGFloat, gap: CGFloat)? {
        let walkState: CoachState = state == .pause ? .idle : state
        guard let image = art(for: walkState, height: height) else { return nil }
        let own = userImage(named: walkState.spriteName) != nil
        let bundled = bundledImage(named: walkState.spriteName) != nil
        let split = !own && bundled
        return (image, split ? walkState.legSplit : 0, split ? walkState.legGap : 0.5)
    }

    private static func matching(named name: String, height: CGFloat) -> NSImage? {
        let key = "art-\(name)-\(Int(height))"
        if let cached = scaledCache[key] { return cached }

        let custom = userImage(named: name)
        let raw = custom ?? bundledImage(named: name) ?? bundledImage(named: "\(name)-hoofd")
        if let raw, raw.size.height > 0 {
            let result = scaled(raw, height: height, smooth: raw.size.height > height * 1.2)
            scaledCache[key] = result
            return result
        }

        // Buiten de app-bundel (bijv. `swift run`): de ingebouwde pixel-coach.
        guard let state = CoachState(rawValue: name),
              let builtin = BuiltinSprites.image(BuiltinSprites.grid(for: state), scale: 8)
        else { return nil }
        scaledCache[key] = builtin
        return builtin
    }

    /// Zoekt `<naam>.png` (en varianten) in de Sprites-map en in de bundle.
    static func image(named name: String) -> NSImage? {
        userImage(named: name) ?? bundledImage(named: name)
    }

    /// Alleen de eigen bestanden van de gebruiker (Sprites-map).
    static func userImage(named name: String) -> NSImage? {
        cached("user-\(name)", name: name, directories: [Paths.spritesDir])
    }

    /// Alleen de bestanden die in de app-bundel zitten.
    static func bundledImage(named name: String) -> NSImage? {
        guard let directory = Paths.bundledSpritesDir else { return nil }
        return cached("bundle-\(name)", name: name, directories: [directory])
    }

    private static func cached(_ key: String, name: String, directories: [URL]) -> NSImage? {
        if let cached = cache[key] { return cached }
        let extensions = ["png", "tiff", "jpg", "jpeg", "gif", "heic", "webp"]
        for directory in directories {
            for ext in extensions {
                let url = directory.appendingPathComponent("\(name).\(ext)")
                if FileManager.default.fileExists(atPath: url.path),
                   let image = NSImage(contentsOf: url) {
                    cache[key] = image
                    return image
                }
            }
        }
        return nil
    }

    /// Welke eigen sprites er gevonden zijn — voor het instellingenvenster.
    static func availableCustomSprites() -> [String] {
        var found: [String] = []
        for name in CoachState.allCases.map(\.spriteName) + ["hero"] {
            if userImage(named: name) != nil { found.append(name) }
        }
        return found
    }

    /// Schaal een plaatje naar een hoogte, met behoud van verhouding.
    private static func scaled(_ image: NSImage, height: CGFloat, smooth: Bool) -> NSImage {
        let source = image.size
        guard source.height > 0 else { return image }
        let width = max(1, (source.width * height / source.height).rounded())
        let target = NSSize(width: width, height: height)
        let canvas = NSImage(size: target)
        canvas.lockFocusFlipped(false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.imageInterpolation = smooth ? .high : .none
        NSGraphicsContext.current?.shouldAntialias = false
        image.draw(in: NSRect(origin: .zero, size: target), from: .zero, operation: .sourceOver, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        canvas.unlockFocus()
        return canvas
    }

    /// Schaal een plaatje naar een vierkant met harde randen (geen blur).
    private static func square(_ image: NSImage, side: CGFloat, fill: Bool) -> NSImage {
        let target = NSSize(width: side, height: side)
        let canvas = NSImage(size: target)
        canvas.lockFocusFlipped(false)

        let source = image.size
        guard source.width > 0, source.height > 0 else {
            canvas.unlockFocus()
            return canvas
        }

        let factor = fill
            ? max(target.width / source.width, target.height / source.height)
            : min(target.width / source.width, target.height / source.height)

        // Vergroten = harde pixels; verkleinen = soepeler resultaat voor
        // gedetailleerde (niet-pixel) afbeeldingen.
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.imageInterpolation = factor >= 1 ? .none : .high
        NSGraphicsContext.current?.shouldAntialias = false

        let size = NSSize(width: source.width * factor, height: source.height * factor)
        let rect = NSRect(
            x: (target.width - size.width) / 2,
            y: (target.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
        image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)

        NSGraphicsContext.restoreGraphicsState()
        canvas.unlockFocus()
        return canvas
    }
}
