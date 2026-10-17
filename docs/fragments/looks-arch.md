# Looks: the architecture, and how to add one

For whoever adds the next looks (`steps`, `type`, `bleed`, `saas`, `violet`,
`blocks`, `wall`, `spot`, `tilt`, `pills`, `macro`, `words`, `shapes`,
`neon`, `data`, `tunnel`, `drawn`, `orbit`, `hero`). The spec keys are in
[`../narration.md`](../narration.md) → Looks and mixing; this file is about
the code.

## In one minute

- A **look** is data plus painters: a `Look` (`lib/src/looks/look.dart`)
  holding `tokens` (colours and ground), `type`, `device`, `camera`,
  `moves`, `props` and `end`. `narrated.dart` reads those fields and nothing
  else about a look. **No `if (look.id == …)` anywhere.**
- Each look is **one file** in `lib/src/looks/` exporting a builder,
  `Look fooLook(Brand brand, LookContext ctx)`.
- The **catalogue** (`lib/src/looks/catalogue.dart`, pure Dart, no Flutter)
  lists every look: id, name, one line, the formats it suits, its origin,
  the studio's thumbnail colours, and its default moves. The command line
  and the studio read it.
- The **registry** (`lib/src/looks/registry.dart`) maps ids to builders. A
  test fails if the catalogue and the registry disagree.
- **Mixing** (`lib/src/looks/mix.dart`, pure Dart): `LookMix.of(spec,
  format:)` works out, for each line, the intro and the end card, a
  `LookPick` (the look in force plus borrowed slots). The plan turns picks
  into `looks` bands; the engine builds each band's `Look` with
  `buildPick`, which applies `Look.borrow(slot, other)` slot by slot.
- **Changing look** is generic: `_Looks` in `narrated.dart` blends the
  ground (`Backdrop.sequence`), the phone's body and the camera over 0.5 s
  centred on each band's start; type, captions and moves switch with the
  line.

## Files

| File | What | Flutter? |
| --- | --- | --- |
| `lib/src/looks/catalogue.dart` | `LookInfo`, `LookMoves`, `LookPreview`, the move enums, `lookCatalogue`, `defaultLook` | no |
| `lib/src/looks/mix.dart` | `lookSlots`, `arcParts`, `LookPick`, `LookMix` (resolution, `check`) | no |
| `lib/src/looks/look.dart` | `Look` and its parts, `LookContext`, `LookFrame`, `LookPainter`, `LookEndCard`, `glassEndCard`, `withLight` | yes |
| `lib/src/looks/registry.dart` | `lookRegistry`, `buildLook`, `buildPick` | yes |
| `lib/src/looks/<id>.dart` | one look | yes |
| `lib/src/narration/narrated.dart` | draws the bands | yes |
| `lib/src/narration/plan.dart` | the `looks` bands; a focus's `style` and `pointer` from the look's moves | no |

## A minimal look

```dart
/// Mint Desk, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../packs/brand.dart';
import 'look.dart';

/// Mint Desk: a cool mint ground, a white phone tilted a little, the line on
/// a white plate. (Say what it looks like and where it came from.)
Look mintLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
  return Look(
    info: lookInfo('mint')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: const Color(0xFFE6F7EF),
        bottom: const Color(0xFFCDEEDD),
        vignette: 0.06,
        light: true, // always say: the type and the logo follow it
      ),
      ink: brand.ink,
      accent: brand.accent,
      secondary: mix(brand.accent, white, 0.5),
      plate: white.withValues(alpha: 0.95),
      typeBox: brand.ink,
      typeInk: white,
    ),
    type: const LookType(weight: 800, tracking: -0.02),
    device: const LookDevice(body: white, tilt: 6, turn: -10, sway: 2),
    camera: const LookCamera(focusZoom: 1.4),
    props: LookProps(behind: _rings),
  );
}

/// Two soft rings behind the phone, fading with the look.
void _rings(Canvas canvas, Size stage, LookFrame f) {
  final c = f.phone.center;
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = stage.width * 0.004
    ..color = f.look.tokens.accent.withValues(alpha: 0.5 * f.strength);
  for (final r in [0.62, 0.8]) {
    canvas.drawCircle(c, f.phone.height * r, paint);
  }
}
```

Its catalogue entry (insert it where the planned list puts it, so parallel
branches touch different lines):

```dart
LookInfo(
  id: 'mint',
  name: 'Mint Desk',
  about: 'A cool mint ground, a white phone tilted a little, the line on a '
      'white plate.',
  suits: ['wide', 'vertical'],
  preview: LookPreview(ground: '#DDF3E8', ink: '#17181A', accent: '#FFD97A'),
  moves: LookMoves(captions: CaptionMove.plate),
),
```

And its registry line, `'mint': mintLook,`, plus an export in
`lib/blaq_reel.dart` (`export 'src/looks/mint.dart';`).

## Checklist

1. **Tokens.** `ground` is a `Backdrop` that says `light: true` or `false`
   (wrap a pack's ground in `withLight`). `ink` is the spoken line's colour
   and must read on the ground (wide) and on `plate` (tall). `accent` marks
   anchors; `marker` softens it when the full accent is too loud;
   `onAccent` is the ink on accent pills and cards. `plateBlur` and
   `plateRadius` make a frosted, rounded plate (Glass Layers).
2. **Type.** Faces default to the brand's (`display`, `text`); set your own
   only if the font ships with BlaqReel (see Open). `size` is per format
   against Clean Studio's; `upper` sets the line in capitals; `label: false`
   hides the step label.
3. **Device.** A dark look must set `device.body` (it defaults to `ink`,
   which on a dark look is the paper colour). `glow` paints an edge glow;
   `tilt`/`turn`/`roll` pose it; `sway` and `period` drift it; `scale`
   sizes it in the frame; `morph` is the shape a morph passes through
   (`MorphForm.circle`, `star`).
4. **Camera.** `driftFrom`/`driftTo` (zoom over the reel), `focusZoom`,
   `liftZoom`, `liftHeight`, `dim`, and depth blur `aperture`/`depth` (the
   focus follows lifted parts, so the screen softens under a lift).
5. **Moves.** Defaults live in the catalogue entry (`LookMoves`), so the
   plan and the studio know them without Flutter. `hand`: `finger`,
   `cursor`. `focus`: `ring`, `brackets`, `spot`. `reveal`: `spoken`,
   `type`, `mask`, `swap`. `transition`: `push`, `morph`, `zoomThrough`,
   `cut`. `captions`: `beside`, `plate`, `pill`, `cards`.
6. **Props.** `LookProps(behind:, front:)` painters draw flat in the frame
   (behind the phone, or over it under the words) on every frame of the
   voice's stretch. Use `frame.strength` for every alpha (it is how props
   fade when the look changes), `frame.phone` to place things around the
   phone, `frame.t` (seconds) to animate. Keep them a function of time
   only.
7. **End colours, grid.** `endTokens` gives the end card other colours
   (Violet Glow ends on white); the ground hands over to them, by a wipe
   when one is light and the other dark. `grid: LookGrid()` puts a grid
   of the reel's phones round the phone, the camera pulling back on it as
   the look comes in and at each chapter (Type Wall). Props that echo the
   words read `frame.line`, `frame.anchors` and `frame.lineStart`.
8. **End card.** `end:` is a `LookEnd` (`Scene Function(LookEndCard)`):
   `glassEndCard` (the default: Glass Layers' card with the screens fanned
   behind the logo), `kineticEndCard`, `glowEndCard`, or your own. Put no
   cues in it; the plan's chime plays. Check tall frames: the logo box is
   large there; `card.logoBox(y)` and `card.under(box)` lay words out
   under the logo's real box. Keep the logo the last layer built from the
   clock (a fold lands on it) and move it and the line up by `card.lift`
   (a button comes under them).
9. **Catalogue entry** (id, name, `about`, `suits`, `origin: 'new'`,
   `preview` colours and `move`, `moves`) and **registry entry**.
10. **Tests.** `test/looks_test.dart` already builds and paints every
    registered look at eight moments in wide and vertical, checks the line
    reads at 4.5:1, and checks catalogue and registry agree; run it. Add a
    test for anything your look adds to the engine.
11. **Stills, wide and vertical.** In an app with BlaqReel set up, a spec
    with `"look": "<id>"`, then `dart run blaq_reel stills <reel> -f wide
    --at 2,5,9,13` and `-f vertical`. Look at every frame: the line, the
    step label, a focus, a lift, the end card. Then a mixed spec (a chapter
    in your look, a borrow from it) to see it hand over.

## Rules

- **Pure product.** Screens, type, shapes and light only: no people,
  hands, faces or characters (a drawn world has props, never figures).
- **Readable.** The spoken line holds 4.5:1 against what it sits on, in
  every format. Faint unspoken words are the reveal, not a licence for low
  contrast once lit.
- **Data, not branches.** If a look needs something the engine cannot do,
  add it generically: a field on a `Look` part, or a new value in a move
  enum (`catalogue.dart`) handled in `narrated.dart` for every look. Then
  document it here and in `narration.md`.
- **Do not change Clean Studio.** The defaults of `LookType`, `LookDevice`
  and `LookCamera` are Clean Studio's, and `test/looks_golden_test.dart`
  compares its frames with ones saved before looks were a system. Change a
  default and the goldens fail; set the value in your look instead.
- **Packs stay as they are.** A pack's look is shared only where it is
  cheap and safe (`KineticLaunch.groundOf`, `DarkGlow.groundOf`,
  `GlassLayers.backdropOf`); the packs' own tests must not change.
- `catalogue.dart`, `mix.dart` and `plan.dart` never import Flutter: the
  command line reads them.
- Public repository: only made-up app names in examples.

## Decisions made here

- **Chapters key by name or by part.** `chapters` takes a line's chapter
  name (case, spaces, `-` and `_` ignored) or `intro`, `hook`, `steps`,
  `payoff`, `end`; a name wins over a part. Parts follow the chapters:
  `hook` is the first chapter when there are two or more, `payoff` the last
  when there are three or more.
- **A line's look and borrow hold until the next chapter** (or another
  line's), so a chapter's own look comes back when it starts. A line's
  `borrow` replaces the line borrow carried; `{}` clears it. `lines[].borrow`
  is new in the contract, for the studio's per-scene settings.
- **The end card is the reel's look unless told**, not the last line's.
- **Bands start when their first line comes on screen** (`show.s`), not at
  its first word, so the ground has turned by the time the words light.
- **`ground` borrows the whole palette** (ground, ink, plate, props): ink
  must follow the ground or the line stops reading.
- **The spec's own `ground` dresses the reel's look only**, where a part
  comes from it; other looks keep theirs.
- **Moves defaults are catalogue data** so the plan can resolve a focus's
  `style` and the `pointer` without Flutter.
- **A borrow names a look, never a move value.** `"reveal": "type"` would be
  ambiguous (the `type` look, or typed words); a line's own `reveal` and a
  `go`'s `via` (Moves B) set move values directly.
- **Unknown looks fail at render**, listing where they are named and the
  known ids; the plan itself stays data, and the studio shows
  `studio.unknownLooks`. Planned looks that are not built yet are unknown.
- The example spec's end card moved from `violet` (not built) to `glow`.
- `BLAQ_REEL_LOOK` (the `looks` command's define) also overrides a narrated
  reel when it names a look, stripping every other choice of look.

## What falls back today

Nothing: since Moves B was merged, every move value is drawn. A look's
`reveal` feeds the plan's line reveal and its `transition` the plan's
`via` (see [`looks-g2.md`](looks-g2.md) for the precedence). `hand:
cursor` and `focus: brackets` are Moves A's. `spot` is the focus without a
ring and with a heavy dim.

## Open

- **Fonts.** No look ships its own face yet. To add one, bundle an
  OFL-licensed font in the package's `pubspec.yaml`, refer to it as
  `packages/blaq_reel/<Family>`, make the render worker load it (a host
  only loads the app's fonts today), and add its licence. Until then use
  the brand's faces with weight, case and tracking.
- **The intro** is still Glass Layers' opening on the intro look's ground;
  a `LookOpen` like `LookEnd` would let a look open its own way.
- `LookFrame.phone` is the phone at rest: props do not follow a focus zoom.
