#!/usr/bin/env bash
# render-trailer.sh <folder>: films the companion, in English and French, tall for phones and wide for the rest.
set -euo pipefail

folder=${1:?Usage: scripts/render-trailer.sh <folder>}
mkdir -p "$folder"
folder=$(cd "$folder" && pwd)
cd "$(dirname "$0")/.."
# Its own build folder, optimised: drawing is slow without it.
build=(-c release -Xswiftc -enable-testing --scratch-path .build/trailer)
swift build --build-tests "${build[@]}"
for language in en fr; do
    for shape in tall wide; do
        NESOS_TRAILER="$folder/nesos-$language-$shape.mp4" NESOS_TRAILER_LANGUAGE=$language NESOS_TRAILER_SHAPE=$shape \
            swift test --skip-build "${build[@]}" --filter TrailerTests
    done
done
# What the encoder leaves behind.
rm -f "$folder"/nesos-*.mp4.sb-*
