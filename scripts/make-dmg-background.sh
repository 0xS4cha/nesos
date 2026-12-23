#!/usr/bin/env bash
# Draws what is behind the icons in the disk image, for normal and Retina screens.
set -euo pipefail

cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swift scripts/make-dmg-background.swift "$work"
tiffutil -cathidpicheck "$work/1x.png" "$work/2x.png" -out Resources/DmgBackground.tiff
echo "Drew Resources/DmgBackground.tiff"
