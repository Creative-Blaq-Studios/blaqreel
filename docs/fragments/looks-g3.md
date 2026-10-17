# Looks, third set: Macro Dark, Neon Tech, Data Panels, UI Tunnel, Orbit Rings (for the integration step)

Five dark looks and what they needed of the engine, to merge into
`reference.md`, `README.md`, `SKILL.md`, `narration.md` and the changelog.
All of it is narrated-only. Clean Studio and the other looks draw exactly as
before (the goldens still match).

## The looks

Every one is dark (its ground says `light: false`, its phone's body is near
black) and works in wide, vertical, square and portrait. Their lines read at
4.5:1 where they sit.

| `look` | Name | On screen |
| --- | --- | --- |
| `macro` | Macro Dark | A close camera that never rests skims tilted panels in the dark: one panel sharp, the rest falling away in an optical blur that blooms where the light is. One line of quiet type, no step label, **no cuts**: the screens wait side by side and the camera glides to each. |
| `neon` | Neon Tech | Dark teal and navy. The phone edged in aqua, rings turning round it with glowing icons riding them, dense little dashboards behind it lit from within and edged in neon, a scan line down the screen. A lifted part carries a lit edge. |
| `data` | Data Panels | Dashboards float and stack behind the phone in true 3D. The ground turns from dark to light and back at each chapter (a circle of the new ground opens out from the phone) and the panels take the other tone each time. The line sits on a block of the brand's accent, which reads on either ground. A lifted part flies out of the phone to sit by the line as a callout. |
| `tunnel` | UI Tunnel | One continuous camera. The screens wait one behind another down a corridor of light, dim and soft in the distance; at each change of screen the camera flies down it, banking, gates of light streaming past and lines racing out of the far end. The end card is the camera coming out the far side. |
| `orbit` | Orbit Rings | A dark phone in a pool of the brand's light; a hand of cards fanned beside it, rings turning round it with coins stamped with the app's mark riding them, in front of the phone and behind it, sparks. A lifted part fans out beside the phone as one more card. |

Spec examples:

```json
{ "look": "macro" }
{ "look": "neon", "formats": { "vertical": { "look": "orbit" } } }
{ "look": "data", "lines": [ { "screen": "home", "say": "The [total] flies out.",
    "do": { "total": { "lift": { "type": "BalanceCard" } } } } ] }
{ "look": "tunnel" }
{ "look": "glass", "borrow": { "camera": "macro" } }
```

`data` takes `count` and `pill` as they are (a dark pill, the accent's tick);
its callouts are the spec's `lift`s.

Defaults, from the catalogue entries and each look's file:

| | Focus | Transition | Captions | Camera and device |
| --- | --- | --- | --- | --- |
| `macro` | `spot` | `fly` (a row of panels, 470 apart) | beside | zoom 1.4 to 1.85, glides across the phone, tilt 20 / turn -30, lens (blur 13, a slanting band, bloom) |
| `neon` | `brackets` | `push` | beside | tilt 6 / turn -12, aqua rim glow on the phone, lift edge in aqua |
| `data` | `ring` | `push` | `plate` (the accent) | tilt 8 / turn -17, lift flies to the callout spot |
| `tunnel` | `brackets` | `fly` (a corridor, 760 deep, zigzag 430 across) | beside | nearly straight on, banks 2.6 degrees on a flight, depth blur ahead |
| `orbit` | `ring` | `push` | beside | tilt 4 / turn -10, lift fans out with a rim of light |

The spec's own `ground` dresses the reel's look as for any other look.

## The one-take camera (`transition: fly`)

A new `TransitionMove`, `fly`: instead of one screen pushing in over the
other, the screens wait along a path in space and the camera flies to the
next at each `go`. Any look can borrow it:

```json
"borrow": { "transition": "tunnel" }
"chapters": { "payoff": { "look": "tunnel" } }
```

The first borrows only the transition: the reel keeps its look and flies on
that look's own path (a `LookPath`, below; Clean Studio's is the default
corridor). The second flies only where the look in force flies; a screen a
push brings shares the spot of the one before it. A `go` can name it itself,
in its own map or beside it, whatever the look: `"go": {"screen": "x",
"via": "fly"}` or `"go": "x", "via": "fly"` (`fly` is one of the model's
`screenTransitions`, so the plan carries it as the scene's `via` like `morph`).
Only that go flies; the others arrive as the look brings screens.

What it does:

- Screen `k` sits at its spot on the path; as the camera travels every screen
  moves the other way. The ones ahead rise out of the distance, dimmer and
  (with the look's depth blur) softer the further they are, up to `ahead`
  screens; the one the camera has just left passes it and is gone in 0.55 of
  a spot.
- A flight sets off 30% of its length before the screen is due (`lead`),
  never on top of the flight before, never over in under 0.45 s, and lands by
  0.8 s after the screen's moment. It is eased under way at once and long to
  settle. The camera banks (`bank`, degrees, toward the side the path turns),
  surges in (`surge`, a fraction of zoom) and the screens blur a little
  (`speedBlur`, a sigma) at the height of it.
- Each spot on the path has its own phone body, moving with its screens.
- A focus lets go 50 ms, and a lifted part comes down 100 ms, before the
  camera sets off (when that leaves it 0.35 s after its own moment); what is
  still up when it goes fades, and blurs, with the screen.
- Where the look flies only in places, the screens ahead come into view
  `Journey.preroll` (0.9 s) before a flight and stay out of sight before it.
- The end card of a look that flies comes by the camera pushing on through the
  last screen (`Transition.zoomThrough` over 0.8 s) instead of a 0.42 s
  fade; the reel is as long as before.
- Props are told how far along the path the camera is (`LookFrame.travel`,
  `speed`), so a corridor can stream past.

`LookPath` (in `LookCamera.path`): `across`, `down`, `depth` (world units
between neighbours, `depth` away from the camera), `wind` (zigzag about the
way through), `ahead`, `flight` (s), `lead`, `bank`, `surge`, `speedBlur`.
The geometry lives in `lib/src/narration/journey.dart` (`Journey.plan`,
`Flight`). A screen's opacity beside its flight is `Track.times`.

## The lens

`Lens` on `CameraPose` (and `Camera.of(lensed: true)`): depth of field laid
over the whole world as the frame is drawn, the spoken line and anything
laid over the world left sharp. A sharp zone, an ellipse about `focus` (from
the world's centre, in fractions of the stage's shorter side), `band` across,
`stretch` times as long, turned by `angle`; outside it a Gaussian that grows
smoothly up to `blur` (a sigma in stage units) at `reach`, as 4 strengths
blended by distance, and `bloom` lets the bright parts of what is out of
focus spread into soft discs of light.

- The stage wraps the world (all of a scene's layers and art, not its words)
  in a `SnapshotWidget`, snapshotted afresh each frame at the render's own
  size, so a 4K render stays sharp (`ReelStageState.renderScale`, set by the
  renderer).
- The strengths are premultiplied blends (what is there is cut back by a
  level's mask and the blurred picture added through the same mask), so the
  world's own edges soften as much as its insides. The soft part is worked
  on a sixteenth of the pixels and added to the full-size sharp part.
- A look's lens (`LookCamera.lens`) blends with the next look's like the rest
  of the camera; a look with none eases the blur in and out.
- In a look with `skimFrom`/`skimTo`, the lens stays where the camera is while
  the phone glides, so what drifts past comes into focus and goes out again.

## What a look can set now (`look.dart`)

| | |
| --- | --- |
| `LookCamera.lens` | the lens above |
| `LookCamera.skimFrom`, `skimTo` | where the camera is, from where the phone sits, over the reel (fractions of the stage's shorter side) |
| `LookCamera.path` | a `LookPath` for `transition: fly` |
| `LookCamera.lift` | `LiftStyle.rise` (default, as always), `fly` (out to a callout spot by the line, then the camera lets go of a focus) or `fan` (out beside the phone, tilted, one card of a hand) |
| `LookCamera.liftEdge` | a colour: a lifted part gets a glowing edge, a slab of light under it as it turns |
| `LookContext.app` | the app's name (`ReelConfig.name`), for a look that stamps its mark on something: Orbit Rings' coins and cards take its first letter |
| `LookFrame.pose`, `project(...)`, `plane(...)` | where the camera is, a point in the world on the frame, and a matrix that draws a flat box lying in the world (a panel behind the phone turns with it) |
| `LookFrame.travel`, `speed`, `chapters`, `chapter`, `lensAt` | how far along the path, how fast, when each chapter starts, which one it is, where the lens's sharp zone is |

Because they sit on `LookCamera` they come with the `camera` slot of `borrow`
(a look borrowing Macro Dark's camera gets its lens, skim and path); no new
slot was added. `LiftStyle` and the fan's and callout's resting places are
worked out in `narrated.dart` for every look (`_Layout.callout`, `fan`, in
fractions of the stage, per format).

## Also fixed and added

- **The first frame is held until the host's fonts are in** (`ReelRenderer.mount`
  lays the stage out transparent, runs `host.ready`, then shows it). A screen
  waiting out of sight (anything a flight flies to) used to be painted first in
  the test's plain font, whose wide glyphs overflow a row that fits in the app's
  own, and the render failed. Looks that show only the first screen never hit it.
- **A look's end card can paint its own world**: the end scene took the card's
  words, layers and media but not its `art`; it does now. `artEndCard`
  (`lib/src/looks/endcard.dart`) is Dark Glow's card with art behind it.
- `lib/src/looks/art.dart`: small helpers for flat props (`neon` strokes,
  `bloom`, `write`, ellipse arcs, `scatter`), blurs painted directly.
- The studio's `MOVE_NAMES` names `fly` as "fly through".

## Decisions made without asking

- **The lens is a post-pass on a snapshot, not per-layer blur.** The existing
  `aperture`/`depth` blur is a Gaussian per layer at one depth; a tilted
  screen is one layer. A real fall-off across it needs a mask, so the world
  is snapshotted (`SnapshotWidget`) and blended. The per-layer blur stays, and
  Macro Dark uses both (a lifted part is sharp over a softened screen).
- **The camera's focus is fixed in the frame, not on the phone.** Macro Dark
  skims the phone past a lens that stays put.
- **`fly` is one transition value, the geometry is the look's.** Macro Dark
  and UI Tunnel use the same code: a row of panels 470 apart and a corridor
  760 deep. A reel with one flight and a push shares spots.
- **Data Panels' ground flips on chapters**, light on every second, because a
  look's colours cannot change with time and its line has to read on both:
  the ground is a prop (a circle opening out from the phone) and the line sits
  on the accent. With no chapters it stays dark. The panels have no words, so no
  made-up figures.
- **Orbit Rings' cards are drawn from the brand, not copied from the app.**
  A copy of an app part needs the stage to find it, so only a spec's `lift`
  can do that; `LiftStyle.fan` fans the real part out beside the phone, among
  the drawn cards. The coin's mark is the first letter of the app's name; with
  none it is a plain ring.
- **A callout or a fan ends the focus before it.** A focus still closed in
  would carry where the part lands off the frame.
- **Neon Tech keeps its own neon** (aqua and electric blue) whatever the
  brand's accent; the accent is the second light on its dashboards.
- **The end overlap of a look that flies is 0.8 s**, as the intro's, not the
  fade's 0.42 s; Glass Layers, whose transition is `zoomThrough`, keeps the
  fade.

## Cost

Time to draw and read back a frame of the short demo reel (4 lines, a focus, a
lift and an end card; wide, 1080p, Flutter 3.47's test renderer; the better of
two runs on a machine that was not idle), against Clean Studio. Video
encoding is on top, and the same for every look.

| look | ms a frame | against clean |
| --- | --- | --- |
| `clean` | 37 | 1.0 |
| `macro` | 99 | 2.7 (the lens: four blurs and a bloom, blended; 5x before the soft part was worked on a sixteenth of the pixels) |
| `neon` | 64 | 1.7 |
| `data` | 41 | 1.1 |
| `tunnel` | 104 | 2.8 (a blurred layer and a phone body for each screen in the corridor, a dozen gates) |
| `orbit` | 75 | 2.0 (rings, cards and coins with their glows) |

A tall frame has the same number of pixels and costs about the same.

## Tests

`test/lens_test.dart` (the lens's maths, its sharp and soft parts on stripes,
the same at any pixel ratio), `test/journey_test.dart` (flights, spots,
fades, the camera's surge and bank), `test/looks_g3_test.dart` (the five looks
are dark and read, the lens and skim, one take in a whole look and as a
borrowed transition and the end card, a screen out of sight not painted before
the fonts are in, lifts in each style, the frame helpers). The looks tests
pick the five up automatically. The one test that used a look not yet built
(`macro`) as its unknown example uses `nowhere`.

## Merged with `narration`

The third set was merged into `narration` (the guide looks, Moves A and B,
beat sync, the hero, the variants). What changed where the two met:

- **The push is Moves B's.** The looks of this set that push (`neon`, `data`,
  `orbit`) now hand screens over by the corrected phone push (the next slides
  in whole over a dimmed one) instead of the fade they had; the flying looks
  are untouched. Their step label's number is drawn in the ground's colour on
  an accent box that cannot carry it (aqua on aqua), where it used to vanish.
- **One status bar per spot.** Moves B draws the kit's status bar once over the
  screens so it holds still through a push; on a flight the screens move, so
  the bar goes with each spot's screens (a bar for each).
- **`via: fly`, and `fly` in `borrow.transition`**, both reach the journey: the
  plan names the scene's `via`, the engine reads it.
- **Your `Track.times` and my product.** Both sides made a product of two
  tracks; mine (`product`, a sampled track) is gone for theirs (`Track.times`).
- **A button on the end card lifts the logo and line** of the five end cards
  too (`LookEndCard.lift`), and the art behind them with it; Moves B's fold into
  the logo works on them (their logo is the card's last timed layer, and the only one).
- **A real press now reaches its own screen in every look**, Clean Studio
  included (the push look's hidden screens no longer take it), and a test keeps
  it so for the flying looks and Clean Studio.
- Names: the only duplicate was the product of two tracks (above). Both sides
  also added a field to `CameraPose` and to `LookCamera`: narration's
  `distance` (the eye's distance), this set's `lens`; they sit side by side,
  and `LookFrame.project` and `plane` honour a pose's `distance`.
  `LookFrame.chapters` and `chapter` are kept beside `LookFrame.beats`, which
  also knows the chapters.

## Open

- The preview thumbnails' `move` for these looks reuses the studio's six
  (`drift`, `glow`, `lift`, `zoom`); none loops a flight yet.
- A one-take camera does not yet fly *to a part* (a focus still zooms about
  the screen it is on).
- A morph and a flight in one reel work side by side, but a morph's shift
  (the end fold's) does not follow a screen that is flying; only its scale
  does.
