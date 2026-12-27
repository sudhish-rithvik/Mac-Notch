#!/bin/bash
# The first launch, as on a Mac that never had NotchIsland: starts a copy of the newest build under a name of its own, which
# macOS has never been asked about, so its questions come one after the other (`PermissionRound`).
#
#   Scripts/first-launch.sh prepare   makes the copy, starts nothing
#   Scripts/first-launch.sh           makes it and starts it beside the running app
#   Scripts/first-launch.sh clean     quits it and takes it away, with what macOS noted for it
#
# Another user account of the same Mac would not do: Accessibility and Input Monitoring are the whole Mac's.
# The copy has a home of its own (no settings, history or agents of the user's), and sends no reports.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUNDLE="com.davidvarga.notchisland.firstlaunch"
COPY="$ROOT/build/NotchIsland Test.app"
PLACE="$ROOT/build/first-launch-home"

quit() {
  pkill -f "^$COPY/Contents/MacOS/NotchIsland" || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    pgrep -f "^$COPY/Contents/MacOS/NotchIsland" >/dev/null || return 0
    sleep 0.2
  done
  echo "error: the copy did not quit" >&2
  exit 1
}

clean() {
  quit
  tccutil reset All "$BUNDLE" >/dev/null 2>&1 || true
  defaults delete "$BUNDLE" 2>/dev/null || true
  rm -f "$HOME/Library/Preferences/$BUNDLE.plist"
  rm -rf "$COPY" "$PLACE"
}

case "${1:-start}" in
  clean) clean; echo "==> gone"; exit 0 ;;
  prepare | start) ;;
  *) echo "usage: $0 [prepare|clean]" >&2; exit 2 ;;
esac

clean
SIGN_ID="$(codesign -dvv "$ROOT/build/Mac-Notch.app" 2>&1 | sed -n 's/^Authority=\(Apple Development: .*\)/\1/p' | head -1)"
[[ -n "$SIGN_ID" ]] || { echo "error: no signed build/Mac-Notch.app (Scripts/run.sh first)" >&2; exit 1; }
cp -R "$ROOT/build/Mac-Notch.app" "$COPY"
mkdir -p "$PLACE/Library/Application Support" "$PLACE/Library/Preferences" "$PLACE/Library/Caches"
INFO="$COPY/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$BUNDLE" "$INFO"
plutil -replace CFBundleName -string "NotchIsland Test" "$INFO"
plutil -replace CFBundleDisplayName -string "NotchIsland Test" "$INFO"
# Its links would be taken for the app's; its reports for a user's.
plutil -remove CFBundleURLTypes "$INFO" 2>/dev/null || true
plutil -remove NITelemetry "$INFO" 2>/dev/null || true
# In the copy itself, not only at this start: macOS quits it and opens it again when Input Monitoring is switched on.
plutil -insert LSEnvironment -json '{}' "$INFO" 2>/dev/null || true
plutil -insert LSEnvironment.NI_FIRST_LAUNCH -string 1 "$INFO"
plutil -insert LSEnvironment.CFFIXED_USER_HOME -string "$PLACE" "$INFO"
codesign --force --sign "$SIGN_ID" --timestamp=none --entitlements "$ROOT/Support/NotchIsland.entitlements" "$COPY" 2>/dev/null
codesign --verify --strict "$COPY"
echo "==> ready: ${COPY#"$ROOT"/}"
[[ "${1:-start}" == start ]] || exit 0

open -n -g "$COPY"
echo "==> started. Its questions: log stream --predicate 'subsystem == \"com.davidvarga.notchisland\" AND eventMessage CONTAINS \"first launch\"'"
