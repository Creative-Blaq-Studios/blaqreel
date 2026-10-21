# Step 1 · The joined shot: Say it on the real 3D phone, rendered on our own clock

Date: 2026-10-21. Worktrees: BlaqReel `flutter-bridge` (`/Volumes/BlaqSSD/work/code/blaqreel-bridge`), Khumio `flutter-bridge` (`/Volumes/BlaqSSD/work/code/khumio-bridge`). Nothing committed.

**Result:** the three parts work as one. Khumio's real Say it screen runs live on the flutter_scene phone. Its transcript card lifts off the glass along a curved path and types the sentence through the app's own speech seam. The whole thing renders on the frame clock, in a launch of the Mac app, to H.264 and to see-through ProRes 4444, and two renders match byte for byte.

| Check | Result |
| --- | --- |
| Render twice, frames byte-identical | **Pass.** 0 of 150 frames differ (SHA-256 of each frame's raw RGBA). Render A also wrote a PNG of every frame and render B did not, so the timing differed and the pixels did not. `shot/frame-diff.txt` |
| Screen sits exactly on the glass at every angle | **Pass.** The bezel is even round all four corners, at the steepest angle (frame 0) and mid-move (frame 18). A new unit test holds the lock: every corner lands within 0.01 px of flutter_scene's own projection at three camera angles (`test/stage_camera_lock_test.dart`). The stage3d spike's 0.077 px pixel measurement still holds, because no point moved. |
| Ghost sits exactly in the card's slot | **Pass.** The ghost's box matches the part's slot to within 3 × 10⁻¹³ pt on every frame (it is recorded per frame in the report). Only the slot changes; the rest of the screen is untouched. |
| Typed text is the real field's text | **Pass.** The lifted card shows exactly the words the screen's own transcript shows, on 150 of 150 frames (both read from the laid-out paragraphs). The words go into Say it's own recogniser seam, so Khumio's own controller and parser handle them. |
| Path is smooth | **Pass.** It reaches each key at its time and never runs backwards. Its speed and direction are continuous through the middle key (`test/shot_path_test.dart`, 4 tests). In the frames the card bends past the middle key to x −63 and turns up-right without a corner. |
| No washed-out colours | **Pass, after a fix.** The page `#F1F1F3`, the card `#17181A` and Butter `#FFD97A` read the same in the 3D frames as in the flat capture. The first render showed a real fault: every blur and shadow in a live layer was about 17 times too wide (see Problems, 2). |
| Safe framing for 9:16 | **Pass.** At rest the phone spans 25–87% of the height, and the card ends 21% from the top and 14% from the right edge. Nothing leaves the frame. |
| Render speed | **0.22–0.33× real time** end to end (5 s of video in 15–22 s) on a machine at load average 19–25. FFmpeg is the bottleneck: ~37 ms a frame for the clock, draw and capture, and ~100 ms waiting on FFmpeg (`shot/speed.txt`). |

## What it looks like

`shot/contact-sheet.png`, left to right and top to bottom:

| Frame | Time | What it shows |
| --- | --- | --- |
| f0 | 0.00 s | Angled view, far away, Say it listening |
| f30 | 1.00 s | The camera easing into the three-quarter view |
| f45 | 1.50 s | The card coming off the glass, with the ghost under it |
| f66 | 2.20 s | Typing under way, the path bending up-left, the app's first row appearing |
| f96 | 3.20 s | Past the middle key, heading up-right; the ghost greyed in the slot |
| f140 | 4.67 s | Hold: the whole sentence, card up-right in front of the phone |

Full-size frames are in `shot/frames/`. `shot/alpha-check-f100.png` shows the see-through clip's matte at 3.33 s (the phone and card opaque, the floor shadow soft, the background clear) next to the same frame over orange.

## Files

All under `docs/step1/shot/`:

| File | What it is |
| --- | --- |
| `say-it-lift.mp4` | H.264 High, 1080×1920, 30 fps, 150 frames, 5.000 s, yuv420p, BT.709 (823 KB) |
| `say-it-lift-alpha.mov` | ProRes 4444, yuva444p12le, straight alpha, no background (101 MB) |
| `contact-sheet.png`, `frames/f*.png`, `alpha-check-f100.png` | The frames above |
| `render-a.report.json`, `render-b.report.json`, `render-alpha.report.json` | Every frame's SHA-256, per-frame checks (path position, slot, ghost box, the copy's and the screen's words), timings, and what the clock held back |
| `frame-diff.txt` | A against B |
| `ffprobe.txt`, `speed.txt` | The clip checks and the timing table |

## How to run it

```bash
cd /Volumes/BlaqSSD/work/code/khumio-bridge/khumio

# Live, looping, hot-reloadable:
flutter run -d macos -t app_reels/shot_main.dart

# Render once and quit (a build per define), or build once and launch with the environment:
flutter run -d macos --profile -t app_reels/shot_main.dart --dart-define=BLAQ_REEL_RENDER=/tmp/shot
flutter build macos --profile -t app_reels/shot_main.dart
BLAQ_REEL_ROOT=$PWD BLAQ_REEL_RENDER=/tmp/shot \
  build/macos/Build/Products/Profile/khumio.app/Contents/MacOS/khumio
```

- **Settings**, as dart-defines or environment variables (a define wins):
  - `BLAQ_REEL_ALPHA=1`: the see-through ProRes 4444 clip.
  - `BLAQ_REEL_FRAMES=1`: a PNG of every frame in `<out>/frames/`.
  - `BLAQ_REEL_HASH=0`: no SHA-256, for timing.
  - `BLAQ_REEL_PRESET`: the x264 preset.
  - `BLAQ_REEL_SHOT`: another shot JSON.
  - `BLAQ_REEL_FFMPEG`: the FFmpeg to use.
- **Profile, not release.** Release uses `Release.entitlements`, which are sandboxed: no FFmpeg, no reading the app folder.
- **Comparing two renders.** Compare `frameSha256` in their reports. The script used here is `/private/tmp/claude-501/-Volumes-BlaqSSD-work-code-Khumio/d6c154db-383c-4c11-a133-df532ecdd4ea/scratchpad/compare.py`, and the launcher with its watchdog is `shot.sh` beside it.
- **What a render writes.** `<out>/say-it-lift.mp4` (or `-alpha.mov`), `.report.json` and `.log.txt`. Every launch quits by itself.

## What was built

**BlaqReel**, new library `package:blaq_reel/shot.dart` (it imports flutter_scene, so it stays out of the main barrel):

| File | What it is |
| --- | --- |
| `lib/src/shot/shot_script.dart` | `ShotScript`, the shot as data, read from JSON: size, fps, duration, ground, camera keys (yaw, pitch, distance, fov and target, eased by name through `Ease.named` and `Track`), parts (a `Pick` by widget type name, lift time, path, ghost, shadow), and typing (a host cue, the text, from and to) |
| `lib/src/shot/shot_path.dart` | `ShotPath` and `PathKey`. Keys are joined by cubic beziers with `in` / `out` handles, or one `handle` for a smooth key (it leaves along the handle and arrives along its opposite). It is walked by arc length, with speed from a monotone cubic through each key's time and distance (Fritsch–Carlson): from rest at the first key, to rest at the last, and no jolt in between. |
| `lib/src/shot/shot_stage.dart` | `ShotStage`, the shot on `Stage3D` (below) |
| `lib/src/shot/shot_app.dart` | `blaqReelShot(host:, kit:, script:)` and `ShotConfig`, the window, live or rendering (below) |
| `lib/shot.dart` | The library entry point |
| `test/shot_path_test.dart`, `test/stage_camera_lock_test.dart` | The path and the lock |

**`ShotStage`** puts these on the 3D stage:

- **The screen.** The kit's screen, live on the glass through `ScreenMount` (the editor's mount), clipped to the phone's screen outline.
- **The part.** Found in that screen by `Pick`, measured in screen points, then copied live twice:
  - **The card** is a layer of its own, placed by `phone.rectToWorld(slot + path.xy, lift: path.z)`.
  - **The ghost** sits in the slot inside the screen layer. It is the copy at 28% opacity, a blur of 1.5 and 15% of its colour, over a patch of the colour read just left of the part.
- **The copy.** It rebuilds from the screen's own widget whenever the time moves. It reads that widget inside a `LayoutBuilder`, which runs after every build in the frame, so it can never show the previous frame's words.
- **The screen shadow.** A soft shadow is cast on the screen along the key light from the card's height.

The driver waits until every part is found and its ground read before it draws frame 0.

**`blaqReelShot`** works like this:

- It starts the app inside `FrameClock.run`, moves to the app folder, loads the bundled faces and the host's `prepare`, and builds the `Stage3DScene`.
- **Live:** a ticker loops the time.
- **Render:**
  1. A warm-up pass plays the whole shot on the clock without capturing (see Problems, 3).
  2. The shot is unmounted, the clock released and held again, and the shot mounted fresh.
  3. Each frame, the words due by t go into the host's cue and the time is set, both in the app's zone. Then come step, settle, capture (straight alpha for ProRes), SHA-256 and FFmpeg.
- The stage sits at the window's origin with a media of its own (540×960 at 2×). The 3D layer's pixel ratio is pinned at 2 and its ticks read the frame clock, with `scene.update` given the clock's own deltas.

**Changed in BlaqReel:**

- `Stage3D`: new `pixelRatio`, `clock` and `onTick`, passed to `SceneView`.
- `Stage3DScene.keyLight`: the key light's direction.
- `StageCamera.layerTransform`: now scales the homography to w = 1 at the layer's centre (Problems, 2).
- `reelAppFolder()`: public now, and it also reads the `BLAQ_REEL_ROOT` environment variable.
- `pubspec.yaml` adds `clock` and `crypto`; both were already in the graph.
- `CHANGELOG.md` has entries for all of this.

**Khumio**, kept thin:

- `khumio/app_reels/shot_main.dart`: the entry, one call.
- `khumio/app_reels/shots/say_it.json`: the shot. This is the data that later becomes the script. The camera keys, the three path keys and the bezier handles are all in it.
- `khumio/pubspec.yaml`: `blaq_reel` moved from `dev_dependencies` to `dependencies`, in this worktree only (Problems, 1).

## Problems found, and how they were handled

1. **flutter_scene's shaders were missing from Khumio's build.**
   - `Exception: The engine shader bundle is missing.` `flutter build` runs package build hooks only for regular dependencies, and Khumio has `blaq_reel` (so flutter_scene) as a dev dependency. The spikes depend on it normally, which is why they worked.
   - The fix here: `blaq_reel` is a regular dependency in the worktree's `khumio/pubspec.yaml`, marked there to go back before anything ships.
   - **This must be solved properly in step 2.** See below.
2. **Blurs and shadows in live 3D layers were about 17 times too wide.** This fault was in the stage3d work, not the shot.
   - The engine sizes a blur (and a glyph raster) from the paint matrix's scale before dividing by w. The lock's homography had w at about the camera's distance.
   - So Khumio's own subtle card and button shadows turned into large grey halos on the glass, and the ghost's 1.5 blur came out at about 25. The spike's colour check didn't see it, because flat colours were right.
   - The fix: `layerTransform` scales the matrix by 1/w at the layer's centre. That is the same homography and moves no point (unit test). The shadows now look as they do flat.
   - This likely also explains part of the spike's text raster spikes under a moving camera: glyphs were being rasterised about 17 times too large. That is not measured yet.
3. **Icons parse off the main isolate outside debug builds.**
   - flutter_svg uses `compute()` in profile and release, and the clock's settle cannot see isolate work. An icon in a row that appears mid-shot could therefore land on a different frame from one run to the next.
   - The fix: a warm-up pass plays the shot once on the clock, giving each frame 12 ms of real time, so every icon the shot needs is in flutter_svg's cache before the render. It costs 3.3 s, and the frames then matched.
4. **My launcher's watchdog stalled 15 minutes between runs.** Killing a subshell doesn't kill its `sleep`. Fixed in `shot.sh`. The spike's `tool/render.sh` has the same pattern.
5. **The app's live parse of this sentence is poor.** This is the app's behaviour, not the shot's, and it is left as it is.
   - On the owner's sentence, written style with "R" and commas, Khumio's real controller and parser (demo data) make three rows:
     - Groceries −R842, No category
     - "Kloof Street Caf" +R186, counted as **income**, with the "é" dropped
     - "Expense" −R28,500, the salary counted as an expense
   - The existing reels feed the same seam a speech-style sentence ("842 at Fynbos Market for groceries 186 at …") instead. The staged `say-it` screen shows the three right rows, but it has no seam to type through.
   - Worth a look in Khumio: the dropped "é", and "came in, R28,500" after a comma. Before a real promo, choose: keep this sentence and fix the parser, feed the speech form, or use the staged rows.
6. **Kit id.** The shot uses `say-it-live`, the same `SayItScreen` with the app's own controller listening to the reel's speech seam. `say-it` has the sentence already heard and nothing to type into.

## What's left for step 2

- **Editor build target.** Give the editor its own build that can depend on `blaq_reel` normally, without the shipping app doing so. Options: an editor flavour, or a small wrapper app package (that needs the host and kit importable from it, and today they import `../app_shots` and `../test/support`). Or have flutter_scene's shaders listed as a generated asset of the editor build only.
- **Encoding speed.** FFmpeg is the bottleneck at 1080×1920: about 8.3 MB a frame through a pipe, plus swscale's RGB-to-YUV. Things to try:
  - convert to YUV 4:2:0 on the GPU (1.5 bytes a pixel);
  - `h264_videotoolbox` for drafts;
  - raw frames to disk with the encode alongside.
  The clock and capture side is already about 0.9× real time on its own.
- **Hashing.** Pure-Dart SHA-256 costs ~44 ms a frame. Keep it as an option for checks, or hash on a second isolate.
- **The script.** `say_it.json` becomes the editor's timeline. Camera keys, path keys with handles, lift time, ghost and typing are already data. Next:
  - more than one part;
  - holds and the part's return;
  - per-key eases on the path;
  - a JSON schema.
- **Stage in its own engine.** Holding the clock still freezes the whole app. A render should run in a second engine (or this separate launch, as here) while the editor's UI stays live.
- **Shadow on the screen.** It is drawn by hand along the key light. Decide whether the editor offers it, or uses "Make 3D" (baked) when a real shadow is wanted. A baked card still needs the UI-true material from the stage3d report.
- **Live mode.** Live mode (`flutter run`, no render define) launches without errors, but I did not see it on screen (no screen capture here). Check it by eye, with hot reload.
