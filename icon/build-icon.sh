#!/bin/bash
# Redraws Resources/AppIcon.icns and docs/logo.png. Only needed after changing the logo.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc Sources/PortsideMark.swift icon/main.swift -o "$work/make-icon"
mkdir "$work/AppIcon.iconset"
for size in 16 32 128 256 512; do
  "$work/make-icon" "$work/AppIcon.iconset/icon_${size}x${size}.png" "$size"
  "$work/make-icon" "$work/AppIcon.iconset/icon_${size}x${size}@2x.png" "$((size * 2))"
done
iconutil --convert icns "$work/AppIcon.iconset" --output Resources/AppIcon.icns
"$work/make-icon" docs/logo.png 512
