# Step 1 · Our own clock: stepping a real macOS app frame by frame

**Result: every proof passes.** A running macOS Flutter app (not `flutter test`) can be held, stepped one frame at a time at an exact time we choose, captured and encoded, and the frames come out the same, byte for byte, launch after launch.

| Proof | Target | Measured | Verdict |
| --- | --- | --- | --- |
| 2 · Our own clock | Positions match the expected values at sampled frames, within 0.5 px | At 8 sampled frames, the widget tree matches the expected values **exactly** (0.000 px off). Positions measured from the pixels are within **0.062 px**. The `AnimationController`, the implicit animation, the typed text, the list offset and a repeating spin all match | Pass |
| 2 · Speed | Report it | Clock and capture alone: **5.4× real time** (3 s of video in 0.56 s). With the H.264 encode: **0.7× real time** (4.3 s). The pipe to FFmpeg is most of that | Pass. Encoding is the slow part |
| 8 · Same frame, same pixels | Count the frames that differ | Three fresh launches: **0 of 90 frames differ** (run A against B, and A against C). Also 0 of 90 with every frame shown on screen (vsync), and 0 of 90 in a window a quarter the size. The frames include a blur, a backdrop blur, a soft shadow, a picture and a lit flutter_scene cube | Pass |
| 8 · 3D cube | Byte-identical? | **Yes.** The flutter_scene cube is in every compared frame, after turning off its GPU frame pacing | Pass |
| MP4 | H.264, checked with ffprobe | 1280×720, 30 fps, 90 frames, 3.000 s, yuv420p, tagged BT.709 (`ffprobe.txt`). See-through clips also made: ProRes 4444 (yuva444p12le) and VP9 with `alpha_mode=1` | Pass |

Machine: Apple M4 (10 cores), macOS 26, Flutter 3.47.2 stable (Impeller on Metal), flutter_scene 0.24.3, FFmpeg 8.1.2, **release** build. The machine was heavily loaded throughout by other work (load average 27 to 42 on 10 cores; other agents' Chromium, node and Dart processes). The determinism results hold under that load. The speed numbers are pessimistic.

## What was built

Reusable code, in `blaq_reel/`, as its own library, `package:blaq_reel/clock.dart`. It does not import `flutter_test`, so an app can use it. The main barrel `blaq_reel.dart` exports it too.

| File | What it is |
| --- | --- |
| `blaq_reel/lib/clock.dart` | The library entry point |
| `blaq_reel/lib/src/clock/frame_clock.dart` | `FrameClock`, a `WidgetsFlutterBinding` subclass. `hold()` / `step(t)` / `settle()` / `release()`, `FrameClock.run(...)` for the timer zone, `offClock` and `inApp` for the driver, and the measures that keep the window out of a render (below) |
| `blaq_reel/lib/src/clock/clock_timers.dart` | `ClockTimers`: every `Timer` the app makes while held waits for clock time and fires in deadline order (a small fake-async). Waiting timers become real timers on release |
| `blaq_reel/lib/src/clock/frame_capture.dart` | `captureFrame(key, pixelRatio:, straight:)`: a `RepaintBoundary` to RGBA bytes, premultiplied or straight alpha |
| `blaq_reel/lib/src/clock/frame_encoder.dart` | `FrameEncoder`: raw RGBA piped to FFmpeg as in `ReelRenderer`, for H.264 MP4, ProRes 4444 MOV and VP9-alpha WebM, tagged BT.709. A named-pipe transport is kept, but it measured slower |
| `blaq_reel/test/clock_timers_test.dart` | Unit tests for the timer queue (5 pass) |
| `blaq_reel/lib/blaq_reel.dart` | One added line: `export 'clock.dart';` |

The spike app, `spikes/clock/` (macOS only), kept thin:

| File | What it is |
| --- | --- |
| `lib/main.dart` | Starts the app inside `FrameClock.run`. The stage sits at the view's origin, untransformed, with its own `MediaQuery`. While rendering, a panel covers it |
| `lib/scene.dart` | The test scene. (a) An `AnimationController` slides a red box over 3 s, eased. (b) An `AnimatedContainer` grows 60→160 px and turns blue→green over 1 s, set off at 0.5 s. (c) A `TextField`, focused at 0.4 s and typed into from 0.6 s, a key every 100 ms. (d) A `ListView` moved by `jumpTo` from 1.0 s to 2.6 s. GPU-heavy parts: a card with a soft shadow and a picture, spun by a repeating controller; an `ImageFiltered` blur whose strength follows the slide; a `BackdropFilter` panel over the list; an on-stage readout of the clock |
| `lib/cube.dart` | A lit PBR cube in flutter_scene, turned by `SceneView`'s own ticker |
| `lib/script.dart` | The schedule (what happens at time t) and `Expected`, the values worked out from the constants alone, to check the render against |
| `lib/render.dart` | The driver: hold, step, settle, capture, hash, encode, measure, and write `report.json` |
| `macos/Runner/` | Sandbox off (to write evidence and start FFmpeg), `FLTEnableFlutterGPU` on, and `CLOCK_WINDOW=WxH` to size the window |
| `tool/render.sh` | Launches the built app once, fresh, with `CLOCK_*` settings, and waits for it to quit (a watchdog kills it after 10 min) |
| `tool/proofs.sh`, `tool/speed.sh`, `tool/compare.dart` | Every proof run and comparison, the speed table, and the byte-for-byte frame compare |

## How it works

1. **A binding of our own.** `FrameClock` extends `WidgetsFlutterBinding`. While held:
   - `scheduleFrame`, `scheduleForcedFrame` and `scheduleWarmUpFrame` only note that a frame is wanted. Nothing asks the engine for a vsync.
   - Engine frames that arrive anyway are dropped: `handleBeginFrame` and `handleDrawFrame` return without running.
   - `step(t)` runs one frame with a raw timestamp of `base + t`. `currentFrameTimeStamp`, and so every `Ticker`, sees exactly `t` from the hold.
   - Tickers measure from their own first frame, so only differences matter, and those are exact integers of microseconds: frame 45 is 1,500,000 µs.
2. **Two ways to drive a frame.**
   - `direct` calls `handleBeginFrame`, drains microtasks (as the engine does between the two halves), then calls `handleDrawFrame`. It is as fast as the machine. The window does not show these frames (the engine ignores a `render` it did not ask for), but `RenderRepaintBoundary.toImage` does not need them shown.
   - `vsync` asks the engine for one frame and swaps our time in for the vsync's. The window shows every frame. Both drives give the same pixels.
3. **Timers on the clock.** The app runs inside `FrameClock.run`, a zone whose `createTimer` / `createPeriodicTimer` go to `ClockTimers` while held. Before each frame, the timers due by `t` fire in deadline order, each at its own deadline, with microtasks drained between them. This puts the cursor's blink, the scrollbar's fade, `Future.delayed` and debounces on our time.
4. **The driver runs off the clock.** It runs in the root zone (`FrameClock.offClock`), so its own I/O is real, and it reaches into the app with `inApp`.
5. **Settle.** After each step the clock waits, in real time, for work that finishes off the clock, and redraws the frame at the same `t` until it is done:
   - pictures decoding (`imageCache.pendingImageCount`);
   - platform messages still awaiting an answer: asset reads and the asset manifest, counted by wrapping the binary messenger.
   A picture then always lands on the frame that asked for it.
6. **Keep the window out of the frames.** While held:
   - the lifecycle is pinned at resumed;
   - window-focus and metrics changes are held back and applied on release;
   - real pointer events are ignored;
   - the text-input and mouse-cursor channels are answered by the clock instead of macOS.
   The stage itself sits at the view's origin with no transform above it and a fixed `MediaQuery` (size, pixel ratio 2).
7. **Capture and encode.** `toImage(pixelRatio: 2)` on the stage's boundary gives 1280×720 from a 640×360 logical stage, whatever the window. Then `toByteData(rawRgba)` (or `rawStraightRgba` for see-through clips) goes to FFmpeg's stdin, while the next frame is drawn during the write.
8. **flutter_scene.** For the cube to be deterministic:
   - `scene.maxGpuFramesInFlight = 0`. Its default of 1 re-presents the last image whenever the GPU is a frame behind, which a fast-stepping clock hits at random.
   - `SceneView(pixelRatio: 2)`, not the window's.
   - `clock:` reads `FrameClock.now`.
   - `onTick` calls `scene.update(1/30)`, so nothing reads the wall clock.

## How to run it

```bash
cd /Volumes/BlaqSSD/work/code/blaqreel-bridge/spikes/clock
flutter build macos --release
tool/proofs.sh              # every run and comparison below (about 10 min; raw frames go to build/raw/, 330 MB a run)
tool/speed.sh > ../../docs/step1/clock/speed.txt   # the speed table (21 runs)
tool/render.sh /tmp/one CLOCK_CUBE=1               # one render: /tmp/one/{report.json,clip.mp4,frames/}
dart tool/compare.dart build/raw/run-a build/raw/run-b   # byte-for-byte compare of two runs
```

Settings (environment variables): `CLOCK_CUBE=1` (the 3D cube), `CLOCK_DRIVE=vsync`, `CLOCK_ALPHA=1` (see-through clips), `CLOCK_FRAMES` / `CLOCK_FPS` (90 / 30), `CLOCK_PRESET` (x264, `medium`), `CLOCK_TRANSPORT=fifo`, `CLOCK_HASH=0`, `CLOCK_SAMPLES=0`, `CLOCK_ENCODE=0`, `CLOCK_WINDOW=WxH`. The controls: `CLOCK_REAL_CLOCK=1`, `CLOCK_REAL_TIMERS=1`, `CLOCK_ISOLATE=0`, `CLOCK_STAGE=transformed`, `CLOCK_HOLD_METRICS=0`, `CLOCK_FOCUS=0`, `CLOCK_PREKEY=1`. Without `CLOCK_OUT` (which `render.sh` sets) the app just shows the scene live. Every run quits by itself.

## Proof 2 · Our own clock

Run A (`runs/run-a/report.json`). "Expected" is worked out from the scene's constants, not read from the app. "Tree" is the widget's position in the render tree. "Pixels" is measured from the captured frame: the box's left edge from the sub-pixel centroid of its coverage along one row, the container's width from summed coverage. All values are logical px.

| Frame | t (s) | Box expected | Box tree | Box pixels | Slide value | Grow expected | Grow tree | Grow pixels | Colour G,B expected / pixels | Text typed | List offset expected / actual | Spin expected / actual |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | 0.000 | 20.000 | 20.000 | 20.000 | 0.0000 | 60.00 | 60.00 | 60.00 | 64,255 / 64,255 | (empty) ✓ | 0.00 / 0.00 | 0.0000 / 0.0000 |
| 15 | 0.500 | 42.652 | 42.652 | 42.698 | 0.1667 | 60.00 | 60.00 | 60.00 | 64,255 / 64,255 | (empty) ✓ | 0.00 / 0.00 | 0.2500 / 0.2500 |
| 20 | 0.667 | 60.555 | 60.555 | 60.574 | 0.2222 | 76.67 | 76.67 | 76.62 | 83,226 / 82,226 | `T` ✓ | 0.00 / 0.00 | 0.3333 / 0.3333 |
| 30 | 1.000 | 112.773 | 112.773 | 112.835 | 0.3333 | 110.00 | 110.00 | 110.00 | 120,168 / 120,168 | `Typed` ✓ | 0.00 / 0.00 | 0.5000 / 0.5000 |
| **45** | **1.500** | **220.000** | **220.000** | **220.000** | **0.5000** | 160.00 | 160.00 | 160.00 | 176,80 / 176,80 | `Typed on o` ✓ | 182.13 / 182.13 | 0.7500 / 0.7500 |
| 60 | 2.000 | 327.227 | 327.227 | 327.284 | 0.6667 | 160.00 | 160.00 | 160.00 | 176,80 / 176,80 | `Typed on our ow` ✓ | 637.26 / 637.26 | 0.0000 / 0.0000 |
| 75 | 2.500 | 397.348 | 397.348 | 397.404 | 0.8333 | 160.00 | 160.00 | 160.00 | 176,80 / 176,80 | `Typed on our own clo` ✓ | 893.27 / 893.27 | 0.2500 / 0.2500 |
| 89 | 2.967 | 419.908 | 419.908 | 419.951 | 0.9889 | 160.00 | 160.00 | 160.00 | 176,80 / 176,80 | `Typed on our own clock` ✓ | 900.00 / 900.00 | 0.4833 / 0.4833 |

- **The box at frame 45 is at exactly 220.000 px**, which is `20 + 400 × easeInOut(1.5 / 3)`. Its controller reads exactly 0.5.
- The worst pixel-measured error is 0.062 px for the box and 0.044 px for the container. The colour is off by one level once, from rounding.
- The implicit animation starts on the frame that builds the change (frame 15, t = 0.5 s), so at frame 20 it is exactly a sixth of the way: 76.67 px.
- Five timers fired on the clock during the render (the scrollbar's fade among them). None were left waiting. Platform messages answered by the clock: 32 on `flutter/textinput`.
- **Control** (`CLOCK_REAL_CLOCK=1`, frames on the real vsync clock): the box is at 307.5 px at frame 15 instead of 42.7 px. Every frame takes about 150 ms of wall time, so the app's animations race ahead, and they land somewhere else every run (89 of 90 frames differ between two such runs).

## Proof 8 · Same frame, same pixels

Every launch is fresh. All 90 frames' raw RGBA are written out and compared byte for byte (`tool/compare.dart`; the outputs are in `clock/compare/`). Each frame's SHA-256 is also in its `report.json`.

| Compared | Frames that differ | What it shows |
| --- | --- | --- |
| run A vs run B | **0 / 90** | Same render, two launches |
| run A vs run C | **0 / 90** | A third launch |
| run A vs run vsync | **0 / 90** | Shown on screen, frame by frame, or not: same pixels |
| run A vs small window (420×300 window, preview at 0.5) | **0 / 90** | The window's size and how the stage is shown do not reach the pixels |
| Control · real clock, run 1 vs 2 | 89 / 90 | Without the clock nothing is repeatable |
| Control · real timers (no zone), run 1 vs 2 | 6 / 90 | The cursor's blink (232 px, frame 84) and the scrollbar's fade (frames 85 to 89) run on wall time |
| Control · stage under the window-fitting transform vs run A | 78 / 90 | The text caret: 123 px in every frame from the focus on (see below) |
| Control · macOS text input left on, run 1 vs 2 | 1 / 90 | Frame 12, where the field opens its OS connection |
| Control · macOS text input left on vs run A | 77 / 90 | Every frame after the focus is rasterized slightly differently |

The frames include Impeller's GPU work: a Gaussian `ImageFiltered` blur whose sigma changes every frame, a `BackdropFilter` over the scrolling list, a soft `BoxShadow` on a rotating card, a decoded PNG drawn rotated and clipped, and the flutter_scene cube (PBR material, image-based light plus a directional light, rendered through Flutter GPU). The settle pass redrew a frame 2 or 3 times per run while a picture decoded, a different count from run to run, and the frames still matched. A redraw at the same time changes nothing.

## The clips

`runs/run-a/clip.mp4` (444 KB) and `runs/alpha/`; `ffprobe.txt` has the details.

- **H.264 MP4:** `h264` High, 1280×720, 30/1 fps, 90 frames read back, 3.000 s, yuv420p, BT.709 matrix, primaries and transfer, TV range.
- **See-through, for editors:** ProRes 4444 MOV, `prores` profile 4444, `yuva444p12le`, 36 MB for 3 s.
- **See-through, for the web:** VP9 WebM with `alpha_mode=1`, 688 KB. Decode it with `libvpx-vp9` to get the alpha back.
- For both see-through clips the stage draws no background, and frames are read with `rawStraightRgba` (FFmpeg's `rgba` is straight alpha). `runs/alpha/prores-alpha-matte-f045.png` and `vp9-alpha-matte-f045.png` are the mattes of frame 45: soft shadow edges, blur falloff and the cube all carry through.

## Speed

`speed.txt`: three runs of each setting, interleaved; 90 frames at 1280×720 with the cube; no hashing, raw dumps or PNGs. Machine load average was 42.

| Setting | Wall time (median of 3) | × real time | Per frame: draw · capture · to FFmpeg |
| --- | --- | --- | --- |
| Clock and capture only (direct) | 0.56 s | **5.4×** | 0.9 · 5.3 · 0 ms |
| Clock and capture only (vsync, on screen) | 0.86 s | 3.5× | 3.7 · 5.9 · 0 ms |
| H.264 `medium`, stdin pipe | 4.32 s | **0.69×** | 0.9 · 10.6 · 29.6 ms |
| H.264 `veryfast`, stdin pipe | 4.05 s | 0.74× | 0.8 · 11.6 · 31.3 ms |
| H.264 `medium`, named pipe written by a second isolate | 12.04 s | 0.25× | 2.2 · 114 · 8.0 ms |

- Stepping and capturing is fast: about 6 ms a frame.
- The cost is moving 3.7 MB a frame to FFmpeg through Dart's `IOSink` (about 30 ms, roughly 120 MB/s). The encoder's preset hardly matters.
- The first frame costs 0.3 to 1.3 s more while Impeller compiles its shaders.
- The proof runs were slower (around 0.2×) because each frame is also hashed and written to disk raw.

## What didn't work, and why

1. **Running the driver inside the app's zone deadlocked.** `Process.start` waits on a `Timer`, and in the app's zone that timer waits for a clock step that never comes. Fix: the driver runs in the root zone (`FrameClock.offClock`), and only what it does to the app goes through `inApp`.
2. **Waiting for pictures before redrawing deadlocked.** A decoded picture is handed over inside a frame callback, so "wait until nothing is decoding, then redraw" waits for ever. Fix: redraw while waiting.
3. **Watching only the image cache let a picture arrive late.** `Image.asset` first reads the asset manifest through a platform message, before the picture is in the cache. So frame 0 had no picture, and it appeared on a frame that depended on timing. Fix: also count platform messages awaiting an answer.
4. **The window reached into frames through the text field.** Focusing a `TextField` opens a connection to the macOS text input system. macOS answers by changing the window's state (a metrics event at that moment), and from then on every frame rasterizes slightly differently: up to 15 of 255 on anti-aliased edges, gradients and blur, with solid colours unchanged. This starts at a wall-clock moment, so one to four frames around it differ between runs.
   - Holding back metrics and window-focus events did not help, and neither did making the window key first. The change is below the framework, in the engine or compositor. I did not dig further.
   - Fix: while held, the clock answers `flutter/textinput` (and `flutter/mousecursor`) itself, as `flutter_test` does. Typing goes through the framework's text-input client, as BlaqReel's `TypeText` does.
5. **A transform above the stage leaked into its pixels.** The first layout scaled the stage to fit the window. `RenderEditable` snaps the caret to the window's physical-pixel grid using the stage's global position, so the caret's position depended on the window (123 px a frame). Fix: the stage sits at the view's origin with no transform above it and a pinned `MediaQuery`. The on-screen preview should be the captured frame, not the live widget.
6. **flutter_scene's frame pacing** (`maxGpuFramesInFlight = 1`, the default) re-presents the previous image whenever the GPU is a frame behind, which a fast-stepping clock hits at random. Set it to 0.
7. **Writing frames from a second isolate through a named pipe made things slower, not faster** (0.25× against 0.69×). The main isolate's capture went from about 11 ms to about 114 ms a frame. Most likely it waits at garbage-collection safepoints for the writer, which is blocked in a native write. stdin stays the default.

## Caveats

- **Same machine only.** Byte-identical is shown on one Apple M4, one macOS, one Flutter and engine version and one set of fonts. Expect differences on another GPU, macOS version or Flutter version (anti-aliasing, blur, text). Across machines, compare with a tolerance, not bytes.
- **Wall-clock reads.** `DateTime.now()` and `Stopwatch` cannot be faked by a zone.
  - Apps that use `package:clock` can be given ours with `withClock`.
  - flutter_scene reads `DateTime.now()` for the time uniform of its post effects (god rays, planar reflections, some post-processing) and for a sky bake. The plain lit cube does not use them, but a scene that does may not repeat.
  - Shaders fed wall time anywhere are the same problem.
- **One clock per isolate.** Holding the clock holds the whole app, including any editor UI in the same isolate.
- **What it cannot step or capture.** Platform views (web views, native maps, video players) are not captured by `toImage` and do not follow the clock. The same goes for work a plugin does on native timers.
- **Fonts and other async loads.** Settle waits for pictures and platform messages, not for `FontLoader` or `google_fonts` HTTP loads. Load fonts before holding, as `ReelRenderer.mount` already does. Anything else asynchronous needs a `busy` check passed to `settle`.
- **Redraws and per-frame counters.** A redraw at the same time is harmless for anything driven by time. Something that advances per frame rather than per unit of time would differ when the redraw count differs: a game loop counting frames, or `scene.update` with a fixed step. Give such code the clock's delta: 0 on a redraw.
- **After release.** The app believes its text field still has an OS text-input connection, because the clock answered for it. The editor should drop focus (or refocus) after a render. Keyboard events are not yet ignored while held, only pointer events.
- **The macOS sandbox is off** in the spike, so it can write anywhere and start FFmpeg. A shipped editor needs a deliberate choice: sandbox exceptions, a bundled FFmpeg, or a helper process.

## What the editor should do with this

1. **Render with `FrameClock`, not `flutter test`.**
   - Start the app inside `FrameClock.run`.
   - Prime: load fonts and flutter_scene resources, hold, mount the stage, and settle at t = 0.
   - Then for each frame: apply the reel's actions due by t (taps through `dispatchSynthetic`, typing through the field's text-input client as `TypeText` does, scrolls), `step(t)`, `settle()`, capture, encode. Release at the end.
   - `ReelStage` and the reel's own `ValueNotifier<Duration>` time drop in where the spike's scene is.
2. **Run the stage in its own isolate or engine:** a second `FlutterEngine` in the macOS app, or a helper process. Holding the clock then freezes only the stage, and the editor's own UI keeps real time. Talk to it over ports or a method channel, and send frames back as textures or images.
3. **Keep the stage out of the window's reach.**
   - A fixed size at the origin of its own view, no transform above it, and a fixed `MediaQuery` (pixel ratio = render scale).
   - The clock answering text input and the cursor.
   - Show previews as captured frames.
4. **Scrubbing.** The clock only moves forward. To show frame n after frame m > n, remount and step forward again: direct stepping costs about 6 ms a frame, so 10 s of reel replays in about 2 s. Cache frames too.
5. **Encoding is the bottleneck, not the clock.** Options to try next:
   - the hardware encoder (`h264_videotoolbox`) for drafts, as `draftEncoder` already picks;
   - smaller frames on the wire (convert to YUV 4:2:0 on the GPU with a shader: 1.5 bytes a pixel instead of 4);
   - a writer in a separate isolate group, which avoids the safepoint stall;
   - raw frames to disk first, encoded alongside.
   Keep libx264 `slow` for finals. For see-through output, use ProRes 4444 (`.mov`) for video editors and VP9 alpha (`.webm`) for the web, captured with straight alpha.
6. **Keep the proof as a guard.** Render the same reel twice on the build machine and compare frame hashes (`report.json` → `frameSha256`). Any difference means something reached a frame from outside the clock.
7. **For 3D (flutter_scene) stages:** `maxGpuFramesInFlight = 0`, a pinned `pixelRatio`, `clock:` from the frame clock, and a fixed `scene.update` step. Avoid, or patch, effects that read `DateTime.now()`.

Side note for `ReelRenderer`: with FFmpeg 8, passing `-color_primaries bt709 -color_trc bt709` as output options left both "unknown" in this spike's MP4 until a `setparams=` filter was added (`colorFilter` in `frame_encoder.dart`). `render.dart` passes the same options, so its renders may be tagged the same way. It is worth an `ffprobe` check.

## Evidence

All under `docs/step1/clock/`:

| Path | What it holds |
| --- | --- |
| `runs/<run>/` | `report.json` (settings, timings, per-sample measurements, every frame's SHA-256, events held back), `frames/f000…f089.png` (8 sample frames), `clip.mp4`, `log.txt` |
| `compare/*.txt` | The byte-for-byte comparisons in the table above |
| `runs/alpha/` | The ProRes 4444 and VP9-alpha clips and the mattes of frame 45 |
| `ffprobe.txt`, `speed.txt` | The clip checks and the speed table |
| `failed/` | Comparisons from before the fixes. `compare-stage-under-a-scale-transform.txt`: the stage under a scale transform, 78 frames differ at the caret. `compare-a-vs-b-os-text-input-on.txt`: A against B with the OS text input reaching the window, frames 12 to 16 |
