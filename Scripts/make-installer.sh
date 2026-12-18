#!/bin/bash
# Maakt één zelfstandig bestand dat MacBook Coach installeert én bijwerkt:
#
#   dist/MacBook Coach installeren (<versie>).command
#
# Het bestand bevat de volledige bron. Dubbelklikken = installeren of
# bijwerken naar de versie in dat bestand. Opnieuw downloaden en dubbelklikken
# is dus de update.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

OUT_DIR="$ROOT/dist"
mkdir -p "$OUT_DIR"
VERSION="$(date +%Y.%m.%d.%H%M)"

# Altijd precies één installer met dezelfde naam: oude versies opruimen.
# Een vaste naam betekent dat een link naar het bestand blijft werken en dat
# "opnieuw downloaden" altijd hetzelfde bestand vervangt.
find "$OUT_DIR" -maxdepth 1 -name 'MacBook Coach Installer.command' -delete 2>/dev/null || true
find "$OUT_DIR" -maxdepth 1 -name 'MacBook Coach installeren*.command' -delete 2>/dev/null || true

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "▸ bron inpakken"
COPYFILE_DISABLE=1 tar -czf "$TMP/payload.tgz" \
    --exclude '.build' \
    --exclude 'build' \
    --exclude 'dist' \
    --exclude '.git' \
    --exclude '.DS_Store' \
    --exclude '._*' \
    --exclude '*/._*' \
    -C "$ROOT" .

echo "▸ installer schrijven (versie $VERSION)"
INSTALLER="$OUT_DIR/MacBook Coach installeren.command"

cat > "$INSTALLER" <<'HEADER'
#!/bin/bash
# ─────────────────────────────────────────────────────────────────────────────
#  MacBook Coach — één bestand dat installeert én bijwerkt.
#
#  Dubbelklik dit bestand. Het pakt de bron uit, bouwt de app en zet hem in
#  /Applications. Bestaat er al een installatie? Dan wordt die vervangen,
#  dus dubbelklikken is ook meteen bijwerken naar deze versie.
#
#  Handig om te weten:
#    APP_DIR=~/Applications   andere plek voor de app
#    SUPPORT_DIR=...          andere plek voor gegevens en bron
#    NO_LAUNCH=1              niet starten na afloop
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

VERSION="@VERSION@"
APP_NAME="MacBook Coach"
APP_DIR="${APP_DIR:-/Applications}"
SUPPORT_DIR="${SUPPORT_DIR:-$HOME/Library/Application Support/MacBookCoach}"

bold() { printf '\033[1;31m▸\033[0m %s\n' "$1"; }
fail() { printf '\033[1;31m✗\033[0m %s\n' "$1"; exit 1; }

bold "MacBook Coach — installeren/bijwerken"
bold "versie $VERSION"

# 1. Swift aanwezig?
SWIFT="$(command -v swift || true)"
[ -n "$SWIFT" ] || SWIFT=/usr/bin/swift
if [ ! -x "$SWIFT" ]; then
    fail "Swift ontbreekt. Installeer eerst de Command Line Tools: xcode-select --install"
fi

# 2. Draaiende coach afsluiten
if pgrep -x MacBookCoach >/dev/null; then
    bold "Draaiende coach afsluiten"
    osascript -e 'tell application "MacBook Coach" to quit' >/dev/null 2>&1 || true
    sleep 1
    pgrep -x MacBookCoach >/dev/null && pkill -x MacBookCoach >/dev/null 2>&1 || true
    sleep 1
fi

WAS_INSTALLED="nee"
for candidate in "$APP_DIR/$APP_NAME.app" "$HOME/Applications/$APP_NAME.app"; do
    [ -d "$candidate" ] && WAS_INSTALLED="ja"
done
bold "Installatie: $WAS_INSTALLED → wordt bijgewerkt naar $VERSION"

# 3. Bron uitpakken
SRC="$SUPPORT_DIR/src"
rm -rf "$SRC"
mkdir -p "$SRC" || fail "Kon $SRC niet aanmaken"
ARCHIVE_LINE="$(awk '/^__PAYLOAD__$/ { print NR + 1; exit }' "$0")"
[ -n "$ARCHIVE_LINE" ] || fail "Dit bestand is beschadigd (geen bron gevonden)."
tail -n +"$ARCHIVE_LINE" "$0" | base64 -D | tar -xzf - -C "$SRC" \
    || fail "Uitpakken mislukt."
bold "Bron uitgepakt in $SRC"

# 4. Bouwen
cd "$SRC" || fail "Kon niet in de bronmap komen"
bold "Bouwen (kan een halve minuut duren)"
if ! "$SWIFT" build -c release; then
    fail "Bouwen mislukt. De bestaande app blijft staan."
fi
BIN="$("$SWIFT" build -c release --show-bin-path)/MacBookCoach"
[ -x "$BIN" ] || fail "Binair bestand niet gevonden na het bouwen."

# 5. App-bundel samenstellen
STAGE="$(mktemp -d)/$APP_NAME.app"
mkdir -p "$STAGE/Contents/MacOS" "$STAGE/Contents/Resources"
cp "$BIN" "$STAGE/Contents/MacOS/MacBookCoach"
cp "$SRC/Resources/Info.plist" "$STAGE/Contents/Info.plist"
if [ -f "$SRC/Resources/AppIcon.icns" ]; then
    cp "$SRC/Resources/AppIcon.icns" "$STAGE/Contents/Resources/AppIcon.icns"
fi
if [ -d "$SRC/Resources/Sprites" ]; then
    cp -R "$SRC/Resources/Sprites" "$STAGE/Contents/Resources/Sprites"
fi
printf 'APPL????' > "$STAGE/Contents/PkgInfo"
codesign --force --sign - --timestamp=none "$STAGE" >/dev/null 2>&1 || true

install_to() {
    local dir="$1"
    mkdir -p "$dir" 2>/dev/null || return 1
    rm -rf "$dir/$APP_NAME.app.old"
    if [ -d "$dir/$APP_NAME.app" ]; then
        mv "$dir/$APP_NAME.app" "$dir/$APP_NAME.app.old" 2>/dev/null || return 1
    fi
    if cp -R "$STAGE" "$dir/$APP_NAME.app" 2>/dev/null; then
        rm -rf "$dir/$APP_NAME.app.old"
        return 0
    fi
    if [ -d "$dir/$APP_NAME.app.old" ]; then
        rm -rf "$dir/$APP_NAME.app"
        mv "$dir/$APP_NAME.app.old" "$dir/$APP_NAME.app"
    fi
    return 1
}

# 6. Installeren
TARGET_DIR="$APP_DIR"
if ! install_to "$TARGET_DIR"; then
    bold "/Applications is niet beschrijfbaar — ik gebruik ~/Applications"
    TARGET_DIR="$HOME/Applications"
    install_to "$TARGET_DIR" || fail "Installeren mislukt."
fi
TARGET="$TARGET_DIR/$APP_NAME.app"

# 7. Onthouden waar de bron staat (voor de bijwerk-knop in de app)
mkdir -p "$SUPPORT_DIR"
cat > "$SUPPORT_DIR/install.json" <<JSON
{
  "sourcePath" : "$SRC",
  "version" : "$VERSION",
  "installedAt" : "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
}
JSON

bold "Klaar: $TARGET"
bold "Bijwerken doe je later door dit bestand opnieuw te downloaden en te openen."

if [ -z "${NO_LAUNCH:-}" ]; then
    open "$TARGET"
    bold "De coach staat nu in je menubalk."
else
    bold "Niet gestart (NO_LAUNCH staat aan)."
fi
exit 0

__PAYLOAD__
HEADER

# Versie invullen
/usr/bin/sed -i '' "s|@VERSION@|$VERSION|" "$INSTALLER"

# Payload toevoegen
base64 -i "$TMP/payload.tgz" >> "$INSTALLER"
chmod +x "$INSTALLER"

# Ook een zip van het hele project, voor wie de bron wil hebben
echo "▸ zip van het project maken"
rm -f "$OUT_DIR/MacBook Coach.zip"
STAGE_ZIP="$TMP/MacBook Coach"
mkdir -p "$STAGE_ZIP"
/usr/bin/rsync -a \
    --exclude '.build' \
    --exclude 'build' \
    --exclude 'dist' \
    --exclude '.git' \
    --exclude '.DS_Store' \
    "$ROOT"/ "$STAGE_ZIP"/
/usr/bin/ditto -c -k --sequesterRsrc --keepParent "$STAGE_ZIP" "$OUT_DIR/MacBook Coach.zip"

SIZE="$(du -h "$INSTALLER" | cut -f1)"
echo
echo "Dit is het bestand om te downloaden:"
echo "  $INSTALLER  ($SIZE)"
echo "  versie $VERSION"
echo
echo "(dist/MacBook Coach.zip is de bron voor ontwikkelen — niet nodig om te installeren.)"
