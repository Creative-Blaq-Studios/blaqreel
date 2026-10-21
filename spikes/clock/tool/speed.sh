#!/bin/bash
# Times the render three times over for each setting, interleaved (the
# machine's load changes as it goes), with no hashing, raw dumps or PNGs.
#   tool/speed.sh > ../../docs/step1/clock/speed.txt
set -uo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
out="$here/build/speed"
mkdir -p "$out"
configs=(
  "clock-only-direct|CLOCK_ENCODE=0"
  "clock-only-vsync|CLOCK_ENCODE=0 CLOCK_DRIVE=vsync"
  "stdin-medium|"
  "fifo-medium|CLOCK_TRANSPORT=fifo"
  "fifo-medium-4-threads|CLOCK_TRANSPORT=fifo CLOCK_THREADS=4"
  "stdin-veryfast|CLOCK_PRESET=veryfast"
  "fifo-veryfast|CLOCK_TRANSPORT=fifo CLOCK_PRESET=veryfast"
)
for round in 1 2 3; do
  for c in "${configs[@]}"; do
    name="${c%%|*}"; args="${c#*|}"
    # shellcheck disable=SC2086
    TIMEOUT=300 "$here/tool/render.sh" "$out/$name-$round" CLOCK_CUBE=1 CLOCK_HASH=0 CLOCK_SAMPLES=0 $args > /dev/null 2>&1
  done
done
echo "load: $(uptime | sed 's/.*load averages*: //')"
echo "setting                 wall s (3 runs)          × real time   ms/frame: draw  capture  to ffmpeg"
for c in "${configs[@]}"; do
  name="${c%%|*}"
  python3 - "$out" "$name" <<'PY'
import json, sys, statistics as st
out, name = sys.argv[1], sys.argv[2]
rs = [json.load(open(f'{out}/{name}-{i}/report.json')) for i in (1, 2, 3)]
walls = [r['wallSeconds'] for r in rs]
med = sorted(rs, key=lambda r: r['wallSeconds'])[1]
m = med['msPerFrame']
print(f"{name:22s}  {' '.join(f'{w:5.2f}' for w in walls)}   median {st.median(walls):5.2f}  {med['speedVsRealTime']:5.2f}×      "
      f"{m['draw']:5.1f}  {m['captureReadback']:7.1f}  {m['pipeToFfmpeg']:8.1f}")
PY
done
