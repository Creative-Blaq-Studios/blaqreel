# The look fixes after the fresh-install rehearsal

The rehearsal (a new user making a 20 s, three-scene Khumio promo with
only the docs) found these visual problems: F6, F7, F13, F14, F15, F16 in
its friction log, plus the grey screens a viewer would notice. This page
says what was wrong, what changed, and how each fix was checked, with
stills from the rehearsal's test bed (a throwaway Khumio checkout) read by
eye.

Two films were used:

- the rehearsal's own `promo.reel` (three 7.2 s scenes, crossfades,
  `focus dim`, a voice line a scene), and
- `lookcheck.reel`, written for this: a `SayItRow` lifted out of Say it's
  list, a crossfade between two framings, the wallet's `_BalanceCard`
  lifted under `focus dim`, a zoom-through, and the lead goal card lifting
  after it.

## Before and after

![Before (top) and after (bottom)](look-fix/before-after.jpg)

Left to right: the row lift (1.6 s), the ghost of a rounded card under
`focus dim` (3.0 s), the status bar (3.8 s), the middle of a crossfade
(2.57 s) and the middle of a zoom-through (4.77 s). Top row before, bottom
row after.

Whole contact sheets: [look check before](look-fix/contact-lookcheck-before.jpg),
[look check after](look-fix/contact-lookcheck-after.jpg),
[the promo before](look-fix/contact-promo-before.jpg) (the rehearsal's),
[the promo after](look-fix/contact-promo-after.jpg),
[the starter's framing with a caption](look-fix/contact-framing.jpg).

## What was wrong, and what changed

| | Was | Cause | Now |
| --- | --- | --- | --- |
| **F6** a row lifted from a list | Words floating with no background over a square grey box; the ghost's words doubled beneath | A row draws no background of its own (its card does). The patch's colour was read 4 points left of the slot, which for a row is outside the card: the page's grey, drawn as a square over the white card. The lifted copy was transparent, so the ghost showed through it. | A part that draws no outline of its own (`PartShape.of` finds none) reads its ground inside its edges (the colour most of five padding points agree on), lifts on a background of that colour in the corners of the card that holds it (`PartShape.drawnBy` on its nearest ancestor that draws one; else `liftRadius`), and its patch is its slot inside that card's outline. |
| **F15** a rounded card's ghost | Square corners and a bright white edge round the ghost | The patch was a square, and it was drawn above `focus dim`'s wash, so it kept the undimmed screen's colour. | Whatever a part leaves (ghost, gap, well, skeleton) is clipped to the part's own outline grown by a point; its shadow is cast in that outline; and `focus dim` / `focus blur` cover the screen with what the parts leave on it. |
| Grey screens | Each screen quite grey while its card was lifted | Not a default: the rehearsal's film wrote `focus dim` on every phone, and dim is a 38% dark wash. The default (`unchanged`) leaves the screen as it is. | Unchanged code. The skill, `MOTION.md`, `reference.md` and `scene-script.md` now say to leave `focus` out, use `blur` for a focus pull, and keep `dim` for a dark app or a brief beat. |
| **F13** stills at a join | Three near-identical stills per crossfade (6.73, 6.77, 6.83 s) | A scene's four stills were spread over all its frames, so the last of one scene and the first of the next fell inside the join beside its middle. | Each scene's stills are spread over the frames it shows alone; a join gets one, at its middle (`stills_test`). The promo's sheet now has 4 + 1 + 4 + 1 + 4. |
| **F14** the status bar | An empty strip at the top of every screen | `ReelKit.statusBar` was null and nothing filled the 59-point inset. | `ReelStatusBar` (9:41, the island, signal, Wi-Fi, a full battery, near-black) is drawn when the kit gives none, on the 3D phone and in the screen editor. `color`, `time`, `island`, `fontFamily`; `const SizedBox()` for none. |
| **F16** crossfades | Two whole phones at half strength in two places: a muddy double exposure | Each scene kept its own camera through the join, and the two framings differed. | Through a crossfade both scenes share one camera, eased from the first scene's framing at its moment to the next's (`SceneShow.camera`, `lerpCamera`). The phones lie exactly on each other, so it reads as one phone whose screen dissolves while the camera glides. The skill and `MOTION.md` steer to `push` or a morph when nobody asked for a crossfade; MOTION.md's two crossfade rules (its intro's and §8/§11's) now say one thing. |
| **Zoom-through** (`step6.md` suspected it) | The zoomed phone's screen black, the balance card clipped to a corner; with parts in the next scene, the stills failed outright: `a scene never found its parts` | The scene's picture was scaled through `FlatTransform`, which oversamples past ×1, and the nested live layers came out clipped in `toImage` (step 6's fault 2). The next scene starts at opacity 0, and an `Opacity` of 0 never paints, so its screen could never be read. | The zoom is drawn by each scene's camera (`ShotStage.zoom` divides the field of view's tangent; the scene's words move and size with it); a push's move still goes through `FlatTransform`. A scene at opacity 0 is painted through a colour filter that zeroes its alpha (`fadeScene`). |
| **F7** captions and framing | Captions over the phone's foot; `aim y`'s direction found by trial | Nothing said where captions sit, and the starter (`aim y 0.45`) moved the phone down, toward them. | `reference.md` → Framing: the caption pill's middle is 150 points above the frame's foot, the pill up to 80 points tall (y 1,540 to 1,700 px in 9:16); keep the phone's foot in the top 79%. A table says what `turn`, `tilt`, `distance`, `fov`, `aim x` and `aim y` do, with numbers. The starter is now `distance 25 → 23.5`, `aim y -0.45`, and a scene the editor adds starts there too (it used the bare default, `distance 16`, the phone filling 87% of the frame). |

## Proof

- **Stills, read by eye** (`dart run blaq_reel stills …` from `khumio/`):
  - Row lift: the `SayItRow` lifts as a white card in the list card's
    22-point corners; its slot is left white, the list card's corners
    intact.
  - Ghost: under `focus dim`, the balance card's slot is a soft trace in
    its own corners, dimmed with the screen; no square, no white edge.
  - Status bar: 9:41, the island and the icons on every screen.
  - Crossfade: one phone; Say it's screen dissolves into Our home's.
  - Zoom-through: the outgoing phone grows past the frame with its screen
    drawn, the next comes up behind it, and the goal card in the next
    scene lifts after the join.
  - The starter's framing with a voice line: the phone's foot at about
    1,440 px, the caption pill from about 1,575 px.
- **Repeat**, `--runs 2 --lock machine`, from the build with every fix:
  - `promo.reel`: all 600 frames match byte for byte (frame 0
    `bc2714bca8c8`), and the sound matches sample for sample
    (`e089002ae9b6`); 171 s and 167 s a run.
  - `lookcheck.reel` (the crossfade's shared camera, the zoom-through by
    the camera, a scene fading in from nothing, the lifted row): all 222
    frames match byte for byte (frame 0 `1ec22f03c596`).
- **Tests**: `test/look_fix_test.dart` (a row in a card has no outline and
  its card's is read; a scene at opacity 0 is still painted, an `Opacity`
  of 0 is not; the status bar's time, island and icons), a crossfade's
  shared camera in `test/film_test.dart`, one still a join in
  `test/stills_test.dart`. `dart analyze` is clean; the full `flutter
  test` passes (1,369 tests, 1 skipped).

## Not done

- No golden of a lifted row: the 3D stage needs the Mac's Metal GPU, which
  `flutter test` does not have, so the lift is proved by stills only.
- A crossfade keeps each scene's phone pose (`phone` `at` keys), its words
  and an export's per-shape nudges as they are; only the camera is
  carried. Two scenes whose phones are moved differently still show two
  phones through a crossfade.
- `focus dim`'s strength is unchanged (a film that chose it keeps its
  look); only the advice changed.
- The caption's own place and size are the voice-and-captions work's, not
  changed here.
