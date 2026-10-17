# Looks G2: Moves B merged, SaaS Motion, Violet Glow, Type Wall (for the integration step)

What users can now do, to merge into `reference.md`, `README.md`,
`SKILL.md` and the changelog. Moves B's own report is
[`moves-b.md`](moves-b.md); the looks system is
[`looks-arch.md`](looks-arch.md).

## The merge

`n-moves-b` was branched before the looks system, Moves A and delivery.
Both sides' behaviour survives; where Moves B read `NarratedLook`, it now
reads the look in force.

| File | Conflict | Resolved |
| --- | --- | --- |
| `lib/blaq_reel.dart` | Moves A's exports beside Moves B's `moves/moves.dart` | both |
| `narration/model.dart` | `ActionKind` (`count`, `pill` against `orbit`); `NarrationAction.options` against `via`, `items`, `lines`, `hold`; the `"style"` beside `focus` and `"via"` beside `go` sugar | all of each. The orbit reads the shared map rather than shadowing it. A `go`'s `via` may now be any of `screenTransitions` (`push`, `morph`, `zoomThrough`, `cut`) |
| `narration/plan.dart` | both sides' constants and doc; the actions switch | both; `reveal` and `via` are resolved with the looks (below) |
| `stage.dart` | Moves A's `_move` beside Moves B's `_slid` with its shadow | both. The push shadow now fades as the screen lands: at rest it lay on the phone's rim and the ground, a hairline down the phone's left edge in every frame |
| `narration/narrated.dart` | 12 hunks: B was written against the single `NarratedLook` | rebuilt from the looks side with B's pieces moved in (below) |
| `docs/narration.md` | both Moves sections | both, the precedence written in |
| `words.dart` | none | auto-merged |

In `narrated.dart`:

- **The end card is drawn first**, by the end look's card (`LookEnd`), so
  a fold knows where the logo lands; `foldInto` measures that card,
  `foldedCard` and `withCta` wrap it. Before, B always measured and drew
  Glass Layers' card.
- **Colours come from the look in force**: a morph's shape is the accent
  of the look at its `go` (`PhoneMorph.color`); an orbit's icons and lines
  are the look's accent and ink; the swap's anchors are the look's accent
  made readable on its ground or plate; the end card's button is the end
  look's accent, its text the end look's `onAccent` when that reads.
- **Screens hand over by `_turns`**: push (B's corrected push: in whole
  from the right, the last moving 30% left and dimming), morph (hidden and
  shown under the shape), zoom through, cut. The status bar is drawn once
  over every screen. A zoom through's scale and the morphs' scale are
  multiplied (`PhoneMoves.motion(scale:)`).
- **During a fold** the camera turns the phone flat to the frame (tilt,
  turn, roll and depth blur ease to nothing), so a tilted look's shape
  lands square on the logo; the last line and its plate clear 0.2 s
  before the fold begins.
- **An end card with a button** moves its logo and line up through a new
  `LookEndCard.lift`; Glass Layers' card takes it as before (`liftedCard`),
  Kinetic Launch's and Dark Glow's cards now honour it too.

A test of B's counted every timed layer as an orbit; the phone's body is
a timed layer since looks, so it counts `OrbitView`s.

**Goldens:** `clean-wide-4.95.png` and `clean-vertical-4.95.png` were
regenerated: 4.95 s is mid-push, and the push is now the corrected one.
Every other Clean Studio golden matches as before.

## The second merge: narration into the looks

`narration` had gained beat sync, the 3D hero clips and look, five looks
(`bleed`, `blocks`, `tilt`, `shapes`, `drawn`) with engine fields every look
reads, bundled fonts and posters with no dim. 25 hunks; both sides kept:

- **Catalogue, registry, exports**: in the planned order, `bleed`, `saas`,
  `violet`, `blocks`, `wall`, `tilt`, `shapes`, `drawn`, `hero` last.
- **`model.dart`**: `ActionKind` has `orbit` and `hero`; the doc lists both.
- **`look.dart`**: `LookDevice` has `morph` beside `radius`, `bare`, `fill`,
  `fillAlign`, `arrive`; `LookFrame` has `line`, `anchors`, `lineStart`
  beside `beats`, `lineBoxes`.
- **`plan.dart`**: the beats `arrange` runs first; then `endMorph`, `cta`
  and the card's delay; cuts carry `via`; each whoosh and the end card's
  first sound keep their `beat`; the card after the voice goes to
  `beats?.end(held + 0.4, after: held + 0.2)` and the length is
  `at + cardDelay + hold`; the plan keeps `beats` and `end`.
- **`narrated.dart`** (rebuilt from this branch, theirs moved in): the
  phone's place per look (`zoomOf`, `panOf`) feeds the drift and the fold's
  landing; the phone's body takes their `radius` and `visible` and its
  motion is the morphs' times their presence and pop; screens take
  `deviceOf` (corners, edge) under the single status bar, which is gated by
  presence too; actions on a held-back phone are left out; spotlights take
  `pull`, `keepCovered`, `rest`; the camera multiplies drift, the grid's
  pull and their `kick`, uses `panOf` and `distance` (blended) and still
  flattens through a fold; props get `beats` and `lineBoxes` as well as the
  line; the over-the-foot captions (`CaptionMove.over`) take a line's
  reveal; the end scene keeps its `art`, and so do `foldedCard` and
  `withCta` now; hero clips join the media; the music starts where the beats
  put it.
- `PhoneMoves.times` gave way to their `Track.times`, an exact product.

**One fix the merge needed.** A look change snapped to a later beat starts
its band a moment after the line that brings it comes on; the line took
the band's look at that moment, so it was drawn in the old look's ink on
the new ground (unreadable for a whole line: a mix going dark to light).
A line and its step label now wear the line's own look from the mix
(`lineLook`), which is the band's without beats; a test covers it.

Checked: their looks' stills (`bleed`, `blocks`, `drawn`, `tilt`, `shapes`,
wide and vertical, at their eight moments) are pixel-identical to their
branch's; this branch's reels (the mixes, each look) are pixel-identical
to before the merge. A beat-synced mix with music moved a screen change
and a look change onto the beat and the bar; a reel opens on a hero clip
and places one in a box.

Open from the merge: `hero new` writes a scene whose focus names `card`
when the catalogue has no parts to put on cards, and `hero render` then
refuses it (give the cards faces).

## The look slots, wired

Every value is resolved in the plan, which the engine and the studio read;
no code branches on a look's id.

**How a line's words arrive** (`lines[].reveal` in the plan), first match
wins:

1. the line's own `reveal`;
2. the spec's `reveal`;
3. the look in force at that line, borrows included (`borrow.reveal`,
   chapter, format, reel: see Looks and mixing);
4. `spoken`.

A value that is not one of `spoken`, `type`, `mask`, `swap` is passed over.

**How a screen arrives** (`via` on the `go` action and the scene it
brings, written only when it is not the push):

1. the `go`'s own `via` (`push`, `morph`, `zoomThrough`, `cut`);
2. the look in force at the `go`'s line, borrows included
   (`borrow.transition`);
3. `push`.

**The fold into the end card** is `end.morph` when it is `true` or
`false`; unset, a reel whose last line's look morphs between screens folds.

There is no reel-wide transition key; the reel-wide `reveal` wins over the
looks the way `hand` and `focusStyle` do.

## The three looks

| `look` | Name | Ground | Moves | End card |
| --- | --- | --- | --- | --- |
| `saas` | SaaS Motion | light: an airy sky, lilac and peach gradient | `hand: cursor`, `focus: brackets`, `reveal: mask`, push | a frosted panel rising and settling flat under the logo, line and button, two small panels at its sides |
| `violet` | Violet Glow | dark violet, a low glow rising from its foot; ends on white | `reveal: type`, `transition: morph` through a star, folds into the end card | white: a violet star blooming behind the logo, the line typed |
| `wall` | Type Wall | near black, filled with giant type | `reveal: mask`, `transition: cut`, the camera pulling back on a grid of phones | the card's line as a wall, the logo stamped in, the line in the accent |

**SaaS Motion.** A white phone, a little small (scale 0.9) and turned in
slight 3D, so chips orbiting it have room. Frosted panels of bare
interface (a bar chart whose last bar is the accent, a few list rows, a
switch that turns on) float around it, each turned in 3D and bobbing on
its own clock; in tall frames they peek out from behind the phone. A
pointer clicks; a focus closes in with corner brackets; words rise into
place; one long glide of the camera (0.96 → 1.05) with a little depth
blur. The line sits on frosted white glass in tall frames. `end.cta`
draws its button inside the end card's panel.

**Violet Glow.** Deep violet with a pool of light under the phone and
small four-pointed stars twinkling round it; the phone in a near-black
violet body glowing at its edges; the line set with a violet glow behind
it and typed behind a caret; pills in a dark violet box with white words
and a glow (a `pill` with `"tick": true` draws its tick); screens morph
through a lilac star that forms as the phone narrows, holds, turns a
quarter and opens out as the next screen; the phone folds into the end
card's logo. The end card switches to white (`endTokens`): the ground
wipes to white from the phone, a violet star blooms behind the logo, the
line is typed in deep plum, the address and the button in violet.

**Type Wall.** Near black filled wall to wall with the line's key words
(its anchors, else its two longest words) in giant capitals, row upon row
sliding opposite ways, every other row outlined; as each line comes on
screen its words rise into the rows through each row's own mask, a beat
apart, flashing the accent as they come. The line itself is in heavy
capitals rising word by word; anchors are marked in the accent. Screens
cut. As the look comes in, and as each chapter starts in it, the camera
pulls back on a 5 × 3 grid of phones showing the reel's screens (the
others a little darker), holds, and closes in on the phone again
(`LookGrid`).

Dark looks set the phone's body and mark their ground dark; the spoken
line holds 4.5:1 on each look's ground (wide) and plate (tall), and
Violet Glow's end colours hold it on white (tests check all of these).

## Light to dark: a wipe from the phone

Before, every change of look crossfaded the ground over 0.5 s, so a light
look handing to a dark one passed through flat grey for about a quarter of
a second, and the type on it lost its contrast.

Now `Backdrop.sequence(…, wipeFrom:)` looks at each pair of grounds: when
their middles stand 3:1 apart in lightness (`Backdrop.unlike`), the new
ground grows from the phone's centre in a soft-edged circle (its edge 22%
of the frame's shorter side) until it covers the farthest corner, over
0.64 s centred on the change; grounds alike in lightness crossfade as
before. A narrated reel always passes the phone's centre, so this holds
for every pair of looks, the end card's hand-over included (Violet Glow's
white end). Across a wipe the old look's props are gone in its first half
and the new look's come in its second, so neither shows as a ghost on the
wrong ground. The phone's body and the camera still blend over 0.5 s.

## Engine additions (Dart API)

- `Backdrop.sequence(wipeFrom:, wipe:)`, `Backdrop.unlike`, `Backdrop.mid`,
  `GroundChange.wipeFrom`.
- `Look.endTokens` and `Look.ending` (a look's colours under its end card;
  a `ground` borrow brings them); `Look.grid` and `LookGrid` (`columns`,
  `rows`, `gap`, `zoom`, `hold`, `travel`, `dim`; a `device` borrow brings
  it).
- `LookFrame.line`, `anchors`, `lineStart`: the spoken line on screen, for
  props that echo it.
- `LookDevice.morph` (`MorphForm.circle`, `star`), `PhoneMorph.color` and
  `form`, `MorphPainter.starPath`, `foldInto(color:)`,
  `PhoneMoves.motion(scale:)` (a product through `Track.times`).
- `LookEndCard.lift`, `under(box)` (an offset that sets words under a
  box), `logoBox(y)`.
- `saasLook`, `saasPanels`, `saasEndCard`; `violetLook`, `violetStars`,
  `violetEndCard`; `wallLook`, `wallType`, `paintWall`, `wallEndCard`.
- In the pure core: `screenTransitions`, `viaOf`, and `revealOf(…, look:)`.

## Decisions made without asking

- **A pill is drawn in the type box's colours** (`typeBox`, `typeInk`),
  not the ink: on a dark look the ink is light, and the pill's light text
  vanished on it. Clean Studio and Kinetic Launch are unchanged (their
  type box is their ink); Glass Layers', Dark Glow's and Story Ad's pills
  are now dark boxes.
- **A step label's number** is in the accent on its box only where that
  reads at 3:1; else it is cut out in the ground's colour (Violet Glow's
  lilac on a near-white box did not read). Clean Studio's is unchanged.
- **Violet Glow's star** is a shape option (`LookDevice.morph`), not the
  app's mark: a mark is a widget from the kit, and the shape is painted;
  the fold into the end card already lands on the real logo.
- **Violet Glow switches to white for its end card**, through
  `endTokens`, rather than needing a second look: any spec in it gets the
  payoff. A mix can still switch mid-reel (`chapters.payoff.look: "saas"`)
  and the wipe carries it.
- **Type Wall's grid** uses the reel's own screens in the other phones,
  cycling through them; it pulls back at the look's first moment and at
  each chapter that starts at least a second into the look and two before
  its end. It does not recentre the frame on the grid: in wide frames that
  put the phones under the spoken line.
- **The grid's phones fade in over 0.2 s at the reel's first moment**
  rather than being there at once: the first frame is laid out before the
  app's fonts load (the host's `ready`), and dense screens overflowed in
  the fallback font.
- The unknown-look test named `violet`; it now names `sepia`, which no
  one plans.

## Seeing it

In a throwaway app (three finance screens), each look rendered as stills
in wide and vertical and as an MP4, and a mixed reel (Kinetic Launch,
Clean Studio, Dark Glow, Glass Layers; mask, swap and typed lines; a
morph; an orbit; the fold and a button) and a second mix (Violet Glow →
SaaS Motion → Type Wall → Violet Glow's white end) across every join.

## Open

- **Kit logos are large in tall end cards**: the cards lay the line out
  under the logo's real box now, but a 360-wide wordmark fills most of a
  9:16 frame's width.
- **Props are flat**: Type Wall's rows and SaaS Motion's panels do not
  follow the camera's zoom through a focus (`LookFrame.phone` is the phone
  at rest, as before).
- **The wipe's centre is the phone at rest**, not where a focus has moved
  it.
- **Fonts**: the looks use the brand's faces (see looks-arch.md → Open).
