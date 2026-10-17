# Adding a look

How the narrated looks are built, and how to add one. The spec keys are in
[`narration.md`](narration.md#looks-and-mixing); the gallery is
[`looks.md`](looks.md). This page is about the code.

## In one minute

- A **look** is data plus painters: a `Look` (`lib/src/looks/look.dart`)
  holding `tokens` (colours and ground), `type`, `device`, `camera`,
  `moves`, `props` and `end`. `narrated.dart` reads those fields and nothing
  else about a look. **No `if (look.id == …)` anywhere.**
- **A look supplies structure and motion; the app supplies colour.** Every
  colour comes from `brand.palette` (a `ReelPalette`: `base`, `baseDeep`,
  `surface`, `tint`, `glow`, `companions`, `accent`, `onAccent`, `ink`,
  `inkSoft`), on its light side (`brand.palette.light`) or its dark side
  (`brand.palette.dark`). **No hex of a hue in a look**: black and white
  only, for shadows and highlights. Mix with `ReelPalette.mix` (OKLab), and
  take a tone of a role with `ReelPalette.atTone`.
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
- **Changing look** is generic: `narrated.dart` blends the ground
  (`Backdrop.sequence`, a wipe from the phone between a light and a dark
  one), the phone's body and the camera over 0.5 s centred on each band's
  start; type, captions and moves switch with the line.

## Files

| File | What | Flutter? |
| --- | --- | --- |
| `lib/src/looks/catalogue.dart` | `LookInfo`, `LookMoves`, `LookPreview`, the move enums, `lookCatalogue`, `defaultLook` | no |
| `lib/src/looks/mix.dart` | `lookSlots`, `arcParts`, `LookPick`, `LookMix` | no |
| `lib/src/looks/beats.dart` | `LookBeats`: the script's moments, for props | no |
| `lib/src/looks/look.dart` | `Look` and its parts, `LookContext`, `LookFrame`, `LookPainter`, `LookEndCard`, `glassEndCard`, `withLight` | yes |
| `lib/src/looks/registry.dart` | `lookRegistry`, `buildLook`, `buildPick` | yes |
| `lib/src/looks/endcard.dart`, `art.dart` | shared end cards (`artEndCard`) and helpers for flat props | yes |
| `lib/src/looks/<id>.dart` | one look | yes |
| `lib/src/narration/narrated.dart` | draws the bands | yes |
| `lib/src/narration/plan.dart` | the `looks` bands; a focus's `style`, a line's `reveal`, a `go`'s `via` and the `pointer`, from the look's moves | no |

## A minimal look

```dart
/// Mint Desk, worn by a narrated reel.
library;

import 'package:flutter/widgets.dart';

import '../backdrop.dart';
import '../packs/brand.dart';
import '../palette.dart';
import 'look.dart';

/// Mint Desk: the app's pale ground washed with its accent's tint, a white
/// phone tilted a little, the line on a white plate.
Look mintLook(Brand brand, LookContext ctx) {
  const white = Color(0xFFFFFFFF);
  final p = brand.palette.light; // the app's colours on a light ground
  return Look(
    info: lookInfo('mint')!,
    tokens: LookTokens(
      ground: Backdrop(
        top: ReelPalette.mix(p.base, p.tint, 0.5),
        bottom: p.baseDeep,
        vignette: 0.06,
        light: true, // always say: the type and the logo follow it
        glows: [Glow(p.glow.withValues(alpha: p.glowAlpha))],
      ),
      ink: p.ink,
      accent: brand.accent,
      secondary: p.companions[0],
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

Its catalogue entry:

```dart
LookInfo(
  id: 'mint',
  name: 'Mint Desk',
  about: "The app's pale ground washed with its accent's tint, a white "
      'phone tilted a little, the line on a white plate.',
  suits: ['wide', 'vertical'],
  // The studio's thumbnail, in a sample app's colours (butter on grey).
  preview: LookPreview(ground: '#F3EEE2', ink: '#17181A', accent: '#FFD97A'),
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
   `plateRadius` make a frosted, rounded plate. `typeBox` and `typeInk`
   colour pills and tips. `endTokens` gives the end card other colours (the
   ground hands over to them). `inkOn(bg, brand)` and `readableField(brand)`
   find an ink, or a nudged accent field, that reads. Every colour is a
   palette role (above); `test/grounds_test.dart` draws your ground and the
   props behind the phone for a butter, a teal and a red app and fails on a
   coloured pixel more than 35° from the accent or its companions, or a
   ground within 3 tones of the screens' page.
2. **Type.** Faces default to the brand's (`display`, `text`). `size` is per
   format against Clean Studio's; `upper` sets the line in capitals;
   `label: false` hides the step label. `place` (a `LookPlace`: `align`,
   `offset`, `width`, `plate`, `textAlign`) moves the line from where its
   caption move puts it.
3. **Device.** A dark look must set `device.body` (it defaults to `ink`,
   which on a dark look is the paper colour). `glow` paints an edge glow;
   `tilt`/`turn`/`roll` pose it; `sway` and `period` drift it; `scale` sizes
   it; `at` places its centre in fractions of the frame; `radius`, `bare`,
   `fill`, `fillAlign` draw a screen without a body that fills the frame;
   `arrive: LookArrival.payoff` holds the phone back until the payoff;
   `morph` is the shape a morph passes through (`MorphForm.circle`, `star`).
   `grid: LookGrid()` puts a grid of the reel's phones round it.
4. **Camera.** `driftFrom`/`driftTo`, `focusZoom`, `liftZoom`, `liftHeight`,
   `dim`, `scrim` (the colour the rest of the screen goes), depth blur
   `aperture`/`depth`, `distance` (the eye's distance, 1100 by default),
   `pull`, `rest` and `kick` (how a focus centres its part and where it
   rests, a zoom kick on each cut), `lens` (depth of field over the whole
   world), `skimFrom`/`skimTo`, `path` (a `LookPath` for `fly`), `lift`
   (`LiftStyle.rise`, `fly`, `fan`) and `liftEdge`.
5. **Moves.** Defaults live in the catalogue entry (`LookMoves`), so the
   plan and the studio know them without Flutter. `hand`: `finger`,
   `cursor`. `focus`: `ring`, `brackets`, `spot`. `reveal`: `spoken`,
   `type`, `mask`, `swap`. `transition`: `push`, `morph`, `zoomThrough`,
   `cut`, `fly`. `captions`: `beside`, `plate`, `pill`, `cards`, `over`.
   `tips`: whether every tap gets a tooltip.
6. **Props.** `LookProps(behind:, front:)` painters draw flat in the frame
   on every frame of the voice's stretch. Use `frame.strength` for every
   alpha (it is how props fade when the look changes), `frame.phone` to
   place things round the phone, `frame.t` to animate. Keep them a function
   of time only. If the props set words of their own (a step card, a
   column of steps), declare where with `keep: (stage, phone) => [rects]`,
   so a product diagram keeps clear of them. To follow the script: `frame.beats` (`LookBeats`: steps,
   cuts, words, anchors, the payoff), `frame.lines`, `frame.current`,
   `frame.line`, `frame.anchors`, `frame.lineBoxes`; for a camera that
   moves through space, `frame.pose`, `project`, `plane`, `travel`, `speed`.
7. **End card.** `end:` is a `LookEnd` (`Scene Function(LookEndCard)`):
   `glassEndCard` (the default), `kineticEndCard`, `glowEndCard`,
   `artEndCard`, or your own. Put no cues in it; the plan's chime plays.
   Lay words out under the logo's real box with `card.logoBox(y)` and
   `card.under(box)`; keep the logo the last layer built from the clock (a
   fold lands on it) and move it and the line up by `card.lift` (a button
   comes under them).
8. **Catalogue entry** (id, name, `about`, `suits`, `origin: 'new'`,
   `preview` colours and `move`, `moves`) and **registry entry**, in the
   catalogue's order.
9. **Tests.** `test/looks_test.dart` builds and paints every registered
   look at eight moments in wide and vertical, checks the line reads at
   4.5:1, and checks catalogue and registry agree; run it. Add a test for
   anything your look adds to the engine.
10. **Stills, wide and vertical.** In an app with BlaqReel set up, a spec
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
  compares its frames with saved ones. Change a default and the goldens
  fail; set the value in your look instead.
- **Packs stay as they are.** A pack's look is shared only where it is
  cheap and safe (`KineticLaunch.groundOf`, `DarkGlow.groundOf`,
  `GlassLayers.backdropOf`); the packs' own tests must not change.
- `catalogue.dart`, `mix.dart`, `beats.dart` and `plan.dart` never import
  Flutter: the command line reads them.
- Public repository: only made-up app names in examples.

## Shipping a font

A look may name a face the package bundles: `LookType(display:
antonFamily)`. The renderer loads every bundled face before it draws a
frame, once per process, as `packages/blaq_reel/<Family>`, and registers its
licence.

1. Put the font file(s) and the SIL OFL text under `lib/src/fonts/`. Only
   SIL OFL faces.
2. Add a `BundledFont(family:, files:, licence:, credit:)` to `bundledFonts`
   in `lib/src/fonts.dart` and a `const <name>Family =
   'packages/blaq_reel/<Family>'`.
3. Name it in the look's `LookType`. A face with one weight needs `weight`
   set to that weight (Anton is 400), or Flutter draws a fake bold.

The files are read from disk through the app's package config and are not
declared in `pubspec.yaml`, so an app never bundles them.

## Open

- The intro is still Glass Layers' opening on the intro look's ground; a
  `LookOpen` like `LookEnd` would let a look open its own way.
- `LookFrame.phone` is the phone at rest: props do not follow a focus zoom,
  and the wipe between grounds starts from the phone at rest.
- Square and portrait frames draw in every look but were tuned less than
  wide and vertical.
