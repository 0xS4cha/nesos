#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
frames=.build/motion
mkdir -p "$frames"
NESOS_MOTION="$PWD/$frames" swift test --filter MotionTests

for clip in hero activities lock; do
    python3 scripts/encode-motion.py "$frames/$clip" "docs/screenshots/$clip.webp"
done
