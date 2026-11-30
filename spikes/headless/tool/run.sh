#!/bin/bash
# Builds the spike as a plain asset bundle (no Xcode, no desktop build) and
# draws it in Flutter's headless runner with Flutter GPU on.
#   tool/run.sh            on a Mac: the real GPU (Metal); elsewhere: the
#                          runner's own software GPU
#   BACKEND=vulkan tool/run.sh   name the runner's backend yourself
set -euo pipefail
cd "$(dirname "$0")/.."

root="$(flutter --version --machine | sed -n 's/.*"flutterRoot": *"\([^"]*\)".*/\1/p')"
case "$(uname -s)-$(uname -m)" in
  Darwin-*)        host=darwin-x64;  target=darwin;      backend="${BACKEND:-metal}" ;;
  Linux-aarch64)   host=linux-arm64; target=linux-arm64; backend="${BACKEND:-}" ;;
  Linux-*)         host=linux-x64;   target=linux-x64;   backend="${BACKEND:-}" ;;
  *) echo "not tried on $(uname -s)"; exit 1 ;;
esac
runner="$root/bin/cache/artifacts/engine/$host/flutter_tester"
# Flutter fetches the runner the first time something needs it.
[[ -x "$runner" ]] || flutter precache --universal >/dev/null
[[ -x "$runner" ]] || { echo "no headless runner at $runner"; exit 1; }

flutter pub get >/dev/null
start=$(date +%s)
flutter build bundle --debug --target-platform "$target" -t lib/main.dart >/dev/null
echo "bundle built in $(( $(date +%s) - start )) s"

# A bundle build packs a package's platform-filtered assets as Android's,
# whatever --target-platform says, so flutter_scene's Metal shaders are left
# out. On a Mac, put them beside the others.
if [[ "$backend" == metal ]]; then
  scene="$(grep -A1 '"name": "flutter_scene"' .dart_tool/package_config.json \
    | sed -n 's/.*"rootUri": *"file:\/\/\([^"]*\)".*/\1/p')"
  packs="$scene/flutter_scene_generated/metal_desktop"
  [[ -d "$packs" ]] || { echo "no Metal shaders in $packs (build once for macOS, or BACKEND=vulkan)"; exit 1; }
  cp -R "$packs" build/flutter_assets/packages/flutter_scene/flutter_scene_generated/
fi

start=$(date +%s)
"$runner" --enable-impeller ${backend:+--impeller-backend=$backend} --enable-flutter-gpu \
  --non-interactive --run-forever --disable-vm-service \
  --flutter-assets-dir=build/flutter_assets \
  --packages=.dart_tool/package_config.json \
  build/flutter_assets/kernel_blob.bin 2>&1 | grep -E '^headless:|Exception|ERROR' | cut -c1-300 || true
echo "drawn in $(( $(date +%s) - start )) s; frames in out/"
