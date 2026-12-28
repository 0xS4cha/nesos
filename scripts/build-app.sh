
#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
# macOS refuses to update or trust an app whose files changed while it runs.
running=$(ps -axo command=)
if [[ "$running" == *"$PWD/build/Nesos.app/Contents/MacOS/Nesos"* ]]; then
    echo "build/Nesos.app is open. Quit it first." >&2
    exit 1
fi
# One app for Apple silicon and Intel.
archs=(--arch arm64 --arch x86_64)
swift build -c release "${archs[@]}"
bin="$(swift build -c release "${archs[@]}" --show-bin-path)"

app="build/Nesos.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Frameworks" "$app/Contents/Resources" "$app/Contents/Helpers"
cp "$bin/Nesos" "$app/Contents/MacOS/Nesos"
cp "$bin/nesos-cli" "$app/Contents/Helpers/nesos"
cp "$bin/libNesosMediaRemoteBridge.dylib" "$app/Contents/Frameworks/"
ditto "$bin/Sparkle.framework" "$app/Contents/Frameworks/Sparkle.framework"
# Only sandboxed apps need Sparkle's XPC services.
rm -rf "$app/Contents/Frameworks/Sparkle.framework/XPCServices" "$app/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices"

cp Sources/NesosApp/Info.plist "$app/Contents/Info.plist"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
for catalog in Localizable InfoPlist; do
    xcrun xcstringstool compile "Sources/NesosApp/Resources/$catalog.xcstrings" --output-directory "$app/Contents/Resources"
done

identity=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}')
identity=${NESOS_SIGN_IDENTITY:-${identity:--}}
echo "Signing with: $identity"
sparkle="$app/Contents/Frameworks/Sparkle.framework"
codesign --force --sign "$identity" "$sparkle/Versions/B/Autoupdate"
codesign --force --sign "$identity" "$sparkle/Versions/B/Updater.app"
codesign --force --sign "$identity" "$sparkle"
codesign --force --sign "$identity" "$app/Contents/Frameworks/libNesosMediaRemoteBridge.dylib"
codesign --force --sign "$identity" --identifier app.nesos.cli "$app/Contents/Helpers/nesos"
codesign --force --sign "$identity" "$app"
echo "Built $app"
if [[ "${1:-}" == "--open" ]]; then
    open "$app"
fi
