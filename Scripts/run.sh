#!/bin/bash
# Bouwt en start de menubalk-app. Een oude coach die nog draait wordt eerst
# afgesloten: `open` brengt anders alleen het oude proces naar voren en dan
# zie je de nieuwe build niet.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"$ROOT/Scripts/build.sh" "${1:-release}"

if pgrep -x MacBookCoach >/dev/null 2>&1; then
    osascript -e 'tell application "MacBook Coach" to quit' >/dev/null 2>&1 || true
    for _ in $(seq 1 20); do
        pgrep -x MacBookCoach >/dev/null 2>&1 || break
        sleep 0.25
    done
    if pgrep -x MacBookCoach >/dev/null 2>&1; then
        pkill -x MacBookCoach >/dev/null 2>&1 || true
        sleep 0.5
    fi
fi

open "$ROOT/build/MacBook Coach.app"
