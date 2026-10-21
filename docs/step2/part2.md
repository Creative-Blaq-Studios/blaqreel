# Step 2 · Part 2: handles, paths you bend, and the shot rebuilt by hand

Date: 2026-10-21. Worktrees: BlaqReel `flutter-bridge` (`/Volumes/BlaqSSD/work/code/blaqreel-bridge`), Khumio `flutter-bridge` (`/Volumes/BlaqSSD/work/code/khumio-bridge`, unchanged in this part).

**Result: done.** A script started from an empty scene that held only the Say it phone and its live screen. Using real pointer events and typed values in the editor, it rebuilt the step-1 shot:

1. keyed the camera's tilt-in;
2. detached the transcript, which leaves a Ghost by default;
3. set its two lift keys by dragging the 3-axis handle;
4. bent its path from the side and from the front;
5. added the Type clip;
6. saved and rendered.

The rebuilt scene matches the step-1 scene exactly: every path key, every bend handle, the clip, and the camera at every frame (0.0 apart). I rendered both scenes with the same build, and **all 150 frames are byte-identical** (SHA-256). Next to the step-1 frames from two weeks back, they look the same. The only visible difference is in the app's own rows ("Fynbos Market" in place of "Groceries"), from the parser fix part 1 noted. 25 new unit tests pass, and so does the whole suite (1,108). `dart analyze` is clean on both packages.

## What was built

| File | What it is |
| --- | --- |
| `blaq_reel/lib/src/stage3d/view_space.dart` | `ViewSpace`: the stage's camera over a view. It projects a world point to the view, casts the ray back out through a point on the view, and meets that ray with a plane (`onPlane`, and `facing` for the plane facing the camera) or with a line (`alongLine`). `unitsPerPoint` keeps a handle the same size on screen. `LayerSpace`: a layer's position values (points: x right, y down, z toward the viewer) to world units and back, plus the axes its rotation values turn about and which way. It has `part` and `phone` constructors that match how the stage places each one. |
| `blaq_reel/lib/src/editor/studio/manipulate.dart` | The handle and the edits, with no widgets. `Gizmo` holds the 3-axis handle's geometry (arrows, rings, size square, hit test). `bendMarks` lists the bend handles on a path. The drags turn pointer moves into document edits through the controller: `MoveAlong`, `MoveFacing` (the part itself, a key, a bend handle), `TurnAbout`, `ScaleBy` and `OrbitView`. |
| `viewport.dart` | `pathOverlay` (redrawn) and the new `handleOverlay`, which draws the handle and owns every pointer on the stage. It replaces part 1's click-to-select layer. The tool row has Detach a widget, Onion skin, Shot camera, Front, Side, Top, "Key the camera here" and Room around the frame. |
| `controller.dart` | Adds undo and redo, the view camera, onion skin, detaching, and the edits the handles make (`placeAt`, `movePathKey`, `bend`, `turnTo`, `scaleTo`, `keyShotToView`). |
| `shot_stage.dart` | Adds `viewCamera` (the editor's view camera, never set for a render) and `onion`. The handle gains `view`, `space(id)`, `candidatesAt(point)` and `screenOutline(rect)`. |
| `scene.dart` | Adds `SceneDoc.assign`, which puts a saved state back in place for undo, so the stage keeps its scene object. |
| `tour_driver.dart`, `rebuild_tour.dart` | The scripted runs' shared driver: presses, drags, double clicks, and typing into a field the way the platform's text input does it. Also the rebuild itself, run with `BLAQ_REEL_REBUILD=<folder>`. Part 1's tour now uses the same driver. |
| `studio_app.dart`, `inspector.dart` | Undo and Redo buttons, ⌘Z and ⇧⌘Z, Esc to stop detaching, and keys on the action clip's fields for the script. |

## How each handle behaves

All drag maths reads the camera the stage is drawn with in that frame (the shot's, or the view camera). So the marks sit on what is drawn, and a drag follows the pointer exactly.

- **The 3-axis handle** sits on the selected part (once it has lifted) or on the phone. Its centre is the layer's projected centre (its drawn position, with presets).
  - **Arrows:** X is red. Y is green and points *up* the screen, the direction Y's value falls. Z is blue and points toward the viewer, off the glass. Each is drawn from the centre to a point 80 view-points away in world space, so perspective shortens it when it points at the camera. An arrow seen end on becomes a ring round the centre, with a dot when it points at you.
  - **Dragging an arrow** moves the layer along that one axis. The new value is the point on the axis nearest the ray under the pointer. Wandering off the line changes nothing else, and values land on whole points. With the axis end on, moving up the view means toward the viewer.
  - **Rings** sit across each axis, with the far half drawn fainter. Dragging one turns the layer by the angle the pointer sweeps in the ring's own plane. When the ring is seen nearly edge on, it uses the angle round the centre on the view instead. The result is in whole degrees.
  - **The corner square** sizes the layer by how much nearer to or further from the centre the pointer goes (in hundredths).
  - Every handle drag sets the value at the playhead: it moves the key there, or makes one.
- **Dragging the part itself** at the playhead moves or makes the key there, in the plane through the part that faces the camera.
- **The path** shows only for the selected part:
  - It starts from a dashed ghost of the part's slot. The first key's diamond sits at the slot's centre.
  - It runs through a diamond at each key, with a white dot every tenth of a second. Bunched dots mean slow, spread dots mean fast.
  - A dot marks where the part is now.
  - The picked key's diamond is butter-coloured.
- **Diamonds:** clicking one picks the key and moves the playhead to it, so the handle sits on it, and the Z arrow sets its depth. Dragging one moves that key in 3D in the plane facing the camera, and its time stays.
- **Bend handles:** each key has one out (all keys but the last) and one in (all but the first).
  - A hollow dot is a handle the document doesn't have yet. It sits a third of the way to the next key, where a handle leaves the path unchanged, and dragging it makes it real.
  - A middle key's handles move together, mirrored, so the path stays smooth through it. Alt splits them into separate in and out handles.
  - The first key gets an `out` handle and the last an `in` handle, which is how the step-1 file is written.
- **Onion skin** draws faint live copies of the part every 0.2 s along its path (none next to where it is now). It is added to the stage only in the editor.
- **Detach a widget:** the pointer highlights the app's widget under it. A click lists the widgets there, innermost first (for the transcript: `AppCard`, then `SayItTranscript`). Choosing one makes it a part:
  - it lifts at the playhead, from a first key where it sat;
  - its kind is set from what it draws;
  - it leaves its kind's default (a card leaves a Ghost).

  A widget counts as "the app's own" when its build is in the app's code, meaning the widget it builds was created outside Flutter's package, as the debug build records.
- **The view camera:** dragging empty space (or a layer that isn't selected) orbits a camera that belongs to the editor. The wheel moves it nearer or further.
  - Front, Side and Top are set views. "Shot camera" goes back to the shot's camera, and "Key the camera here" keys the shot camera to the view at the playhead.
  - While the view camera is on, the frame label reads "View camera · not what renders", and the render never sees it.
  - The shot camera itself is keyed on the Camera layer.
- **Undo and Redo:** each drag is one step, however many moves it makes. A drag that ends where it began leaves no step. Inspector drags of the same value in quick succession are one step. Undo puts the saved state back into the same scene object and replays the app if any action clip changed.

When a press lands on several things, it picks in this order: the handle's square and arrows, then bend handles, then diamonds, then rings, then the selected part, then other layers (a click selects one), then empty space (orbit). Diamonds come before rings because the first run showed the problem: a press on a key's diamond inside the rings turned the card 132° instead of moving the key.

## The rebuild by hand

Run it like this:

```bash
cd /Volumes/BlaqSSD/work/code/khumio-bridge/khumio
flutter build macos --debug -t app_reels/editor_main.dart
BLAQ_REEL_ROOT=$PWD BLAQ_REEL_REBUILD=<folder> BLAQ_REEL_TOUR_RENDER=1 BLAQ_REEL_FRAMES=1 BLAQ_REEL_FLOAT=1 \
  build/macos/Build/Products/Debug/khumio.app/Contents/MacOS/khumio
```

It writes `<folder>/say_it-rebuilt.json` (an empty scene like `say_it.json`), edits only that file, writes a picture per step and `rebuild.json`, and quits. The launcher with a watchdog is `/private/tmp/claude-501/-Volumes-BlaqSSD-work-code-Khumio/d6c154db-383c-4c11-a133-df532ecdd4ea/scratchpad/step2p2/rebuild.sh`. The run took about 2½ minutes, including the 37 s render.

The steps (pictures in `part2/`):

| # | Step | Done by |
| --- | --- | --- |
| 01 | The empty scene: the phone selected, its handle on the screen's centre, Z end on | — |
| 02–03 | Camera at 0 s: yaw −40, pitch 24, distance 30, the Target row keyed, then target Y 0.6. At 1.2 s: −22, 8, 22.5, target 0.15, 0.9, and the Cinematic ease | Clicks on the Layers row, a click on the ruler, values typed into the Inspector (double click, words, Return), the Target diamond, the ease chip |
| 04–06 | Detach: hover shows the card; the click offers `AppCard · card` and `SayItTranscript · card`; choosing the transcript makes `part-0`, lifting at 1.2 s and leaving a Ghost | The Detach chip, hovering, clicks |
| 07–09 | At 2.8 s: Y arrow up 110, X −40, Z 170. At 4.4 s: Y 90 more, X 70, Z 60 | Arrow drags (16 moves each), each landing on exactly the value aimed at |
| 10–11 | Side view: the first key's handle out set to y −10, z 120; the middle key's to y −60, z 40 (both were hollow) | The Side chip, bend-handle drags |
| 12 | Front view: the first key's x to 0, the middle key's to 70, the last key's in-handle to −40, 30 | The Front chip, bend-handle drags |
| 13 | Back through the shot camera at 3.2 s: the bent path, the card on it, the handle on the card | The Shot camera chip |
| 14 | Onion skin on | The chip |
| 15–16 | The middle diamond dragged (the key moved to 32, −70, 205), then Undo: the scene equals what it was, byte for byte | A diamond drag, the Undo button |
| 17–18 | The Z ring swept an eighth of a turn (−45°), undone; the square dragged to 1.5×, undone; Redo brings back 1.5×, Undo takes it away again, and the scene equals the one before the handles | Ring and square drags, Undo, Redo |
| 19 | Empty space dragged: the view camera at yaw 71°, pitch 25°, showing the card off the glass and the path from the side; the shot's camera untouched | A drag on empty space |
| 20 | At 1.8 s: + Type, the step-1 words typed in, length 1.8 s (the clip runs 1.8–3.6 s) | Clicks, typing |
| 21–22 | Save; Render: "Rendered: …/say-it-lift-rebuilt.mp4" in 37 s | The Save and Render buttons |

What came out (`rebuild.json`, `say_it-rebuilt.json`):

- **Path:** `[{t 1.2, at [0,0,0], out [0,-10,120]}, {t 2.8, at [-40,-110,170], handle [70,-60,40]}, {t 4.4, at [30,-200,230], in [-40,30,-20]}]`. This is the step-1 path, key for key and handle for handle.
- **Camera:** within 0.0 of step 1's at every one of the 151 frame times.
- **Clip:** `{type, cue speech, text "Fynbos Market R842 …", at 1.8, length 1.8}`. Again the same as step 1.
- **The only addition** is `"kind": "card"`, the kind the editor found. It gives the same Ghost that step 1's default gave.

**The render, compared:**

- `part2/render/frame-diff.txt`: I rendered step 1's own `say_it.json` and the rebuilt scene with this build, and all 150 frames have identical SHA-256.
- `part2/compare/cmp-f000/045/096/140.png`: each puts step 1's frame (left, from `docs/step1/shot/frames/`) next to the rebuilt one (right). Read by eye, the camera, the card's lift and path, the ghost, the shadow and the typed words all match. The rows under the card read "Fynbos Market" and "Kloof Street Café", where the step-1 frames had "Groceries" and "Kloof Street Caf". That is the app's parser fix part 1 already noted, not the editor.

## Review rounds (looking at the pictures)

I did two rounds:

- **Round 1** found the diamond-under-a-ring fault above. I fixed the hit order and made the script read the part again after an undo, because undo puts back a copy of the part.
- **Round 2** checked each item in the brief and found nothing misplaced:

| Check | Result |
| --- | --- |
| Handle on the element's projected centre | It sits on the card's middle at every angle shown: on the glass (07), mid-path (13, 15), turned (17), sized (18), from an orbit (19). On the phone, it sits on the screen's centre (01). |
| Path ends | It starts at the centre of the dashed ghost slot (07, 13) and ends on the last key's diamond. The "now" dot sits on the handle's centre. |
| Arrows point the right way | From the shot camera (yaw −22°), Z (out of the glass) leans right and slightly down. That is what the glass's normal does seen from the camera's left: the component square to the line of sight is (+0.34, −0.13). Straight on (01), Z is end on, toward you. From the orbit (19), Z points away from the glass toward the viewer's side. Rings: about Z a near-circle, about X an upright ellipse, and about Y nearly edge on at pitch 8°. That is right for those views. |

Unit tests (Given-When-Then):

- `test/view_space_test.dart` (10): the projection matches flutter_scene's to under 0.001 px at four cameras; the ray through a drawn point passes through it; the facing plane gives the same point back; `alongLine` reads distance along a line; end on it has no answer; `unitsPerPoint` gives an 80-point handle 80 points long; a part's path point goes to world exactly where `rectToWorld` puts it on a turned phone, and back; z comes toward the camera; turn signs match the stage's own rotation; the phone's axes are right.
- `test/manipulate_test.dart` (15): detaching; Y, X and Z arrow drags making a key at exactly (−40, −110, 170); a wandering pointer changing only its axis; a body drag in the facing plane; a diamond drag keeping its time; a hollow middle handle becoming a mirrored smooth handle that bends the path; Alt splitting; first/last keys getting out/in; a quarter turn on the Z ring keyed as 90° with the card's x pointing where the pointer went; the square doubling the size; undo/redo one step per drag; a still drag leaving no step; undoing a detach; orbit not touching the shot camera until "Key the camera here"; the phone's X arrow keying only X.

## Problems

1. **Diamonds under the rings.** In the first run, pressing a key inside the handle's rings turned the part instead of moving the key. Fixed by the hit order above.
2. **Undo replaces the part objects.** A put-back state is read from JSON, so anything holding a `PartLayer` from before the undo holds a stale copy. The editor holds only ids, so it is unaffected. The script had to read the part again. If something later needs to hold layer objects, `SceneDoc.assign` could keep matching objects by id.
3. **A double click needs a real pause.** Flutter rejects a second tap that comes within 40 ms of the first. The driver waits 90 ms of real time between them.
4. **Values from a drag are whole points and whole degrees.** That is what a hand gives, and the script relies on it to hit exact values. Finer values are still typed in the Inspector.
5. **Onion copies are live copies of the part as it is now**, not as it was at each time. A card whose words change shows today's words at every step. They are drawn only in the editor.
6. **"The app's own widget"** relies on the debug build tracking where widgets are created (it does by default). Without that (a profile build), the editor falls back to names that aren't common Flutter widgets.
7. **The handle measures turns about the layer's own unturned axes** (a "parent" handle). Once a part is already turned on two axes, a ring turns one value, not about the axis as it now looks.

## What's left

- Handles for words over the frame (they are 2D overlays today; only the part and the phone get the handle).
- Bending a handle in depth from the shot camera. Today you go to the Side or Top view for depth; a Z arrow on the picked bend handle would remove that step.
- The shot camera drawn as a frustum while you look through the view camera.
- Snapping (to the slot, to other keys) and a numeric readout next to the pointer during a drag.
- Keyboard nudges for the picked key, and a marquee to pick several keys.
- Shift-drag for finer moves (Alt is taken by splitting handles).
