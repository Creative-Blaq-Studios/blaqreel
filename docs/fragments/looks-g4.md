# Looks G4: bleed, shapes, drawn, tilt, blocks (for the integration step)

Five looks for narrated reels, and the engine additions they needed, to
merge into `narration.md` (Looks and mixing), `reference.md`, `README.md`,
`SKILL.md` and the changelog. A spec names them like any look:
`"look": "bleed"`, `"chapters": {"payoff": {"look": "shapes"}}`,
`"borrow": {"type": "blocks"}`.

## The looks

| Id | Name | Suits | In a line |
| --- | --- | --- | --- |
| `bleed` | Full-bleed UI | vertical, portrait, wide | the screen fills the frame and cuts hard; one big phrase over its foot on a dark scrim |
| `blocks` | Colour Blocks | vertical, portrait, wide | bold flat colour (a new one each chapter), melting blobs, phone-shaped blocks, Anton capitals |
| `tilt` | Brand Tilt | wide, vertical | the phone leaning in deep perspective on a flat brand field, numbered steps beside it, props between |
| `shapes` | Shape System | wide, vertical, square | dots, rings, tiles and bars move with the voice; the phone only arrives at the payoff |
| `drawn` | Drawn World | wide, vertical, square | the app standing in a hand-drawn country; a sun, clouds, hills, plants, a signpost naming the chapter |

All five are `origin: new`, pure product (no people, hands, faces or
characters), and hold the spoken line at 4.5:1 (the looks tests check each,
and `blocks` and `tilt` check it on brands with dark and mid-tone accents).

### Full-bleed UI (`bleed`)

The screen is scaled until it covers the frame and drawn with no body,
shadow or lit edge, square-cornered. Screens **cut** to each other (no push),
the camera kicking in 4.5 % as each lands. A focus or lift **follows** its
part (the camera centres it, a little above the middle, and never past the
screen's edge); focus is corner brackets. The line is set heavy and big over
the foot of the frame, anchors in the accent, on a dark scrim that grows
with the phrase and eases from one phrase's place to the next; a frame of
light flashes on each cut. A tall frame rests on the top of the screen, a
wide one on the body under it (a wide frame shows a band of the screen).
No step label. `"look": "bleed"`; or only its way of cutting on another
look, `"borrow": {"device": "bleed", "captions": "bleed", "camera": "bleed"}`.

Every cut is a time in `LookBeats.cuts`, so a beat-synced cut has one list
to move.

### Colour Blocks (`blocks`)

Three grounds, one to a chapter, easing over 0.6 s: the brand's accent, then
two turns of its hue (`blocksPalette(brand)`, found so the type reads on
each). Over each, two or three blobs of the other colours melt slowly (seven
points on a closed spline, radii moving with time), two phone-shaped blocks
tip behind the real phone (a pale one and a dark hard shadow), and the
chapter's number stands giant in the top-right corner, dropping away as the
next rises. The line is Anton, capitals, one weight (400), on the ground in
wide and on a solid paper block in tall frames; anchors on a paper band. The
step label is the brand's text face on an ink box. The end card is a blob
with the logo and the line in capitals.

### Brand Tilt (`tilt`)

A flat field of the accent (`readableField`: the accent itself, or nudged
lighter or darker until the ink or paper holds 4.5:1). The phone, in a dark
body, leans 11°, swings -21° and sways ±5° over 12 s, seen from 760 units
(the default is 1100), so the perspective is deep. Behind it a soft disc and
a ring drift. **Wide**: a column of numbered discs right of the phone with a
line through them, the current disc filled and swelling, its name beside it.
**Tall**: a stepper along the top. As a chapter turns a **coin** rolls across
the lower third, spinning on its edge; at a screen change that is not a
chapter turn a **card** tips across the upper third. The line has no step
label (the list is it). The end card is the logo popping in with a coin and a
card passing.

### Shape System (`shapes`)

A paper ground of faint dots and fourteen shapes in the brand's colours
(circles, rings, rounded tiles, bars; the accent, the ink, and two hues
turned from the accent). Round the place the phone will be (the *arena*) the
shapes take a formation for each line: scatter for the first, then gather,
split (round to the left, the rest to the right), line up, ring, stack,
grid, cycling. Each shape moves with a 35 ms stagger and a spring. Each
word swells a few shapes; each **anchor** sends every shape bouncing (each
hop half as high as the last, squashing as it lands) and rings a ripple out
through the dots. The phone is held back: **it arrives with a pop at the
payoff** (the last chapter's start when there are two or more, else the last
couple of lines) as the shapes ring out to make room. The end card ties the
shapes into a ring round the logo.

### Drawn World (`drawn`)

Drawn in code as vector paths, all with one wobbly ink line (0.46 % of the
shorter side) and flat fills in tints of the accent's hue; the sun, the
clouds, the wood and the flower hearts are fixed colours. The sky is the
ground's gradient. Behind the phone: a sun crossing from left to right over
the phone's top as the voice runs, rays turning; four clouds drifting; three
ranges of hills with tufts, flowers, bushes and trees swaying along their
crests; a **signpost** beside the phone whose board names the chapter and
folds away and unfolds as it turns; a yellow **star** that pops in the sky at
each anchor and fades after 2.4 s. In front: grass in the near corners. In a
tall frame the hills run under the plate. The end card is the landscape with
the logo painted on a signboard that drops in.

## What the engine gained

Everything is a field or a value, handled for every look; nothing branches on
a look's id. Clean Studio's frames are unchanged (its goldens still match).

| Where | What |
| --- | --- |
| `LookDevice.bare`, `.radius`, `.fill`, `.fillAlign`, `.arrive` | a screen without body, shadow or edge; its corner radius; scaled to cover the frame and resting on a part of it (-1 top, 1 foot); `LookArrival.payoff` holds the phone out until the payoff |
| `LookCamera.pull`, `.rest`, `.distance`, `.kick` | how far a focus or lift centres its part even with no zoom (1 centres it, never past a filling screen's edge), where it comes to rest (fractions of the frame from the middle), the eye's distance (1100 by default), and a zoom kick on each cut |
| `CaptionMove.over` | the line large over the foot, no plate; the look paints its scrim |
| `LookFrame.beats`, `.lineBoxes` | props are told the script's moments (`LookBeats`) and where each line sits in the frame |
| `LookBeats` (`looks/beats.dart`, pure Dart) | `fromPlan`; `steps`, `cuts`, `lines` (with `words`), `anchors`, `payoff`, `intro`, `end`, `length`; `stepAt`, `lineAt`, `lineIndexAt`, `sinceCut`, `untilCut`, `cutsBy`, `sinceAnchor`, `anchorsBy`, `sinceWord`, `wordsBy`, `progress` |
| `Spotlight.pull`, `.keepCovered`, `.rest` | the stage's follow: part pulled to the middle at any zoom, clamped to a filling screen's edge, resting off-centre |
| `Device.edge`, `Device.shaped(radius:, edge:)` | a framed device without its lit edge; one reshaped |
| `CameraPose.distance` | the eye's distance for a moment, over the camera's; carried through spotlights and transitions, blended between looks |
| `Track.times(other)` | two tracks multiplied (the phone's presence over a screen's own opacity) |
| `readableField(brand)` | the accent as a flat field and the type colour that reads on it |
| end scenes | a look's end card may carry `Scene.art` (it is kept now) |
| `bundledFonts`, `loadBundledFont(s)`, `antonFamily` | faces the package ships, see below |

Screens inside a held-back phone: while a look holds the phone out, actions
that would play on it (taps, lifts, counts, pills, typing into a box) are
left out, so no cursor roams and no part floats over an empty frame; scrolls
and typing into a real field still happen, so the screen is as it should be
when it arrives. A look that holds the phone back only does so in its own
band: a mix that hands over to another look brings the phone in as the band
ends.

## How a look ships a font

A look may name a face the package bundles: `LookType(display:
antonFamily)` (and `text:` the same way). The renderer loads every bundled
face before it draws a frame (`ReelRenderer.mount`, so stills, previews,
finals and the studio's worker all have it), once per process, under the
family name `packages/blaq_reel/<Family>`, and registers its licence with
Flutter's `LicenseRegistry`.

To add a face:

1. Put the font file(s) and the SIL OFL text under `lib/src/fonts/`
   (`Anton-Regular.ttf`, `Anton-OFL.txt`). Only SIL OFL faces.
2. Add a `BundledFont(family:, files:, licence:, credit:)` to `bundledFonts`
   in `lib/src/fonts.dart` (paths are under `lib/`) and a
   `const <name>Family = 'packages/blaq_reel/<Family>'`.
3. Name it in the look's `LookType`. A face with one weight needs `weight`
   set to that weight (Anton is 400): Flutter would otherwise draw a fake
   bold.

The files are read from disk, found through the app's
`.dart_tool/package_config.json`, and are **not** declared in the package's
`pubspec.yaml`. `flutter test` cannot resolve a `package:` URI
(`Isolate.resolvePackageUri` is unsupported there) and has no use for the
asset bundle here; leaving them undeclared means an app that lists
`blaq_reel` as a dev dependency never bundles them. Anton (Vernon Adams, SIL
OFL 1.1, 170 KB) is the first; `test/fonts_test.dart` checks it draws with
its own widths (not the test font's boxes) and that its licence is
registered.

## Decisions made

- **Where the new looks sit in the catalogue**: after Story Ad, in the
  planned order (`bleed`, `blocks`, `tilt`, `shapes`, `drawn`).
- **Cover, not contain, for `bleed` in wide.** A vertical screen cropped to a
  16:9 frame shows a band; the camera follows the part named (centred a
  little above the middle, clear of the phrase) instead of showing the
  whole. A blurred fill behind a contained screen would not be full-bleed.
- **A screen's corners and edge come from the look in force when it arrives**
  (a screen is one layer for its whole stay). A look change in the middle of
  a screen blends the camera, ground and body, not the corners.
- **`over` has no plate**, so the looks test checks the ink against the
  ground (which is as dark as the scrim) for it.
- **The payoff** is the last chapter's start with two or more chapters, else
  the second-to-last line's (the first line's if there are fewer than three).
  It is on the plan's clock and is `LookBeats.payoff`.
- **Drawn World is a day scene, always light.** Its ink is the brand's ink on
  a pale sky; its colours other than the sun, the clouds and the wood are
  tints of the accent's hue, so any accent gives a country.
- **Brand Tilt and Colour Blocks nudge a mid-tone accent** (`readableField`)
  rather than put 3:1 type on it: the field is then near the brand colour,
  not exactly it.
- **Colour Blocks' chapter number is a single digit**, not `01`: at that size
  two digits sit behind the phone.
- **The studio thumbnails** are a ground colour, an ink and an accent from
  the default brand, with a `move` the studio loops (`zoom`, `lift`,
  `sweep`, `drift`).

## Open

- **Beat sync.** `bleed` (and `tilt`, whose props move on cuts) read cuts
  from `LookBeats.cuts`; when a beat-sync feature lands, snapping that list
  (and the plan's `go` times) to beats is the one change they need.
- **Square and portrait** draw (a test renders every new look in both) but
  were tuned for wide and vertical.
- **`CaptionMove.over`, `LookDevice.arrive` and the other new fields** are
  not yet in the studio's look inspector or in `docs/narration.md`.
- **A look that wants a square-cornered screen mid-screen**, or a different
  device per band of one screen, would need the corners to be a track.
