# What the Khumio promo taught BlaqReel · 23 Oct 2026

A fresh install of BlaqReel (INSTALL.md, then the skill, headless, no
editor) was used to make a 60 s vertical promo of Khumio. The first cut
was rejected, the second reworked twice. This file is what came out of it
for BlaqReel itself: two renderer fixes on this branch, the bugs still
open, the patterns an app needed to write that BlaqReel should offer, and
the person's feedback on how a film must move.

Branch `fix-close-cull`, off `main` at `d9d675f`. Local commits only.

## 1. Fixed on this branch

### A screen brought close draws only part of itself · `ec68a66`

- **Seen:** under a close camera (distance below about 17 on a 9:16
  film), a live screen lost its right-hand values, its lower rows, its tab
  bar, whole cards. Khumio's Home and its join-request screen both did;
  the card backgrounds stayed, the small things on them went.
- **Why:** `FlatTransform` draws its flat picture up to 3× its points so
  text stays sharp, then lays it on the camera with an
  `ImageFilter.matrix`. The engine culls what is drawn under that filter
  to the clip above it **as if the filter were not there**, in the
  enlarged picture's coordinates, so everything past `clip / k` was
  dropped. `maxOversample = 1` made every screen whole; `2` was worse
  than `3`, which is what pinned it.
- **Fix:** `RenderFlatTransform._room()` finds the nearest clipping
  ancestor (a `RenderStack` with a clip, `RenderClipRect`, `…RRect`,
  `…Path`) and `FlatTransform.oversample(…, room:)` never draws the
  picture larger than fits it. A whole screen is drawn once over; a part
  small enough still gets 2–3×.
- **Tests:** two in `test/flat_transform_test.dart` (a screen capped to
  its room, a small part still oversampled); all 7 pass. CHANGELOG entry.
- **Still open:** close-up text is a little softer than before. Oversample
  without the cull (render the screen at k× into an image, or give the
  engine the right cull) and drop the cap.

### A lifted row loses the letters in its corners · `f662c64`

- **Seen:** "ating out", "R1,50", "'485 over" on a lifted budget row; a
  half avatar on a lifted activity row.
- **Why:** `_Backing` (the colour a part with no background of its own
  lifts on, in its card's corners) clipped the row to that superellipse,
  and a row runs to the edges of its slot. The `corners` look key does
  not reach this clip.
- **Fix:** the backing is painted behind the row (`_ShapePainter`), not
  clipped around it. CHANGELOG entry. **No test yet**: add a widget test
  that a lifted row's corner pixels are drawn.

## 2. Bugs found, not fixed

1. **`tap` never reaches the app.** Neither a keypad key nor a button
   reacted, in stills or render. `ShotActor._tap` sends pointer events at
   `_targetCentre`, which is `localToGlobal` through the camera's
   `FlatTransform`; the likely fault, unconfirmed. (An earlier note blamed
   `Offstage`: wrong, that is only the hidden phone.) Either hit-test in
   the screen's own coordinates, or press through the widget's callback,
   as Khumio's seams do (section 3).
2. **Parts are found only when the scene mounts.** A widget the app
   builds later (Say it's rows as they are heard, Ask's chart once it
   answers) cannot be named: the scene fails with "never found its parts
   in 20 s". Look a part up at its `lift at` time.
3. **A lifted field or button leaves its original.** Its kind's default is
   `original`, so the screen shows two (seen in Ask: two input bars). Make
   `ghost` or `gap` the default for a part that moves, or have `lsp
   --check` warn.
4. **A `.reel` shows no tap.** The JSON reels have a fingertip; a scene
   script has nothing. Khumio drew its own (`TouchMarks`: a disc that
   presses in, a ring that spreads, 0.52 s, on the frame clock), and the
   person asked for exactly that. Make it a built-in, e.g. `touch` drawn
   wherever an action presses.
5. **A row's backing does not cover what it draws outside its box.**
   Khumio's activity row paints its avatar left of its layout box, so the
   avatar stuck out of the backing. Size the backing from the row's paint
   bounds.
6. **Words over a close-up.** A `text` at the top sits over the phone
   when the camera pushes into its lower half. Not a bug, but nothing
   warns: `stills` could flag words overlapping the phone's screen.

## 3. What Khumio had to write that BlaqReel should offer

All in Khumio's `app_reels/seams.dart`, `host.dart`, `kit.dart`.

- **Seams that make the app act, not screens staged in their end state.**
  The film types into a seam; the app's own code makes the change.
  - Speech: a `SpeechSource` whose `listen()` stream is fed by `type …
    into speech`; Say it's own parser then builds the rows word by word.
  - Keypad: call the dock's `onKey` for each letter.
  - Data that arrives or grows: `follow(ref, ValueNotifier, make)`, a
    provider override that `invalidateSelf()`s when the notifier changes
    (a new record on Home, budget meters filling, a goal ring, a year's
    bars month by month, an AI answer in stages).
  - Presses: find the widget (`AppBtn` by title) and call its callback,
    with a touch mark drawn on it.
  A small `ReelSeams` kit in BlaqReel (`follow`, `press(where:)`,
  `typeInto(EditableText)`, `speechSeam`) would save every app this.
- **Seams must be idempotent.** BlaqReel plays a scene more than once
  (warm-up, stills that replay from the scene's start) and tells each seam
  `''` first. A seam has to set its state from the words so far, never
  apply a delta (the keypad clears, then retypes everything). Say so in
  `reference.md` → The host and the kit.
- **Nested `ProviderScope` overrides reach only providers the screen reads
  directly.** A provider the app declares at the root and derives from the
  overridden one still reads the root's (Khumio's join requests, its year
  drawings). Override the leaf, or override in the host. Worth a line in
  `reference.md`.
- **Find copies.** BlaqReel keeps copies of a screen's widgets (lifted
  parts, ghosts), so "the first `AppBtn` titled X" can be a copy. A seam
  should touch every match and let the screen's own layer pick its own.

## 4. How a film must move: the person's notes

- **Every scene shows its feature happening on the real screen.** Speech
  heard and rows building, an amount keyed in, a record arriving, meters
  filling, a request read and approved with a visible tap. A card lifting
  under the same camera orbit, scene after scene, was rejected outright:
  "lifting random stuff".
- **Timing comes from the action.** Speech at a speaking pace, typing at a
  typing pace, a short beat short; scene lengths, staggers and holds all
  differ. Camera moves and joins vary too. After two reworks the person
  still found the transitions repetitive and wants to give a reference
  video for the movement and vibe.
- **Nothing on the app may disappear, clip or double.** All three
  happened (sections 1 and 2) and each was caught by eye in the MP4.
- **Taps are seen.**
- The brief could ask, in round 2, for a reference film. The stills
  review should look at each action's moment (`--at`), not only the four
  default stills a scene, and check for clipping and duplicates.

## 5. Where things are

- This branch: `fix-close-cull` (`ec68a66`, `f662c64`, this file), in the
  main checkout `/Volumes/BlaqSSD/work/code/BlaqReel`. Local only.
- The work that sat uncommitted on `render-3d` since 18 Oct (37 files) is
  kept on `render-3d-wip` (`cad1e96`), untouched.
- Khumio worktree `/Volumes/BlaqSSD/work/code/khumio-fresh` (branch
  `reel-fresh`, uncommitted `khumio/app_reels/`): its
  `app_reels/editor/pubspec_overrides.yaml` points `blaq_reel` at this
  checkout. Local only, git-ignored; delete it once these fixes are on
  `main`. The film is `khumio/app_reels/shots/khumio.reel`.
