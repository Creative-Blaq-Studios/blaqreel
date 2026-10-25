# Promos as data and as code

## Promos as data: the spec

A promo is `app_reels/specs/<name>.json`. Parts are found
by the names the map gives them, so a spec needs no Dart. Specs whose name
starts with `_` are the studio's scratch files and stay out of the lists.
(A narrated reel's spec is in [`docs/narration.md`](../narration.md).)

```json
{
  "pack": "glass",
  "format": "vertical",
  "look": "mesh",
  "length": 30,
  "sound": "effects",
  "open": { "logo": "mark", "lines": ["Who paid for {groceries}?"], "length": 3.4 },
  "beats": [
    {
      "screen": "add",
      "word": "Add it.",
      "move": "tap",
      "parts": [
        { "type": "TextField", "to": [-9, -174], "scale": 1.18,
          "typing": { "text": "5000", "at": 4150, "every": 220 } },
        { "type": "AppCard", "text": "FOR", "layer": 2 }
      ],
      "words": { "places": { "vertical": { "pos": "bl", "dy": 9.2 } } }
    }
  ],
  "end": { "logo": "wordmark", "line": "Shared money, no awkward chats.", "length": 4.7 }
}
```

### The reel

| Key | Values | |
| --- | --- | --- |
| `pack` | `glass`, `kinetic`, `glow`, `story` | the style pack |
| `format` | `vertical`, `wide`, `square`, `portrait` | |
| `look` | `ink`, `mesh`, `butter`, `echo`, `studio`, `grid` | the ground's look (a pack's grounds; narrated looks are another list) |
| `ground` | a [ground](#a-ground) | a moving ground for the whole reel |
| `words` | a [words style](#words) | how every beat's words look |
| `length` | seconds | the video's length: the beats speed up or slow down to fit; the intro and end card keep theirs |
| `pace` | number | how fast the beats play, if `length` is not set |
| `sound` | `all`, `effects`, `silent` | silent renders no audio track |
| `music` | `none`, a path, or `{"file", "offset"}` | `none` is the same as `"sound": "effects"` |
| `beatSync` | `true`, or `{"snap", "within", "at"}` | scene changes snap to the music's beats; the reel keeps its length |
| `open` | an [intro](#the-intro-and-the-end), a logo name, `{"hero": "<scene>"}`, or `false` | |
| `end` | an [end card](#the-intro-and-the-end) | |
| `thumbnail`, `loop` | as for a narrated reel | the poster image and a silent loop |
| `flip` | `true` | the beats swing the other way, first to the left |
| `motionBlur` | frames | blended per output frame |
| `hook`, `problem`, `meetLine`, `proof` | lines | Story Ad only |

### A beat

| Key | |
| --- | --- |
| `screen` | the kit's id for the screen or component |
| `word` | its words (Glass Layers, Story Ad); `line` for Kinetic Launch and Dark Glow |
| `parts` | what lifts, in order: [parts](#a-part) |
| `move` | `lift`, `scan`, `spread`, `fan`, `zoom`, `tap`, `pop`, `orbit` |
| `length` | seconds; 5.6 by default |
| `words` | its own [words style](#words), over the reel's |
| `look`, `ground` | its own ground |
| `zoom`, `framing` | the screen's size and place in frame |
| `media` | [pictures and clips](#media) in this beat |
| `type`, `typeInto` | text typed into a field that stays on the screen, and which field |
| `skip` | `true` leaves it out of the video |

### A part

| Key | |
| --- | --- |
| `type`, `text`, `nth` | which widget: its type, the text inside it, and which of several |
| `to` | `[x, y]` where it lands, from the screen's centre |
| `z`, `scale`, `tilt`, `turn`, `roll` | height, size, rotation in degrees |
| `delay`, `rise` | ms after the screen settles; ms to rise |
| `scan` | `true` for a scan line as it rises |
| `layer` | stacking among the beat's parts, whatever their heights |
| `typing` | `{ "text", "at" (ms into the beat), "every" (ms a key), "sound" }` |

### Words

`color`, `accent`, `size` (80 is a beat word in 9:16), `weight` (100–900),
`reveal` (`letters`, `words`, `type`, `fade`), `at`, `until` (seconds),
`plate` (`none`, `soft`, `solid`), `layer` (`behind` for behind the phone),
and `places`, one per format: `{ "vertical": { "pos": "bl", "dx": 0, "dy": 5, "width": 80 } }`.
`pos` is two letters, `t`/`m`/`b` then `l`/`c`/`r`; `dx`, `dy` and `width`
are percentages of the frame.

### The intro and the end

| Key | Intro (`open`) | End card (`end`) |
| --- | --- | --- |
| `logo` | `mark` by default; `null` for none | `wordmark` by default; `null` for none |
| `length` | seconds; about 1.4 a line, plus 2 for a logo | 4.7 |
| `lines`, `reveal` | hook lines before the logo, and how they arrive | |
| `line`, `url` | | a closing line; the address (`false` for none, the kit's by default) |
| `words` | the lines' style | |
| `lineWords`, `urlWords` | | the line's and address's style |
| `logoScale`, `logoPlaces` | the logo's size, and place per format | same |
| `entrance` | `zoom` for the studio's zoom on top of the logo's own animation | same |
| `fan`, `blur` | | the screens fanned behind it (`false` for none), and how soft (0–4) |
| `off` | `true` turns it off and keeps its settings | same |

### A ground

In the app's own colours, with no hexes:

```json
{ "preset": "silk", "mood": "match", "speed": 1, "seed": 7, "grain": true }
```

`preset` (or `pattern`) is one of `drift`, `aurora`, `breathe`, `orbit`,
`sweep`, `bokeh`, `grid`, `mesh`, `silk`, `ribbons`, `rays`. `mood` is
`match` (the screens' brightness, a few tones off their page; the
default), `lifted` (the same side, toward the accent's hue), `deep` (dark,
whatever the screens are) or `bold` (the accent as the field); `light`
picks a side. `beat` pulses the first colour at that tempo; `grain` (true,
or 0 to 1) adds film grain, drawn in the frame so stills match the video.
Light grounds take dark words. Every pattern is a pure function of time
and `seed`, and moves slower than the screens (cycles of 12 to 30 s at
speed 1); `silk` (slow folds of domain-warped noise) and `mesh` (four
colours melting, their centres wandering) are shaders, with a CPU
fallback.

Or in colours of its own:

```json
{ "pattern": "mesh",
  "palette": { "top": "#F5E6C8", "bottom": "#E8E2F4",
               "colours": ["#FFD97A", "#F2A65A", "#F7E3A8"], "light": true,
               "ink": "#17181A" } }
```

### Media

Pictures and clips, generated by an AI or your own, live in
`app_reels/media/`:

```json
"ground": {"image": "app_reels/media/bg.png", "dim": 0.2},
"hand": {"image": "app_reels/media/hand.png", "tip": [0.32, 0.04], "width": 200},
"media": [
  {"image": "app_reels/media/spark.png", "box": [70, 8, 22, 12],
   "at": 1.2, "until": 4, "move": "float"},
  {"frames": "app_reels/media/waves", "fps": 30, "box": [0, 0, 100, 100],
   "behind": true, "fit": "cover", "opacity": 0.6},
  {"hero": "orbit", "at": 1.5, "box": [50, 0, 50, 50], "behind": true}
]
```

- **A ground picture** fills the frame behind everything and breathes
  slowly; `dim` darkens it (or lightens a light one) so screens and words
  read on it.
- **A hand** does every tap in place of the round fingertip, reaching in
  over the screen and anything lifted; `tip` is where its fingertip is in
  the picture, as fractions. `dart run blaq_reel media cutout` makes one
  from a photo.
- **Media** go on the reel, a beat, the intro or the end card: a picture, a
  folder of frames (`dart run blaq_reel media frames clip.mp4 --name
  waves` turns a video into one), or a rendered 3D hero clip (`hero`). `box`
  is left, top, width and height in percent of the frame; `at` and `until`
  in seconds; `behind` puts it behind the screens; `move` is `none`,
  `float`, `rise`, `drift`, `zoom`, `spin` or `pop`; `fit` is `contain`,
  `cover` or `fill`; `loop: false` holds a clip's last frame.

## Reels as code

A Dart reel is a function from a format to a `Reel`, registered in
`render_test.dart`:

```dart
// app_reels/cuts/promo.dart
Reel promo(ReelConfig config, Format format) => GlassLayers(
  brand: Brand.from(config),
  format: format,
  open: (t) => AppMark(progress: progress(t, 150.ms, 1500.ms)),
  beats: [
    GlassBeat(
      'Share.',
      screen: homeScreen,
      lift: [Pick.type<WalletSummaryCard>()],
      move: GlassMove.spread,
    ),
    GlassBeat(
      'Add it.',
      screen: const AddExpenseScreen(),
      lift: [Pick.type<TextField>()],
      partMoves: [PartMove(typing: PartTyping('186'))],
    ),
  ],
  end: GlassEnd(logo: (t) => const AppWordmark(), logoSize: const Size(340, 110),
      line: 'Shared money, no awkward chats.'),
).build('promo');
```

```dart
reels: {'promo': (format) => promo(config, format)},
```

Below the packs, scenes can be written directly with layers, cameras and
tracks: see [The building blocks](packs.md#the-building-blocks) and the skill's
`reference.md`. Narrated reels are built from specs by `NarratedReel`; the
narration core (`package:blaq_reel/narration.dart`) is plain Dart.
