# Moves A: cursor, brackets, counters, pills (for the integration step)

What users can now write in a narrated spec, and what each move draws, to
merge into `reference.md`, `README.md`, `SKILL.md` and the changelog. Also
a fix: soft shadows in a reel's first scene.

## In a spec

| Key | Where | Values | |
| --- | --- | --- | --- |
| `hand` | reel | `"cursor"` | a desktop pointer clicks and types instead of the fingertip (a `{"image"}` map is still a hand picture) |
| `focusStyle` | reel | `ring` (default), `brackets` | how every focus marks its part, unless the action says |
| `style` | a `focus` | `ring`, `brackets` | `{"focus": {"type": "Row", "style": "brackets"}}`, `{"focus": {"box": [l, t, w, h], "style": "brackets"}}`, or beside it: `{"focus": [l, t, w, h], "style": "brackets"}` |
| `count` | action | see below | a figure on the screen counts up while its anchor is said |
| `pill` | action | see below | a pill pops beside a part, with a tick if asked |

### `count`

```json
"count": {"to": 18240.5, "from": 0, "box": [0.1, 0.19, 0.46, 0.05],
          "prefix": "R", "decimals": 2, "group": ",", "point": ".",
          "suffix": "", "bg": "#15171C", "color": "#FFFFFF", "hold": 1.2}
```

| Key | Default | |
| --- | --- | --- |
| `to` | 0 | where it lands; normally the figure the screen shows |
| `from` | 0 | where it starts |
| `box` or `part` | | the figure: a box in fractions of the screen, or a part (`{"type": "BalanceFigure"}`, `{"type": "Text", "text": "R6,482.15"}`) |
| `prefix`, `suffix` | none | written around the figure: `R`, `$`, ` kg`. No currency is ever assumed |
| `decimals` | 2 if `to` has a fraction, else 0 | places after the point |
| `group`, `point` | `,` and `.` | thousands separator and decimal mark (`" "` and `","` for 18 240,50) |
| `bg` | read from the screen | the patch's colour, `#RRGGBB` |
| `color` | the real figure's | the number's colour, `#RRGGBB` |
| `hold` | stays | seconds the patch stays after landing, then fades to show the real figure |

### `pill`

```json
"pill": {"text": "Saved", "at": {"type": "SaveButton"}, "tick": true,
         "glow": true, "place": "above", "hold": 2}
```

Or just `"pill": "Saved"`.

| Key | Default | |
| --- | --- | --- |
| `text` | | what it says |
| `at` | the middle of the screen | a part, a point `[x, y]` or a box `[l, t, w, h]` in fractions of the screen |
| `tick` | false | a disc with a tick that draws itself |
| `glow` | true | a soft glow in the accent as it pops |
| `place` | `above` | `above`, `below`, `left`, `right` or `center` of its target |
| `hold` | to the line's end + 0.6 s | seconds it stays |

## What each move draws

| Move | On screen |
| --- | --- |
| cursor | A white arrow with an ink outline and a soft shadow, scaled with the phone (34 units tall on a 393-wide screen). It shows 0.6 s before it first sets off, near its first target, glides on a gently bowed, eased path (0.42 to 0.9 s by distance) and arrives 0.11 s before the press; the press still lands 0.08 s before the anchor word. It presses (shrinks 12 %, a ripple in the ink spreads) and rests, stepping back a few units and drifting faintly. Over typing (into a field or a box) it turns into an I-beam on the field, clicks, and stays until the typing ends. It stays on screen between taps and across screen changes; it fades out and comes back by the next target only when that is on another screen and more than 45 % of the screen's width away |
| brackets | Four corner brackets in the look's accent, thin with a soft dark edge so a pale accent reads on a pale screen, close in on the part from a quarter larger than it to just outside it, a touch past and back (0.5 s). They keep inside the screen. The focus's zoom (×1.55) and dim stay as they were; brackets replace only the ring |
| count | A patch in the colour the screen paints behind the figure (read from the screen: the last solid fill under it), covering the figure's line, and the number running from `from` to `to` with an ease-out over the anchor's spoken span (at least 0.8 s). It is set in the real figure's own type (face, weight, colour, size, alignment) when the figure is found as text under the box, else in the brand's text face at 72 % of the box height. Digits are of one width while they run, so the number holds still |
| pill | A dark pill in the look's ink with light words, beside its target, kept inside the screen (above a part too near the top, it goes below). It pops 0.6 → 1.04 → 1 over 0.38 s with a soft accent glow that settles; the tick's disc pops in the accent and its stroke draws over 0.34 s. It is drawn over the focus dim. It fades at its end. A `pop` sound plays as it comes |

## The plan (`narrationPlan`)

- Every `focus` action carries `style` (`ring` or `brackets`).
- `count` actions: `t`, `e` (when it lands), `box` or `part`, `from`,
  `to`, `prefix`, `suffix`, `decimals`, `group`, `point`, and `bg`,
  `color`, `hold` when given.
- `pill` actions: `t`, `e`, `text`, `at` (a point or box) or `part`,
  `tick`, `glow`, `place`, `hold` when given; `sfx` gets a `pop` at `t`.
- Top level: `pointer`, `finger`, `cursor` or `hand`.
- New constants: `countMin` (0.8 s), `pillHold` (0.6 s). New function:
  `formatFigure(value, {decimals, group, point, prefix, suffix})`.

## Engine additions (Dart API)

- `ScreenMove` (on `Layer.screen(moves:)`): something drawn over a screen
  for a while, on or beside a part (`where`) or a box; `MoveTarget` is what
  the stage found there (its rect, the colour behind it, its text's style).
- `CountUp`: a figure counting up over the real one.
- `PillPop` and `PillPlace`: a pill popping in.
- `Pointer` (on `Layer.screen(pointer:)`), `PointerStop`, `PointerPose`,
  `pointerAt`, `PointerPainter`, `pointerArrive`, `pointerGlide`: the
  desktop pointer. The stage gathers every tap and typing of a scene's
  pointer screens into one path, so the pointer moves across screens that
  take turns in one phone.
- `Spotlight(brackets: color)` and `paintBrackets`: corner brackets.

## Decisions made

- `"hand": "cursor"` reuses the existing key rather than adding one; the
  cursor is narrated-only for now (packs do not read it).
- The count patch stays on the landed figure by default (`hold` fades it).
  With the type read from the real text, the patch and the real figure are
  the same, so either way is seamless.
- A count's patch covers the figure's own text line, widened to the box,
  not the whole box, so a loosely drawn box never hides a label above it.
- The pill's tick is off by default, the glow on.
- Brackets keep inside the screen: a part whose box includes its margins
  (a `Container(margin:)`) still gets four visible corners.

## The shadow fix

Every pack's first scene drew the phone's shadow (and any app card with a
`ShapeDecoration` shadow) as a solid black block offset under it. Cause:
`ShapeDecoration`'s painter makes its shadow paints once, the first time it
paints, and keeps them; `ReelRenderer.mount` pumped the first frame while
flutter_test's `debugDisableShadows` was still on, so those paints had no
blur, for the rest of the reel. Scenes first painted later (during a seek,
with shadows on) were fine. `mount` now runs with shadows on too, and
restores the flag before the test ends. `test/shadow_test.dart` checks the
blur spreads past where a solid block would stop.
