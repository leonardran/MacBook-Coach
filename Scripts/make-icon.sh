#!/bin/bash
# Maakt Resources/AppIcon.icns uit Resources/Sprites/focus-hoofd.png.
#
# Het icoon is een afgeronde donkerblauwe tegel met het coach-gezicht.
# Gebruik:  ./Scripts/make-icon.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SPRITE="Resources/Sprites/focus-hoofd.png"
[ -f "$SPRITE" ] || { echo "✗ $SPRITE ontbreekt"; exit 1; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

cat > "$TMP/icon.swift" <<'SWIFT'
import AppKit

// Waar het gezicht staat in focus-hoofd.png (72x72): x 24...71, y 14...57.
// De duim links valt daarbuiten en hoort niet in het icoon.
let cropX = 24, cropY = 14, cropW = 48, cropH = 44

func croppedHead(_ path: String) -> NSImage {
    let image = NSImage(contentsOfFile: path)!
    var rect = NSRect(origin: .zero, size: image.size)
    let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil)!
    let cropped = cg.cropping(to: CGRect(x: cropX, y: cropY, width: cropW, height: cropH))!
    return NSImage(cgImage: cropped, size: NSSize(width: cropW, height: cropH))
}

/// Elke maat apart tekenen: scherper dan één groot beeld verkleinen.
func makeIcon(size: CGFloat, head: NSImage) -> NSImage {
    // Apple's raster voor macOS-iconen: 1024 canvas, de tegel 824 breed
    // (dus 100 px marge), hoekradius 185,4 / 824 = 0.225.
    let inset = size * (100.0 / 1024.0)
    let tile = NSRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let radius = tile.width * 0.225

    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let context = NSGraphicsContext.current!
    context.imageInterpolation = .high

    NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius).addClip()

    NSGradient(colors: [
        NSColor(srgbRed: 0.17, green: 0.20, blue: 0.30, alpha: 1),
        NSColor(srgbRed: 0.08, green: 0.10, blue: 0.16, alpha: 1)
    ])!.draw(in: tile, angle: 90)

    // Warme gloed midden-onder, achter het gezicht.
    let glow = NSGradient(colors: [
        NSColor(srgbRed: 0.60, green: 0.15, blue: 0.23, alpha: 0.0),
        NSColor(srgbRed: 0.60, green: 0.15, blue: 0.23, alpha: 0.45)
    ])!
    let center = NSPoint(x: size / 2, y: tile.minY + tile.height * 0.34)
    glow.draw(fromCenter: center, radius: tile.width * 0.55, toCenter: center, radius: 0, options: [])

    let targetWidth = tile.width * 0.82
    let target = NSSize(width: targetWidth, height: targetWidth * CGFloat(cropH) / CGFloat(cropW))
    let dest = NSRect(
        x: size / 2 - target.width / 2,
        y: tile.minY + (tile.height - target.height) * 0.50,
        width: target.width,
        height: target.height
    )
    head.draw(in: dest, from: .zero, operation: .sourceOver, fraction: 1)

    image.unlockFocus()
    return image
}

let args = CommandLine.arguments
let source = args[1]
let iconset = args[2]

let head = croppedHead(source)
try! FileManager.default.createDirectory(atPath: iconset, withIntermediateDirectories: true)

let variants: [(String, CGFloat)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32),
    ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256),
    ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024)
]
for (name, px) in variants {
    let image = makeIcon(size: px, head: head)
    guard let tiff = image.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else { continue }
    try! png.write(to: URL(fileURLWithPath: "\(iconset)/\(name).png"))
}
SWIFT

echo "▸ de tien maten tekenen"
swiftc -O -o "$TMP/icon" "$TMP/icon.swift"
"$TMP/icon" "$SPRITE" "$TMP/AppIcon.iconset"

# iconutil doet dit normaal, maar valt in sommige omgevingen weg; het
# .icns-formaat is simpel genoeg (kop, lengte, PNG-blokken).
echo "▸ icns schrijven"
python3 - "$TMP/AppIcon.iconset" "$ROOT/Assets/AppIcon.iconset" "$ROOT/Resources/AppIcon.icns" <<'PY'
import struct, sys, os, shutil

source, backup, out = sys.argv[1], sys.argv[2], sys.argv[3]

# De losse maten bewaren we in Assets/, zodat je ze los kunt bekijken.
if os.path.isdir(backup):
    shutil.rmtree(backup)
shutil.copytree(source, backup)

entries = [
    ("icon_16x16.png",      b"icp4"), ("icon_16x16@2x.png",   b"ic11"),
    ("icon_32x32.png",      b"icp5"), ("icon_32x32@2x.png",   b"ic12"),
    ("icon_128x128.png",    b"ic07"), ("icon_128x128@2x.png", b"ic13"),
    ("icon_256x256.png",    b"ic08"), ("icon_256x256@2x.png", b"ic14"),
    ("icon_512x512.png",    b"ic09"), ("icon_512x512@2x.png", b"ic10"),
]

chunks = b""
for name, kind in entries:
    data = open(os.path.join(source, name), "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", f"{name} is geen PNG"
    chunks += kind + struct.pack(">I", len(data) + 8) + data

open(out, "wb").write(b"icns" + struct.pack(">I", len(chunks) + 8) + chunks)
print(f"  {out}  ({len(chunks) + 8} bytes)")
PY

echo "Klaar: Resources/AppIcon.icns"
echo "Bouwen: ./Scripts/build.sh"
