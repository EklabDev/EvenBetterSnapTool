#!/usr/bin/env bash
# Builds EvenBetterSnap.app into ./build. Usage:
#   scripts/bundle.sh                 # ad-hoc signed
#   SIGN_IDENTITY="Apple Development: …" scripts/bundle.sh
#   scripts/bundle.sh --install       # also copy to /Applications
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/EvenBetterSnap"
APP="build/EvenBetterSnap.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/EvenBetterSnap"
cp Resources/Info.plist "$APP/Contents/Info.plist"

codesign --force --deep --options runtime --sign "${SIGN_IDENTITY:--}" "$APP"
echo "Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x EvenBetterSnap 2>/dev/null || true
  rm -rf /Applications/EvenBetterSnap.app
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/EvenBetterSnap.app"
fi
