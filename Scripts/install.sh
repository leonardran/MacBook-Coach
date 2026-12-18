#!/bin/bash
# Installeert MacBook Coach in /Applications en start hem.
# Zonder /Applications-rechten? Zet APP_DIR=~/Applications.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_DIR="${APP_DIR:-/Applications}"
APP_NAME="MacBook Coach"

"$ROOT/Scripts/build.sh" release

echo "▸ installeren in $APP_DIR"
mkdir -p "$APP_DIR"
rm -rf "$APP_DIR/$APP_NAME.app"
cp -R "$ROOT/build/$APP_NAME.app" "$APP_DIR/$APP_NAME.app"

open "$APP_DIR/$APP_NAME.app"
echo "Geïnstalleerd: $APP_DIR/$APP_NAME.app"
echo "De coach staat nu rechtsboven in je menubalk."
