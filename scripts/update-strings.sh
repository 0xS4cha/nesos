#!/bin/zsh
set -euo pipefail
cd "${0:A:h}/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swift build --scratch-path "$work/build" \
    -Xswiftc -emit-localized-strings -Xswiftc -emit-localized-strings-path -Xswiftc "$work/strings" >/dev/null
catalog=Sources/NesosApp/Resources/Localizable.xcstrings
[[ -f $catalog ]] || echo '{"sourceLanguage":"en","strings":{},"version":"1.0"}' > $catalog
xcrun xcstringstool sync $catalog --stringsdata "$work"/strings/*.stringsdata
echo "Updated $catalog"
