#!/usr/bin/env bash
# release.sh <version> <release notes> [--dry-run]: tests, builds, signs and publishes a version.
# It asks before anything goes online. --dry-run stops there and puts Info.plist back.
set -euo pipefail

fail() { echo "$1" >&2; exit 1; }
usage="Usage: scripts/release.sh <version> <release notes> [--dry-run]"
[[ $# -eq 2 || ( $# -eq 3 && "$3" == "--dry-run" ) ]] || fail "$usage"
version=$1
dry=${3:-}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "$usage"
[[ -f "$2" ]] || fail "No file $2"
notes="$(cd "$(dirname "$2")" && pwd)/$(basename "$2")"

cd "$(dirname "$0")/.."
plist=Sources/NesosApp/Info.plist
repo=0xS4cha/nesos
tag="v$version"
dmg="build/Nesos-$version.dmg"

# The island shows the points under this title.
grep -q '^## New' "$notes" || fail "The notes need a '## New' section"
# Notes copied from the last release often keep its file name.
other=$(grep -oE 'Nesos-[0-9]+\.[0-9]+\.[0-9]+\.dmg' "$notes" | grep -vxF "Nesos-$version.dmg" || true)
[[ -z "$other" ]] || fail "The notes name another version: $other"

[[ "$(git branch --show-current)" == main ]] || fail "Switch to main first"
[[ -z "$(git status --porcelain)" ]] || fail "Commit or stash your changes first"
gh auth status >/dev/null 2>&1 || fail "Sign in with gh auth login first"
git fetch --quiet --tags origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "main and origin/main differ: pull or push first"
! git rev-parse --quiet --verify "refs/tags/$tag" >/dev/null || fail "$tag already exists"

current=$(plutil -extract CFBundleShortVersionString raw "$plist")
build=$(plutil -extract CFBundleVersion raw "$plist")
newest=$(printf '%s\n' "$current" "$version" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)
[[ "$version" != "$current" && "$newest" == "$version" ]] || fail "$version does not come after $current"

work=$(mktemp -d)
committed=
cleanup() {
    rm -rf "$work"
    [[ -n "$committed" ]] || git checkout --quiet -- "$plist"
}
trap cleanup EXIT

next=$((build + 1))
sed -i '' \
    -e "s|\(<key>CFBundleShortVersionString</key><string>\)[^<]*|\1$version|" \
    -e "s|\(<key>CFBundleVersion</key><string>\)[^<]*|\1$next|" "$plist"
[[ "$(plutil -extract CFBundleShortVersionString raw "$plist")" == "$version" ]] || fail "Could not set the version"
[[ "$(plutil -extract CFBundleVersion raw "$plist")" == "$next" ]] || fail "Could not set the build number"

swift test
scripts/make-dmg.sh
codesign --verify --deep --strict build/Nesos.app
for file in build/Nesos.app "$dmg"; do
    xcrun stapler validate -q "$file" || fail "$file is not notarized: see docs/releasing.md"
done
spctl --assess --type execute build/Nesos.app || fail "macOS would block build/Nesos.app"
# The feed offers the update to every Mac: each file must run on both chips.
for file in MacOS/Nesos Helpers/nesos Frameworks/libNesosMediaRemoteBridge.dylib Frameworks/Sparkle.framework/Versions/B/Sparkle; do
    built=" $(lipo -archs "build/Nesos.app/Contents/$file") "
    [[ "$built" == *" arm64 "* && "$built" == *" x86_64 "* ]] || fail "$file is not built for both Apple silicon and Intel"
done
scripts/make-appcast.sh "$notes"

sum=$(shasum -a 256 "$dmg" | cut -d' ' -f1)
{ cat "$notes"; printf '\nSHA-256 of `%s`: `%s`\n' "$(basename "$dmg")" "$sum"; } > "$work/notes.md"

echo
echo "Nesos $version (build $next), after $current. Since then:"
git log --oneline "v$current..HEAD"
if [[ -n "$dry" ]]; then
    echo "Dry run: nothing was published."
    exit 0
fi
read -r -p "Push to main and publish $tag? [y/N] " answer
[[ "$answer" == [yY] ]] || fail "Nothing was published."

git commit --quiet -m "chore: version $version" -- "$plist"
committed=1
git push origin main || fail "The version commit is on this Mac only. Undo it with git reset --hard HEAD~1, then start again."
gh release create "$tag" "$dmg" build/appcast.xml --repo "$repo" --target "$(git rev-parse HEAD)" \
    --title "Nesos $version" --notes-file "$work/notes.md" \
    || fail "The version commit is on GitHub, but the release is not complete. Look at https://github.com/$repo/releases, then publish $dmg and build/appcast.xml by hand: see docs/releasing.md."
git fetch --quiet --tags origin

# Its download button and its list of versions. It also looks by itself every morning.
gh workflow run widgets.yml --repo 0xS4cha/nesos-web || echo "The site will show $version tomorrow morning."
gh workflow run update.yml --repo 0xS4cha/homebrew-nesos || echo "Homebrew will have $version tomorrow morning."

# What installed copies will read. GitHub can take a moment to serve it.
for _ in 1 2 3 4 5 6; do
    if curl -fsSL "https://github.com/$repo/releases/latest/download/appcast.xml" -o "$work/live.xml" \
        && cmp -s "$work/live.xml" build/appcast.xml; then
        echo "Published, and the update feed is online: https://github.com/$repo/releases/tag/$tag"
        exit 0
    fi
    sleep 5
done
fail "Published, but the update feed online is not the one just built. Check https://github.com/$repo/releases/latest"
