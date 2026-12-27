#!/bin/bash
# Builds build/Mac-Notch.app from the SwiftPM product and signs it.
#
#   Scripts/build.sh                 debug build
#   CONFIG=release Scripts/build.sh  optimised build
#   SIGN_ID="Apple Development: …"   override the signing identity
#   UNIVERSAL=1                      for Apple silicon and Intel (the image for other Macs)
#   NO_HARDENED=1                    a release build without the hardened runtime, for measuring:
#                                    sample, leaks, footprint, heap and vmmap need the task port,
#                                    which the runtime keeps to itself (make-dmg.sh refuses it)
#
# The bundle is assembled by hand (SwiftPM has no app-bundle product): binary, Info.plist, PkgInfo
# and, if Scripts/vendor-mediaremote.sh was run, the MediaRemote adapter under Resources/.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/Scripts/developer-dir.sh"
CONFIG="${CONFIG:-debug}"
# A stable identity keeps TCC grants (Accessibility, Automation) across rebuilds: TCC keys them on
# the bundle id plus the signing identity, and an ad-hoc signature changes with every build.
# Default: the first Apple Development certificate in the keychain.
SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -1)}"

APP="$ROOT/build/Mac-Notch.app"
ENTITLEMENTS="$ROOT/Support/NotchIsland.entitlements"
VENDOR="$ROOT/Vendor/MediaRemoteAdapter"

case "$CONFIG" in
  debug|release) ;;
  *) echo "error: CONFIG must be 'debug' or 'release' (got '$CONFIG')" >&2; exit 64 ;;
esac

cd "$ROOT"

ARCHS=()
if [[ "${UNIVERSAL:-}" == 1 ]]; then ARCHS=(--arch arm64 --arch x86_64); fi

echo "==> swift build -c $CONFIG ${ARCHS[*]-}"
xcrun swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"} --product NotchIsland
xcrun swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"} --product NotchIslandAgentHook
BIN_DIR="$(xcrun swift build -c "$CONFIG" ${ARCHS[@]+"${ARCHS[@]}"} --show-bin-path)"

echo "==> assembling ${APP#"$ROOT"/}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/NotchIsland" "$APP/Contents/MacOS/NotchIsland"
# What the coding agents' hooks run.
mkdir -p "$APP/Contents/Helpers"
cp "$BIN_DIR/NotchIslandAgentHook" "$APP/Contents/Helpers/NotchIslandAgentHook"
cp "$ROOT/Support/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
# What this build is; make-dmg.sh takes only a release.
/usr/libexec/PlistBuddy -c "Add :NIBuildConfiguration string $CONFIG" "$APP/Contents/Info.plist"
# Icon Composer supplies the system appearances in Assets.car and the full-size fallback for the DMG.
xcrun actool "$ROOT/Support/AppIcon.icon" --compile "$APP/Contents/Resources" \
  --platform macosx --target-device mac --minimum-deployment-target 26.0 \
  --app-icon AppIcon --standalone-icon-behavior all \
  --output-partial-info-plist "$ROOT/build/AppIcon.plist" --output-format human-readable-text
# The licences of the code built into the app (the adapter brings its own, in its folder).
cp -R "$ROOT/Support/ThirdPartyLicenses" "$APP/Contents/Resources/ThirdPartyLicenses"

if [[ -d "$VENDOR" ]]; then
  REVISION="$(head -n 1 "$VENDOR/REVISION" 2>/dev/null || echo 'unknown revision')"
  echo "==> bundling MediaRemote adapter ($REVISION)"
  cp -R "$VENDOR" "$APP/Contents/Resources/MediaRemoteAdapter"
else
  echo "    no Vendor/MediaRemoteAdapter: Now Playing will use Music and Spotify only"
  echo "    (run Scripts/vendor-mediaremote.sh to add every player)"
fi

echo "==> signing"
if security find-identity -v -p codesigning | grep -qF "\"$SIGN_ID\""; then
  IDENTITY="$SIGN_ID"
else
  IDENTITY="-"
  cat >&2 <<WARN

  !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
  !!  Signing identity not found:
  !!    $SIGN_ID
  !!  Falling back to AD-HOC signing. macOS treats every ad-hoc build as a new
  !!  app, so Accessibility and Automation grants are LOST on each rebuild.
  !!  Set SIGN_ID to an identity from: security find-identity -v -p codesigning
  !!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!

WARN
fi

# A release is stripped before it is signed (the symbol table names the folders it was built in); the
# symbols are taken out into a dSYM first.
DSYM="$ROOT/build/Mac-Notch.app.dSYM"
if [[ "$CONFIG" == release ]]; then
  if [[ "${NO_SYMBOLS:-}" != 1 ]]; then
    rm -rf "$DSYM"
    dsymutil "$APP/Contents/MacOS/NotchIsland" -o "$DSYM" 2>/dev/null && echo "==> symbols: ${DSYM#"$ROOT"/}"
  fi
  strip -S "$APP/Contents/MacOS/NotchIsland" "$APP/Contents/Helpers/NotchIslandAgentHook"
fi

# The hardened runtime, on releases; what the app needs under it is in the entitlements.
SIGN=(codesign --force --sign "$IDENTITY" --timestamp=none)
if [[ "$CONFIG" == release && "${NO_HARDENED:-}" != 1 ]]; then SIGN+=(--options runtime); fi

# Inside-out: nested frameworks first, then the bundle (whose seal covers them).
while IFS= read -r -d '' framework; do
  "${SIGN[@]}" "$framework"
done < <(find "$APP/Contents/Resources" -maxdepth 2 -name '*.framework' -type d -print0)
"${SIGN[@]}" "$APP/Contents/Helpers/NotchIslandAgentHook"
"${SIGN[@]}" --entitlements "$ENTITLEMENTS" "$APP"
codesign --verify --strict "$APP"

codesign -dv "$APP" 2>&1 | sed 's/^/    /'

echo "==> built ${APP#"$ROOT"/}"
