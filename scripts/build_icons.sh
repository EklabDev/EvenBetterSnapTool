#!/usr/bin/env bash
# Regenerates every app icon file from scripts/make_icon.py. Needs Pillow; uses a
# throwaway venv so nothing is installed globally.
#   Resources/AppIcon-1024.png            designed icon (rounded body, transparent margin)
#   Resources/AppIcon-fullbleed-1024.png  full-bleed square, what macOS 26 expects
#   Resources/AppIcon.iconset, AppIcon.icns, AppIcon.appiconset (Xcode), all from the full-bleed one
set -euo pipefail
cd "$(dirname "$0")/.."
VENV="${TMPDIR:-/tmp}/evenbettersnap-iconvenv"
[[ -x "$VENV/bin/python" ]] || { python3 -m venv "$VENV" && "$VENV/bin/pip" install -q pillow; }
"$VENV/bin/python" -I scripts/make_icon.py Resources/AppIcon-1024.png
"$VENV/bin/python" -I scripts/make_icon_fullbleed.py Resources/AppIcon-1024.png Resources/AppIcon-fullbleed-1024.png

SRC=Resources/AppIcon-fullbleed-1024.png
rm -rf Resources/AppIcon.iconset Resources/AppIcon.appiconset
mkdir -p Resources/AppIcon.iconset Resources/AppIcon.appiconset
for sz in 16 32 128 256 512; do
  sips -z $sz $sz "$SRC" --out "Resources/AppIcon.iconset/icon_${sz}x${sz}.png" >/dev/null
  sips -z $((sz*2)) $((sz*2)) "$SRC" --out "Resources/AppIcon.iconset/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns
cp Resources/AppIcon.iconset/*.png Resources/AppIcon.appiconset/
python3 - <<'PY'
import json
images = [{"idiom": "mac", "size": f"{s}x{s}", "scale": f"{k}x",
           "filename": f"icon_{s}x{s}{'@2x' if k == 2 else ''}.png"}
          for s in (16, 32, 128, 256, 512) for k in (1, 2)]
json.dump({"images": images, "info": {"author": "xcode", "version": 1}},
          open("Resources/AppIcon.appiconset/Contents.json", "w"), indent=2)
PY
# The Xcode project (App Store build) uses the same icon set from its asset catalog.
rm -rf Xcode/App/Assets.xcassets/AppIcon.appiconset
cp -R Resources/AppIcon.appiconset Xcode/App/Assets.xcassets/
echo "Icons written to Resources/ and Xcode/App/Assets.xcassets/"
