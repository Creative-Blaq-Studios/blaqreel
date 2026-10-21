#!/bin/bash
# Runs every proof for the frame clock spike: fresh launches of the built app,
# then byte-for-byte comparisons of their frames.
#   flutter build macos --release && tool/proofs.sh
# Evidence goes to docs/step1/clock/; raw frames (330 MB a run) to build/raw/.
set -uo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
docs="$(cd "$here/../.." && pwd)/docs/step1/clock"
raw="$here/build/raw"
runs="$docs/runs"; cmp="$docs/compare"
mkdir -p "$runs" "$cmp" "$raw"
render() { local name="$1"; shift; echo "== $name $*"; TIMEOUT=300 "$here/tool/render.sh" "$runs/$name" "$raw/$name" "$@" | head -1; }
quick()  { local name="$1"; shift; echo "== $name $*"; TIMEOUT=300 "$here/tool/render.sh" "$runs/$name" "$@" | head -1; }
compare() { dart "$here/tool/compare.dart" "$raw/$1" "$raw/$2" | sed "s#$raw/##" > "$cmp/$1-vs-$2.txt"; sed -n 3p "$cmp/$1-vs-$2.txt" | sed "s#^#$1 vs $2: #"; }

# Proofs 2 and 8: three fresh launches, the same render.
render run-a CLOCK_CUBE=1
render run-b CLOCK_CUBE=1
render run-c CLOCK_CUBE=1
# The same frames when each is shown on the display (vsync), and in a small window.
render run-vsync CLOCK_CUBE=1 CLOCK_DRIVE=vsync
render run-small-window CLOCK_CUBE=1 CLOCK_WINDOW=420x300 CLOCK_PREVIEW_SCALE=0.5

# Controls: what each part of the clock is for.
render control-real-clock-1 CLOCK_CUBE=1 CLOCK_REAL_CLOCK=1
render control-real-clock-2 CLOCK_CUBE=1 CLOCK_REAL_CLOCK=1
render control-real-timers-1 CLOCK_CUBE=1 CLOCK_REAL_TIMERS=1
render control-real-timers-2 CLOCK_CUBE=1 CLOCK_REAL_TIMERS=1
render control-os-text-input-1 CLOCK_CUBE=1 CLOCK_ISOLATE=0
render control-os-text-input-2 CLOCK_CUBE=1 CLOCK_ISOLATE=0
render control-transformed-stage CLOCK_CUBE=1 CLOCK_STAGE=transformed CLOCK_PREVIEW_SCALE=0.37

compare run-a run-b
compare run-a run-c
compare run-a run-vsync
compare run-a run-small-window
compare control-real-clock-1 control-real-clock-2
compare control-real-timers-1 control-real-timers-2
compare control-os-text-input-1 control-os-text-input-2
compare run-a control-os-text-input-1
compare run-a control-transformed-stage

# See-through clips: ProRes 4444 and VP9 with alpha.
quick alpha CLOCK_CUBE=1 CLOCK_ALPHA=1

# Speed: see tool/speed.sh (three runs of each setting, interleaved).

# The clips, as FFmpeg reads them back, and the alpha mattes of frame 45.
ff=/opt/homebrew/bin/ffmpeg; fp=/opt/homebrew/bin/ffprobe
for f in "$runs/run-a/clip.mp4" "$runs/alpha/clip-alpha-prores4444.mov" "$runs/alpha/clip-alpha-vp9.webm"; do
  echo "## $(basename "$f") $(du -h "$f" | cut -f1)"
  "$fp" -v error -select_streams v:0 -count_frames -show_entries \
    stream=codec_name,profile,width,height,pix_fmt,r_frame_rate,nb_read_frames,color_space,color_primaries,color_transfer,color_range:stream_tags=alpha_mode:format=duration \
    -of default=nw=1 "$f"
done > "$docs/ffprobe.txt" 2>&1
"$ff" -loglevel error -y -i "$runs/alpha/clip-alpha-prores4444.mov" -vf "select=eq(n\,45),alphaextract" -frames:v 1 "$runs/alpha/prores-alpha-matte-f045.png"
"$ff" -loglevel error -y -c:v libvpx-vp9 -i "$runs/alpha/clip-alpha-vp9.webm" -vf "select=eq(n\,45),alphaextract" -frames:v 1 "$runs/alpha/vp9-alpha-matte-f045.png"
echo "ffprobe → $docs/ffprobe.txt"
