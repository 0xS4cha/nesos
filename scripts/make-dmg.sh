#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
# The release certificate when this Mac has it, see scripts/make-certificate.sh. Ad hoc otherwise.
release=$(security find-certificate -c "Nesos Release" -Z 2>/dev/null | awk '/SHA-1 hash/ {print $3; exit}')
NESOS_SIGN_IDENTITY="${NESOS_SIGN_IDENTITY:-${release:--}}" scripts/build-app.sh

version=$(plutil -extract CFBundleShortVersionString raw Sources/NesosApp/Info.plist)
dmg="build/Nesos-$version.dmg"
tools=.build/dmg-tools
if ! cmp -s scripts/dmg-requirements.txt "$tools/requirements.txt"; then
    rm -rf "$tools"
    python3 -m venv "$tools"
    "$tools/bin/pip" install --quiet --disable-pip-version-check --no-deps --only-binary :all: --require-hashes -r scripts/dmg-requirements.txt
    cp scripts/dmg-requirements.txt "$tools/requirements.txt"
fi
rm -f "$dmg"
"$tools/bin/dmgbuild" -s scripts/dmg-settings.py -D app=build/Nesos.app "Nesos $version" "$dmg" >/dev/null
echo "Built $dmg"
