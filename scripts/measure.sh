#!/usr/bin/env bash
# Measures what Nesos costs in a few everyday situations, with a copy of build/Nesos.app
# that has its own settings and sockets. `everything` is every feature with music playing.
# Each one takes about eight seconds. Keep the mouse still: Nesos follows it.
#   scripts/measure.sh [app] [situation…]
#   NESOS_MEASURE_LIMIT=5 fails when a situation takes more than 5 % of a core.
set -euo pipefail

cd "$(dirname "$0")/.."
source=build/Nesos.app
if [[ "${1:-}" == *.app ]]; then source=$1; shift; fi
situations=("$@")
[[ $# -gt 0 ]] || situations=(rest everything claude music companion open)

id=app.nesos.measure
work=$(mktemp -d "${TMPDIR:-/tmp}/nesos.XXXXXX")
app="$work/Nesos.app"
nesos="$app/Contents/Helpers/nesos"
export NESOS_SOCKET="$work/s" NESOS_CLAUDE_SOCKET="$work/c" NESOS_CODEX_SOCKET="$work/x" NESOS_WIDGETS="$work/widgets"
pid=
helper=
stop() {
    for process in $helper $pid; do kill "$process" 2>/dev/null && wait "$process" 2>/dev/null; done
    pid= helper=
}
trap 'stop || true; defaults delete $id 2>/dev/null || true; rm -rf "$work"' EXIT

ditto "$source" "$app"
mkdir "$NESOS_WIDGETS"
# Plays a track that does not exist, instead of whatever the Mac plays.
cat > "$work/media.c" <<'C'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
void nesos_main(void) {
    const char *mode = getenv("NESOS_MODE");
    if (mode && strcmp(mode, "stream")) return;
    puts("{\"pid\":1,\"playing\":true,\"title\":\"Track\",\"artist\":\"Artist\",\"duration\":600,\"elapsed\":1,\"rate\":1}");
    fflush(stdout);
    while (getppid() > 1) sleep(1);
}
C
library="$app/Contents/Frameworks/libNesosMediaRemoteBridge.dylib"
clang -dynamiclib -arch arm64 -arch arm64e -o "$library" "$work/media.c" 2>/dev/null || clang -dynamiclib -o "$library" "$work/media.c"
plutil -replace CFBundleIdentifier -string $id "$app/Contents/Info.plist"
codesign --force --sign - "$library" 2>/dev/null
codesign --force --sign - "$app" 2>/dev/null

seconds() { ps -o time= -p "$pid" | awk -F: '{ total = 0; for (i = 1; i <= NF; i++) total = total * 60 + $i; print total }'; }
hook() { echo "{\"hook_event_name\":\"$1\",\"session_id\":\"m\",\"cwd\":\"/tmp/measure\",\"prompt\":\"Measure\"}" | "$nesos" claude-hook >/dev/null 2>&1 || true; }

all=(appVolume battery bluetooth calls claude clipboard codex companion drives github localAPI network nowplaying privacy screenrecording screenshots shelf stats timer toolbox transfers widgets)
failed=0
printf '%-12s %8s %10s %9s\n' situation cpu wakeups memory
for situation in "${situations[@]}"; do
    defaults delete $id 2>/dev/null || true
    defaults write $id app.onboardingRevision -int 999
    defaults write $id feature.companion.hasSaidHello -bool true
    case $situation in
        rest) on=() ;;
        everything|open) on=("${all[@]}") ;;
        companion) on=(companion localAPI) ;;
        music) on=(nowplaying) ;;
        *) on=("$situation") ;;
    esac
    off=()
    for feature in "${all[@]}" volume brightness mediakeys updates focus messages calendar lockScreen; do
        [[ " ${on[*]-} " == *" $feature "* ]] || off+=("$feature")
    done
    defaults write $id host.enabledFeatures -array ${on[@]+"${on[@]}"}
    defaults write $id host.disabledFeatures -array "${off[@]}"
    environment=()
    [[ $situation == open ]] && environment+=(NESOS_EXPANDED=1)
    env ${environment[@]+"${environment[@]}"} "$app/Contents/MacOS/Nesos" >/dev/null 2>&1 &
    pid=$!
    sleep 2.5
    case $situation in
        claude) hook SessionStart; hook UserPromptSubmit ;;
        companion) "$nesos" ask Measure >/dev/null 2>&1 & helper=$! ;;
    esac
    sleep 1.5
    before=$(seconds)
    wakeups=$(top -l 2 -s 4 -pid $pid -stats pid,idlew | awk -v p=$pid '$1 == p { v[n++] = $2 + 0 } END { printf "%.0f", (v[1] - v[0]) / 4 }')
    after=$(seconds)
    memory=$(footprint $pid 2>/dev/null | sed -n 's/.*Footprint: \([0-9.]* [KMG]B\).*/\1/p' | head -1)
    cpu=$(awk -v a="$before" -v b="$after" 'BEGIN { printf "%.1f", (b - a) / 4.6 * 100 }')
    printf '%-12s %6s %% %8s/s %9s\n' "$situation" "$cpu" "$wakeups" "$memory"
    if awk -v c="$cpu" -v l="${NESOS_MEASURE_LIMIT:-1000}" 'BEGIN { exit !(c > l) }'; then failed=1; fi
    stop || true
done
exit $failed
