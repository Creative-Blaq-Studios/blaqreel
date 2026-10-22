# Step 6: export

Date: 2026-10-22. Worktrees: BlaqReel `step6-export` (`/Volumes/BlaqSSD/work/code/blaqreel-s6-export`), Khumio `step6-export` (`/Volumes/BlaqSSD/work/code/khumio-s6-export`). Both have flutter-bridge merged in, with steps 5 and 7.

**Result: done.** This is the owner's Q11 choice (Export A · Formats A), built:

- the finished film;
- each scene as a clip of its own, with a second of handles either side;
- see-through versions (ProRes 4444 `.mov`, VP9 alpha `.webm`);
- the layers apart on request (ground · 3D phone · app · text);
- all four shapes (9:16, 16:9, 1:1, 4:5) from one film, each with framing you can nudge per scene.

The "done when" list:

1. **One export run of the promo wrote all 13 files**: `dart run blaq_reel export app_reels/shots/promo.reel --lock …`. All 13 were made in 56.8 min, each in a launch of its own, one at a time, taking the render lock per file (`export.json`). The files:
   - the film in all four shapes, as MP4s with their sound;
   - three scene clips with 1 s handles;
   - the film see-through, as ProRes 4444 and as WebM alpha;
   - the four layer passes of scene 2 (say-it).
2. **ffprobe checked every file**, as the queue does after each one, and again by hand afterwards:

   | File | Codec | Size | Frames | Length | Pixels | Alpha |
   | --- | --- | --- | --- | --- | --- | --- |
   | `khumio-promo-9x16.mp4` | h264 + aac | 1080×1920 | 900 | 30.00 s | yuv420p | no |
   | `khumio-promo-16x9.mp4` | h264 + aac | 1920×1080 | 900 | 30.00 s | yuv420p | no |
   | `khumio-promo-1x1.mp4` | h264 + aac | 1080×1080 | 900 | 30.00 s | yuv420p | no |
   | `khumio-promo-4x5.mp4` | h264 + aac | 1080×1350 | 900 | 30.00 s | yuv420p | no |
   | `clips/…-01-invite-9x16.mp4` | h264 | 1080×1920 | 360 | 12.00 s (10 s + 2 × 1 s) | yuv420p | no |
   | `clips/…-02-say-it-9x16.mp4` | h264 | 1080×1920 | 420 | 14.00 s (12 s + 2 × 1 s) | yuv420p | no |
   | `clips/…-03-goals-9x16.mp4` | h264 | 1080×1920 | 342 | 11.40 s (9.4 s + 2 × 1 s) | yuv420p | no |
   | `khumio-promo-9x16-alpha.mov` | prores 4444 | 1080×1920 | 900 | 30.00 s | yuva444p12le | **yes** |
   | `khumio-promo-9x16-alpha.webm` | vp9 | 1080×1920 | 900 | 30.00 s | yuv420p + `alpha_mode=1` | **yes** |
   | `layers/…-say-it-9x16-{ground,phone,app,text}.mov` | prores 4444 | 1080×1920 | 420 each | 14.00 s | yuva444p12le | **yes** |

   - ffprobe's own VP9 decoder reports yuv420p. Decoded with `libvpx-vp9`, the alpha is there. `alpha-f400.png` shows frame 400's matte from the ProRes, the matte from the WebM, and the WebM laid on a green it was never drawn on.
3. **I looked at frames of every shape.** The sheets are `film-9x16.jpg`, `film-16x9.jpg`, `film-1x1.jpg` and `film-4x5.jpg`, each of frames 45, 200, 288, 450, 627 and 850.
   - In every shape the title, the phone, the lifted cards, the captions, the push and the morph are whole.
   - Nothing is cut off: each shape keeps the film's whole frame (below).
   - In 16:9, scene 3 is nudged to 112 % (`scene goals scale 112%`). Its phone fills more of the wide frame, and it and its words still clear the edges.
4. **The four layer passes, laid back together, give the normal frame.**
   - I laid the passes of scene 2 over each other, back to front (ground, phone, app, text; straight alpha, "over").
   - I compared them with the say-it clip's own frames, from the PNGs each launch wrote, with no video coding in between.
   - At five frames (0030, 0120, 0200, 0300, 0389) **no pixel is off by more than 1 level in 255**. The mean difference is 0.011, which is the rounding of 8-bit straight alpha (`composite.txt`, `tools/composite.dart`).
   - `layers-f200.jpg` shows ground, phone, app and text (empty at that moment) over a checkerboard, then the composite, then the normal frame.
5. **`blaq_reel repeat` still passes** for the default output, under the lock.
   - `repeat --runs 2`: both launches match on all 900 frames, byte for byte, and on the sound, sample for sample (`repeat.json`). Frame 0 is `99f88eb29c2b`, as in step 4 and the shared pass.
   - The export's 9:16 film, a third launch, matches both on every frame.
   - `repeat --job clip-03-9x16 --runs 2` passes on all 342 frames (`repeat-clip-03.json`). Both runs also match the export's own clip-03, a third launch.
6. **Clips are the film's scenes, exactly.** Comparing the frames' SHA-256:
   - Clip 1's frames 30–305 are the film's frames 0–275, byte for byte.
   - Clip 2's own frames equal the film's on 318 of 342. The 24 that differ are exactly the crossfade, where the film shows scene 1 fading over it.
   - Each clip's first 31 frames are one frame: the head handle holds the scene's first frame.
7. **Tests and analysis.** The whole suite passes: 1,303 tests, 1 skipped. 29 of them are new, in `test/export_test.dart` and `test/editor_export_test.dart`. `dart analyze` is clean on `blaq_reel` and on the Khumio workspace.

Commits are at the end.

## How a shape is framed

Every shape keeps the film's own layout and is drawn at its own pixels (`FrameFit`, `lib/src/export/job.dart`).

- The film is laid out at half its pixels: 540 × 960 points for 1080 × 1920.
- A shape **contains** that frame. The stage grows around it until the shape is filled, so nothing the film's frame holds is cut and nothing shrinks.
- The stage is drawn at that shape's own pixels to a point:

| Shape | Pixels | Stage (points) | Pixels a point |
| --- | --- | --- | --- |
| 9:16 | 1080×1920 | 540 × 960 | 2 |
| 16:9 | 1920×1080 | 1,706.7 × 960 | 1.125 |
| 1:1 | 1080×1080 | 960 × 960 | 1.125 |
| 4:5 | 1080×1350 | 768 × 960 | 1.406 |

- The camera's field of view is vertical. So at the same height the phone is the same size against the frame's height, and a wider shape only shows more at the sides.
- A shape taller than the film (a 9:16 export of a 16:9 film) widens the field of view so the 3D keeps the film's size (`fovScale`; there is a test).
- The points are trimmed by a hair where needed, so the capture (which rounds its pixels up) is exactly the frame, with no half-covered edge column.

**A nudge** (`scene <name> x … y … scale …` under a `format`) is applied **through the camera, not to a picture**:

- the scene's phones' stages sit in a box moved by x and y, on whole pixels, and grown by as much either side, so the frame is still covered to its edges;
- the field of view narrows by the scale;
- the scene's ground stays where it is;
- words over the frame move with the scene and keep their size.

My first version laid a finished picture of the scene on a scale (`FlatTransform`). In a render it lost the app's screens past the top-left quarter of the frame: the engine clips a filtered layer nested in a scaled one (more under Problems). The camera route resamples nothing, so the 3D and the screens stay as sharp as ever.

## What a clip is

`output clips [handles <time>]` gives each scene alone, on its own clock (`FilmStage(solo:)`, `filmStateAt`).

- No join moves it and nothing morphs. That is what an editor needs to make its own transitions.
- It stands on the film's ground (when it has none of its own) and under the film's titles and captions, at the film's time.
- **The head handle holds the scene's first frame**, because a scene has nothing before its own 0 s. Starting its app a second early would also shift the app's own animations against the scene's keys, and then the clip would no longer match the film frame for frame.
- **The tail handle runs the scene on past its end**: its keys held, its app still running.
- Clips are frames only: the film's mix goes under the film MP4s (step 5's `FilmSound.lay`), not under the clips.

## Layers apart

`output layers <ground phone app text> [as prores|webm] [scene <name>]` draws each layer alone, see-through (`FilmStage(layers:)`, `ShotStage(layers:)`, `Stage3D(hideScene:, hideLive:)`):

| Layer | What it holds |
| --- | --- |
| `ground` | The film's ground and the scene's |
| `phone` | The flutter_scene phone: body, glass and its soft shadow |
| `app` | The live screens, the lifted parts and their shadows, the ghosts, the morphs |
| `text` | Titles, the scene's words and step 5's captions |

- The layers left out **still lay out, run and paint**, under a clip to nothing (`PaintHidden`, `lib/src/stage3d/paint_hidden.dart`).
  - That matters: the screen's repaint boundary is read back for the patch under a lifted card, and a boundary that never paints cannot be read.
  - So everything the drawn layer depends on happens exactly as in the full frame. The test checks that a hidden child's boundary paints and reads back while none of its pixels show.
- With `scene <name>`, the passes cover that scene's clip (its frames, handles and all), so they lay straight over the clip. Without it, they cover the whole film.
- `scene` on the layers line is the one word I added to my part of the grammar. The parser warns on a name that is no scene's.

## The plan, the queue, the command

**The plan.** `planExport` (`lib/src/export/plan.dart`) turns the export block into one `ExportJob` per file.

- `output film` makes one per shape.
- Clips, alpha and layers are made in the **first** shape.
- With no `format`, the film keeps its own frame and the file keeps its old name. With no `output`, it is the film alone.
- Files go to `app_reels/out/export/<film>/`.
- A job is pure Dart (`job.dart`): its frame, its film frames, its head, its codec, its layers, its framing and its quality (draft is x264 `veryfast` crf 23).

**The render.** `ShotApp` reads `BLAQ_REEL_JOB=<job.json>`. It warms up over the job's frames only, then renders them:

- writing the first frame `head` extra times;
- capturing at the shape's pixels a point, with straight alpha when see-through;
- encoding with the job's codec;
- laying the sound under film MP4s.

The other settings:

- `BLAQ_REEL_PLAN` writes the plan and quits.
- `BLAQ_REEL_FRAMES=<n,n,…>` keeps only those frames as PNGs, for checks.
- Each file gets `<file>.report.json` (every frame's SHA-256, as before) and `.job.json`, `.log.txt` and `.stdout.txt` beside it.

**The queue.** `ExportQueue` (`queue.dart`) is shared by the command line and the editor.

- It launches the built app once per job, one after another, and reads each launch's progress (`frame n of N`).
- It checks each file with ffprobe: size, frame count, length and alpha (`ClipProbe.problems`).
- **It takes the render lock per file**, with `mkdir`, and gives it up between files, so other renders get their turn.

**The commands:**

- `blaq_reel export <film.reel> [--list] [--only id,id] [--out …] [--lock …]` prints the files, makes them and writes `export.json`.
- `blaq_reel repeat <film.reel> --job <id>` checks any one export file across launches.

## The editor

All of this is in the Mac editor. The pictures in `tour/` come from a scripted run with real input: `BLAQ_REEL_EXPORT_TOUR=<folder>`, `lib/src/editor/studio/export_tour.dart`.

**The Export row in Layers opens an editable Inspector** (`export_panel.dart`). Every change is one undo step, written into the script's `export` block. It has:

- **Shapes**: the four, toggled.
- **See it in**: Film, 9:16, 16:9, 1:1, 4:5. The viewport shows the film in that shape, with its nudges, drawn through the same `FilmStage` as the export (`tour/03`–`06`).
- **The nudge of the scene being edited, in the shape seen**: x, y (in the frame's points) and size, with Reset (`tour/07`). There, say-it is moved −120 and grown to 115 % in 16:9, mid-scene, and the script gained `scene say-it x -120 scale 115%`.
- **Outputs**: film, scene clips (with their handles), see-through ProRes, see-through WebM, layers apart (which layers, of which scene, which codec).
- **Quality**.

**Export (top bar, or Export … in the Inspector) opens the dialog:**

- It lists every file the export writes: its words, its path and its frames, each with a tick box (`tour/08`).
- **Export N files** saves the film and runs the ticked ones through the queue, one launch at a time: each row has its state, a progress bar and its percentage, and Stop is offered (`tour/10`).
- When a file is written, its row shows what ffprobe read: "✓ written · prores 1080×1920, 420 frames, 14.00 s, yuva444p12le (alpha), 23.6 MB · 209 s" (`tour/11`).
- Open folder shows them. The dialog honours `BLAQ_REEL_RENDER_LOCK` too.

In the tour, every file but one was unticked by hand and the text layer of say-it was run (`export-tour.json`).

## Problems

1. **My first two export runs ignored the render lock.** `Directory.createSync` succeeds on a folder that is already there, so the queue never waited.
   - The smoke test, the first tour and part of a first full run rendered while another step held the lock. The coordinator caught it.
   - Fixed in `59b482c`: the queue takes the lock with `mkdir` (with a test that it waits), and the planning launch takes it too.
   - Those outputs were all thrown away. The files above come from one later run that took turns properly.
2. **A filtered layer nested in a scaled one is clipped in a render.**
   - The first framing laid the scene's picture on a scale through `FlatTransform`, which draws its child at a whole multiple of its size. The live layers inside, each a `FlatTransform` of their own, came out clipped to the top-left quarter of the frame in a render's `toImage`. The phone's screen went black past it, and the words were cut mid-line. In the editor's on-screen preview it looked right.
   - Framing now goes through the camera, so that case no longer arises.
   - **But a zoom-through join scales a scene's layer the same way** (oversampled ×2 once its scale passes 1). It may show the same fault in a render. The promo has no zoom-through, so I did not test one; it is worth a render before any film uses one.
   - Tested and fixed in the look fixes (`docs/fresh/look-fix.md`): it did black out the zoomed phone's screen, and a zoom-through into a scene with parts failed outright (`a scene never found its parts`), because the next scene starts at opacity 0 and an `Opacity` of 0 never paints it. The zoom is now the camera's, and a scene at opacity 0 is still painted.
3. **Clips are frames only.** The film's sound goes under the film MP4s. A clip's share of the mix (and a silent second at its head) could be cut from `<film>.sound.wav`; that is left for later.
4. **Clips, see-through films and layers are made in the first shape only.** The grammar has no per-output shape. Another shape's clips need its shape listed first.
5. **The editor's handles in a nudged preview.** Outlines and handles over a nudged scene in the preview are drawn where the scene would be without its nudge (the stage's box is moved under them). Picking works on the scene as edited.
6. **Speed.** On this loaded machine (load average 16–60):
   - a 900-frame film took 190–394 s;
   - the ProRes see-through took 319 s (590 MB);
   - the VP9 alpha took 1,159 s, because libvpx-vp9 is slow at 1080×1920;
   - a 420-frame layer took about 115 s.
   - Hashing every frame (for repeat) is a large part of each frame's time under load.
7. **Not changed.** The step-4 caveat holds: byte-for-byte repeats are on this machine and display.

## Files

| Path | What |
| --- | --- |
| `blaq_reel/lib/src/export/job.dart` | `ExportJob`, `FrameFit`, `SceneFraming` (pure Dart) |
| `blaq_reel/lib/src/export/plan.dart` | `planExport`, `fitOf`, `framingOf`, `exportFolder` |
| `blaq_reel/lib/src/export/queue.dart` | `ExportQueue`, `JobRun`, `ClipProbe`, `planWithApp` |
| `blaq_reel/lib/export.dart` | The library |
| `blaq_reel/lib/cli/export_command.dart`, `repeat.dart` | `blaq_reel export`; `repeat --job` |
| `blaq_reel/lib/src/doc/export.dart`, `doc/scene_script.dart`, `script/{schema,parser}.dart` | `output layers … scene` (my sections) |
| `blaq_reel/lib/src/shot/shot_app.dart` | Jobs and plans in the render; head handles; PNG frames by number |
| `blaq_reel/lib/src/shot/film_stage.dart` | Frame size, a scene alone, layers, framing through the camera, `filmStateAt`, `framingBox` |
| `blaq_reel/lib/src/shot/shot_stage.dart`, `stage3d/stage.dart`, `stage3d/paint_hidden.dart` | Layers drawn alone; the field of view's scale |
| `blaq_reel/lib/src/editor/studio/export_panel.dart`, `export_tour.dart`, `controller.dart` (Export section), `studio_app.dart` | The Inspector, the dialog, the preview, the tour |
| `blaq_reel/test/export_test.dart`, `editor_export_test.dart` | New tests |
| `docs/scene-script.md` | The Export section |
| `khumio/app_reels/shots/promo.reel` | The promo's export block |
| `docs/step6/` | This report; `export.json`; the sheets; `alpha-f400.png`; `layers-f200.jpg`; `composite.txt` and `tools/composite.dart`; `repeat*.json`; `tour/` and `export-tour.json`; `promo.reel`; `khumio-promo-16x9.mp4` |

The 13 files themselves are in Khumio's `app_reels/out/export/khumio-promo/`, which git ignores.

To run them again:

```bash
cd /Volumes/BlaqSSD/work/code/khumio-s6-export/khumio
flutter build macos --debug -t app_reels/editor_main.dart
dart run blaq_reel export app_reels/shots/promo.reel --list
dart run blaq_reel export app_reels/shots/promo.reel --lock /Volumes/BlaqSSD/work/code/.blaqreel-render-lock
dart run blaq_reel repeat app_reels/shots/promo.reel --runs 2 --job clip-03-9x16   # under the lock
```

## Commits

The hashes are listed in the reply that hands this report over (this file is part of the last commit). Nothing is pushed. Khumio's `pubspec_overrides.yaml` stays local.
