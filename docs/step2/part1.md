# Step 2 · Part 1: the scene document, the evaluator, and the editor shell

Date: 2026-10-21. Worktrees: BlaqReel `flutter-bridge` (`/Volumes/BlaqSSD/work/code/blaqreel-bridge`), Khumio `flutter-bridge` (`/Volumes/BlaqSSD/work/code/khumio-bridge`).

**Result:** the editor opens on Say it as a Mac app with Layers, a live Viewport, an Inspector and a Timeline. A scripted run used real pointer events to do every step on the "done when" list:

1. scrub to 2.4 s;
2. select the transcript;
3. drag its middle key from 2.8 s to 3.2 s;
4. drag its X from −40 to 10;
5. set its ease to Spring;
6. drop Lift off;
7. save and read the file back.

After reading back, the file equals what was saved, and the stage's pixels are identical to before (0 bytes differ). The preview at the playhead matches the rendered frame within 2/255 on every pixel. The Render button saves the scene and renders it in a launch of its own. 42 evaluator tests pass, and `dart analyze` is clean on both packages.

## The document model

The code is in `blaq_reel/lib/src/doc/`, exported as `package:blaq_reel/doc.dart`. It is pure Dart plus `dart:ui` colours, with no flutter_scene, so it tests without a GPU.

| Piece | File | What it is |
| --- | --- | --- |
| `SceneDoc` | `scene.dart` | The frame (size, fps, length, ground) and its layers: one `CameraLayer`, one `PhoneLayer`, the `PartLayer`s and the `TextLayer`s. Reads and writes JSON. |
| `DocLayer` | `layers.dart` | An id, a name, visible or hidden, keyframes by property, the presets dropped on it, and the app actions on its row. |
| `Prop` | `prop.dart` | What can animate (decision Q4): position X/Y/Z, rotation X/Y/Z, scale, opacity, colour (tint), blur and corner radius. The camera animates yaw, pitch, distance, fov and target. Every value is a number: a colour is packed as its ARGB, and the file writes it as `#RRGGBBAA`. |
| `PropTrack`, `DocKey` | `track.dart` | Keys `{t, value, ease}`. A value holds before the first key and after the last. Between two keys, the later key's ease shapes the move. |
| `DocEase` | `ease.dart` | Smooth (ease-in-out cubic), Cinematic (smootherstep), Spring (a damped spring that overshoots by about a fifth and lands on exactly 1) and Linear. |
| `PathKey`, `ShotPath` | `path.dart` (moved from `shot/`) | A part's position: keys joined by bezier curves with bend handles. A key can now carry its own ease. Without one, it keeps the even, no-jolt timing from step 1, so the step-1 shot moves as before. |
| `PresetDef`, `PresetUse` | `preset.dart` | Rise in, Fade out, Pop, Slide, Fly in and Lift off: saved keys on their own 0-to-1 clock. A dropped preset keeps its own copy of the keys, so it can be opened and edited without changing the saved preset. It acts on top of the layer's own keys: moves, turns, blur and corners add; scale and opacity multiply; colour washes over. |
| `ActionClip` | `action.dart` | Type (words into one of the host's seams), Tap (press a widget) and Scroll (move a list by some points). Each is a clip with a start and a length (decision Q6). |
| `LeaveBehind`, `PartKind`, `ScreenFocus` | `leave.dart` | What a lift leaves (decision Q3): Original stays, Ghost, Gap, Soft well or Skeleton. "Closes up" is shown as "later". Defaults by kind of widget: rows and cards leave a Ghost; buttons, text and fields leave the original; photos leave a Gap. The phone can add a Dim or Focus blur to the rest of the screen; the default is Unchanged. |

**On disk** it is still JSON: the step-1 shot shape, extended (decision Q9). New files carry `"format": 2`. Step-1 files still read; their top-level `typing` becomes a type clip on the first part's row. Keys are written one object per time and ease, as the camera keys already were. Here is a short example, the transcript part after the tour's edits (`docs/step2/say_it-tour.json` is the whole file):

```json
{
  "id": "part-0", "type": "SayItTranscript", "kind": "card",
  "lift": 1.2, "leave": "softWell", "shadow": 0.18,
  "path": [
    {"t": 1.2, "at": [0, 0, 0], "out": [0, -10, 120]},
    {"t": 3.2, "at": [10, -110, 170], "handle": [70, -60, 40], "ease": "spring"},
    {"t": 4.4, "at": [30, -200, 230], "in": [-40, 30, -20]}
  ],
  "presets": [{"name": "Lift off", "at": 4.4, "length": 0.8}],
  "actions": [{"type": "type", "cue": "speech", "text": "Fynbos Market R842 …", "at": 1.8, "length": 1.8}]
}
```

Each field maps onto one line of the plain-words script that comes in step 3:

```
part SayItTranscript, a card, lifts at 1.2 s leaving a soft well
  path: at 1.2 s 0 0 0 out 0 -10 120 · at 3.2 s 10 -110 170, spring · at 4.4 s 30 -200 230
  lift off at 4.4 s for 0.8 s
  type "Fynbos Market R842 …" into speech at 1.8 s for 1.8 s
```

A preset is written by name only, unless its keys were edited; then its keys are written too.

## How the evaluator works

`evaluate(scene, t)` is in `evaluate.dart`. It is pure and returns a `StageState`:

- **Camera:** a `CameraPose`, from the camera's tracks.
- **Each layer's look:** a `Pose`. For every property it takes the layer's own value at `t`, then folds in each preset on that property. For a part, X/Y/Z come from walking its path once.
- **Each part:** whether it is lifted (from its lift time), its pose, what it leaves (its own choice, else its kind's default), its ghost settings and its shadow.
- **The screen's focus:** how far it has gone, easing in over 0.4 s after the first lift.
- **Words:** each text layer's pose, and whether it is on screen.
- **Actions:** each clip's progress.
- **Seams:** what each of the host's seams has been told by `t`: for each cue, the words its latest started typing clip has typed so far, and `''` before the first clip.

The stage draws only from this, in both the editor and the render. `ShotActor` (in `shot_stage.dart`) turns the state into app input: it feeds the seams when their words change, presses and releases taps, and moves scrolls. The render and the editor use the same actor.

The tests are in `blaq_reel/test/doc_evaluate_test.dart` (42, Given-When-Then). They cover:

- each ease's ends, middle, shape and overshoot;
- tracks holding, interpolating, setting and moving keys, and mixing colours;
- presets expanding onto the scene's clock, stretching, adding and multiplying, two presets on one layer, an edited copy, and Lift off on a path;
- the step-1 camera matching the old shot script at every frame (to 1e-12);
- the old typing becoming a clip;
- save and reload giving the same scene at every frame;
- path keys with their own ease, Spring overshooting along the path, setting a position where there was no key, and moving a key in time;
- defaults by kind, and a choice winning over the default;
- the focus easing in;
- action progress, two typing clips on one seam, and clips kept through a save;
- text windows.

## The shot now draws from the document

- `ShotScript` is gone. `ShotApp` loads a `SceneDoc`, and `ShotStage` draws `evaluate(scene, t)`.
- New in the stage:
  - a part's rotation and scale about its own centre, and its opacity, colour, blur and corners (each applied only when it changes something);
  - the phone's own pose (its 3D node), and its opacity, colour and blur on the screen;
  - the five leave-behind looks;
  - Dim and Focus blur;
  - words over the frame;
  - finding a part's kind from what it draws (an editable field, a picture filling it, a short tappable box, words only, a short full-width band, else a card).
- The handle reports each layer's outline in stage points, the slot a part starts from, and a part's path point projected through the camera.

The refactored render was compared with step 1's frames. Three renders were byte-identical to each other. Frames 0 and 45 match step 1 to within 1/255 on a handful of pixels beside the pulsing mic button. Later frames differ where the other agent's parser fix changed the app's rows ("Groceries" is now "Fynbos Market"; the "é" is back).

## The editor's panels

The code is in `blaq_reel/lib/src/editor/studio/`, exported as `package:blaq_reel/editor.dart` with `blaqReelStudio`. It is a separate library because it imports flutter_scene, which the main barrel avoids. `editor_app.dart` keeps the step-1 harness and `reelAppFolder`. The look is the workbook's: dark rounded panels, one orange `#FF6B00` accent, a butter LIVE badge and preset blocks, and mint-striped action clips. It uses plain widgets, no Material.

| Panel | What it does |
| --- | --- |
| **Top bar** | The scene (size, fps, length), the file, "edited", a status line (the last replay's time, saves, the render's progress and result), and Read again, Save and Render. |
| **Layers** (left) | The camera, words, the phone (LIVE) and its parts indented under it (LIVE, with their kind and what they leave). Click a row to select it; the eye shows or hides the layer in the preview and the render. "+ Text" adds words with Rise in. |
| **Viewport** (centre) | The live stage at the render's raster and media. The 9:16 frame is marked, and "Room around the frame" shows the 3D view wider, with the outside dimmed. The selected layer is outlined. A selected part's path is drawn as a dashed start box on the glass, an orange polyline with a dot every tenth of a second, a diamond at each key, and a dot where it is now. Clicking on the stage selects the layer drawn there. |
| **Inspector** (right) | The selected layer's values at the playhead, one row per group. Drag a number sideways to change it (Shift for ×10, Alt for ×0.1), or double-click to type. Each row has a diamond: outlined when the row has no keys, with a dot when it has keys elsewhere, filled when a key sits at the playhead. Clicking the diamond adds or removes a key. Changing a value sets the key at the playhead, or makes one. Below the values: ease chips with the curve drawn; the six presets to drop at the playhead, and the dropped ones (pick one to open its keys and edit them, ✕ to remove it); for a part, its lift time and what it leaves; for the phone, the rest of the screen; and the layer's action clips (start, length, the words typed), with + Type, + Tap and + Scroll. |
| **Timeline** (bottom) | Play/Pause, the time and the frame. Drag or click the ruler to scrub. Each layer's row has its bar, its key diamonds (drag them in time; they snap to frames and stay clear of their neighbours), preset blocks (drag to move, pull the right edge to stretch) and action clips (drag to move, pull either edge to trim). The selected layer opens into one row per animated group, with that group's own diamonds. |

Keys: Space plays and pauses; ⌘S saves; ⌘R reads the file again; ← and → step one frame; Delete removes the picked key.

**What you see is the frame that renders.** While the playhead is dragged, the stage follows at once and the app is fed the words due by then (approximate). When the playhead is let go, when play stops, or when an action clip changes, the editor replays the scene on the frame clock:

1. It holds the clock and mounts the stage afresh.
2. It steps every frame from 0 to the playhead, with the actions applied, exactly as the render does.
3. It mutes the app's tickers on that frame and releases the clock (the epoch is reset, so nothing jumps when time runs again).

73 frames take about 0.9–1.2 s on this machine. This is decision Q6: going back replays from the scene's start.

**Render** saves the scene, then starts this same app with `BLAQ_REEL_RENDER`, `BLAQ_REEL_SHOT` and `BLAQ_REEL_ROOT` in its environment. That launch runs `blaqReelShot`, renders on the frame clock to `app_reels/out/render/<name>/<name>.mp4` and quits, and the status line reports the result. From the debug build it took 27–44 s.

## How to run it

```bash
cd /Volumes/BlaqSSD/work/code/khumio-bridge/khumio
flutter run -d macos -t app_reels/editor_main.dart          # the editor on app_reels/shots/say_it.json
```

- The window is 1600×960 (`BLAQ_REEL_WINDOW=WxH` to change it). `BLAQ_REEL_FLOAT=1` keeps it above other windows for scripted runs.
- **The tour:** build once with `flutter build macos --debug -t app_reels/editor_main.dart`, then launch `build/macos/Build/Products/Debug/khumio.app/Contents/MacOS/khumio` with `BLAQ_REEL_ROOT=$PWD BLAQ_REEL_TOUR=<folder> BLAQ_REEL_FLOAT=1`. Add `BLAQ_REEL_TOUR_RENDER=1 BLAQ_REEL_FRAMES=1` to also press Render and keep the render's frames. The tour edits a copy of the scene (in `<folder>`), writes a picture per step and `tour.json`, and quits. The launcher with a watchdog is `/private/tmp/claude-501/-Volumes-BlaqSSD-work-code-Khumio/d6c154db-383c-4c11-a133-df532ecdd4ea/scratchpad/step2/tour.sh`.
- `app_reels/shot_main.dart` still plays or renders a scene on its own, as in step 1.

## Evidence (this folder)

| File | What it shows |
| --- | --- |
| `01-open.png` … `12-rendered.png` | The window at each tour step: open; scrubbed to 2.4 s; the transcript selected, with its path; its key moved to 3.2 s; X changed; Spring; Lift off dropped (opened up); read back; Soft well and Focus blur; words with Rise in; rendering; rendered |
| `tour.json` | What the tour found: the window 1600×960; the 73-frame replay in 889 ms; key moved to 3.2 s; X −40 → 10; ease spring; the preset; `savedEqualsReloaded: true`; `stageSameAfterReload` 0 bytes differ; the render's status and time |
| `say_it-tour.json` | The scene after the tour, in format 2 |
| `stage-f036/072/096/132.png`, `render/f036…f132.png`, `preview-vs-render.txt` | The editor's stage at four exact frames, beside the same frames of the render. No pixel differs by more than 2/255. |
| `render/say-it-lift.report.json` | The render's report (each frame's SHA-256 and checks) |

## Hooks left for the next part (direct manipulation)

- **`ViewportOverlay`** (`viewport.dart`) is a widget builder drawn over the stage in the stage's own points. `StageViewport(overlays: [...])` takes a list of them. Today's two overlays are `selectionOverlay` and `pathOverlay`. The 3-axis handle, draggable path keys with bend handles, and onion skin all slot in as more overlays.
- **`ViewportScope`** gives an overlay:
  - the `EditorController`;
  - the frame's rectangle;
  - `partAt(i, t)` (the part's projected position);
  - and, through the `ShotStageHandle`: `outline(id)` (any layer's drawn corners), `slotOutline(i)` (the start box) and `projectPart(i, p)` (any path point through the camera).
- **Edits go through `EditorController`.** For direct manipulation the useful calls are `setValue`, `toggleKey`, `moveKey` and `setEase`. For a part, `PartLayer.setPosition` makes or moves a path key. Handle edits would set `PathKey.handle`, `inHandle` or `outHandle`, then call the controller's `edits.ping()` to redraw. Clicking a layer in the viewport already selects it.
- **Turning a drag into 3D** needs the inverse of `projectPart` along one axis at a time (screen delta → world delta → points). `StageCamera.layerTransform` and `PhoneModel.rectToWorld` are the two halves.

## Problems and decisions

1. **The preview's room around the frame changes the 3D picture slightly.** With the 3D view wider than the frame, about 0.1% of the frame's pixels (text and caret edges, shadows, the mic glow) differed from the render by up to about 100/255. A view of a different size fits its shadows and rasterises a little differently. With the stage exactly the frame's size, the preview matches the render within 2/255 everywhere. So "Room around the frame" is a toggle, off by default.
   - Three other causes were ruled out along the way: muting the app's tickers (the frame just before muting is identical), the window's pixel ratio, and the frame clock on the 3D layer.
   - One real fault was found and fixed: a stage width with a fractional margin put the frame half a pixel off the render's grid, which showed on every edge.
2. **The window opened at 800×600.** macOS restored the last launch's size after `awakeFromNib`. The runner now turns restoration off and sets the size again once launched.
3. **The first render after a fresh build differed** from the three renders after it, all frames by small amounts. The later renders matched each other byte for byte. Most likely a cold first launch (shader or icon caches) that the warm-up pass does not fully cover. It is worth a check on a quiet machine.
4. **Play is live, not exact.** While playing, the app runs in real time and its own animations may run a frame or so off. When play stops, the replay makes the frame exact. When play starts from a held frame, an app animation that was mid-way can jump by the time spent paused, because muted tickers keep counting.
5. **Replay cost grows with the playhead's time:** about 12–16 ms a frame here, under load (the full 5 s is about 2 s). For longer scenes this wants the stage in its own engine (step 1's recommendation) or cached checkpoints.
6. **Tap and scroll clips** work through the same actor, by finding a widget by its words or type name. They are only unit-tested (in the evaluator); the Say it shot has none, so they have not run against a real screen.
7. **The phone's corners and the camera take no presets.** A preset dropped on the camera is refused. The phone's opacity, colour and blur act on its screen, not on the 3D body.
8. **`say_it.json` itself is still in the step-1 format.** The editor reads it as is, and writes format 2 on the first Save. The tour saved only its own copy.
9. **The editor runs inside `FrameClock.run`**, so its own timers follow the clock during a replay (about a second). Nothing in the editor depends on them.
