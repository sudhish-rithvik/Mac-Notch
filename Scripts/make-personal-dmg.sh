#!/bin/bash
# Builds build/Mac-Notch.dmg to install the app on one's own other Macs (Apple silicon and Intel, macOS 26 and later).
#
# Not a release: there is no certificate, so each Mac asks once to allow the app (the steps are in the image), and may ask for
# its permissions again after an update. Releases are make-dmg.sh's, with its checks.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/build/Mac-Notch.app"
DMG="$ROOT/build/Mac-Notch.dmg"

CONFIG=release UNIVERSAL=1 "$ROOT/Scripts/build.sh"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$APP" "$STAGE/Mac-Notch.app"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Read me first.txt" <<'TEXT'
Installing Mac-Notch

Needs macOS 26 or later.

1. Drag Mac-Notch onto Applications.
2. Open Mac-Notch from Applications. macOS says it could not verify the app. Click Done (not Move to Trash).
3. Open System Settings > Privacy & Security and scroll down to Security.
4. Next to the line about Mac-Notch, click Open Anyway, then confirm with your password.

This is needed once on each Mac, because the app is not signed with an Apple developer certificate.
Allow Accessibility and the microphone when asked: Voice to Text needs both to type where your cursor is.
To quit, use Mac-Notch's icon in the menu bar.
TEXT
rm -f "$DMG"
hdiutil create -quiet -volname Mac-Notch -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 "$DMG"
hdiutil verify -quiet "$DMG"
echo "==> $DMG"
