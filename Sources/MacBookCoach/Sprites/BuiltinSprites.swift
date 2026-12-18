import AppKit

/// Ingebouwde pixel-art coach, 18x18 per stand (precies de maat van een
/// menubalk-icoon, dus 1 op 1 scherp). Wordt gebruikt zolang er geen eigen
/// sprite in de Sprites-map staat.
enum BuiltinSprites {
    static let width = 18
    static let height = 18

    /// Kleurcodes in de rasters hieronder.
    static let palette: [Character: NSColor] = [
        ".": .clear,
        "k": NSColor(srgbRed: 0.11, green: 0.14, blue: 0.19, alpha: 1),
        "r": NSColor(srgbRed: 0.84, green: 0.15, blue: 0.25, alpha: 1),
        "d": NSColor(srgbRed: 0.63, green: 0.09, blue: 0.17, alpha: 1),
        "w": NSColor(srgbRed: 0.97, green: 0.96, blue: 0.93, alpha: 1),
        "s": NSColor(srgbRed: 0.95, green: 0.74, blue: 0.56, alpha: 1),
        "S": NSColor(srgbRed: 0.86, green: 0.61, blue: 0.44, alpha: 1),
        "b": NSColor(srgbRed: 0.42, green: 0.26, blue: 0.15, alpha: 1),
        "y": NSColor(srgbRed: 1.00, green: 0.82, blue: 0.40, alpha: 1),
        "g": NSColor(srgbRed: 0.68, green: 0.73, blue: 0.79, alpha: 1)
    ]

    // Pet met wit voorpaneel, gezicht, kraag — het rustige basisgezicht.
    private static let base: [String] = [
        "..................",
        "......kkkkkk......",
        "....kkrrrrrrkk....",
        "..kkrrrrrrrrrrkk..",
        "..krrwwwwwwwwrrk..",
        "..krrwwwwwwwwrrk..",
        ".kkkkkkkkkkkkkkkk.",
        "..kssssssssssssk..",
        "..kssssssssssssk..",
        "..ksskksssskkssk..",
        "..ksskwsssskwssk..",
        "..kssssssssssssk..",
        "..kssskkkkkksssk..",
        "..kSssssssssssSk..",
        "...kkSssssssSkk...",
        ".krrrrrrrrrrrrrrk.",
        "krrrrrrrrrrrrrrrrk",
        "krrrrrrrrrrrrrrrrk"
    ]

    // Oogrijen
    private static let closedEyes = "..kssssssssssssk.."
    private static let closedEyesLine = "..ksskksssskkssk.."

    // Mond
    private static let mouthNeutral = "..kssskkkkkksssk.."
    private static let mouthSmall = "..ksssskkkkssssk.."
    private static let mouthOpen = "..kskkkkkkkkkssk.."
    private static let smileCorners = "..kssksssssskssk.."

    static func grid(for state: CoachState) -> [[Character]] {
        var rows = base.map { Array($0) }

        switch state {
        case .idle:
            break

        case .focus:
            rows[12] = Array(mouthSmall)
            set(&rows, 0, 13, "y")
            set(&rows, 1, 14, "y")

        case .alarm:
            rows[8] = Array("..ksskkksskkksk...")
            rows[12] = Array(mouthOpen)
            set(&rows, 0, 14, "y")
            set(&rows, 1, 15, "y")

        case .pause:
            rows[9] = Array(closedEyes)
            rows[10] = Array(closedEyesLine)
            rows[12] = Array(mouthSmall)
            set(&rows, 0, 12, "g")
            set(&rows, 1, 13, "g")

        case .good:
            rows[9] = Array(closedEyes)
            rows[10] = Array(closedEyesLine)
            rows[11] = Array(smileCorners)
            rows[12] = Array(mouthNeutral)
            set(&rows, 0, 2, "y")
            set(&rows, 1, 1, "y")
            set(&rows, 0, 15, "y")
            set(&rows, 1, 16, "y")
        }

        return rows
    }

    private static func set(_ rows: inout [[Character]], _ row: Int, _ col: Int, _ char: Character) {
        guard rows.indices.contains(row), rows[row].indices.contains(col) else { return }
        rows[row][col] = char
    }

    /// Zet een raster om in een scherpe NSImage. `scale` = hoeveel scherm-
    /// pixels één pixel-art-pixel krijgt (2 = crisp op een Retina-scherm).
    static func image(_ rows: [[Character]], scale: Int = 2) -> NSImage? {
        let h = rows.count
        let w = rows.map(\.count).max() ?? 0
        guard w > 0, h > 0 else { return nil }

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: w * scale,
            pixelsHigh: h * scale,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: w, height: h)

        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .none
        context.shouldAntialias = false

        for (y, row) in rows.enumerated() {
            for (x, char) in row.enumerated() {
                guard let color = palette[char], char != "." else { continue }
                color.setFill()
                NSRect(x: x, y: h - 1 - y, width: 1, height: 1).fill()
            }
        }

        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: w, height: h))
        image.addRepresentation(rep)
        return image
    }
}
