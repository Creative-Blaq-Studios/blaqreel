#!/bin/bash
# Launches the built spike once, fresh, to render on its own clock, and waits
# for it to quit (killing it after 10 minutes).
#   tool/render.sh <out dir> [<raw frames dir>] [KEY=VALUE ...]
# e.g. tool/render.sh ../../docs/step1/clock/run-a /tmp/raw-a CLOCK_CUBE=1
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
out="$1"; shift
raw=""
if [[ $# -gt 0 && "$1" != *=* ]]; then raw="$1"; shift; fi
mode="${BUILD:-Release}"
app="$here/build/macos/Build/Products/$mode/clock_spike.app/Contents/MacOS/clock_spike"
[[ -x "$app" ]] || { echo "build first: flutter build macos (--release or --profile)"; exit 1; }
mkdir -p "$out"
env CLOCK_OUT="$out" ${raw:+CLOCK_RAW="$raw"} "$@" "$app" > "$out/stdout.txt" 2>&1 &
pid=$!
( sleep "${TIMEOUT:-600}"; kill -9 $pid 2>/dev/null ) & watchdog=$!
set +e; wait $pid; code=$?; set -e
kill $watchdog 2>/dev/null || true; wait $watchdog 2>/dev/null || true
echo "exit $code"; tail -3 "$out/stdout.txt"
exit $code
