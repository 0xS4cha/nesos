#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
# The Developer ID certificate when this Mac has it: the app and the disk image are then notarized.
# Otherwise the one of scripts/make-certificate.sh, or ad hoc.
developer=$(security find-identity -v -p codesigning | awk '/Developer ID Application/ {print $2; exit}')
release=$(security find-certificate -c "Nesos Release" -Z 2>/dev/null | awk '/SHA-1 hash/ {print $3; exit}' || true)
identity=${NESOS_SIGN_IDENTITY:-${developer:-${release:--}}}
notarize=
if [[ -n "$developer" && "$identity" == "$developer" ]]; then
    notarize=1
    scripts/notarize.sh --check
fi
NESOS_SIGN_IDENTITY="$identity" scripts/build-app.sh
[[ -z "$notarize" ]] || scripts/notarize.sh build/Nesos.app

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
if [[ -n "$notarize" ]]; then
    codesign --sign "$identity" --timestamp "$dmg"
    scripts/notarize.sh "$dmg"
fi
echo "Built $dmg"
