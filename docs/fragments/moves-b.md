# Moves B: reveals, morphs, the end card button, orbits (for the integration step)

What users can now write in a narrated spec and what each move draws, to
merge into `reference.md`, `README.md`, `SKILL.md` and the changelog. All
of it is narrated-only (a spec with `lines`); old specs build as before.

## The push, corrected

A `go` with no `via` (or `"via": "push"`) now moves screens the way a
phone's navigation push does. Before, the incoming screen faded in over
the old one, so mid-change both showed at part opacity and two status bars
overlapped.

- The incoming screen slides in from the right edge, fully opaque, with a
  soft shadow on its leading edge (`PushShadow`, drawn by the stage beside
  any screen with a `slide`).
- The outgoing screen moves 30% of the way left and dims a little (a
  whole-screen `Spotlight` at zoom 1, dim 0.14). It never fades.
- 0.42 s on a decelerating curve (`Cubic(0.32, 0.72, 0, 1)`).
- The kit's status bar is drawn once, over all the screens, so it holds
  still and single through every change.

## Line reveals

How a spoken line's words arrive, each on its own time from `timing.json`.
Set it for the reel with a top-level `"reveal"`, or for one line with the
line's `"reveal"`; the line's wins. Default `spoken`.

```json
{ "reveal": "mask",
  "lines": [
    { "screen": "home", "say": "Bring in [every account] you have.", "reveal": "type" },
    { "screen": "home", "say": "The words that matter turn [violet] on cue.", "reveal": "swap" } ] }
```

| `reveal` | On screen |
| --- | --- |
| `spoken` | as before: every word faint, lighting as it is said; anchors get the accent's marker band |
| `type` | nothing until said; each word's characters are typed over the word's own time (quicker for short words, never past the next word), behind a caret in the accent that is steady while typing, blinks while it waits, and leaves 0.6 s after the last word; an anchor's marker band grows under it as it is typed |
| `mask` | nothing until said; each word rises 0.42 s into place from behind its own line (clipped to it), eased |
| `swap` | every word in ink from the start; as an anchor is said a highlight band in the accent grows across it, then slips off its far end, and the word turns to the accent behind the band's trailing edge, so it is never colour on colour |

The swap's accent is drawn as text, so it is darkened (or lightened on a
dark ground) until it stands 3:1 off the ground or the plate behind the
line (`readableOn`): a pale brand accent such as a butter yellow still
reads. Works in every format: beside the phone in wide and square, on the
plate in vertical and portrait (the plate keeps the line's full size from
the start, so a typed or masked line fills an empty plate as it is said).

The plan gives each line its resolved `reveal`.

## Morph transitions

A `go` can bring the next screen in by morph:

```json
"do": { "add": { "tap": { "type": "QuickAction", "text": "Add" },
                 "go": { "screen": "add", "via": "morph" } } }
```

(`"go": "add", "via": "morph"` side by side in the anchor's map is read the
same way, as `into` beside `type` is.)

Over 0.7 s from the `go`: the phone floods with the accent (0.15 s) while
it eases to 88% of its size; the accent shape narrows through a rounded
square into a circle 42% of the phone's width (its height gives way first);
it opens out again the same way; the next screen is already under the
accent as it reaches the phone's outline; the accent fades to reveal it
and the phone grows back to full size. The shape has a soft gradient, a
thin light edge and a soft shadow. The plan's `whoosh` sounds on the `go`;
the scene the morph brings carries `"via": "morph"` in the plan.

### The end card morph

```json
"end": { "logo": "wordmark", "line": "Money, sorted.", "morph": true }
```

On `go: "end"` (or after the voice, when nothing goes there) the phone
floods with the accent, folds into the end card logo's own box (rounded at
28% of its shorter side: a rounded square for a square mark, a rounded bar
for a wordmark) and flies to exactly where the logo will be, over 0.75 s.
The last spoken line and step label clear away as the fold begins, so the
shape never crosses them. The card's own clock starts 0.33 s into the fold
(`endMorphCard`), so its line and address come that much later; the shape
lands as the voice's stretch leaves, sits on the logo's place, then grows
8% and fades while the logo fades and grows (0.9 → 1) into place: a
crossfade from the shape into whatever widget the kit's logo is.
Sounds: `whoosh` as the fold starts, `chime` as it lands (0.75 s later).
The card holds `endCardMin` (3.2 s) from its own start.

## The end card button (CTA)

```json
"end": { "logo": "wordmark", "line": "Money, sorted.", "cta": "Get Fennel" }
"end": { "logo": "wordmark", "line": "Money, sorted.",
         "cta": { "text": "Get Fennel", "url": "fennel.app/get" } }
```

- A pill in the accent under the card's line, centred on the line (on the
  safe area, which is not always the frame's middle). Text in the brand's
  ink when that reads at 4.5:1 on the accent (an `onAccent`-style dark
  text), else white (`ctaInk`). Type: the brand's text face, bold, 4.6% of
  the frame's shorter side.
- It rises in at 2.0 s on the card's clock (`ctaRise`, after the logo at
  0.5 s and the line at 1.5 s): up from below, scaling 0.92 → 1, fading in.
- At 3.1 s (`ctaPress`) it is pressed: in to 0.96 in 0.11 s, back with a
  little spring, its shadow softening, a soft white glow spreading inside
  it; the plan adds a `tap` cue there.
- The card's logo and line move up (7.5% of the frame in wide and square,
  5% in tall frames) to make room. The pill holds still on the frame while
  the card's camera drifts, as the card's words do.
- The address: `cta.url` replaces the card's own (the kit's `url` or
  `end.url`); either way it is drawn once, moved under the button, arriving
  0.45 s after it rises. With no `cta.url`, `"url": ""` on the card still
  turns the address off.
- The card holds at least `endCardCta` (4.4 s) from its own start.

The plan's `end` says `{s, card, morph, cta: {text, url?, at, press}}`.

## Orbits

A new action, on an anchor like any other:

```json
"do": { "every account": { "orbit": {
  "items": [ "Cash", { "text": "Card", "icon": "card" }, { "text": "Bank", "icon": "bank" } ],
  "lines": true,
  "around": "phone" } } }
```

| Key | Values | |
| --- | --- | --- |
| `items` | text, or `{"text", "icon"}` | the chips, in the order they come out; `"orbit": ["A", "B"]` is short for items alone |
| `icon` | `dot`, `card`, `coin`, `bank`, `cloud`, `shield`, `wallet`, `chart`, `lock`, `bell` | a small stroke icon in an accent-tinted circle; any other name draws a dot |
| `lines` | `true`/`"dashed"` (default), `"solid"`, `false`/`"none"` | from the hub to each chip |
| `around` | `"phone"` (default), a part (`{"type", "text", "nth"}`), or a point `[x, y]` in fractions of the screen | the hub |
| `hold` | seconds | how long before the chips fold back; default until the line ends + 0.8 s (`orbitHold`), never past the next screen change, at least 1 s |

On screen:

- Chips are white pills with a hairline border and a soft shadow, the
  text in the brand's ink, semi-bold. They come out one by one (0.14 s
  apart) from the hub's edge to their place on an ellipse, with a little
  pop, and orbit it slowly; then fold back into the hub's edge in reverse
  order.
- Around the phone the ellipse is wide and flat (95% of the phone's width
  either side in wide frames, 84% in tall ones) and the chips are kept to
  its sides, alternating left and right, so they stay clear of the screen
  and the frame. Around a part it is a ring a little larger than the part;
  around a point, a ring around a pulsing accent dot.
- Lines run from the hub's edge to each chip's edge: thin dashes that
  drift outward, or a solid line, with an accent highlight running out
  along each.
- Chips are sized for the frame (text 26 units of the phone's screen in
  wide, 25 in tall, 24 in square). The orbit is drawn over the phone and
  moves with it (and the camera, through focuses).
- A part hub is found in the screen as laid out, once; until then the
  orbit draws nothing.

The plan's orbit action: `{t, e, kind: "orbit", line, anchor, items:
[{text, icon}], lines, around, hold?}`.

## Engine additions (Dart API)

In `lib/src/moves/`, exported through `package:blaq_reel/blaq_reel.dart`:

- `PushShadow`: the leading-edge shadow of a slid screen.
- `SpokenReveal` (`light`, `type`, `mask`, `swap`; `SpokenReveal.of(id)`),
  `Words.spokenReveal`, `paintSpokenReveal`, `readableOn(color, ground)`.
- `PhoneMorph`, `PhoneMoves` (one scale and shift shared by the phone's
  body, screens, status bar and shape; `shown()` hides them while covered),
  `MorphShape` / `MorphPainter`, `MarkShape`, `foldInto`, `foldedCard`,
  `endLogo`.
- `CtaPill`, `ctaInk`, `withCta`, `wordsRect`, `wordsAt`, `ctaLift`,
  `liftedCard`.
- `Orbit`, `OrbitView`, `OrbitPainter`, `OrbitIcon`, `findPart`.

In the pure core (`package:blaq_reel/narration.dart`): `ActionKind.orbit`,
`OrbitItem`, `orbitIcons`, `lineReveals`, `NarrationAction.via` / `items`
/ `lines` / `hold`, `NarratedLine.reveal`, `revealOf`, `ctaOf`, and the
constants `morphLength` (0.7), `endMorphLength` (0.75), `endMorphCard`
(0.33), `ctaRise` (2.0), `ctaPress` (3.1), `endCardCta` (4.4), `orbitHold`
(0.8).

## Decisions made without asking

- A wordmark logo: the phone folds into the logo's whole box (a rounded
  bar), not a square, because a square landing on the middle of a wordmark
  crossfaded into the wrong part of it.
- The CTA's text is the brand's ink only when it reads at 4.5:1; otherwise
  white. A violet accent gets white text; a butter one gets ink.
- `swap` darkens the accent for the anchors' text to 3:1 against the ground
  or plate; the highlight band keeps the true accent.
- An orbit around the phone keeps its chips to the phone's sides (they
  would cover the screen above and below it, and leave a wide frame's top
  and bottom); a ring orbit is used for parts and points.
- Orbits stop at the next screen change, like a focus.
- The default push now has the status bar drawn once over the phone, so a
  focus's dim no longer covers the status bar.
- The phone's body, screens and status bar are hidden (not carried) once
  the fold has covered them; only the shape is carried through the fade
  into the end card. Carrying a screen moved it to another parent and
  disposed its scroll positions.
