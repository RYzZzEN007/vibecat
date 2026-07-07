#!/bin/bash
# Builds VibeCat and assembles a runnable .app bundle at build/VibeCat.app.
# Usage: scripts/build.sh [debug|release]   (default: debug)
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-debug}"
swift build -c "$CONFIG"

APP="build/VibeCat.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp ".build/$CONFIG/VibeCat" "$APP/Contents/MacOS/VibeCat"
cp Support/Info.plist "$APP/Contents/Info.plist"

# Ad-hoc signature — enough for local running and stable TCC permission grants.
codesign --force --sign - "$APP"

echo "Built $APP"
echo "Run with: open $APP"
echo "Logs:     log stream --predicate 'subsystem == \"com.ryzzzen.vibecat\"' --style compact"
