#!/usr/bin/env bash
# notarize.sh <app or disk image>: has Apple check it, then staples the ticket to it,
# so that it opens without a warning, even offline. notarize.sh --check only tries the password.
set -euo pipefail

profile=${NESOS_NOTARY_PROFILE:-nesos}
if [[ "$1" == --check ]]; then
    xcrun notarytool history --keychain-profile "$profile" >/dev/null || {
        echo "Cannot sign in to Apple's notary service. See \"The certificate\" in docs/releasing.md." >&2
        exit 1
    }
    exit 0
fi

target=$1
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
upload=$target
if [[ -d "$target" ]]; then
    upload="$work/$(basename "$target").zip"
    ditto -c -k --keepParent "$target" "$upload"
fi

echo "Notarizing $target. It often takes a few minutes."
# The status decides, not the exit code: a refused app is a successful request.
xcrun notarytool submit "$upload" --keychain-profile "$profile" --wait --output-format json > "$work/result.json" || true
status=$(plutil -extract status raw "$work/result.json" 2>/dev/null || true)
if [[ "$status" != Accepted ]]; then
    echo "Apple did not accept $target: ${status:-no answer}" >&2
    cat "$work/result.json" >&2
    if id=$(plutil -extract id raw "$work/result.json" 2>/dev/null); then
        xcrun notarytool log "$id" --keychain-profile "$profile" >&2 || true
    fi
    exit 1
fi
xcrun stapler staple -q "$target"
xcrun stapler validate -q "$target"
echo "Notarized $target"
