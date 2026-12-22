#!/usr/bin/env bash
# make-appcast.sh <release notes>: signs the disk image and writes the feed that
# installed copies read. The key is in the keychain of whoever publishes.
set -euo pipefail

notes=$(cat "$1")
cd "$(dirname "$0")/.."
sparkle=.build/artifacts/sparkle/Sparkle/bin
plist=build/Nesos.app/Contents/Info.plist
version=$(plutil -extract CFBundleShortVersionString raw "$plist")
dmg="build/Nesos-$version.dmg"
base=${NESOS_DOWNLOADS:-https://github.com/0xS4cha/nesos/releases/download/v$version}
page=https://github.com/0xS4cha/nesos/releases/tag/v$version

[[ "$notes" != *"]]>"* ]] || { echo "The notes cannot contain ]]>" >&2; exit 1; }
[[ "$("$sparkle/generate_keys" --account nesos -p)" == "$(plutil -extract SUPublicEDKey raw "$plist")" ]] \
    || { echo "The key in the keychain is not the one in Info.plist" >&2; exit 1; }
if codesign -d -r- build/Nesos.app 2>&1 | grep -q cdhash; then
    echo "Signed ad hoc: users would lose their permissions. Run scripts/make-certificate.sh, then scripts/make-dmg.sh." >&2
    exit 1
fi
signature=$("$sparkle/sign_update" --account nesos "$dmg")

cat > build/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Nesos</title>
    <sparkle:bundleIdentifier>$(plutil -extract CFBundleIdentifier raw "$plist")</sparkle:bundleIdentifier>
    <item>
      <title>$version</title>
      <link>$page</link>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$(plutil -extract CFBundleVersion raw "$plist")</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>$(plutil -extract LSMinimumSystemVersion raw "$plist")</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <description sparkle:format="plain-text"><![CDATA[$notes]]></description>
      <enclosure url="$base/$(basename "$dmg")" type="application/octet-stream" $signature />
    </item>
  </channel>
</rss>
XML
"$sparkle/sign_update" --account nesos build/appcast.xml
echo "Built build/appcast.xml"
