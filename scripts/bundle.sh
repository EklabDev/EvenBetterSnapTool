#!/usr/bin/env bash
# Builds PaneLink.app (a SwiftPM build, for local use) into ./build. For the App Store,
# use EvenBetterSnap.xcodeproj (generated from project.yml) instead. Usage:
#   scripts/bundle.sh                 # signed with your Apple Development identity if you have one, else ad-hoc
#   SIGN_IDENTITY="Apple Development: …" scripts/bundle.sh
#   SIGN_IDENTITY=- scripts/bundle.sh # force ad-hoc
#   scripts/bundle.sh --install       # also copy to /Applications
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN="$(swift build -c release --show-bin-path)/EvenBetterSnap"
APP="build/PaneLink.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PaneLink"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # regenerate: scripts/build_icons.sh

# Sign with a stable identity when one exists: macOS ties the Accessibility grant to the
# signature, so an ad-hoc build loses the grant on every rebuild, but an Apple Development
# signature keeps it. Override with SIGN_IDENTITY=... (or SIGN_IDENTITY=- for ad-hoc).
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -n 1)"
  SIGN_IDENTITY="${SIGN_IDENTITY:--}"
fi
codesign --force --deep --options runtime --sign "$SIGN_IDENTITY" "$APP"
echo "Built $APP (signed: $SIGN_IDENTITY)"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x PaneLink 2>/dev/null || true
  rm -rf /Applications/PaneLink.app
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/PaneLink.app"
fi
