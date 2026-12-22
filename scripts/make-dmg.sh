#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
# The release certificate when this Mac has it, see scripts/make-certificate.sh. Ad hoc otherwise.
release=$(security find-certificate -c "Nesos Release" -Z 2>/dev/null | awk '/SHA-1 hash/ {print $3; exit}')
NESOS_SIGN_IDENTITY="${NESOS_SIGN_IDENTITY:-${release:--}}" scripts/build-app.sh

version=$(plutil -extract CFBundleShortVersionString raw Sources/NesosApp/Info.plist)
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp -R build/Nesos.app "$stage/"
ln -s /Applications "$stage/Applications"

dmg="build/Nesos-$version.dmg"
rm -f "$dmg"
hdiutil create -volname "Nesos $version" -srcfolder "$stage" -ov -format UDZO "$dmg" >/dev/null
echo "Built $dmg"
