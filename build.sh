#!/bin/bash
# Builds Portside.app next to this script. Needs only the Xcode command line tools.
#   ./build.sh                     build only
#   ./build.sh --install [folder]  also install to /Applications (or folder) and open it
set -euo pipefail
if [[ $# -gt 0 && "$1" != "--install" ]]; then
  echo "Usage: ./build.sh [--install [folder]]" >&2
  exit 2
fi
if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Portside needs the Xcode command line tools. Run: xcode-select --install" >&2
  exit 1
fi
install=${1:-}
destination=${2:-/Applications}
if [[ -n "$install" && ! -w "$destination" ]]; then
  echo "Can't write to $destination. Try: ./build.sh --install ~/Applications" >&2
  exit 1
fi
[[ -z "$install" ]] || destination=$(cd "$destination" && pwd)
cd "$(dirname "$0")"
app=Portside.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
swiftc -O -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx14.0" \
  Sources/*.swift -o "$app/Contents/MacOS/Portside"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>Portside</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>ai.domesystems.portside</string>
  <key>CFBundleName</key><string>Portside</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app" 2>/dev/null
echo "Built $PWD/$app"

if [[ -n "$install" ]]; then
  # Quit any running copy so the new one takes its place.
  if pkill -x Portside; then sleep 1; fi
  rm -rf "$destination/$app"
  ditto "$app" "$destination/$app"
  open "$destination/$app"
  echo "Installed $destination/$app. Look for the porthole icon in the menu bar."
fi
