#!/bin/bash
# mkapp.sh <binary> <dest.app>: a test copy of build/Mac-Notch.app with another binary in it,
# signed alike — for back-to-back comparisons of builds.
#   swift build -c release --product NotchIsland && Scripts/perf/mkapp.sh .build/release/NotchIsland Scripts/perf/apps/new.app
set -e
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
rm -rf "$2"; mkdir -p "$(dirname "$2")"; cp -R "$ROOT/build/Mac-Notch.app" "$2"
cp "$1" "$2/Contents/MacOS/NotchIsland"
ID="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -1)"
codesign --force --sign "$ID" --timestamp=none --entitlements "$ROOT/Support/NotchIsland.entitlements" "$2" 2>&1 | tail -1
