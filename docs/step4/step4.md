# Step 4: films of scenes, joins, the film level and morphs

Date: 2026-10-21. Worktrees: BlaqReel `flutter-bridge` (`/Volumes/BlaqSSD/work/code/blaqreel-bridge`), Khumio `flutter-bridge` (`/Volumes/BlaqSSD/work/code/khumio-bridge`).

**Result: done.** These are the owner's Q7 and Q8 choices, built:

- **Q7:** a video is scenes, each with its own clock from 0 s, several phones and its own words and ground. Grounds can be swapped at render time. Scenes join by a cut, a crossfade, a push or a zoom-through.
- **Q8:** a film level above the scenes, on the film's own clock, for titles and the ground (music has its lane, played in step 5). An element in two neighbouring scenes **morphs** across the join, Magic Move style.

The "done when" list:

1. **A three-scene, 30-second Khumio promo, built in the editor** by a scripted run with real input (29 pictures in `tour/`, what it found in `film-tour.json`):
   - scene 1 Invite (its invite card);
   - scene 2 Say it (the transcript lifts and types, as in step 1, 2.8 s later);
   - scene 3 Goals;
   - the invite card morphs into scene 2's hero spot;
   - a title spans scenes 1 and 2 on the film level;
   - one crossfade (with the morph) and one push;
   - a ground of its own for each scene, and one for the film.
2. **Saved as `khumio/app_reels/shots/promo.reel`** (copy here: `promo.reel`).
3. **Rendered to one MP4 on the frame clock**: `khumio-promo.mp4` (900 frames, 1080×1920, 30 fps).
   - The tour pressed the editor's own Render button, which rendered in 141 s.
   - The copy here is a render from the final build, in 99 s, warm-up included. Its frames are byte-identical to the repeat runs'.
4. **`dart run blaq_reel repeat app_reels/shots/promo.reel --runs 4` passes.**
   - All 4 launches match on every one of 900 frames, byte for byte (`repeat.json`).
   - A fifth launch (the final render) matches too.
   - Getting there took three fixes, under Repeats below. The last was that **a render's frames depended on which display its window opened on.**
5. **The morph is exact.** It starts on the card's slot (progress 0 on the join's first frame) and ends exactly on the hero card's spot (progress 1 on its last). On the frame after, scene 2 draws its own card 0.0 points from where the morph left it.
6. **Tests and analysis.** 1,227 tests pass, 34 of them new. `dart analyze` is clean on `blaq_reel` and on the Khumio workspace.

Commits are at the end.

## The document

### A film

`FilmDoc` (`blaq_reel/lib/src/doc/film.dart`) holds:

| Piece | What it is |
| --- | --- |
| `scenes` | `SceneDoc`s in order. Each keeps its own clock from 0 s; the film gives them all its size and fps. |
| `joins` | `SceneJoin`s (`join.dart`, pure Dart), one fewer than the scenes: `kind` (cut, crossfade, push, zoom-through), `length` (how long the two scenes overlap), `way` (push: left, right, up, down) and `ease`. |
| `titles` | `TextLayer`s on the film level. Their `shows`, keys and presets are on the film's clock. Ids are `title-<n>`. |
| `grounds` | `FilmGround`s: a ground and when it covers (film seconds). They show behind every scene that has no ground of its own. |
| `music` | `MusicClip`s (file, from, to). This is the slot for step 5: read, written and shown, not yet heard. |
| `isFilm` | False for a lone scene's file, which stays a scene's file when written. |

**Timing, in frames, so every scene's own frames stay on its own grid:**

- Scene i + 1 starts on `startFrame(i) + frames(i) − joinFrames(i)`.
- A join's frames are its length in frames. They never exceed what either scene can give.
- Through join j, both scenes show, each at its own time. The join's progress runs from 0 on the first shared frame to 1 on the last.

The promo comes out as: invite 0–10 s, say-it 9.2–21.2 s, goals 20.6–30 s; 900 frames.

### A scene

`SceneDoc` gained:

- **Several phones.** `phones`, back to front; `phone` is still the first, so step 1–3 code is unchanged.
  - Each `PartLayer` names its phone. Parts are kept in their phones' order, which is the order the script writes them.
  - `SceneDoc.view(phone)` is the scene as one phone draws it. It shares every layer with the scene, so an edit to one is an edit to both.
- **An optional ground.** `ground` is a `Backdrop` (`backdrop.dart`): one colour, a gradient top to bottom, a picture filling the frame, or none.
  - Left out, a scene in a film stands on the film's ground.
  - The step-2 `background` still reads.
- **A morph name per part.** `PartLayer.morph`.

### The moment

`evaluateFilm(film, t)` (`film_evaluate.dart`, pure) returns:

- the scenes showing, back to front, each with its own time and how the join moves it: opacity, a move in frame widths, a scale;
- the film's ground;
- the titles;
- the morphs in flight, each with its eased progress;
- for each scene, the parts a morph is carrying.

What each join does, with `e` the eased progress:

| Join | The scene before | The scene after |
| --- | --- | --- |
| crossfade | on top, opacity 1 − e | underneath, as drawn |
| push | moves `way × e` | moves `way × (e − 1)`, a frame behind it |
| zoom-through | on top, grows to 1 + 0.9e² and fades out over e 0.3–0.8 | grows from 0.72 to 1 and fades in over e 0.1–0.6 |

Since the look fixes (`docs/fresh/look-fix.md`), a crossfade also draws both scenes through one camera (`SceneShow.camera`), each value eased from the scene before's camera at its moment to the scene after's at its own, so the two phones lie on each other and only the screens and grounds dissolve. A zoom-through's growing is drawn by each scene's camera (its field of view's tangent divided by the scale, its words moved and sized with it), not by scaling the scene's picture, and a scene at opacity 0 is still painted, so the next scene's parts are found while it is still invisible.

`evaluate(scene, t, carried: …)` is unchanged otherwise. A carried part's slot shows what it leaves (its ghost, gap, and so on), and its own copy is not drawn.

## The script

The grammar grew in `ReelSchema` (`schema.dart`), so the parser, the writer, autocomplete, hover, quick fixes, the language server and the VS Code grammar all have it at once. `docs/scene-script.md` has the reference. Here is the promo as the editor saved it (abridged):

```
film "khumio-promo"
  size 1080×1920
  fps 30
  ground #F4F1EA #E4DED2

  title "Share a wallet. Then just say it."
    shows from 0.8s to 13.6s
    at 0s y 410
    rise in at 0.8s for 0.6s
    fade out at 13s for 0.5s

  scene "invite" 10s
    ground #FFF6DC #FFE3A3

    camera
      at 0s turn 28° tilt 14° distance 31 fov 35° aim x 0 aim y 0.3 ease cinematic
      …

    phone invite
      part AppCard
        kind card
        morph appcard
        at 0s move 0 0 0

  crossfade for 0.8s

  scene "say-it" 12s
    ground #E9ECF1 #CDD2DB
    …
    phone say-it-live
      part SayItTranscript
        …

    phone invite
      hidden

      part AppCard
        kind card
        morph appcard
        at 0s move 0 0 300
        at 0s scale 175%
        at 1.8s move 0 0 300
        at 2.8s move 0 -1500 300 ease cinematic

  push left for 0.6s

  scene "goals" 9.4s
    ground #E6F4EC #C5E4D3
    …
```

### What is new

| Where | Line |
| --- | --- |
| The file | `film "<name>"` in place of `scene …` |
| Under `film` | `size`, `fps`; `ground <colours> [from …] [to …]`; `ground image "<path>" […]`; `title "<words>"` (its lines are a `text`'s); `music "<file>" [from …] [to …]`; `scene "<name>" <length>` |
| Between two scenes | `crossfade for <time>`; `push left\|right\|up\|down for <time>`; `zoom-through for <time>`; `cut`. Each takes `[ease …]`. A cut is also what no join line means, so the writer leaves it out. |
| Under `scene` | `ground image "<path>"`. Several `phone` lines; the first is `phone`, the next `phone-1`, and `id` names one otherwise. |
| Under `part` | `morph <name>` |

### What the parser says

- `A join goes between two scenes: there is no scene before this one.` (and "…after this one")
- `Two joins in a row (the other is on line 5): a join goes between two scenes.`
- `Two scenes are called “a” (the other is on line 2): give each its own name.`
- `In a film every scene has the film's size: write it under film, not here.`
- `There is a “ground” line here already (line 4): a scene stands on one ground.`
- `Unknown “crosfade” in the film. Did you mean crossfade?`, with its quick fix.
- Warnings: `No part in the scene before or after morphs as “lonely”: …`; `A join this short is a cut: …`

Autocomplete under `film` offers scene, title, music, the four joins, ground and ground image. After `push ` it offers the four ways, and under a part, `morph`.

**Targets.** Every line now points at its scene: `ScriptTarget.scene`, -1 for the film level. Clicking a line in scene 2 switches the editor to scene 2. A join's line selects the join, a title's line the title, a ground's line the ground.

### JSON

The film JSON (`"format": 3`) holds `scenes` (each a scene's format-2 JSON, with `phones`, `phone` and `morph` where used), `joins`, `titles`, `grounds` and `music`. `FilmDoc.load` reads a `.reel` (film or scene) or any JSON (a film's, or any scene's as a film of one). `SceneDoc.load` still reads scenes and says plainly when handed a film.

## The editor

All of this is in the Mac editor (`blaq_reel/lib/src/editor/studio/`); the pictures are in `tour/`.

- **The scene strip** (`film_panels.dart`, `SceneStrip`), along the top:
  - The film's name: double-click to rename.
  - A card per scene: its number, name, length, screens and a swatch of its ground. Click edits that scene; double-click renames it.
  - Between each pair, the join as a chip: `⨯ Crossfade 0.8s ⇄1`. A click opens it in the Inspector.
  - ◀ ▶ move the scene; Duplicate (the copy morphs with nothing yet); Remove.
  - + Scene lists the kit's screens. Adding a second scene to a lone scene's file makes it a film.
- **The film level in the timeline** (`FilmTimeline`), above the scene's own lanes:
  - A film ruler and playhead. Dragging it moves through the film: the scene showing becomes the one edited, and through a join the one edited stays.
  - Lanes for Titles, Ground and Music.
    - Title clips can be moved, and stretched by either edge, across scene boundaries. They snap to a scene's start or end within 8 points (⌘ for free).
    - The Ground lane reads "swappable at render".
    - The Music lane says it is kept for step 5.
  - The scenes laid end to end on the film's clock. Each block carries its own ruler from 0 s. Each join sits over the overlap with its mark (⨯, →, ◎, and ⇄ when a morph crosses it).
- **Layers.** A Film level group (titles, Film ground, Music) sits above the scene's group (Ground, Camera, words, then each phone with its parts). + Title, + Text and + Phone add to them.
- **The Inspector:**
  - **A scene's Ground row:** the scene's length and the ground picker. The picker offers the film's ground, None, eight swatches, colours typed in, or a picture from `app_reels/media` or `app_reels/grounds`.
  - **The Film ground row:** the same picker, and how to swap grounds at render time.
  - **A join:** its kind, overlap (in seconds and shared frames), push way and ease; Preview the join (the playhead goes to its middle); the morphs across it, each with Unpair; and an offer to pair any part that is on the same screen in both scenes.
  - **A title:** its words, its span on the film's clock with the scenes it covers, then the usual values, ease and presets, keyed on the film's clock.
  - **A part:** a Morph section. It shows what the part is paired with, and the parts of the next and the last scene to pair it with (one click).
- **The viewport draws the film**, not one scene (`FilmStage`). Scrubbing into a join shows both scenes, the join and the morph in flight (`tour/24`–`27`).
  - The handles, paths and picking act on the scene being edited, through `LiveSceneHandle`.
  - Detaching works on any phone; the front one is tried first.
- **The exact frame:**
  - Letting go of the playhead replays the apps on the frame clock, as before. It now starts from the start of the earliest scene showing then, so through a join both scenes play their own clocks.
  - Only the scenes showing then are mounted.
  - Play runs on the film's clock, through the joins.

## How morphs pair and fly

- **Pairing is by a shared name.**
  - A part with `morph appcard` in scene j flies into the part with `morph appcard` in scene j + 1, across join j. Each partner is taken once, and a cut has no frames to fly in.
  - The editor's Morph section and the join's offers set both names at once. The name comes from the part's name, made unique.
  - `FilmDoc.pairable(j)` finds the same widget, at the same match, on the same screen in both scenes. That is what the join offers to pair.
- **The flight** (`film_stage.dart`):
  1. Each scene's stage reports where the part's slot-sized box is drawn right now, at its pose through its camera, as four corners in the stage's points (`ShotStageHandle.quad`). This works even while the scene does not draw the part.
  2. Each corner is moved as its scene is moved by the join (the push's shift; a zoom's scale is drawn by the scene's camera, so its corners have it already).
  3. The flying corners are the two sets mixed by the eased progress, corner by corner.
  4. The part's live copy is laid on those corners by a homography (`boxOntoQuad`, with a test that every corner lands to 1e-9). Drawing goes through `FlatTransform`, so its pixels repeat.
  5. The partner's copy is drawn underneath, and the part's own copy fades off it. They are the same widget here, so only a difference between the two would show.
- **What the scenes do meanwhile.** Both scenes mark the pair as carried. The slot in scene 1 shows what the card leaves (a ghost), and scene 2's card is not drawn until the hand-over.
- **Why it is exact.** Progress is 0 on the first shared frame and 1 on the last. So the flight starts exactly where the card sits in scene 1 and ends exactly where scene 2 has it. The next frame, scene 2 draws the card itself in the same place.

From the render's report (`render/khumio-promo.report.json`, `checks`):

| Frame | Progress | Card's top-left (stage points, 540 × 960) |
| --- | --- | --- |
| 275 | (before the join) | on its slot: 153.34, 439.43 |
| 276 | 0 | from scene 1's slot: 153.32, 439.45 (the camera is still easing in) |
| 288 | 0.574 | between the two |
| 299 | 1 | scene 2's hero spot: 34.87, 397.59, 470 points wide |
| 300 | (after) | scene 2's own card: 34.87, 397.59; 0.0 points from frame 299's |

## Rendering

- `ShotApp` now renders a `FilmDoc`; a lone scene is a film of one.
- For each frame:
  1. The scenes' actions due then are acted out, each scene at its own time.
  2. The clock steps.
  3. A scene first shown on that frame is mounted, found and read (its parts and grounds) before the frame is captured, then acted on again.
- A scene is let go once it has ended.
- **Each phone of each mounted scene gets a 3D stage of its own** (`Stage3DPool`), made the first time it is asked for. A remounted scene gets fresh ones, so the stage it replaces (released at the end of the frame) cannot move its phone.
- **Layers, back to front:**
  1. the film's ground;
  2. each scene as a layer: its ground, then a `ShotStage` per phone;
  3. the morphs;
  4. the titles.
- **A join's move is applied through `FlatTransform`**, like every tilted layer, so its pixels repeat between launches. A crossfade's opacity is a plain `Opacity`. (A zoom-through's scale was a `FlatTransform` too, until a render showed the zoomed phone's screen black: it is the camera's now.)
- **Grounds can be swapped at render time.** `BLAQ_REEL_GROUNDS="film=#FFD97A #FFF3D1;goals=image \"media/wash.png\""` replaces the film's ground (one ground for the whole film) or a scene's, for that launch. The grounds swapped are written into the report.
- The report gained `scenes` (where each starts), `joins` (frames and morphs), and per frame the scenes shown, their times and join moves, the carried parts, each part's corners, and each morph's two ends.

## Results

### The scripted run

`BLAQ_REEL_FILM_TOUR=<folder>` (`film_tour.dart`) starts from a seed of one scene: the Invite screen on its phone, an empty camera, nothing else. It saves to `app_reels/shots/promo.reel`.

- **Input:** real pointer presses, drags and double clicks through the gesture binding. Words are typed as the platform's text input sends them, as in steps 2 and 3.
- **Output:** a picture per step in `tour/` and `film-tour.json`.

The run took about 20 minutes, most of it the exact-frame replays after each move of the playhead.

| # | Step | Done by |
| --- | --- | --- |
| 01 | The seed: a lone scene | — |
| 02 | Scene 1 stands on Butter | Ground row, a swatch |
| 03 | Its camera at 0 s, 3.5 s and 10 s: turn, tilt, distance and aim, two keys Cinematic | Ruler clicks, values typed into the Inspector, row diamonds, ease chips |
| 04–05 | The invite card detached (the offer lists `AppCard · card`) | Detach, hover, clicks |
| 06–07 | + Scene, `say-it-live`; the card double-clicked and renamed `say-it`; the film named `khumio-promo`; 12 s; Cool grey | Strip, typing, the Ground row |
| 08 | Its camera: straight on at 0 s, held to 2.4 s, the step-1 angle at 4 s | Inspector |
| 09–10 | The transcript detached at 4 s; keys at 5.6 s and 7.2 s; the Type clip at 4.6 s for 1.8 s; its three bends typed onto the ends of their lines in the Script pane | Inspector, + Type, the Script pane |
| 11–13 | + Phone, `invite`; its card detached (the front phone is tried first); the phone hidden; the card's hero spot (z 300, 175 %), held, then flown off up | Layers, the eye, Inspector |
| 14–15 | + Scene, `goals`; 9.4 s; Mint; camera; the lead goal card detached at 1.6 s and lifted with a Spring; a bend typed in; words "Goals you reach together." with Rise in | All of the above |
| 16–17 | Join 1: Crossfade (0.8 s). Join 2: Push, 0.6 s, left | Join chips, kind chips, the overlap typed |
| 18–19 | Film ground: Paper. A title at 0.8 s; its words typed; its right edge dragged from 4.8 s to **13.6 s, across the boundary at 9.2 s** | Layers, the film ruler, + Title, the title clip's edge |
| 20 | Fade out dropped on the title at 13 s | Film ruler, the preset |
| 21–22 | Scene 1's card picked; its Morph section offers scene 2's parts; `AppCard (part-1)` chosen: both are `morph appcard` | The strip, Layers, the Morph section |
| 23–27 | Preview the join, then the film ruler clicked at four points across it: the scene behind, the card in flight at 0, 0.19, 0.84 and 1 | Join inspector, the film ruler |
| 28 | Mid-push at 20.85 s | The film ruler |
| 29 | Save: the file read back is the film edited (`savedEqualsEdited: true`); 900 frames, 30.0 s | Save |
| 30–31 | Render, in its own launch: "Rendered: …/khumio-promo.mp4" in 141 s | Render |

### The render

`khumio-promo.mp4` is the whole film. The contact sheets were made from it:

- `contact-film.png`: the film from its first frame to its last.
- `contact-morph.png`: frames 275, 276, 279, 282, 285, 288, 291, 294, 297, 299, 300, 330, 360 and 400, which is the crossfade with the morph and the hero card flying off.
- `contact-push.png`: frames 540, 600, 617, 618, 621, 624, 627, 630, 633, 635, 636, 660, 760 and 899, which is the push and scene 3.

### Repeats

The first `blaq_reel repeat --runs 4` failed: three different results among four launches. I found three causes and fixed each.

1. **A join remounted its scene.**
   - On a join's first moving frame, the scene's layer was wrapped in a new `FlatTransform` (for a push) or `Opacity` (for a crossfade). That changed the widget at that spot, so Flutter mounted the whole scene again, mid-join: its apps, its found parts, its copies.
   - One launch in four differed on frame 619 (the push's second frame), in the lifted transcript's words as it slid out.
   - **Fix:** the scene's layer has a GlobalKey, so it is moved into the wrapper, not made again.
2. **A join moved a scene by a fraction of a pixel.**
   - A push's shift is now rounded to whole pixels of the render (`onPixels`), so the scene's own layers keep the pixel grid they have when still.
3. **A render's frames depended on the display its window opened on.**
   - This machine has two displays (LS27C31x at 75 Hz and LS27D300G at 100 Hz).
   - A render's window opened on the one with the keyboard focus. On one display every frame came out one way (frame 0 `99f88eb29c2b`), on the other another way (`fb400bbf0bfa`). The difference is one level of 255, in a dither-like pattern across the ground's gradient and on soft edges of the screen. Flat grounds came out the same on both.
   - One launch in a run that changed display part-way ("metrics" events at step 598) differed from frame 599 to the end.
   - **The proof:** the small case, with the window pinned (`BLAQ_REEL_SCREEN`), gave `99f88eb29c2b` twice on display 0 and `fb400bbf0bfa` twice on display 1.
   - **Fix (Khumio's runner, `MainFlutterWindow.swift`):**
     - A render's window always opens on the first display, the one with the menu bar; `BLAQ_REEL_SCREEN=<n>` picks another.
     - The window has a fixed sRGB colour space.
     - The render prints which display it is on.
   - The render's report now lists `displayChanged`, and the log warns if the window's display changes during a render.
   - **Not found:** why the display changes the pixels, even of an offscreen `toImage`. Setting the window's colour space alone did not remove it.
   - **What this means:** step 3's "same machine" caveat really means the same machine and the same display.

How the causes were found, in order:

- Raw PNGs of four launches (written only for this, then deleted) put the frame-0 difference on the ground and soft edges.
- The same scene run lone, without its part, and with its patch colour given narrowed it down.
- Swapping in flat grounds at render time (`BLAQ_REEL_GROUNDS`, which `repeat` now passes through): 10 of 10 launches matched at frame 0.
- The window's display, chosen by hand, decided the result every time.
- Step 3's `say_it.reel` still repeats through the new renderer (4 of 4), and its frame 0 is still step 3's `476c999478a2`. A lone scene renders byte for byte as before.

### Tests

The whole suite passes: 1,227 tests. The new ones are Given-When-Then.

- **`test/film_test.dart` (22):**
  - timing: the start frames, a join longer than a scene, a cut;
  - what shows: the frame before a join; the crossfade's first and last frames, with the morph exactly at 0 and 1 and the carried parts; the push a frame apart; the zoom-through; the title on the film's clock; grounds and the render-time swap;
  - morphs offered and paired;
  - the promo's script and JSON round trip, and the same moments every 7th frame;
  - a lone scene stays a scene, and a film can't be read as a lone scene;
  - notes kept on save;
  - the parser's film messages and quick fix; autocomplete under film, after push, and under a part; what each film line points at;
  - **200 random films** (1–3 random scenes each, several phones, morph names, picture grounds, joins of every kind, titles, grounds, music) written and read back to the same film and the same text, with every moment the same to the last bit at three times and at every join's first and last shared frame.
- **`test/editor_film_test.dart` (12):**
  - scenes added (a lone scene's file becoming a film), duplicated, renamed, moved and removed, with undo putting each back exactly;
  - the film's playhead choosing the scene edited, through a join;
  - joins set (a cut keeps no length);
  - grounds per scene and for the film;
  - a title added, stretched across a boundary and moved;
  - a morph paired and unpaired;
  - a second phone and a widget detached from it;
  - script lines selecting a join, a title, and a part in another scene;
  - typing into the film's script, undone;
  - `boxOntoQuad` landing each corner to 1e-9;
  - a join's move on whole pixels.
- `test/scene_script_test.dart`'s random scenes can now also use a film's fields.
- The VS Code grammar was written again from the schema.

## Review rounds

I looked at the renders over three rounds.

**Round 1** was a first render of a hand-written draft, and the first full tour with its render. It found three faults:

1. The hero spot was barely bigger than the slot. I moved it to z 300 at 175 %, which makes it 470 of 540 points wide and centred.
2. **Lifted cards drew far taller than their slot.** A part's copy is laid out in a box taller than its slot, so that growing text has room. `AppCard` fills the height it is given, so it grew to the whole box (a white block under the invite code and the goal card). The copy now gets unbounded height and is its own height, as on the screen. The transcript, which never filled its box, draws as before.
3. **The hero card's exit to y −900 left its edge in frame** (a white band at the top of frames 560–618). It now goes to −1500.

The tour itself also turned up two editor faults:

- The tour driver measured a widget without the viewport's scale, so it clicked beside the scaled detach menu. It now maps both corners.
- The film lanes overflowed by 4 points, and a join's mark hid the next scene's name. Both are fixed.

**Round 2** checked the frames around each join and the morph:

| Check | Result |
| --- | --- |
| Start on its slot | Frame 276 is the card exactly where it sat (on the screen, inside the phone), with scene 2 underneath at opacity 1 and scene 1 fully over it |
| The flight | It grows smoothly along the eased progress (279–297) while scene 1 fades out over scene 2. The flying card covers its own slot for most of the way, so the ghost it leaves there barely shows. |
| End on its spot | Frame 299 and frame 300 (scene 2 alone, drawing its own card) are the same card in the same place: 0.0 points apart in the report |
| Push | 618 is the push's first frame, the same as 617. 621–633 carry both scenes left by the same eased amount, a frame width apart: scene 3 enters from the right, and its ground travels with it. 636 is scene 3 alone. |
| Title | Rises in at 0.8 s, stays up through the crossfade, fades out at 13–13.5 s. It clears the phone. |
| Grounds | Butter, Cool grey and Mint, each travelling with its scene through the joins |

**Round 3** checked the whole film's sheet (`contact-film.png`, from the final render). It found nothing misplaced:

- the camera moves;
- the typing in scene 2 ("Fynbos Mark|" at 4.8 s);
- the goal card's lift with its shadow;
- the words in scene 3;
- the last frame.

## Problems

1. **Renders repeat only on one display** (see Repeats). Renders now always open on the first display. Moving the window during a render, or rearranging the displays, is logged as a warning in the report (`displayChanged`).
2. **A scene's first frame can show a part's copy one frame stale.** It happens on the frame the scene mounts mid-film (frame 276, the transcript's copy against the screen). The copy is not drawn then (the transcript lifts at 4 s), so nothing shows, but the report's `same` check reads false there once.
3. **Phones of one scene do not hide each other in depth.** Each phone is its own 3D stage, layered back to front. Phones side by side are right, but a lifted part from a back phone cannot pass in front of a front phone.
4. **The host's seams are shared.** Two scenes showing at once that both type into the same seam (`speech`) would each tell it their words. In the promo only Say it types, so this does not arise.
5. **Replays get longer with films.** Letting go of the playhead replays from the start of the earliest scene showing. Inside a join that means both scenes' worth: about 300 frames for scene 2's first second. The tour's 20 minutes are mostly these replays.
6. **Editing during a join's preview.** The handles act on the scene being edited, drawn moved by the join. The 3-axis handle of a carried part shows on the flying copy's spot, not its own.
7. **A morph flies its corners in a straight line**, eased. An arc, or matching corner radii, is a later refinement. Each copy keeps its own look (opacity, tint, blur, corners) rather than mixing them.
8. **The editor's window needs room.** The film lanes and the strip take about 200 points. The tour ran at 1800 × 1030; at the default 1600 × 960 the viewport is small.
9. **This FFmpeg has no `drawtext`**, so the contact sheets carry no frame numbers. The frame lists above give them in order.

## What's left for step 5 (sound)

- **The music lane is a slot.** `music "<file>" [from] [to]` is read, written, kept in the film JSON and shown on the timeline and in Layers, but not mixed into the render. Step 5 needs to mix the film's music (and the scenes' cues) into the MP4 on the film's clock, and duck it under voice (Q12).
- Cues suggested from actions and joins (Q12) can read `film.joins` and each scene's start (`FilmDoc.start`), which are already in the render's report.
- Voice-over with captions belongs on the film level beside the titles. A title's clip and its clock are the pieces to reuse.
- The editor's Music row should then gain a picker, a gain, and a drawn waveform.

## Files

| Path | What |
| --- | --- |
| `blaq_reel/lib/src/doc/film.dart`, `join.dart`, `film_evaluate.dart`, `film_script.dart`, `backdrop.dart` | The film, its joins, the moment, its script, grounds |
| `blaq_reel/lib/src/doc/{scene,layers,evaluate,scene_script}.dart` | Several phones, optional grounds, morph names, carried parts |
| `blaq_reel/lib/src/script/{schema,parser,tree}.dart` | The grammar, its checks, scene-aware targets |
| `blaq_reel/lib/src/shot/film_stage.dart` | `FilmStage`, `Stage3DPool`, `SceneStageHandle`, `LiveSceneHandle`, `boxOntoQuad`, the morph layer |
| `blaq_reel/lib/src/shot/{shot_stage,shot_app}.dart` | Quads and morph copies, grounds, carried parts, copies at their own height; the film render and its report |
| `blaq_reel/lib/src/editor/studio/film_panels.dart` | Scene strip, film lanes, ground picker, join, title span, morph section |
| `blaq_reel/lib/src/editor/studio/film_tour.dart` | The scripted run |
| `blaq_reel/lib/src/editor/studio/{controller,studio_app,layers_panel,inspector,timeline,viewport,tour_driver}.dart` | The editor on a film |
| `blaq_reel/test/film_test.dart`, `editor_film_test.dart` | New tests |
| `blaq_reel/lib/cli/repeat.dart` | Passes `BLAQ_REEL_GROUNDS` through |
| `khumio/macos/Runner/MainFlutterWindow.swift` | A render's window on the first display, in sRGB |
| `khumio/app_reels/editor_main.dart` | Opens the promo |
| `docs/scene-script.md` | The film's grammar |
| `khumio/app_reels/shots/promo.reel` | The promo |
| `docs/step4/` | This report, `promo.reel`, `khumio-promo.mp4`, the contact sheets, `tour/`, `film-tour.json`, `render/khumio-promo.report.json`, `repeat.json` |

To run the tour, then check the render:

```bash
cd /Volumes/BlaqSSD/work/code/khumio-bridge/khumio
flutter build macos --debug -t app_reels/editor_main.dart
BLAQ_REEL_ROOT=$PWD BLAQ_REEL_FILM_TOUR=<folder> BLAQ_REEL_WINDOW=1800x1030 BLAQ_REEL_TOUR_RENDER=1 \
  build/macos/Build/Products/Debug/khumio.app/Contents/MacOS/khumio
dart run blaq_reel repeat app_reels/shots/promo.reel --runs 4
```

The launcher with a watchdog is `/private/tmp/claude-501/-Volumes-BlaqSSD-work-code-Khumio/d6c154db-383c-4c11-a133-df532ecdd4ea/scratchpad/step4/run.sh`.

## Commits

- BlaqReel `flutter-bridge`: `c387439`, "Make a video a film of scenes: joins, a film level, morphs, in the script, the editor and the render".
- Khumio `flutter-bridge`: `8c57471`, "Add the promo, a film of three scenes, and keep renders on one display".

Nothing is pushed. `docs/HANDOFF.md` in the BlaqReel worktree is not mine and is left uncommitted. Khumio's `pubspec_overrides.yaml` stays local, as before.
