#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
NESOS_SIGN_IDENTITY="${NESOS_SIGN_IDENTITY:--}" scripts/build-app.sh

version=$(plutil -extract CFBundleShortVersionString raw Sources/NesosApp/Info.plist)
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R build/Nesos.app "$stage/"
ln -s /Applications "$stage/Applications"

dmg="build/Nesos-$version.dmg"
rm -f "$dmg"
hdiutil create -volname "Nesos $version" -srcfolder "$stage" -ov -format UDZO "$dmg" >/dev/null
echo "Built $dmg"
