#!/bin/bash
# Runs the Swift Testing suite. Extra arguments go to `swift test` (e.g. --filter AppCommand).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT/Scripts/developer-dir.sh"

cd "$ROOT"
exec xcrun swift test ${@+"$@"}
