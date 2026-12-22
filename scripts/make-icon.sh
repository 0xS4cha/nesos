#!/usr/bin/env bash
# Draws the logo everywhere it is a file: the app icon and the README.
set -euo pipefail

cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cat Sources/NesosKit/Components/NesosMark.swift scripts/make-icon.swift > "$work/icon.swift"
swift "$work/icon.swift" Resources/AppIcon.png

mkdir "$work/AppIcon.iconset"
for size in 16 32 128 256 512; do
    sips -z $size $size Resources/AppIcon.png --out "$work/AppIcon.iconset/icon_${size}x$size.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) Resources/AppIcon.png --out "$work/AppIcon.iconset/icon_${size}x$size@2x.png" >/dev/null
done
iconutil -c icns "$work/AppIcon.iconset" -o Resources/AppIcon.icns
sips -z 256 256 Resources/AppIcon.png --out docs/screenshots/icon.png >/dev/null
echo "Drew the icon"
