# Step 1 · Stage 3D spike: a real 3D phone behind live Flutter layers

**Result: all three proofs pass.**

| Proof | Target | Measured | Verdict |
| --- | --- | --- | --- |
| 5 · Real-3D phone, live | 60 fps | **119.8 fps** on a 120 Hz display. Build p50 0.77 / p90 0.89 ms, raster p50 0.28 / p90 0.39 ms, 0 of 1,439 frames over 16.7 ms | Pass |
| 6 · Camera lock | < 0.5 px | **0.077 px max** drift over 285 corner samples at 72 camera angles (p50 0.018 px, p90 0.035 px) | Pass |
| 7 · "Make 3D" cost | measure it | Capture **p50 0.78 / p90 1.16 ms** per frame for a 357×98 pt card at 3× that updates every frame (120 captures/s). The frame itself costs about the same as the unbaked card, and nothing went over budget | Pass, and cheap |

Machine: Apple M4, macOS 26, Flutter 3.47.2 stable (Impeller, Metal), flutter_scene 0.24.3, profile build. Window 1280×720 logical at DPR 2 (2560×1440 physical), display at 120 Hz.

## What was built

Reusable code, in `blaq_reel/` (exported as its own library, `package:blaq_reel/stage3d.dart`, so the main `blaq_reel.dart` barrel does not pull in flutter_scene):

| File | What it is |
| --- | --- |
| `blaq_reel/lib/stage3d.dart` | The library entry point |
| `blaq_reel/lib/src/stage3d/geometry.dart` | Squircle outlines, the same squircle as a Flutter `Path`, cap and rim meshes, `mul()` for typed matrix products, linear colours (ported from P4) |
| `blaq_reel/lib/src/stage3d/phone_model.dart` | `PhoneSpec` (393×852 screen, bezel 12, depth 30, P4's corner fit) and `PhoneModel`: graphite rim and back, black glass, an optional 3D screen cap, and `screenToWorld()` / `rectToWorld()`, which place a layer's points on the glass |
| `blaq_reel/lib/src/stage3d/stage_camera.dart` | `StageCamera` (orbit: yaw, pitch, distance, fov). It gives the flutter_scene camera and `layerTransform()`, the Flutter `Matrix4` for a live layer, built from flutter_scene's own `getViewTransform` |
| `blaq_reel/lib/src/stage3d/stage.dart` | `Stage3DScene` (scene, key light with soft shadows, fill light, shadow-catcher floor) and the `Stage3D` widget: `SceneView` behind, live `StageLayer`s in front, and `make3d: true` to bake a layer with `WidgetComponent` |
| `blaq_reel/pubspec.yaml` | Adds `flutter_scene: 0.24.3` and `vector_math` |

The spike app, `spikes/stage3d/` (macOS only): `lib/main.dart` (the stage, the modes, and an autorun that measures, captures and quits), `lib/live_card.dart` (a 357×98 card that changes every frame: a per-frame counter, a clock and a sweeping bar), `lib/measure.dart` (percentiles and marker centroids). In `macos/Runner/`: `Info.plist` has `FLTEnableFlutterGPU`; the sandbox is off in both entitlements so the app can read the screen PNG and write evidence; `MainFlutterWindow.swift` fixes a 1280×720 window, keeps it above other windows and opts out of App Nap.

Evidence is in `docs/step1/stage3d/`: `results.json` (every number and all 285 drift rows), `diagnostics.json`, the run logs, and the PNGs listed below.

## How to run it

```bash
cd spikes/stage3d
flutter build macos --profile \
  --dart-define=OUT_DIR=$PWD/../../docs/step1/stage3d \
  --dart-define=SCREEN_PNG=<a Khumio screen render>  # add --dart-define=DIAG=true for the diagnostic runs
build/macos/Build/Products/Profile/stage3d.app/Contents/MacOS/stage3d
```

It measures each mode for 12 s, runs the drift sweep, saves the PNGs and `results.json` to `OUT_DIR`, and quits (about 2 minutes). The settings are dart-defines: `OUT_DIR` and `SCREEN_PNG` (Khumio's Say it render, which it only reads), both absolute paths and both needed, `MEASURE_SECONDS`, `SWEEP` (number of angles), `AUTORUN=false` (just orbit) and `DIAG`. The Flutter screen layer uses the real Khumio render; the live widget is the spike's own card.

## How the lock works

- **One camera, one function.** flutter_scene renders with `Camera.getViewTransform(viewport)` (projection × view, at the view's logical size). The live layer's matrix is `clipToViewport × getViewTransform × layerToWorld`, from that same function and the same `StageCamera` value in the same frame. `clipToViewport` is the homogeneous NDC-to-pixels mapping, and Flutter does the divide by w.
- **No depth for Flutter.** The z row and z column are replaced so the matrix is a pure plane-to-screen homography. Flutter then has no z to clip against, and the matrix stays invertible, so hit tests into the live layer still work.
- **Three renderer settings the lock needs:**
  - `antiAliasingMode = msaa`, not TAA. TAA shifts the projection by a sub-pixel every frame, which the Flutter layer would not follow.
  - `maxGpuFramesInFlight = 0`. The default of 1 lets flutter_scene re-show its previous 3D image when the GPU is behind, while the Flutter layer moves on. `pacedFrames` was 0 in every run.
  - `fitNearPlane` changes only depth, so it can stay on.
- **Seen from behind.** A live layer facing away from the eye is hidden (`facesEye`); otherwise Flutter would paint it mirrored over the back of the phone.

## Proof 5 · A real-3D phone, live

The scene is P4's phone: a squircle slab with a graphite metallic rim, a black glass front and a screen cap. It has a PBR key light with soft PCF shadows (2048 map, contact shadows), a fill light, image-based lighting from the default studio environment, a shadow-catcher floor with a soft shadow, and a Flutter-painted backdrop. The camera orbits continuously: yaw ±32° over 12 s, pitch 3–17°. Timings come from `SchedulerBinding.addTimingsCallback` over 12 s per mode, after 2 s of settling.

| Mode | fps | Build p50 / p90 ms | Raster p50 / p90 / p99 ms | Frames > 16.7 ms |
| --- | --- | --- | --- | --- |
| `sceneOnly`: 3D phone, screen as a 3D texture, no live layers | 119.8 | 0.77 / 0.89 | 0.28 / 0.39 / 0.59 | 0 of 1,439 |
| `layered`: 3D phone + live screen layer + live card lifted 40 pt | 115.3 | 1.11 / 1.42 | 1.48 / 2.94 / 13.5 | 5 of 1,385 |

flutter_scene encodes its GPU work on the UI thread inside `paint`, so the 3D cost appears in the build column. Both threads use under a fifth of a 60 Hz budget at p90. Evidence: `sceneOnly-left.png`, `sceneOnly-close.png`, `layered-left.png`, `layered-front.png`, `layered-right.png`, `layered-close.png`.

## Proof 6 · The camera lock

Method: four red discs (radius 6 pt) sit in the 3D scene on the corners of the screen rectangle, 0.6 pt above the glass. Four green discs sit in a live Flutter layer placed on the same plane by `layerTransform`. At each of 72 angles, the camera is held still and two frames are captured from inside the app (`RenderRepaintBoundary.toImage` at DPR 2): one with only the 3D markers, then one with only the Flutter markers. The angles sweep yaw −60° to +60°, pitch −30° to +20° and distance 15–20, which is much wider than the orbit. Each marker is located by its colour-weighted centroid.

| Measure | Max | p50 / p90 |
| --- | --- | --- |
| Rendered 3D marker vs rendered Flutter marker (**the drift**) | **0.077 px** | 0.018 / 0.035 px |
| Rendered 3D marker vs flutter_scene's own projection (`worldToScreen`) | 0.055 px | |
| Rendered Flutter marker vs the Flutter matrix's prediction | 0.047 px | |
| The two predictions against each other (maths only) | 0.0001 px | |

285 corner samples were measured; 3 were skipped because the corner fell off the view. The residual 0.02–0.08 px is centroid noise from anti-aliasing and the background, not a real offset. In motion, both halves read the same `StageCamera` value in the same frame, and pacing is off, so the static result holds while the camera moves.

Visual check:
- `lock-left.png`, `lock-front.png`, `lock-right.png`: each red 3D disc sits centred inside a green Flutter ring.
- `lock-*-zoom.png`: the four corners at 8×, with the predicted point as a white cross.
- `layered-*.png`: the live screen layer sits on the glass, with the bezel even all round.

## Proof 7 · "Make 3D" cost

The card (357×98 pt, pixel ratio 3, 1071×294 texels) floats 40 pt off the screen. Baked (`WidgetComponent` on a rounded quad, lit plus emissive material), it casts a real shadow onto the 3D screen (`make3d-close.png`, `make3d-left.png`). Compare `cardLive-close.png`, the same card live: no shadow.

| Mode (same 3D screen texture in all three) | fps | Build p50 / p90 ms | Raster p50 / p90 / p99 ms | Capture p50 / p90 / p99 ms | Frames > 16.7 ms |
| --- | --- | --- | --- | --- | --- |
| `cardLive`: card as a live layer (not baked) | 118.6 | 1.11 / 1.37 | 1.56 / 3.08 / 13.6 | — | 2 of 1,423 |
| `make3d`: baked, re-captured every frame | 119.8 | 1.02 / 1.17 | 0.25 / 0.34 / 0.57 | **0.78 / 1.16 / 2.8** | 0 of 1,438 |
| `make3dStatic`: baked once, frozen | 119.8 | 0.68 / 0.93 | 0.25 / 0.46 / 0.65 | — | 0 of 1,440 |

The capture time is `WidgetTextureController.lastCaptureDuration`: wall-clock time to rasterise the card and wrap the result as a GPU texture (zero copy, no readback). It ran at 120 captures per second. It runs asynchronously, one in flight at a time, so it adds GPU load but does not lengthen the frame. Baking a card that updates every frame costs about 1 ms of capture. A baked card that doesn't change costs nothing extra.

## Surprise: live text under a moving camera has raster spikes

The live card's raster p99 (13–14 ms, with single frames of 30–50 ms) is much worse than the baked card's (0.6 ms). Three diagnostic runs (`diagnostics.json`) find the cause:

| Diagnostic | Raster p50 / p90 / p99 ms | Frames > 16.7 ms |
| --- | --- | --- |
| Live ticking card, camera held still | 0.39 / 0.54 / 1.0 | 0 of 1,421 |
| Frozen card (no change), camera moving | 1.38 / 2.88 / **15.5** | 10 of 1,416 |
| Live screen image alone, camera moving | 0.33 / 0.62 / 1.0 | 1 of 1,397 |

It is the **text under a perspective that changes every frame**, not the card's content changing. Impeller rasterises glyphs at the scale they are drawn, so each new camera pose re-rasterises the text. An image under the same moving camera is cheap. The effect is about 0.2–0.7% of frames over a 60 Hz budget: visible as an occasional hitch in a preview, and irrelevant to an offline render.

## What didn't work, or needed care

- **A covered window stops drawing.** One full run measured 0–3 frames for three modes, because macOS stops vsync for an occluded window. The window now floats above other windows and opts out of App Nap, and a mode that measures under 30 fps is run again.
- **The displays changed between runs.** The machine was in use: one run saw a 75 Hz display for its first three modes, then 120 Hz, plus a 2.2 s stall. The numbers above come from a clean run with all modes at 120 Hz. The earlier runs are not used.
- **One `Texture creation failed`** (flutter_scene's depth prepass, `Texture descriptor was invalid`) appeared once in the first, short trial run, outside any measurement window. It did not recur in the next four runs. It is probably a zero-size viewport for one frame; to watch for, not fixed.
- **A lit 3D screen washes out light greys.** P4's material for the screen (base 0.8 plus emissive 0.32) blows pale UI greys to white. Compare `sceneOnly-left.png` (the row cards, pills and icon tiles vanish, and the dark card turns grey) with `layered-left.png` (exact colours). The same happens to the baked card's pale progress track. Live layers keep UI colours exact; baked surfaces don't yet.
- **Not tested:** pointer input into baked layers (`WidgetInput.automatic`); the backface case beyond hiding the layer; and offline `flutter test` rendering of this stage, which still needs P4's one-line flutter_scene patch.

## What this changes in the design

1. **Layered is right, and the lock is effectively exact.** Keep the three settings (MSAA, `maxGpuFramesInFlight = 0`, the matrix from `getViewTransform`) as rules of the stage, not options. A layer is hidden when it faces away.
2. **"Make 3D" is cheaper than expected.** About 1 ms of capture per updated frame for a card, free when static. It can be offered freely, not reserved for rare shots.
3. **A baked layer is always behind every live layer.** Its shadow on the screen only shows if the screen is 3D too, so "Make 3D" on a detached widget needs the layers under it (in practice the screen) baked for that shot. The editor should do this automatically, or say so.
4. **Baked surfaces need a UI-true material.** Something like full emissive colour times a received-shadow term, rather than P4's lit/emissive mix, so baking does not change the app's colours. This is the main open task before "Make 3D" ships.
5. **Text-heavy live layers under a moving camera can hitch.** For the live preview, consider a per-layer "snapshot while moving" option: capture at a fixed scale, as `WidgetTexture` already does, and draw it through the same matrix. Return to live vector text when the camera rests or for the final render. Offline renders are unaffected.
6. **The dependency.** `blaq_reel` now depends on flutter_scene, which raises its floor to Flutter 3.47 and runs flutter_scene's shader build hook for every app that uses blaq_reel, even though only `stage3d.dart` imports it. If that is unwelcome, move the stage into its own package (for example `blaq_reel_stage3d`). Nothing is committed.
