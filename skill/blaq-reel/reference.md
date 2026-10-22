# BlaqReel reference

Everything an agent needs to write and render a reel. Paths are relative
to the app's folder; commands run there as `dart run blaq_reel <command>`.

- [Setting up](#setting-up)
- [The spec](#the-spec): a promo as data, `app_reels/specs/<name>.json`
- [Narrated reels](#narrated-reels): `lines`, anchors, actions, voices, looks
- [Media](#media)
- [The command line](#the-command-line)
- [Output](#output)
- [Reels in Dart](#reels-in-dart)

The full reference for narrated reels, with every key and the plan they
make, is `docs/narration.md` in the BlaqReel repository (two folders up
from this file in a clone); the looks are in `docs/looks.md`. How a reel
should move (eases, durations, the camera, what is banned) is
[`MOTION.md`](MOTION.md), beside this file: read it before writing moves.

## Setting up

```yaml
# pubspec.yaml
dev_dependencies:
  blaq_reel:
    git:
      url: https://github.com/Creative-Blaq-Studios/blaqreel.git
      path: blaq_reel
      ref: main
    # or: path: ../BlaqReel/blaq_reel
```

`dart run blaq_reel init` writes `app_reels/`: `reel.yaml`, `host.dart`,
`render_test.dart`, a first reel in `cuts/`, `REELS.md`. Then:

```yaml
# app_reels/reel.yaml
name: My App
fps: 30
format: vertical          # vertical 1080×1920, wide 1920×1080, square, portrait 4:5
out: app_reels/out
ffmpeg: /opt/homebrew/bin/ffmpeg
music: pad                # a synthesized placeholder, or a path to a track
sound: app_reels/sound
brand: {ink: "#17181A", accent: "#FFD97A", paper: "#F1F1F3",
        # optional: the screens' page, card, quiet text and on-accent colours
        # page: "#F1F1F3", card: "#FFFFFF", inkSoft: "#65686F", onAccent: "#17181A",
        fonts: {display: packages/my_shared/Gabarito, text: packages/my_shared/PlusJakartaSans}}
```

```dart
// app_reels/host.dart: how a screen is drawn
final host = ReelHost(
  wrap: (screen) => ProviderScope(
    overrides: demoOverrides,
    child: MaterialApp(theme: AppTheme.light, debugShowCheckedModeBanner: false,
      home: Material(type: MaterialType.transparency, child: screen)),
  ),
  ready: (tester) async {},    // once mounted: load fonts, warm caches
  settle: (tester) async {},   // once lifted parts are copied
  cues: {'speech': speech.hear}, // the app's seams a `hear` action feeds
);
```

A kit's `device` (default `Device.iphone`: a 393×852 screen, insets 59 and
34, corners 55, a 12-unit bezel) is the one phone: its screens are captured
at that size, and the 2D and 3D phones are built to it. Change it in the kit,
never in one renderer.

```dart

// app_reels/kit.dart: what a spec can use
final kit = ReelKit(
  screens: {
    'home': const ReelScreen(HomeScreen(), label: 'Home'),
    'save': ReelScreen.component(SaveButton(), label: 'Save button',
        size: const Size(320, 64),
        taps: [Tap(where: Pick.type<SaveButton>(), at: 1.s, press: true)]),
  },
  logos: {   // built from the clock, so they animate
    'mark': (t, color) => AppMark(color: color, progress: progress(t, 150.ms, 1500.ms)),
    'wordmark': (t, color) => AppWordmark(color: color),
  },
  logoSizes: const {'mark': Size(220, 220), 'wordmark': Size(340, 110)},
  statusBar: const MyStatusBar(), liftRadius: 24, url: 'myapp.com',
  // The app's theme: every ground's colours come from it. Its real tokens,
  // or ReelPalette.fromTheme(AppTheme.light); null uses reel.yaml's brand.
  palette: ReelPalette.fromTokens(page: AppColors.light.bg,
      card: AppColors.light.card, ink: AppColors.light.ink,
      inkSoft: AppColors.light.ink2, accent: AppColors.light.accent,
      onAccent: AppColors.light.onAccent),
);

// app_reels/render_test.dart
void main() {
  final config = ReelConfig.load('app_reels/reel.yaml');
  blaqReelMain(config: config, host: host, kit: kit, reels: {});
}
```

Every spec in `app_reels/specs/` is then a reel, by its file name. Names
starting with `_` are the studio's scratch files.

For narrated reels, once per machine: `dart run blaq_reel voice setup`
(Kokoro and the listening models in `~/.blaqreel`; Python 3.10 to 3.13) and
`brew install whisper-cpp` (or a built `whisper-cli` in `~/.blaqreel/bin`).
`doctor` shows them under "Narration (optional)". Hosted voices read
`OPENAI_API_KEY`, `AZURE_SPEECH_KEY` + `AZURE_SPEECH_REGION`, or
`ELEVENLABS_API_KEY` from the environment only. Hero clips need Chrome;
device clips need Maestro and an iOS simulator or a running Android
emulator. An app that should render in other languages gives its host
`locale: reelLocale` (or follows the device) and its own
`localizationsDelegates` and `supportedLocales`.

## The spec

```json
{
  "pack": "glass",
  "format": "vertical",
  "look": "mesh",
  "length": 30,
  "sound": "effects",
  "open": {"logo": "mark", "lines": ["Who paid for {groceries}?"]},
  "beats": [
    {"screen": "home", "word": "Share.", "move": "spread",
     "parts": [{"type": "WalletSummaryCard"}, {"type": "AppCard", "text": "Activity"}]},
    {"screen": "add", "word": "Add it.", "move": "tap",
     "parts": [{"type": "TextField", "typing": {"text": "186"}}]}
  ],
  "end": {"logo": "wordmark", "line": "Shared money, no awkward chats."}
}
```

### The reel

| Key | Values |
| --- | --- |
| `pack` | `glass` (Glass Layers), `kinetic` (Kinetic Launch), `glow` (Dark Glow), `story` (Story Ad) |
| `format` | `vertical`, `wide`, `square`, `portrait` |
| `look` | `ink`, `mesh`, `butter`, `echo`, `studio`, `grid` |
| `ground` | a [ground](#a-ground) for the whole reel |
| `words` | a [words style](#words) for every beat |
| `length` | seconds the video runs; the beats speed up or slow down to fit, the intro and end card keep their own |
| `pace` | how fast the beats play, when no `length` |
| `sound` | `all` (music and effects), `effects`, `silent` (no audio track) |
| `music` | `none`, a path, or `{"file", "offset"}` (`offset` in seconds or `"auto"`) |
| `beatSync` | `true`, or `{"snap": "beat"\|"bar", "within": 0.15, "at": "start"\|"middle"\|"end"}`: scene changes move onto the music's beats; the reel keeps its length |
| `thumbnail` | the poster image's moment: seconds, `{"at", "title"}`, or `false` |
| `loop` | `{"from", "to"}`: a silent loop made with every render |
| `open` | the [intro](#the-intro-and-the-end-card), a logo's name, `{"hero": "<scene>"}`, or `false` |
| `end` | the [end card](#the-intro-and-the-end-card) |
| `media` | [pictures and clips](#media) over the whole reel, on its clock as made |
| `hand` | a [hand](#media) for every tap |
| `flip` | `true`: the beats swing the other way, the first to the left |
| `motionBlur` | frames blended per output frame |
| `hook`, `problem`, `meetLine`, `proof` | Story Ad's lines |

### A beat

| Key | |
| --- | --- |
| `screen` | the kit's id |
| `word` | Glass Layers and Story Ad: one or two words ending in a full stop; `line` for Kinetic Launch and Dark Glow, with `{braces}` for the accent |
| `parts` | what lifts, in order: [parts](#a-part) (up to six) |
| `move` | `lift`, `scan`, `spread`, `fan`, `zoom`, `tap`, `pop`, `orbit` |
| `length` | seconds, 5.6 by default |
| `words` | this beat's [words style](#words) over the reel's |
| `look`, `ground` | its own ground |
| `media` | pictures and clips in this beat |
| `zoom`, `framing` | the screen's size, and `[x, y]` its place, in frame |
| `type`, `typeInto` | text typed into a field that stays on the screen (not lifted), and which field: `{"type": "TextField", "text": null}`; the screen's first field if no `typeInto` |
| `skip` | `true`: left out of the video, kept in the spec |

### A part

| Key | |
| --- | --- |
| `type`, `text`, `nth` | which widget: its type name, text inside it, which of several |
| `to` | `[x, y]` where it lands, from the screen's centre in screen units |
| `z` | height it rises to (100–250 typical) |
| `scale`, `tilt`, `turn`, `roll` | size, and degrees |
| `delay` | ms after the screen settles before it rises |
| `rise` | ms it takes to rise |
| `scan` | `true`: a scan line reads it as it rises |
| `layer` | stacking among the beat's parts, lowest drawn first |
| `typing` | `{"text": "186", "at": ms into the beat, "every": ms per key, "sound": false}` |

### Words

| Key | |
| --- | --- |
| `color`, `accent` | `#RRGGBB` |
| `size` | 80 is a beat word in 9:16 |
| `weight` | 100–900 |
| `reveal` | `letters`, `words`, `type`, `fade` |
| `at`, `until` | seconds into the beat |
| `plate` | `none`, `soft`, `solid` |
| `layer` | `behind` puts them behind the phone |
| `places` | per format: `{"vertical": {"pos": "bl", "dx": 0, "dy": 5, "width": 80}}`; `pos` is `t`/`m`/`b` then `l`/`c`/`r`; `dx`, `dy`, `width` are percent of the frame |

### The intro and the end card

| Key | Intro (`open`) | End card (`end`) |
| --- | --- | --- |
| `logo` | `mark` by default; `null` for none | `wordmark` by default; `null` for none |
| `length` | seconds; about 1.4 a line, plus 2 for a logo | 4.7 |
| `lines`, `reveal` | up to three hook lines before the logo, and how they arrive | |
| `line`, `url` | | the closing line; the address (`false` for none, the kit's by default) |
| `words` | the lines' style | |
| `lineWords`, `urlWords` | | the line's and address's style |
| `logoScale`, `logoPlaces` | size; place per format `{"vertical": {"dx": 0, "dy": -5}}` | same |
| `entrance` | `zoom` adds the studio's zoom to the logo's own animation | same |
| `fan`, `blur` | | the reel's screens fanned behind it (`false` for none); how soft, 0–4 |
| `media` | pictures in the intro | pictures in the end card |
| `off` | `true`: off, settings kept | same |

### A ground

A moving pattern in the app's own colours (no hexes; prefer this):

```json
{"preset": "silk", "mood": "match", "speed": 1, "seed": 7, "beat": 120, "grain": true}
```

| Key | Values | Default |
| --- | --- | --- |
| `preset` (or `pattern`) | `drift`, `aurora`, `breathe`, `orbit`, `sweep`, `bokeh`, `grid`, `mesh`, `silk`, `ribbons`, `rays` | `drift` |
| `mood` | `match` (the screens' brightness, a few tones off their page), `lifted` (that side, toward the accent's hue), `deep` (dark), `bold` (the accent as the field) | `match` |
| `light` | `true`/`false`: which side, for `match` and `lifted` | the screens' |
| `speed`, `seed` | pace (1: cycles of 12 to 30 s); which bokeh, folds or points | 1, 7 |
| `grain` | `true` (0.6) or 0 to 1, drawn in the frame | none |
| `beat` | a pulse of the first colour at this tempo | none |

`silk` (slow domain-warped folds) and `mesh` (four colours melting) are
shaders with a CPU fallback. Light grounds take dark words.

Colours of its own instead (only when the person asks for specific ones):

```json
{"pattern": "mesh", "palette": {"top": "#F5E6C8", "bottom": "#E8E2F4",
 "colours": ["#FFD97A", "#F2A65A", "#F7E3A8"], "light": true, "ink": "#17181A"}}
```

A picture: `{"image": "app_reels/media/bg.png", "dim": 0.2, "light": false}`.

## Narrated reels

A spec with `lines` is narrated. The script is the timeline: each line
names its screen, words in `[brackets]` are anchors, and `do` says what
happens on each. Every action fires 0.08 s before its anchor's first word.

```json
{
  "format": "wide",
  "look": "clean",
  "voice": {"provider": "kokoro", "voice": "af_heart", "pace": 150,
            "tone": "warm, unhurried", "names": ["Khumio"]},
  "lines": [
    {"screen": "home", "say": "Paid for the groceries again? Don't type it in.",
     "hold": 0.3, "chapter": "Say it"},
    {"screen": "home", "say": "Tap the [mic],",
     "do": {"mic": {"tap": [0.645, 0.954], "go": "say-it"}}},
    {"screen": "say-it", "say": "and just say it: [eight forty-two at Fynbos Market.]",
     "do": {"eight forty-two at Fynbos Market.": {"hear": "842 at Fynbos Market"}}},
    {"screen": "say-it", "say": "It becomes [its own record].", "chapter": "Check it",
     "do": {"its own record": {"focus": {"type": "SayItRow", "text": "Fynbos Market"},
                               "style": "brackets"}}},
    {"screen": "end", "say": "Khumio. [Spend, say it, done.]",
     "do": {"Spend, say it, done.": {"go": "end"}}}
  ],
  "end": {"logo": "wordmark", "line": "Spend, say it, done.", "cta": "Get Khumio", "morph": true}
}
```

The Say it screen starts empty, as the app does: `hear` feeds the words to
the app as they are said and the app writes the record itself, so the
focus on the next line lands on a row the viewer saw being made. Targets
are named parts; the mic is a point only because the map has no part of
its own for it.

### The reel

| Key | |
| --- | --- |
| `lines` | the script (below) |
| `timing` | `voice` (default), `audio` (a recording, `voice.audio`), `read` (silent, paced for reading) |
| `voice` | `provider` (`kokoro` default, `openai`, `azure`, `elevenlabs`, `say` drafts only, `file`), `voice`, `model` (OpenAI: `gpt-4o-mini-tts`, `tts-1-hd`, `tts-1`), `speed`, `pace` (words a minute, 150), `tone`, `names` (names and brands the listener must spell right), `audio` |
| `arc` | `walkthrough`, `tutorial`, `explainer`, `feature`, `launch` |
| `look`, `borrow`, `formats`, `chapters` | the [look](#looks) and how it mixes |
| `words` | the spoken line moved and sized from where the look puts it: `{"scale": 1.2, "weight": 800, "color": "#17181A", "places": {"vertical": {"dx": 0, "dy": -6, "width": 85}}}` |
| `reveal` | how every line's words arrive: `spoken`, `type`, `mask`, `swap` |
| `hand` | `"cursor"` for a desktop pointer instead of the fingertip |
| `focusStyle` | `ring`, `brackets`, `spot` |
| `tips` | `true`/`false`: a tooltip on every tap |
| `open` | an intro before the voice (as a promo's), or `{"hero": "<scene>"}` |
| `end` | `logo`, `line`, `url`, `look`, `borrow`, `morph` (fold the phone into the logo), `cta` (text, or `{"text", "url"}`: a button that rises and is pressed) |
| `thumbnail` | the poster: seconds, `{"line": 3}` (from 1), `{"at", "title"}`, `{"title"}`, `false` |
| `loop` | `{"from", "to"}` |
| `beats` | `true`, or `{"snap": "beat"\|"bar", "within": 0.12}`: screen and look changes and the end card snap to the music's beats (never a word or a tap) |
| `music` | a path, `"none"`, or `{"file", "offset": seconds or "auto", "endOnBeat": true}` |
| `language`, `hooks` | the reel's own language; [alternative openings](#languages-and-hooks) |
| `format`, `ground`, `sound`, `media`, `fps`, `motionBlur` | as for a promo |

The voice sets the length. With no voice (`"timing": "read"`), `length` fits the reel, intro and end card included, to that many seconds: the reading pace follows (the plan's `fit` says at what pace); without one, `voice.pace` sets the reading speed.

### A line

| Key | |
| --- | --- |
| `screen` | a kit screen id, or `end`; a line starts on the screen the one before left on |
| `say` | what is said. No digits or symbols: numbers and money are words ("eight forty-two") |
| `do` | `{anchor: {action: target, …}}`; each key a bracketed phrase of `say`, letter for letter |
| `hold` | seconds of silence after it (0–3) |
| `chapter` | a step starts here: the step label, a YouTube chapter |
| `look`, `borrow`, `reveal` | this line's look (held to the next chapter), borrowed slots, how its words arrive |

### Actions

Targets: a part (`{"type", "text", "nth"}`, or `{"label"}` for an accessibility label (an icon button), as the map or catalogue lists
it), or in fractions of the screen a point `[x, y]` or a box `[l, t, w, h]`.
**Name a part wherever one is listed**; a point or box only where nothing
can be named. A box drawn on a listed part is flagged by the drafter's
check (`part`) and turned into the part by the studio.

| Action | Target | |
| --- | --- | --- |
| `tap` | part or point; `"press": true` presses the real button | fingertip (or cursor) presses and ripples |
| `type` | `"text"`, `{"text", "into": part}` (the real field, key by key), `{"text", "into": box}` (drawn over the screen as said). Typed as the app writes it (`R842`) | |
| `focus` | part or box; `"style": "ring"\|"brackets"\|"spot"` beside it or inside | camera closes in ×1.55, the rest dimmed; held to the next focus or the line's end + 0.7 s, let go before the next screen arrives |
| `lift` | part or box; its own motion and timing beside the part: `z`, `scale`, `tilt`, `turn`, `roll`, `delay`, `rise`, `hold` (seconds) | rises toward the camera; held to the line's end + 1 s, or for its `hold`, and down before the next screen arrives |
| `go` | screen id or `end`; `"via": "push"\|"morph"\|"zoomThrough"\|"cut"\|"fly"` | the next screen (0.34 s after a tap on the same anchor) |
| `scroll` | offset, or `{"to"}` | the screen's first list scrolls |
| `count` | `{"to", "from", "box" or "part", "prefix", "suffix", "decimals", "group", "point", "bg", "color", "hold"}` | the figure counts up over the anchor; no currency assumed |
| `pill` | `"Saved"`, or `{"text", "at", "tick", "glow", "place": "above"\|"below"\|"left"\|"right"\|"center", "hold"}` | a pill pops beside its target |
| `tip` | `true` (the anchor's words), `"text"`, `{"text", "at", "place": "above"\|"below"\|"auto", "hold"}`, `false` | a tooltip names a control |
| `orbit` | `["Cash", "Card"]`, or `{"items": [text or {"text", "icon"}], "lines": true\|"solid"\|false, "around": "phone"\|part\|[x, y], "hold"}`; icons `dot`, `card`, `coin`, `bank`, `cloud`, `shield`, `wallet`, `chart`, `lock`, `bell` | chips orbit a hub, joined by lines |
| `hero` | `"scene"`, or `{"scene", "box": "full"\|[l, t, w, h], "behind"}` | a rendered 3D hero clip plays |
| `clip` | `"flow"`, or `{"flow" or "file", "fit": "screen"\|"frame", "speed": "fit"\|rate, "from", "to", "hold"}` | a device recording plays in the phone's screen until the next screen change |
| `hear` | `"text"`, or `{"text", "cue"}`; the text as the phone's recogniser writes it (`842 at Fynbos Market`), in the order the app reads it; the cue one the host offers | the app hears the anchor's words through the host's `cues` seam (`speech`), a word at a time as said; its own code makes what follows. Use it wherever a line says the person speaks |
| `camera` | `{"zoom", "turn", "tilt", "roll", "x", "y"}` over the look's camera: zoom multiplies, angles in degrees, `x`/`y` percent of the frame's shorter side; a value or a list of keyframes; timing `for` (1), `ease` (`cinematic`), `delay`, `hold`, `back`, `stay` | the camera moves from the word, holds to the line's end + 1 s (or its `hold`), and is home before the next screen arrives (`stay` carries it on) |
| `lens` | `{"focus", "aperture", "blur"}`: the sharp depth (the screen's points toward the camera), blur per 100 points from it, blur over everything; same timing | depth of field changes from the word: focus on a part moved to `z`, soften the rest, pull focus |
| `move` | part or `{"box"}` with `{"x", "y", "z", "turn", "tilt", "roll", "scale", "opacity"}` (the screen's points, degrees); same timing | the part leaves its screen in 3D, its place left open, and comes back before the screen goes |
| `diagram` | `{"collapse": {"from", "to", "label", "merge"}}`, `{"flow": [pieces]}` (or `{"nodes", "direction"}`), `{"total": {"rows", "label", "to", …}}`, `{"compare": {"before", "after", "labels", "style": "side"\|"wipe"}}`; every form takes `hold` | copies of the app's parts explain what it does, beside the phone |

**Several of one kind on one word**: `lift`, `move`, `pill` and `count`
may be a list (`"move": [{…}, {…}]`), every item firing on the word with
its own target, motion and `delay`, so several parts of a screen move at
once; every other action is one per word.

A diagram **piece** is `"screen/Type"` (every match), `{"part":
"screen/Type", "nth": 2}` or `{"screen", "type", "text"}` (one),
`{"screen": "id"}` (the whole screen), or words, a number, or `{"text",
"amount"}` (a chip); any may add `"label"` and `"amount"`.

**Words arrive** (`reveal`): `spoken` (faint, lighting as said), `type`
(typed behind a caret), `mask` (rising from behind a line), `swap` (ink, the
anchors turning to the accent). First match: the line's, the spec's, the
look's.

**Screens arrive** (`via`): `push` (the phone's own push), `morph` (through
a shape), `zoomThrough`, `cut`, `fly` (one camera between screens in space).
First match: the `go`'s, the look's.

### Looks

| Look | | Look | |
| --- | --- | --- | --- |
| `clean` | Clean Studio: the app's pale greys, the default | `spot` | Spotlight Guide: all dims but the phone; tooltips |
| `glass` | Glass Layers: line on frosted glass | `tilt` | Brand Tilt: phone leaning on a brand field, steps |
| `kinetic` | Kinetic Launch: bold words, slow colour | `pills` | Caption Pills: each line on a pill |
| `glow` | Dark Glow: near black, glowing phone | `macro` | Macro Dark: close camera, deep blur, no cuts |
| `story` | Story Ad: big words on cards | `words` | Word Cards: a card names each chapter |
| `steps` | Step Cards: numbered steps, control in bold | `shapes` | Shape System: shapes move with the voice |
| `type` | Type-led: huge words, small phone | `neon` | Neon Tech: the app's greys at night, neon dashboards |
| `bleed` | Full-bleed UI: the screen fills the frame | `data` | Data Panels: stacked dashboards, callouts |
| `saas` | SaaS Motion: airy panels, a pointer | `tunnel` | UI Tunnel: a corridor of screens |
| `violet` | Night Glow: the app's palette deep, typed lines, a white end | `drawn` | Drawn World: a hand-drawn country |
| `blocks` | Colour Blocks: flat colour per chapter | `orbit` | Orbit Rings: cards, rings and coins |
| `wall` | Type Wall: walls of giant words | `hero` | Hero 3D: between 3D hero clips |

Every look takes its colours from the app's palette (`ReelKit.palette`, else
reel.yaml's brand): its greys, its accent's tint and glow, two companions
about 20° either side of the accent. No look adds a hue of its own, so pick
a look for its structure and motion; the colours will be the app's.

```json
"look": "clean",
"borrow": {"camera": "glass"},
"formats": {"vertical": {"look": "story"}},
"chapters": {"hook": {"look": "kinetic"}, "payoff": {"look": "glass"}},
"end": {"look": "glow"}
```

Which look a line wears, first match: the line's `look` (held to the next
chapter), `chapters.<chapter name>`, `chapters.<part>` (`intro`, `hook`,
`steps`, `payoff`, `end`), `formats.<format>`, `look`, `clean`. `borrow`
replaces one slot with another look's: `camera`, `ground`, `type`, `device`,
`hand`, `focus`, `reveal`, `transition`, `captions`. An unknown id fails the
render, naming it. Steps, Word Cards, Type Wall, Colour Blocks and Shape
System draw from chapters: give lines a `chapter`.

### Voices and timing

| Provider | Key | Note |
| --- | --- | --- |
| `kokoro` | none | free, local, publishable; `af_heart` default, British `bf_emma`; Spanish, French, Hindi, Italian, Japanese, Brazilian Portuguese, Mandarin voices too |
| `openai` | `OPENAI_API_KEY` | `alloy` default (`marin`, `cedar`, `nova`…); disclose the AI voice to viewers |
| `azure` | `AZURE_SPEECH_KEY`, `AZURE_SPEECH_REGION` | `en-US-AvaMultilingualNeural` default; any neural voice in the region |
| `elevenlabs` | `ELEVENLABS_API_KEY` | a voice id; the free plan is not for commercial use |
| `say` | none | macOS: drafts only |
| `file` | none | a recording: `align` |

Keys are read from the environment only and never written anywhere. The
take is listened to with whisper.cpp; `app_reels/voice/<reel>/timing.json`
records every word (`source`, `matched` of `total`, `heard`). Lines are
cached by their words, provider, voice and speed, so changing an action
never voices a line again; changing a word does, and until then the reel
runs on an estimate.

### Languages and hooks

`translate <reel> --to fr,pt` writes `app_reels/specs/<reel>.fr.json`
beside the reel (only what the language changes: lines, voice, intro and
end lines, poster title, hooks). `voice`, `align`, `script`, `stills`,
`render` take `--lang fr|fr,pt|all`; a French render draws the screens in
French and writes `<reel>-wide.fr.mp4`.

```json
"hooks": [
  {"say": "Lost track of your spending again?"},
  {"lines": [{"say": "Receipts pile up.", "screen": "add"}, {"say": "Not any more."}], "replaces": 1}
]
```

A hook replaces the first line (or the first `replaces` lines). `render
--hooks` makes one video per hook (`-hook1`, `-hook2`); `voice --hooks`
voices only their own lines. Variants are named with dots: `say-it.fr`,
`say-it.hook2`.

### Hero scenes and device clips

`app_reels/hero/<name>.json`: `{"mood": "studio"|"orbit"|"desk"|"macro",
"objects": [{"id": "phone", "face": "home"}, {"id": "card", "face":
"home/BalanceCard"}]}`, plus `length`, `fps`, `size`, `transparent`,
`camera`, `focus`, `quality`, `world`, `tall`. Render with `hero render`
before a reel plays it. A part that rises out of the phone: the card's
`"from": "phone"` starts it exactly on its place on that phone's screen
(keys then move it from there: `"pos": [0, 0, 0.4]` lifts it), and the
phone's `"holes": ["home/BalanceCard"]` leaves the slot it came from.

`app_reels/clips/<name>.yaml` is a Maestro flow (`clip new` writes it from
a line); `clip record` records it. reel.yaml: `clips: {device: ios, id:
<bundle id>, ios: {app: <.app build>, simulator: "iPhone 17 Pro"}, android:
{app: <.apk>, emulator: <serial>}}`.

## Media

Pictures (PNG, JPEG, WebP) and clips live in `app_reels/media/`.

```json
"media": [
  {"image": "app_reels/media/spark.png", "box": [70, 8, 22, 12],
   "at": 1.2, "until": 4, "move": "float", "fit": "contain"},
  {"frames": "app_reels/media/waves", "fps": 30, "box": [0, 0, 100, 100],
   "behind": true, "fit": "cover", "opacity": 0.6}
],
"hand": {"image": "app_reels/media/hand.png", "tip": [0.32, 0.04], "width": 200}
```

| Key | |
| --- | --- |
| `image` or `frames` | a picture, or a folder of frames played in name order, looping |
| `fps` | the frames' rate |
| `box` | `[left, top, width, height]` in percent of the frame |
| `at`, `until` | seconds on the scene's clock (on a reel, its clock as made) |
| `behind` | behind the screens and lifted parts |
| `fit` | `contain`, `cover`, `fill` |
| `move` | `none`, `float`, `rise`, `drift`, `zoom`, `spin`, `pop` |
| `opacity` | 0–1 |
| `hero` | instead of `image`: a rendered 3D hero scene's name |
| `loop` | `false`: a clip holds its last frame instead of looping |

A hand's `tip` is where the fingertip is in its picture, as fractions:
`[0.32, 0.04]` is a third of the way across, at the top. (Generated media
never shows people: offer a hand only as the person's own picture, if they
ask.)

## The command line

| Command | |
| --- | --- |
| `init [--force] [--no-ai]` | write `app_reels/` |
| `doctor` | check FFmpeg, Flutter, `app_reels/`, and the optional narration, loop, hero and device-clip tools |
| `list` | reels, scenes, lengths |
| `map <reel>` | every screen with its parts numbered, on a page |
| `looks <reel> --at 4.2 [--looks ink,mesh]` | that moment on every Glass Layers ground |
| `looks --narrated [--json]` | the 24 narrated looks |
| `looks <reel> --narrated --at 4,9 [--looks clean,violet]` | a narrated reel's moments in each look |
| `storyboard <reel>` | a frame per scene, with notes |
| `stills <reel> --at 1,3.5 [-f wide] [--lang fr] [--hooks]` | PNGs in `out/stills/` |
| `check <reel> [-f wide] [--open]` | stills at every action's word time, plus the first and last frames, in `out/check/<reel>-<format>/` with an `index.html`; reports taps that miss, presses that change nothing, focuses off screen, the app on its splash; exits 1 on any |
| `render <reel> [-f vertical,wide \| all] [--fps 60] [--no-audio] [--open] [--reveal]` | MP4s; prints each path and link, and what it wrote beside them |
| `render … --draft` | half size, 15 fps, hardware encoder, into `out/drafts/`: for finding faults, never a final |
| `render … [-f vertical,wide] [--jobs N]` | one process per format at once, `N` at a time (default from the core count, at most 3) |
| `render … [--quick \| --half \| --4k] [--loudness -16\|social]` | a quick look, a quicker soft one, or 2160p; the master level |
| `render … [--no-chapters] [--no-thumbnail] [--loop 4.2-10.6\|off] [--loop-width 800] [--loop-fps 20]` | chapters, the poster image, a silent loop |
| `render … [--lang fr,pt\|all] [--hooks]` | languages; one video per hook |
| `render <film.reel> [--mode debug\|profile] [--app <app>] [--no-build] [--out dir] [--lock dir\|none] [--start-timeout 120] [--stall-timeout 180] [--visible] [--open]` | a scene script rendered by the app's Mac build (`app_reels/editor/`'s, which `init` makes, else the app's own; built first when missing or older than its sources), its window kept out of sight, under the machine's render lock and a watchdog: `app_reels/out/render/<film>/<film>.mp4` with the film's sound mixed under it; prints the path, frames, seconds and time taken |
| `stills <film.reel> [--at 2s,4.5,45f \| --every 1s] [same options as render]` | stills of a scene script (default four a scene and each join's middle), drawing only the frames it takes (a scene replays from its mount): PNGs, `contact.png` (a labelled grid of them all, to look at instead of opening the editor) and `stills.json` in `app_reels/out/stills/<film>/` |
| `repeat <film.reel> [--runs 6] [--job <id>] [--mode debug \| --app <app>] [--lock dir\|machine] [--start-timeout 120] [--stall-timeout 180] [--visible]` | renders it in several fresh launches and exits 1 if any frame or the sound differs |
| `export <film.reel> [--list] [--only id,id] [--out dir] [--lock dir\|machine] [--start-timeout 120] [--stall-timeout 180] [--visible]` | every file the film's `export` block lists, each in its own launch, checked with ffprobe |
| `studio [<reel>] [-f wide] [--port 4455] [--no-watch] [--no-open] [--old-editor]` | the studio in the browser (the editor at `/`, the hand-written one at `/old`, or at `/` with `--old-editor`: the app's screens, sheets, dialogs and components, the reel, its renders); it re-renders when files change unless `--no-watch` |
| `draft <reel> "<brief>" [--arc walkthrough\|explainer] [--length 30] [--pace 150] [--tone "…"] [--format wide] [--from <reel>] [--force] [--hooks 3]` | a narrated script drafted with Claude Code and checked against the app; prints the voice script and the problems left. `--brief` instead of the positional brief |
| `script <reel> [--pace 150] [--tags] [--lang fr]` | `voice-script.txt`, `tts.txt` and an estimated `timing.json` in `app_reels/voice/<reel>/` |
| `voice <reel> [--provider kokoro\|openai\|azure\|elevenlabs\|say\|file] [--voice v] [--model m] [--speed 1] [--line N] [--audio f] [--lang fr] [--hooks]` | voice the script and time every word |
| `voice setup` | install Kokoro and the listening models (once per machine) |
| `align <reel> [--audio take.wav] [--lang fr]` | time a recording you bring |
| `translate <reel> --to fr,de,pt [--force]` | translate a narrated reel with Claude Code |
| `beats <track or reel> [--force] [--json]` | a track's tempo, beats and bars, cached |
| `hero new <name> [--mood studio\|orbit\|desk\|macro] [--force]` | start a 3D hero scene |
| `hero render <name> [--draft] [-f wide] [--spp 128] [--frames 0,60] [--catalogue dir] [--out dir] [--open]` | render it in headless Chrome |
| `hero list [-f wide]` | the hero scenes and whether each is rendered |
| `clip new <name> --from <reel> --line <n> [--app-id id] [--force]` | a device clip's Maestro flow from a line |
| `clip record <name> [-d ios\|android] [--app build] [--on simulator] [--by-hand] [--force] [--keep-raw] [--open]` | record it on a simulator or emulator |
| `clip import <video> [--no-trim]` | a recording made by hand |
| `clip list` | the device clips and whether each is recorded |
| `media frames <video> [--name x] [--fps 30] [--width 720]` | a clip as frames in `app_reels/media/<name>/` |
| `media cutout <photo> [--name hand] [--subject person\|object] [--region "x,y x,y …"] [--no-solid] [--fade rb] [--drop-dark] [--tip left] [--credit "…"]` | a subject cut out of a photo into `app_reels/media/<name>.png`; prints its size and, with `--tip`, the fingertip for `"hand"`. macOS uses Vision; elsewhere `rembg` |
| `clean [--finals] [--keep 1] [--dry-run]` | clear out `app_reels/out/` |
| `inventory [--find "the settings sheet"]` | the app's screens worth showing, found with Claude Code |
| `sfx [--pad 30]` | the built-in sounds and a placeholder pad |
| `lsp [--check <file.reel> …]` | the scene script's language server on stdin and stdout (problems, autocomplete, hover help, quick fixes for `.reel` files; `editors/vscode` in the BlaqReel repo uses it); `--check` prints the files' problems and exits 1 on an error. The format: `docs/scene-script.md` |
| `voice --script app_reels/voice/script.yaml [--voice Tessa] [--rate 172]`, `voice --text "…" --out line.m4a` | placeholder voice-over for promos (macOS) |

## Output

A scene script's (`.reel`) renders go to `app_reels/out/render/<film>/`
(`<film>.mp4`, `<film>.report.json` with every frame's SHA-256,
`<film>.sound.wav`, `launch.txt`), its stills to
`app_reels/out/stills/<film>/`, its exports to
`app_reels/out/export/<film>/`, and the Mac build's log to
`app_reels/out/build/`.

`app_reels/out/`: `<reel>.mp4` in reel.yaml's format, `<reel>-<format>.mp4`
in others (`-4k` for 4K, `.fr` for a language, `-hook1` for a hook), each
with `.srt` and `.vtt` captions (narrated), `.chapters.txt` (when YouTube
would show them), a `.jpg` poster and, when asked, `-loop.webp`, `.gif`
and `.mp4`. Also `stills/`, pages in `map/`, `looks/`, `storyboard/`,
`beats/`, `hero/`, `clips/`, the studio's previews in `studio/`, and the
last run's full log in `last.log`. A narrated reel's voice is in
`app_reels/voice/<reel>/` (`take.wav`, `timing.json`, `voice-script.txt`,
`tts.txt`, `lines/`). A new render of the same reel and format replaces
the old file.

## Reels in Dart

For what specs can't do. Register in `render_test.dart`:
`reels: {'promo': (format) => promo(config, format)}`.

```dart
Reel promo(ReelConfig config, Format format) => GlassLayers(
  brand: Brand.from(config), format: format,
  open: (t) => AppMark(progress: progress(t, 150.ms, 1500.ms)),
  beats: [
    GlassBeat('Share.', screen: const HomeScreen(),
        lift: [Pick.type<WalletCard>()], move: GlassMove.spread),
    GlassBeat('Add it.', screen: const AddExpenseScreen(),
        lift: [Pick.type<TextField>()],
        partMoves: [PartMove(typing: PartTyping('186'))],
        media: [Media(image: 'app_reels/media/spark.png',
            box: const Rect.fromLTWH(.7, .08, .22, .12), move: MediaMove.float)]),
  ],
  end: GlassEnd(logo: (t) => const AppWordmark(), logoSize: const Size(340, 110),
      line: 'Shared money, no awkward chats.'),
).build('promo');
```

Below the packs:

```dart
Scene(name: 'Share.', length: 5.s,
  camera: Camera.tracks(tilt: Track.from(15).to(1.5.s, 6, Ease.arrive), zoom: Track.constant(.5)),
  layers: [
    Layer.screen(const HomeScreen(),
      lifts: [Lift(where: Pick.type<WalletCard>(), motion: Motion(z: Track.from(0).hold(1.5.s).to(3.s, 200)))],
      taps: [Tap(where: Pick.text('Done'), at: 3.s, press: true)],
      scrolls: [Scroll(offset: Track.from(0).to(2.s, 600))],
      typing: [TypeText(text: '186', at: 1.s)]),
    Layer.timed((t) => AppMark(progress: progress(t, 0.s, 1.s)), size: const Size(200, 200)),
  ],
  words: [Words('Share{.}', at: 2.s, until: 4.5.s, reveal: Reveal.letters)],
  media: [Media(image: 'app_reels/media/spark.png', box: const Rect.fromLTWH(.7, .1, .2, .1))],
  cues: [Cue(1.5.s, 'rise')],   // tap tick pop rise whoosh chime, or a path
)
```

| Block | |
| --- | --- |
| `Pick` | `Pick.type<T>()`, `.nth(1)`, `Pick.typeName('_Private')`, `Pick.text('Total', contains: true)`, `.containing(...)`, `Pick.key(...)`, `Pick.label('Say it')` (an accessibility label) |
| `Track`, `Ease` | `Track.from(0).to(1.s, 100, Ease.out).hold(2.s)`; `Ease.out`, `arrive`, `inOut`, `leave`, `linear`, `pop` |
| `Camera` | `tilt`, `turn`, `roll`, `zoom`, `panX`, `panY`, `focus`, `aperture`, `blur` |
| `Transition` | `cut`, `fade`, `swing`, `zoomThrough`, `wipe`, `rise` |
| `Backdrop` | `top`, `bottom`, `glows`, `vignette`, `motion` (a `GroundMotion`; `GroundMotion.of(palette, pattern:)` in the app's colours), `image`, `imageDim` |
| `ReelPalette` | the colour roles grounds are painted from: `base`, `baseDeep`, `surface`, `tint`, `glow`, `companions`, `accent`, `onAccent`, `ink`, `inkSoft`. `fromTokens(page:, card:, ink:, inkSoft:, accent:, onAccent:)`, `fromTheme(ThemeData)`, `fromSeed(accent)`; `.light`, `.dark`, `.inMood(GroundMood.deep)`; `ReelPalette.mix` mixes in OKLab. `brand.palette` is the app's |
| `Reel` | `pace`, `steady`, `media`, `hand`, `captions`, `copyWith(...)` |
| Narrated | `NarratedReel` builds a reel from a narrated spec; `Tap.onScreen`, `Spotlight`, `TypeBox` and `Words` with `Reveal.spoken` are what it uses; `package:blaq_reel/narration.dart` (no Flutter) has `narrationPlan`, `voiceScript`, `ttsText` and the timing model |

Inside `flutter test`, real I/O only finishes in `tester.runAsync` or done
synchronously; anything awaited on disk or a process outside it hangs
without an error.
