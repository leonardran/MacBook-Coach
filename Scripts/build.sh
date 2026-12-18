#!/bin/bash
# Bouwt MacBook Coach als echte macOS-app: build/MacBook Coach.app
# Gebruik:  ./Scripts/build.sh            (release)
#           ./Scripts/build.sh debug      (snelle ontwikkelbuild)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="MacBook Coach"
CONFIG="${1:-release}"
APP="$ROOT/build/$APP_NAME.app"

echo "▸ swift build -c $CONFIG"
swift build -c "$CONFIG"

BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)"

echo "▸ app-bundel samenstellen"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH/MacBookCoach" "$APP/Contents/MacOS/MacBookCoach"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

if [ -d "$ROOT/Resources/Sprites" ]; then
    cp -R "$ROOT/Resources/Sprites" "$APP/Contents/Resources/Sprites"
fi

# Ad-hoc ondertekenen: nodig voor een stabiele bundle-identiteit.
codesign --force --sign - --timestamp=none "$APP" >/dev/null 2>&1 || true

# Onthouden waar de bron staat, zodat de app zichzelf kan bijwerken
# (menu -> Bijwerken). De installer schrijft hetzelfde bestand.
VERSION="$(date +%Y.%m.%d.%H%M)"
SUPPORT="${SUPPORT_DIR:-$HOME/Library/Application Support/MacBookCoach}"
if mkdir -p "$SUPPORT" 2>/dev/null; then
    cat > "$SUPPORT/install.json" <<JSON
{
  "sourcePath" : "$ROOT",
  "version" : "$VERSION",
  "installedAt" : "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
JSON
fi

echo
echo "Klaar: $APP"
echo "Starten:  open \"$APP\""
echo "Bijwerken: ./Scripts/install.sh  (of: menu -> Bijwerken)"
