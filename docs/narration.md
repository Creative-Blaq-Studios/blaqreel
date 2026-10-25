# Narrated reels: the reference

How BlaqReel makes narrated walkthroughs, tutorials, explainers and feature
drops. **The script is the timeline.** Each line names its screen; words in
`[brackets]` are anchors, and actions (a tap, typing, a focus, a lift, the
next screen, a counter, a diagram) fire on them. Whatever audio arrives (a
free local voice, a hosted voice, a recording of a person) BlaqReel listens
to it, finds when each word is spoken, and moves every anchor onto its word.
With no voice, the same script paces itself for reading.

This page is the complete reference for narrated specs and the plan they
make. [Narrated walkthroughs](guide/narrated.md) is the tour; [`looks.md`](looks.md) shows
every look; [`contributing-looks.md`](contributing-looks.md) is how to add
one.

- [Principles](#principles)
- [The spec](#the-spec)
- [Lines and anchors](#lines-and-anchors)
- [Actions](#actions)
- [Reveals, transitions and the end card](#reveals-transitions-and-the-end-card)
- [Looks and mixing](#looks-and-mixing)
- [Voice and timing](#voice-and-timing)
- [Sound](#sound)
- [Delivery](#delivery)
- [Languages and hooks](#languages-and-hooks)
- [Hero clips and device clips](#hero-clips-and-device-clips)
- [Product diagrams](#product-diagrams)
- [The plan](#the-plan)
- [Files on disk](#files-on-disk)
- [The studio's endpoints](#the-studios-endpoints)

## Principles

1. **One core, no Flutter.** `lib/src/narration/` (`model.dart`, `plan.dart`,
   `outputs.dart`) and `lib/src/looks/catalogue.dart` are pure Dart, exported
   by `package:blaq_reel/narration.dart`. The command line (which must not
   import Flutter), the engine and the studio all use them, so a moment means
   the same thing everywhere.
2. **Times are seconds on the video's clock**, as doubles, in JSON and in the
   core. An intro (`open`) moves everything after it. The engine converts to
   `Duration` at its edge.
3. **The command line makes files; the engine reads them.** Synthesis,
   listening and alignment happen in `dart run blaq_reel …`; the engine,
   inside `flutter test`, only reads `timing.json` and the take. It never
   starts Chrome or a simulator.
4. **Old reels keep working.** A spec without `lines` builds exactly as
   before.

## The spec

A spec in `app_reels/specs/<reel>.json` is narrated when it has `lines`.
Full example: [`narration-spec.example.json`](narration-spec.example.json).

```json
{
  "format": "wide",
  "look": "clean",
  "voice": { "provider": "kokoro", "voice": "af_heart", "pace": 150 },
  "lines": [
    { "screen": "home", "say": "Paid for the groceries again? Don't type it in.",
      "hold": 0.3, "chapter": "Say it" },
    { "screen": "home", "say": "Tap the [mic],",
      "do": { "mic": { "tap": [0.645, 0.954], "go": "say-it" } } },
    { "screen": "say-it", "say": "Each one becomes [its own record] as you speak.",
      "chapter": "Check it",
      "do": { "its own record": { "focus": [0.037, 0.297, 0.923, 0.267] } } }
  ],
  "end": { "logo": "wordmark", "line": "Spend, say it, done." }
}
```

| Key | Values | |
| --- | --- | --- |
| `lines` | a list of [lines](#lines-and-anchors) | makes the spec narrated |
| `arc` | `walkthrough`, `tutorial`, `explainer`, `feature`, `launch` | what kind of script: read by the drafter (`walkthrough`, `explainer`) and shown in the studio |
| `timing` | `voice` (default), `audio`, `read` | where the times come from: a voice reads it, a recording (`voice.audio`), or no voice (paced for reading, at `voice.pace`: 150 by default). `audio` is the default when `voice.audio` is set |
| `open.logoFor` | seconds, 2 by default | how long the intro's logo holds after its lines; the lines share the time before it. The plan's `introParts` says when each line and the logo are on screen |
| `words` | `{scale, weight, color, accent, marker, plate, places}` | the spoken line, moved and sized from where the look puts it: `scale` of the look's size, `weight` 100–900, `color` `#RRGGBB`, `accent` the highlighted words' colour (else `color`), `marker` the band under them (or `false`), `plate` the box behind the line (`#RRGGBB`, `#RRGGBBAA`, or `false` for none), and per format `places: {"vertical": {"dx", "dy", "width"}}` (`dx`/`dy` percent of the frame, `width` percent of the safe area) |
| `colors` | `{ground, glow, ink, accent, marker, plate, label}` | the reel's own colours over every look it wears, its end card too: `ground` one colour, a list run top to bottom, or `{"colors": [...], "stops": [0, 0.5, 1], "angle": 180}` (as many colours as you like, `stops` fractions along it, `angle` in degrees as CSS writes them), drawn as given under the look's vignette (the look's moving pattern, glows and picture stand aside), `glow` its soft lights, `ink` the type (and with it the phone's dim during a focus or lift; the spoken line alone takes `words.color`), `accent` the step number, anchors and caret, `marker` the band under anchor words, `plate` the box behind the spoken line and cards, `label` the step label's box; `#RRGGBB` or `#RRGGBBAA`. A ground that turns a light look dark (or a dark one light) turns its type and plate to read on it, unless `ink` and `plate` say |
| `voice` | a [voice map](#the-voice-map) | who reads it, at what pace, in what tone |
| `look` | a look id | the reel's look (`clean` when none): [Looks and mixing](#looks-and-mixing) |
| `borrow` | `{slot: look id}` | one slot taken from another look |
| `formats` | `{"vertical": {"look", "borrow"}}` | a look (and borrows) per format |
| `chapters` | `{"<chapter or part>": {"look", "borrow"}}` | a look per chapter, by its name or by `intro`, `hook`, `steps`, `payoff`, `end` |
| `reveal` | `spoken`, `type`, `mask`, `swap` | how every line's words arrive, over the look's |
| `hand` | `"cursor"`, or a `{"image", "tip", "width"}` map | a desktop pointer instead of the fingertip, or a hand picture |
| `focusStyle` | `ring`, `brackets`, `spot` | how every focus marks its part, over the look's |
| `tips` | `true`, `false` | a tooltip on every tap, over the look's |
| `open` | an intro, as for a pack (`logo`, `lines`, `length`), or `{"hero": "<scene>"}` | played before the voice; the voice starts as it ends |
| `end` | an end card: `logo`, `line`, `url`, `look`, `borrow`, `morph`, `cta`, `hold` (seconds it runs, never shorter than it needs) | drawn by its look's card; a `go: "end"` action brings it in |
| `thumbnail` | a time, `{"line", "at", "title"}`, or `false` | the [poster image](#poster-images) |
| `loop` | `{"from", "to"}` | a [silent loop](#loops) made with every render |
| `beats` | `true`, or `{"snap", "within"}` | screen and look changes and the end card [snap to the music's beats](#beats) |
| `music` | a path, `"none"`, or `{"file", "offset", "endOnBeat"}` | the bed; a map without `file` plays reel.yaml's |
| `sound` | `all`, `effects`, `silent` | as for a pack: `effects` drops the music, `silent` everything |
| `language` | a tag (`fr`, `pt-br`) | the language the reel is written in; English without it |
| `hooks` | a list of [hooks](#hooks) | alternative openings, one video each |
| `format`, `ground`, `media`, `fps`, `motionBlur` | as for a pack | a spec's `ground` dresses the reel's own look only |

The voice sets the length; with no voice (`"timing": "read"`), `length` fits the reel (intro and end card included) to that many seconds, the reading speed solved for it (the plan's `fit`: `{length, cps, pace}`), and without one `voice.pace` sets the reading speed (15 characters a second at 150). `beatGrid` is
written by the engine and the studio, never by hand.

## Lines and anchors

| Key | | |
| --- | --- | --- |
| `screen` | a kit screen id, or `end` | the screen the line starts on |
| `say` | text | what is said; `[brackets]` mark anchors |
| `do` | `{anchor: {action: target, …}}` | what each anchor does; one anchor may carry several actions |
| `hold` | seconds | silence after the line (0 to 3) |
| `chapter` | text | a chapter starts here: a step label (`STEP 02  CHECK IT`), a YouTube chapter, a mark in the MP4 |
| `look` | look id | the look from this line until another line sets one or the next chapter starts |
| `via` | `push`, `morph`, `zoomThrough`, `cut`, `fly` | how the line's screen arrives when the line cuts to it; the look's when absent |
| `borrow` | `{slot: look id}` | slots borrowed from this line, held the same way; `{}` clears what was carried |
| `reveal` | `spoken`, `type`, `mask`, `swap` | how this line's words arrive |

**Anchors.** Brackets pair and do not nest. Every `do` key is, letter for
letter, a bracketed phrase of that line's `say`. A phrase can run a whole
sentence (`[I spent seven hundred and sixty rand at the market]`): a `type`
on it writes each word as it is said.

**Write `say` for the ear.** No digits or symbols: numbers and money are
words ("eight forty-two"), so every voice reads them the same and the times
match. Typed text is written as the app writes it (`"R842"`).

**Screens.** A line whose `screen` differs from the one showing, with no
`go` bringing it, cuts to it as the line starts (the plan marks that `go`
`implicit`), by the line's own `via` when it has one (`push`, `morph`,
`zoomThrough`, `cut` or `fly`), else the look's. A line starts best on the screen the one before left on.

**Every action fires `actionLead` (0.08 s) before its anchor's first word.**
A line comes on 0.3 s before its first word and stays until the next line's
turn, but never leaves before its own last word has lit. With `end` set and
no `go: "end"`, the end card follows the voice for 3 s.

**Layout by format.** Wide (16:9): the phone right of centre, the line
large on the left, each word lighting as it is said, a step label above it
from the chapter. Vertical (9:16): the phone above, the line on a plate at
the foot of the safe area, the step label at the top; zooms damped to 0.45
of the way. Square: as wide, the phone smaller (zooms 0.6). Portrait (4:5):
as vertical (zooms 0.6). A look may move the phone and the line
([`contributing-looks.md`](contributing-looks.md)).

## Actions

Targets name parts the way the rest of a spec does (`{"type", "text",
"nth"}`), by what the app calls them for accessibility (`{"label": "Say
it"}`, alone or with a `type`: an icon button has no text but has this), or,
where there is nothing to name, a place in **fractions of the screen**: a
point `[x, y]`, a box `[left, top, width, height]`. A part is found among
what the screen shows: a page the app has covered with another (a route
beneath the current one) is passed over. **Name a part
wherever the map lists one**: a part fits what it names and follows the
app's layout, so a focus ring is the part's own shape; a box measured by
hand overlaps its neighbours or misses when the layout moves. The check
flags a box on a listed part (`part`); in the studio any point or box on
a part offers **Use** it in the inspector (for `type`, typing into the real
field), and **Parts** on the preview turns the screen into a stage:
pick parts (Shift for several), drag them to where they move to, size them
by a corner and arrange them with a preset and a stagger, each written as
one `move` of a list on the word.

A kit screen can be **the whole app**, its own router and shell on demo
data, so a pressed tap navigates as the app does and the next screen arrives
with the app's own transition: keep every line on that one screen and let
the presses move it (`"tap": {"label": "Say it", "press": true}`), with no
`go`. The host passes it through unwrapped. An app's router usually keeps
global keys, so only one copy can run: an end card that shows the screens
used should get a still picture for the second.

| Action | Target | What happens |
| --- | --- | --- |
| `tap` | part or `[x, y]`; `"press": true` makes it real | a fingertip (or the cursor) arrives, presses on the anchor, ripples. With `press` the app's own button is pressed and its code runs |
| `type` | `"text"`; `{"text", "into": part}`; `{"text", "into": box}` | into a real field key by key, through its formatters, over the time the anchor is said; or drawn into a box over the screen word by word with the voice, in quotes, behind a caret. Text alone types into the screen's first field |
| `focus` | part or box; `"style"` | the camera closes in ×1.55, pulling the part toward the middle, the rest dimmed and the part ringed (or bracketed, or lit alone); held until the next focus in the line or the line's end + 0.7 s, and let go 0.45 s before the next screen starts to arrive |
| `lift` | part, or a box (a cut of the screen) | it rises toward the camera with its shadow while the screen dims; the camera closes in ×1.28; held until the line's end + 1 s, and down 0.5 s before the next screen starts to arrive (rising quicker if it must). Beside the part (or `{"box": […]}`), its own motion over the look's: `z` (how high, the screen's units), `scale`, `tilt`, `turn`, `roll` (degrees); and its timing: `delay` after its word, `rise` (seconds to rise), `hold` (seconds up) |
| `go` | screen id, or `end`; `"via"`, `"delay"` | the next screen arrives (0.34 s after a tap on the same anchor, else on the anchor, then its own `delay` in seconds later), by the look's transition or its own `via`; `end` brings the end card |
| `scroll` | offset, or `{"to"}` | the screen's first list scrolls there over 0.8 s |
| `count` | `{"to", "from", "box" or "part", …}` | a figure counts up over the real one while the anchor is said |
| `pill` | `"text"`, or `{"text", "at", …}` | a pill pops beside a part, with a tick if asked, and a `pop` |
| `tip` | `true`, `"text"`, `{"text", "at", "place", "hold"}`, `false` | a tooltip with a small arrow names a control |
| `orbit` | `{"items", "lines", "around", "hold"}` | chips come out of a hub, orbit it, joined by flowing lines |
| `hero` | `"scene"`, or `{"scene", "box", "behind"}` | a rendered 3D hero clip plays from the anchor |
| `clip` | `"flow"`, or `{"flow" or "file", "fit", "speed", "from", "to", "hold"}` | a recording of the real app plays inside the phone's screen |
| `hear` | `"text"`, or `{"text", "cue"}` | the app hears the anchor's words: the text (written as the phone's recogniser would, `842 at Fynbos Market`) goes into the app's own seam, the host's `cues` entry named `cue` (`speech` by default), a word at a time 0.45 s after each is said. The app's own code makes what follows: a record appears when its words do |
| `diagram` | `{"collapse" \| "flow" \| "total" \| "compare": {…}}` | copies of the app's parts lift out and explain what the product does, beside the phone |
| `camera` | `{"zoom", "turn", "tilt", "roll", "x", "y", …timing}` | the camera moves on top of the look's own, and comes back. See [Motion](#motion) |
| `lens` | `{"focus", "aperture", "blur", …timing}` | what is sharp changes: a depth in focus, the rest softer, a focus pull. See [Motion](#motion) |
| `move` | part or `{"box"}`, with `{"x", "y", "z", "turn", "tilt", "roll", "scale", "opacity", …timing}` | the part moves in 3D off its screen, its place left open, and comes back. See [Motion](#motion) |

Shorthands read the same as the long form: `"style"` beside `"focus"`,
`"via"` beside `"go"`, `"into"` beside `"type"`.

**Several of one kind on one word.** An anchor carries one of each action,
except `lift`, `move`, `pill` and `count`, which may be a list: every item
fires on the word, each with its own target, motion and `delay`, so
several parts of one screen move together, or one after another.

```json
"do": {
  "with a code.": {
    "move": [
      {"type": "AppCard", "text": "INVITE CODE", "z": 140, "turn": 14},
      {"type": "AppBtn", "text": "Copy", "z": 80, "x": 40, "delay": 0.15}
    ]
  }
}
```

One item is the same as writing it alone. In [the plan](#the-plan) each
carries `n`, its place in the list.

### Motion

The camera, the lens and any part of a screen move on a word, as
keyframes: a value is where a property goes from wherever it is; a list is
every keyframe it passes through, the first where it starts, spread evenly
over the move.

```json
"do": {
  "with a code.": {
    "camera": {"zoom": 1.25, "turn": -12, "for": 1.2},
    "move": {"type": "AppCard", "text": "INVITE CODE", "z": [0, 140], "turn": 14},
    "lens": {"focus": 140, "aperture": 4}
  }
}
```

| Action | Changes | At rest |
| --- | --- | --- |
| `camera` | `zoom` (multiplies: 1.2 is a fifth closer), `turn` (degrees: the right side swings away), `tilt` (the top goes away), `roll` (clockwise), `x` and `y` (the camera travels, in percent of the frame's shorter side: `x: 10` goes right, so the picture slides left) | 1, 0 |
| `lens` | `focus` (the depth that is sharp, in the screen's points toward the camera: a part moved to `z: 120` is sharp at `focus: 120`), `aperture` (blur per 100 points of depth from it), `blur` (everything at once: a focus pull) | 0 |
| `move` | `x`, `y`, `z` (the screen's points; `z` toward the camera), `turn`, `tilt`, `roll` (degrees), `scale`, `opacity` (0 to 1) | 0, 1 for scale and opacity |

Each is on top of what the look does: a camera move adds to the look's
drift, focus and lift zooms; a lens adds to the look's depth blur. A moved
part leaves its screen as a copy, its place left open, with a shadow that
grows as it rises.

Timing, beside what it changes:

| Key | | Default |
| --- | --- | --- |
| `for` | seconds it takes | 1 |
| `ease` | `cinematic` (sets off and stops with no jolt), `smooth`, `out`, `in`, `arrive`, `drift`, `pop`, `linear` | `cinematic` |
| `delay` | seconds after its word | 0 |
| `hold` | seconds it stays once there | to its line's end + 1 s |
| `back` | seconds going back to rest | as long as `for` |
| `stay` | `true`: it never goes back, until another move takes over | |

A move that starts while another of the same thing is under way takes over
from wherever that one has it. **Nothing a line moves is carried over the
next screen**: a part, the camera and the lens are all home by the time the
next screen starts to arrive, coming back quicker than `back` when there is
little room. One that `stay`s holds: a part until its screen starts to leave
(then it is gone), the camera and the lens across screens. A move written wrongly
(a property it cannot change, a word for a number, an ease that does not
exist, a `move` with no part) stops the plan with what to write instead.

### tap, cursor and hand

`"hand": "cursor"` on the reel turns every fingertip into a desktop pointer:
a white arrow with an ink outline, shown 0.6 s before it first sets off,
gliding on a gently bowed path (0.42 to 0.9 s by distance) and arriving
0.11 s before the press, which still lands 0.08 s before the word. It
presses (shrinks 12%, a ripple), rests and drifts faintly; over typing it
turns into an I-beam. It stays across taps and screen changes, fading out
only when the next target is on another screen and far away. A `hand` map
(`{"image", "tip", "width"}`) does the taps with a picture, as in a pack.
Without either, the look's `hand` move decides (`finger` or `cursor`).

### focus and its style

```json
{"focus": {"type": "BalanceCard", "style": "brackets"}}
{"focus": [0.05, 0.11, 0.9, 0.16], "style": "brackets"}
```

| Style | |
| --- | --- |
| `ring` | a ring round the part, the rest dimmed |
| `brackets` | four corner brackets in the accent close in on the part from a quarter larger, a touch past and back (0.5 s), kept inside the screen; zoom and dim as for a ring |
| `spot` | only the part lit, the rest of the frame dimmed hard, no ring |

An action's `style` wins over the reel's `focusStyle`, which wins over the
look's `focus` move.

In a look with a lens (Macro and others), the sharp zone moves onto the
focused part while the focus is shown, wide enough to hold it: the lens
softens what is not being talked about, never the part that is.

### hear

```json
"eight forty-two at Fynbos Market": {"hear": "842 at Fynbos Market"}
```

The screen is the app as it starts, not a staged end state: what the line
says happens on it as it is said. The host names the seams it offers
(`ReelHost(cues: {'speech': speech.hear})`), each taking everything heard so
far; a frame drawn at any moment feeds the app exactly what it would have
by then. Write the text in the order the app reads it: a script whose
words the app would turn into something else is a script to change.

**The app does what the line says.** Where a line says the person speaks,
`hear` its words (or `type` them where they type), and point at the result
on a later anchor: never draw the screen already holding what the line is
about to make. The voice says the words naturally ("eight forty-two at
Fynbos Market"); the text is what the phone writes ("842 at Fynbos
Market"), in the same order.

In the studio, `hear` is an action like any other: add it on an anchor,
edit its text and cue in the inspector (the cue offers the host's own, from
`studio.cues`), and see it on the Actions track. The live preview shows
what the app makes of what it hears, as the video does.

### count

```json
"count": {"to": 18240.5, "from": 0, "box": [0.1, 0.19, 0.46, 0.05],
          "prefix": "R", "decimals": 2, "group": ",", "point": ".",
          "suffix": "", "bg": "#15171C", "color": "#FFFFFF", "hold": 1.2}
```

| Key | Default | |
| --- | --- | --- |
| `to` | 0 | where it lands; normally the figure the screen shows |
| `from` | 0 | where it starts |
| `box` or `part` | | the figure: a box, or a part (`{"type": "Text", "text": "R6,482.15"}`) |
| `prefix`, `suffix` | none | written around the figure (`R`, `$`, ` kg`); no currency is ever assumed |
| `decimals` | 2 if `to` has a fraction, else 0 | places after the point |
| `group`, `point` | `,` and `.` | thousands separator and decimal mark |
| `bg` | read from the screen | the patch's colour, `#RRGGBB` |
| `color` | the real figure's | the number's colour |
| `hold` | stays | seconds the patch stays after landing, then fades to the real figure |

A patch in the colour behind the figure covers its line, and the number
runs from `from` to `to` with an ease-out over the anchor's spoken span (at
least 0.8 s), in the real figure's own type when it is found as text, with
digits of one width so it holds still.

### pill

```json
"pill": {"text": "Saved", "at": {"type": "SaveButton"}, "tick": true,
         "glow": true, "place": "above", "hold": 2}
```

| Key | Default | |
| --- | --- | --- |
| `text` | | what it says (`"pill": "Saved"` is the short form) |
| `at` | the middle of the screen | a part, a point or a box |
| `tick` | `false` | a disc with a tick that draws itself |
| `glow` | `true` | a soft glow in the accent as it pops |
| `place` | `above` | `above`, `below`, `left`, `right`, `center` |
| `hold` | to the line's end + 0.6 s | seconds it stays |

It pops 0.6 → 1.04 → 1 over 0.38 s, in the look's type box colours, over
the focus dim, kept inside the screen.

### tip

```json
"do": {"Save": {"tap": {"type": "SaveButton"}, "tip": true}}
```

| Written | Meaning |
| --- | --- |
| `"tip": true` | the anchor's words (first letter capitalised), over the anchor's tap, else its focus, lift or typing |
| `"tip": "Tap Save"` | those words, over the same target |
| `"tip": {"text", "at", "place", "hold"}` | `at` names another target; `place` is `above`, `below` or `auto`; `hold` in seconds |
| `"tip": false` | none here, where the look or the spec would add one |

A look with tips in its moves (`spot`) adds one to every tap whose anchor
writes none; the spec's `"tips": true` or `false` wins over the look. A tip
arrives 0.45 s before the word (`tipLead`), with the fingertip, and stays
until the next tip in its line, the line's end + 0.5 s (`tipHold`), or the
screen changing. Under a look whose focus is `spot`, a tip also lights its
control and dims the rest.

### orbit

```json
"do": { "every account": { "orbit": {
  "items": [ "Cash", { "text": "Card", "icon": "card" }, { "text": "Bank", "icon": "bank" } ],
  "lines": true, "around": "phone" } } }
```

| Key | Values | |
| --- | --- | --- |
| `items` | text, or `{"text", "icon"}` | the chips, in the order they come out; `"orbit": ["A", "B"]` is items alone |
| `icon` | `dot`, `card`, `coin`, `bank`, `cloud`, `shield`, `wallet`, `chart`, `lock`, `bell` | a stroke icon in an accent-tinted circle; any other name draws a dot |
| `lines` | `true` or `"dashed"` (default), `"solid"`, `false` or `"none"` | from the hub to each chip |
| `around` | `"phone"` (default), a part, or `[x, y]` | the hub |
| `hold` | seconds | before the chips fold back; default the line's end + 0.8 s, never past the next screen change, at least 1 s |

Around the phone the chips keep to its sides on a wide, flat ellipse;
around a part or a point they ring it.

### hero and clip

`hero` and `clip` play footage made by the command line: see
[Hero clips and device clips](#hero-clips-and-device-clips).
`diagram` has its own section: [Product diagrams](#product-diagrams).

## Reveals, transitions and the end card

### How a line's words arrive

```json
{ "reveal": "mask",
  "lines": [
    { "screen": "home", "say": "Bring in [every account] you have.", "reveal": "type" },
    { "screen": "home", "say": "The words that matter turn [violet] on cue.", "reveal": "swap" } ] }
```

| `reveal` | On screen |
| --- | --- |
| `spoken` | every word faint, lighting as it is said; anchors get the accent's marker band |
| `type` | nothing until said; each word typed over its own time behind a caret in the accent, which leaves 0.6 s after the last word |
| `mask` | nothing until said; each word rises 0.42 s into place from behind its own line |
| `swap` | every word in ink from the start; as an anchor is said a band in the accent sweeps across it and the word turns to the accent behind it |

First match wins: the line's `reveal`, the spec's `reveal`, the look in
force at that line (borrows included), then `spoken`. A swap's accent is
darkened (or lightened on a dark ground) until it stands 3:1 off what it
sits on, so a pale accent still reads.

### How a screen arrives

```json
"do": { "add": { "tap": { "type": "QuickAction", "text": "Add" },
                 "go": { "screen": "add", "via": "morph" } } }
```

| `via` | |
| --- | --- |
| `push` | as a phone's navigation does: the next screen slides in whole from the right with a soft shadow on its edge, the last moving 30% left and dimming (0.42 s); the status bar holds still over both |
| `morph` | the phone floods with the accent while it eases to 88%, narrows through a rounded square into a circle (or the look's star) and opens out as the next screen (0.7 s) |
| `zoomThrough` | the screen grows past the camera as the next comes up behind it |
| `cut` | straight from one to the next |
| `fly` | one take: the screens wait along a path in space and the camera flies to the next, banking, the ones ahead dim and soft |

First match wins: the `go`'s own `via`, the look in force at the `go`'s line
(`borrow.transition` included), then `push`. Borrowing `transition` from a
flying look (`tunnel`, `macro`) flies on the reel's own look; a look that
flies brings its end card by the camera pushing through the last screen.

### The end card

```json
"end": { "logo": "wordmark", "line": "Spend, say it, done.",
         "morph": true, "cta": { "text": "Get Khumio", "url": "khumio.app" } }
```

| Key | |
| --- | --- |
| `logo`, `line`, `url` | as for a pack; `"url": ""` turns the address off |
| `look`, `borrow` | the card's own look; it is the reel's look unless told, not the last line's |
| `morph` | `true`: on `go: "end"` the phone floods with the accent, folds into the logo's own box and flies to where the logo will be (0.75 s); the card's clock starts 0.33 s into the fold and the logo crossfades in from the shape. `false`: a fade. Unset: a reel whose last line's look morphs between screens folds |
| `cta` | a button: text, or `{"text", "url"}`. A pill in the accent under the line rises in at 2.0 s on the card's clock and is pressed at 3.1 s (a `tap` cue); the logo and line move up to make room; `url` replaces the card's address, drawn once under the button. The card then holds at least 4.4 s |

Without a CTA the card holds at least 3.2 s from its own start. Sounds:
a `whoosh` as a fold starts and a `chime` as it lands.

## Looks and mixing

A look decides everything about how a narrated reel looks: the ground and
its colours, the type, the phone (body, shadow, size, pose), the camera's
habits, its moves (how taps show, how a focus marks a part, how words
arrive, how screens hand over, where the line sits), its props and the end
card. Any look plays any arc. There are 24; [`looks.md`](looks.md) shows
each. `dart run blaq_reel looks --narrated` lists them (`--json` for the
full entries).

| Id | Name | Id | Name | Id | Name |
| --- | --- | --- | --- | --- | --- |
| `clean` | Clean Studio | `saas` | SaaS Motion | `macro` | Macro Dark |
| `glass` | Glass Layers | `violet` | Night Glow | `words` | Word Cards |
| `kinetic` | Kinetic Launch | `blocks` | Colour Blocks | `shapes` | Shape System |
| `glow` | Dark Glow | `wall` | Type Wall | `neon` | Neon Tech |
| `story` | Story Ad | `spot` | Spotlight Guide | `data` | Data Panels |
| `steps` | Step Cards | `tilt` | Brand Tilt | `tunnel` | UI Tunnel |
| `type` | Type-led | `pills` | Caption Pills | `drawn` | Drawn World |
| `bleed` | Full-bleed UI | | | `orbit` | Orbit Rings |
| | | | | `hero` | Hero 3D |

```json
"look": "clean",
"borrow": {"camera": "glass"},
"formats": {"vertical": {"look": "story"}},
"chapters": {"hook": {"look": "kinetic"}, "payoff": {"look": "glass"}, "end": {"look": "glow"}},
"lines": [{"say": "…", "look": "kinetic", "borrow": {"focus": "glow"}}],
"end": {"logo": "wordmark", "look": "glow"}
```

**Which look is in force** for a line, first match wins:

1. the line's `look`, or the last line `look` before it in its chapter;
2. `chapters.<its chapter's name>.look` (any case; spaces, `-` and `_` alike);
3. `chapters.<its part>.look`: `hook` is the first chapter when there are
   two or more, `payoff` the last when there are three or more, `steps`
   the rest (lines before the first `chapter` are a chapter of their own);
4. `formats.<format>.look`;
5. `look`, else `clean`.

The intro (`open`) takes `chapters.intro.look`, else 4–5. The end card takes
`end.look`, else `chapters.end.look`, else 4–5.

**Borrow** replaces one slot of whichever look is in force with another
look's. Slot by slot, a line's `borrow` (held like its `look`) wins over the
chapter's (name over part), over the format's, over the reel's; the end
card adds `end.borrow`, the intro `chapters.intro.borrow`. A borrow always
names a look, never a move value.

| Slot | Brings | A spec's own key still wins |
| --- | --- | --- |
| `camera` | drift, zoom onto a focus and a lift, lift height and style, dim, depth blur, the lens, the flight path | |
| `ground` | the ground, the type's colours and plate, the props, the end colours | the spec's `ground`, on the reel's look |
| `type` | faces, weight, case, tracking, sizes | |
| `device` | the phone's body, shadow, size, pose, sway, and a grid of phones | |
| `hand` | `finger` or `cursor`, and the look's tips | `hand`, `tips` |
| `focus` | `ring`, `brackets` or `spot` | an action's `style`, then `focusStyle` |
| `reveal` | `spoken`, `type`, `mask` or `swap` | a line's `reveal`, then the spec's |
| `transition` | `push`, `morph`, `zoomThrough`, `cut` or `fly` | a `go`'s `via` |
| `captions` | `beside`, `plate`, `pill`, `cards`, `over` | |

Take `ground` and `type` together from a look that draws on the page
(`steps`, `type`, `words`): its props are laid out for its own line.

**Changing look.** The ground, the phone's body and the camera blend over
0.5 s centred on the band's start (when its first line comes on screen); the
type, captions and moves change with that line, never mid-word. A light
ground and a dark one (middles 3:1 apart) never crossfade, which would pass
through grey: the new ground wipes in from the phone in a soft-edged circle
over 0.64 s, and the old look's props leave before the new look's come. A
look may end on other colours (Night Glow's white end card), handed over
the same way.

**Unknown ids fail.** The render refuses a spec naming a look or a slot that
does not exist, saying where and listing the ones there are; the studio's
plan lists them as `studio.unknownLooks`.

**Comparing.** `dart run blaq_reel looks <reel> --narrated --at 4,9` renders
those moments in every look (`--looks clean,violet,neon` for some), side by
side on a page, every other choice of look left out. It sets
`BLAQ_REEL_NARRATED_LOOK` (a pack's `looks` sets `BLAQ_REEL_LOOK`, one of
Glass Layers' grounds).

### The reel's ground

Every look's colours are roles of the app's `ReelPalette`, never hues of
its own (`base`, `baseDeep`, `surface`, `tint`, `glow`, `companions`,
`accent`, `onAccent`, `ink`, `inkSoft`; [`looks.md`](looks.md#colour) lists
them). The palette comes from the kit's `ReelKit.palette` (the app's real
theme tokens), else reel.yaml's `ink`, `accent`, `paper` and optional
`page`, `card`, `inkSoft`, `onAccent`. A look needs no setting for it, and
a look must never branch on the app or hold a hex of its own (black and
white only as shadows and highlights).

A spec's own `ground` dresses the reel's look. In the app's colours:

```json
"ground": {"preset": "silk", "mood": "match", "speed": 1, "seed": 7, "grain": true, "beat": 120}
```

| Key | Values | Default |
| --- | --- | --- |
| `preset` (or `pattern`) | `drift`, `aurora`, `breathe`, `orbit`, `sweep`, `bokeh`, `grid`, `mesh`, `silk`, `ribbons`, `rays` | `drift` |
| `mood` | `match` (the screens' brightness, a few tones off their page), `lifted` (that side, toward the accent's hue), `deep` (dark whatever the screens are), `bold` (the accent as the field) | `match` |
| `light` | `true` or `false`: the side, for `match` and `lifted` | the screens' |
| `speed` | 1 is the pattern's own pace (cycles of 12 to 30 s) | 1 |
| `seed` | picks the bokeh, the silk's folds, the mesh's points | 7 |
| `grain` | `true` (0.6) or 0 to 1: film grain, drawn in the frame | none |
| `beat` | a pulse of the first colour at this tempo | none |
| `palette` | `{"top", "bottom", "colours": [3], "light", "ink"}`: colours of its own instead of the app's | the app's |
| `image`, `dim` | a picture for the ground, and how much it is dimmed | none |

Every pattern is a pure function of the reel's time and the seed, so every
render of a frame is the same. `silk` (slow folds of domain-warped noise)
and `mesh` (four colours melting, their centres wandering) are fragment
shaders (`lib/src/shaders/`), with a coarser CPU drawing when a shader
cannot load; `sweep` and `rays` light the ground in its glow (never white),
and `grid` lays its floor in the ink at 4–6% on the ground as it is. A
faint still dither is drawn over every ground against banding, and film
grain moves from frame to frame; both come from a hash of the pixel and
the moment, inside the frame, so a still matches its frame in the video
(the encoder adds noise only when the grain shader cannot load).

## Voice and timing

### Three ways to work

| Way | What you do | What BlaqReel does |
| --- | --- | --- |
| **A generated voice** | `dart run blaq_reel voice <reel>` | reads the script with Kokoro (free, local), OpenAI, Azure or ElevenLabs, joins the lines with their holds into one take, and finds every word in it |
| **Script only** | `dart run blaq_reel script <reel>`, record it (a person, any voice tool), then `align <reel> --audio take.wav` | writes a voice script with target times and the anchors in capitals, then listens to the recording and times it |
| **Silent** | `"timing": "read"` | paces every line for reading; captions and moves follow it; no take |

Before a take exists, or when the words have changed since, the reel is
paced by the estimate at `voice.pace` (or for reading with `timing: read`),
and the take is left out until it is voiced again.

### The voice map

| Key | |
| --- | --- |
| `provider` | `kokoro` (default), `openai`, `azure`, `elevenlabs`, `say` (drafts only), `file` (a recording) |
| `voice` | the provider's voice: `af_heart` (Kokoro), `alloy` (OpenAI), `en-US-AvaMultilingualNeural` (Azure), a voice id (ElevenLabs), `Tessa` (say) |
| `model` | OpenAI: `gpt-4o-mini-tts` (default), `tts-1-hd`, `tts-1` |
| `speed` | 1 is the provider's own pace: Kokoro 0.5 to 2, OpenAI `tts-1` 0.25 to 4, Azure 0.5 to 2, ElevenLabs 0.7 to 1.2; `gpt-4o-mini-tts` has none |
| `pace` | words a minute (150) for the voice script's target times and the estimate. For Kokoro with no `speed`, the speed is `pace / 200` |
| `tone` | how it sounds ("warm, unhurried"): OpenAI's `gpt-4o-mini-tts` reads it as instructions; the drafter writes it |
| `names` | names and brands the script says (`["Khumio"]`), given to the listening model so it spells them right; the app's name is always added. Names only |
| `audio` | a recording to time (`timing: audio`); makes the provider `file` |
| `gain` | dB the take is mixed at, over the take as voiced (`-3` quieter, `2` louder); carried into translations |

Options on the command line replace the spec's. Naming another provider
leaves the spec's `voice` and `speed` behind (they were chosen for the
first) but keeps its `tone`.

### Providers

| Provider | Cost and licence | Key |
| --- | --- | --- |
| **Kokoro** | free, runs on the machine, Apache-2.0: publish what it makes. 54 voices; British ones start with `b` (`bf_emma`) | none |
| **OpenAI** | billed to your account (`tts-1-hd` about a cent for a 70-word reel). Its usage policies require telling viewers the voice is AI-generated: say so in the description or on the end card | `OPENAI_API_KEY` |
| **Azure AI Speech** | billed to your account; the free tier gives 0.5 million neural characters a month. Any neural voice in your region | `AZURE_SPEECH_KEY`, `AZURE_SPEECH_REGION` (`eastus`, `westeurope`) |
| **ElevenLabs** | billed to your account; **the free plan does not allow commercial use**. The default voice is a premade one: name your own | `ELEVENLABS_API_KEY` (`ELEVENLABS_MODEL`, default `eleven_multilingual_v2`) |
| **say** (macOS) | Apple's licence limits system voices to personal, non-commercial use: **drafts only**. The command says so and the timing's source keeps saying it | none |
| **file** | a recording you bring: a person, your own voice tool | none |

Keys come **only from the environment**. They are sent only to the
provider's own host, as a header, and never written to a file, a log, a
cache key or an error message. `doctor` says whether each is set, never its
value. A missing key stops the command before any work, naming the
variable.

### The commands

| Command | |
| --- | --- |
| `script <reel> [--pace N] [--tags] [--lang fr]` | writes `voice-script.txt` (target times, the screen, anchors of up to three words in CAPITALS, an `on "anchor" → actions` row, `pause N s` for holds), `tts.txt` (one block for a voice tool; `--tags` writes pauses as `[short pause]` for ElevenLabs v3 instead of `<break time="0.3s" />`) and an estimated `timing.json`. It never replaces a timing that was heard for these words |
| `voice <reel> [--provider p] [--voice v] [--model m] [--speed n] [--line N] [--lang fr] [--hooks]` | voices every line (cached), joins them into the take and times it. `--line N` (from 1) voices one line again |
| `voice <reel> --provider file --audio take.wav` | the same as `align` |
| `align <reel> [--audio file] [--lang fr]` | times a recording: `--audio` relative to the app's folder, else `voice.audio`, else the take already made |
| `voice setup` | installs the free local tools once per machine; safe to run again |
| `voice --text "…" --out line.m4a`, `voice --script lines.yaml [--voice Tessa] [--rate 172]` | the older placeholder for packs: macOS voices to `.m4a` |
| `doctor` | under "Narration (optional)": whisper.cpp and its models, Python, the Kokoro environment, and whether each key is set |

### How the times are found

1. **ElevenLabs** reports when each character is spoken; they are grouped
   into words.
2. **Kokoro, OpenAI, Azure, say and recordings**: the take is listened to
   with whisper.cpp at 16 kHz, the names as a prompt, with token times from
   dynamic time warping (`-dtw base.en`, which needs `-nfa`).
3. The times are fitted to the sound: each word starts at the sharpest rise
   in loudness just before the model's time and ends where it dies away.
4. Numbers heard as digits ("760") are written out to match the script's
   words (English, French, Portuguese, Spanish, German, Italian).
5. A voiced take is matched one line at a time (its line boundaries are
   known); a misheard word is spread across its own line only. A recording
   is matched as a whole script.

The take is 0.35 s of silence, then each line trimmed of its engine's
silence and followed by 0.18 s plus its `hold`; loudest sample at -1 dB;
24 kHz for a voiced script, 48 kHz for a recording. A line's cache key is a
hash of its words (no brackets), provider, voice (and model, and a hash of
the tone where the model reads it) and speed: changing an action does not
voice it again, changing a word does.

### `timing.json`

```json
{ "version": 1, "source": "kokoro:af_heart", "audio": "app_reels/voice/say-it/take.wav",
  "length": 27.3, "matched": 61, "total": 67, "heard": "Paid for the groceries again…",
  "words": [ { "w": "Paid", "s": 0.35, "e": 0.56, "l": 0, "i": 0 } ] }
```

`source`: `estimate`, `read`, `kokoro:<voice>`, `openai:<voice>`,
`azure:<voice>`, `elevenlabs:<voice>`, `say:<voice>`, `file:<name>`.
`matched` of `total` words were found in what was `heard`; the rest are
spread between their neighbours. A timing that no longer fits the script
(the words changed) is stale: the engine falls back to the estimate and the
studio marks the voice for re-voicing.

### The free local tools: `voice setup`

1. Finds Python 3.10 to 3.13 (3.14 is not supported by kokoro-onnx yet).
2. Creates `~/.blaqreel/kokoro/venv` with `kokoro-onnx==0.5.0`,
   `soundfile==0.14.0`, `phonemizer-fork==3.3.2`, `espeakng-loader==0.2.4`,
   and writes `~/.blaqreel/kokoro/synth.py`.
3. Copies espeak-ng's data to `~/.blaqreel/kokoro/esd` (espeak-ng ignores a
   data path over 160 characters; the phonemizer resolves links, so it is a
   real directory).
4. Downloads `kokoro-v1.0.int8.onnx` (about 90 MB) and `voices-v1.0.bin`
   (about 28 MB). whisper.cpp's `ggml-base.en.bin` (about 150 MB) comes too
   when whisper.cpp is installed or `--whisper` is given, and the
   multilingual `ggml-base.bin` (about 148 MB) only with `--multilingual`,
   each to `~/.blaqreel/models/`, checked against its published SHA-1.
5. Voices and times a test line through Kokoro. Kokoro reports its own
   word times (the model's phoneme durations), so a Kokoro reel needs no
   listening.
6. Checks `whisper-cli`, which is optional: it listens to recordings and to
   the voices that do not time their words (OpenAI, Azure, `say`; without
   it their times are estimated from the sound). BlaqReel does not install
   it: `brew install whisper.cpp`, or the user-space build in INSTALL.md
   §10. If it is missing, setup warns and exits 0.

`whisper-cli` is looked for at `WHISPER_CLI`, `~/.blaqreel/bin`, the `PATH`,
then `/opt/homebrew/bin` and `/usr/local/bin`. `BLAQREEL_HOME` moves
`~/.blaqreel` (keep it short).

### When something is off

- "Kokoro is not set up": run `voice setup`.
- "Listening needs whisper.cpp": `brew install whisper.cpp` (or the build
  in INSTALL.md §10), then `voice setup --whisper` for the model.
- A low `matched` count ("N of M words matched"): compare `heard` with the
  script in `timing.json`. Add misspelled names to `voice.names`; if a
  sentence was skipped, voice again.
- 401: a bad key (Azure: or a key from another region); 404 (ElevenLabs) a
  voice the account lacks, (OpenAI) a model the key cannot use; 429: a rate
  limit or, for OpenAI, no credit. Lines already voiced are kept, so run it
  again.

## Sound

- **The take** plays as one voice-over line from the voice's start (after
  any intro).
- **Cues** from the plan: `tap` on taps, `whoosh` on screen changes and
  morphs, `pop` on pills and diagrams, `chime` as the end card
  comes. `"sound": "effects"` drops the music, `"silent"` everything.
- **Ducking.** The music drops 14 dB under exactly the plan's `speech`
  stretches, starting 0.2 s before each and coming back over 0.6 s after;
  stretches closer than a quarter of a second stay down throughout. Only the
  music ducks.
- **Loudness.** A render lands the whole mix within about a quarter of a LU
  of its target with true peak about -1 dBTP: -16 LUFS by default, -14 with
  `loudness: social` in reel.yaml or `render --loudness social` (any number
  from -30 to -6).

### Beats

`dart run blaq_reel beats <track or reel>` listens to a track once, finds
its tempo, beats and bar starts, and keeps them in
`app_reels/out/beats/<file>.beats.json`, keyed by the file's hash. `render`,
stills and the studio read the same cache, and listen themselves when it
is missing. It says when it is unsure (`confidence`, `barConfidence`, "could
also be 60.0 BPM", "Bar starts are a guess").

```json
{ "beats": true, "music": {"file": "app_reels/music/bed.mp3", "offset": "auto"} }
```

| Key | Values | |
| --- | --- | --- |
| `beats` | `true`, or `{"snap": "beat" \| "bar", "within": 0.12}` | screen changes, look changes and the end card move onto the nearest beat (or bar start) within `within` seconds (0.01 to 0.5) |
| `music.file` | a path | the track, relative to the app |
| `music.offset` | seconds, or `"auto"` | how far into the file the reel starts; `auto` starts the music so a bar begins on the first screen change |
| `music.endOnBeat` | `true` | start the music so a bar begins as the end card arrives (over `offset: auto`) |

Nothing else moves, and no word: taps, focuses, lifts, counts, pills, typing
and scrolls keep their times; a screen change stays before its word, at
least 0.25 s after a tap on the same anchor, and never closer than a push to
another. Where no beat keeps those rules, the change stays. With no music,
the pad, a missing file or no FFmpeg, the render goes on unsynced and says
why. Packs take the same as `beatSync` (with `at`: `start`, `middle`, `end`).

## Delivery

Every `render` (also `--quick`, `--half`, `--4k`) writes beside each MP4:

```
app_reels/out/say-it-wide.mp4
app_reels/out/say-it-wide.srt              captions
app_reels/out/say-it-wide.vtt
app_reels/out/say-it-wide.chapters.txt     YouTube chapters, when YouTube would show them
app_reels/out/say-it-wide.jpg              the poster image
app_reels/out/say-it-wide-loop.webp        a silent loop, when asked
app_reels/out/say-it-wide-loop.gif
app_reels/out/say-it-wide-loop.mp4
```

A file that cannot be made is reported and does not fail the render.

### Captions

The plan's captions: at most two rows of 42 characters, breaking at full
stops, on the video's clock. Written for `render`, not previews.

### Chapters

Each line with a `chapter` starts one; the first moves to 0:00.
`<stem>.chapters.txt` (`0:00 Say it`, one a line, for a YouTube description)
is written only when YouTube would show them: at least three, each at
least 10 s; otherwise the output says which rule failed and a stale file is
removed. Two or more are also written into the MP4 as chapter marks.
`--no-chapters` turns both off.

### Poster images

`<stem>.jpg`: 1280×720 for wide, the format's own size otherwise, drawn by
the engine at that size (not taken from the video). A narrated poster never
shows the spoken line.

| `thumbnail` | Frame |
| --- | --- |
| `12.4` | that second |
| `{"line": 3}` | when line 3 (from 1) has landed its first action, else its middle |
| `{"at": 12.4, "title": "Say it, done"}` | that second, with a title (also with `line`) |
| `{"title": "Say it, done"}` | the default frame, with a title |
| no key | the first focus or lift + 0.6 s, else 40% of the way in |
| `false` | none |

With a title the frame is laid out as a thumbnail: the title large in the
brand's display face on one side (left in wide and square, top in tall
frames), the phone a little larger on the other. `--no-thumbnail` turns it
off.

### Loops

`render <reel> --loop 4.5-9.2` (or `"loop": {"from": 4.5, "to": 9.2}`) cuts
that stretch as a silent loop: an animated WebP (quality 75), a GIF (256
colours, ordered dither) and a silent MP4. 800 px on the long side at 20 fps
(`--loop-width`, `--loop-fps`), drawn at that size. The last 0.3 s are
blended into the first, so it does not jump where it starts over. At least
1 s, inside the video; `--loop off` makes none. The WebP needs FFmpeg with
libwebp or `img2webp` (`brew install webp`); `doctor` says which.

### Sizes and speed

| Flag | |
| --- | --- |
| (none) | 1080p, motion blur, the final encode |
| `--quick` | full size at preview quality, quickly |
| `--half` | `--quick` at half size: the quickest look, soft |
| `--4k` | twice the format's size each way (3840×2160 wide), the screens painted again at that size; about 4× the time and the file. Written as `<reel>-<format>-4k.mp4`, its captions and poster with it; a loop is shared with the HD final |

## Languages and hooks

### Languages

`dart run blaq_reel translate <reel> --to fr,de,pt` translates a narrated
reel with your own Claude Code: each line for speech, its anchors moved
onto the words the action lands on, typed text and labels as the app shows
them in that language (read from its ARB files), and the chapters, intro,
end line, poster title and hooks. It writes
`app_reels/specs/<reel>.<lang>.json` beside the reel, holding only what the
language changes; it is laid over the reel's spec whenever the language is
read.

| Key in a language file | |
| --- | --- |
| `language` | the tag: `fr`, `pt`, `pt-br`, `zh-hant` |
| `lines` | the whole script in the language; each line keeps the reel's `screen`, `hold`, `look` and `borrow` |
| `voice` | merged into the reel's: the voice for the language |
| `open.lines`, `end.line`, `thumbnail.title` | translated |
| `hooks` | the reel's hooks, translated (a language without `hooks` has none) |
| `variantOf`, `source`, `problems` | what the file is, a hash of what was translated, and what the checks still found |

`voice`, `align`, `script`, `stills` and `render` take `--lang fr` (or
`fr,pt`, or `all` for the reel and every language). A render in French
draws the app's screens in French (the device language is set for the
test) and writes `<reel>[-<format>].fr.mp4` with French captions, chapters
and poster. An app fixed to one language reads `reelLocale` in its host.
When the reel's words change, the studio marks the language "reel
changed" and `translate --force` translates it again.

| The reel's provider | A translation's voice |
| --- | --- |
| `kokoro` | Kokoro's voice for the language when it has one (Spanish, French, Hindi, Italian, Japanese, Brazilian Portuguese, Mandarin), else Azure's native voice, with a note |
| `azure` | Azure's native voice (`fr-FR-DeniseNeural`, `de-DE-KatjaNeural`) |
| `openai`, `elevenlabs` | the same voice |
| `say` | the macOS voice for the language (drafts only) |
| `file` | Kokoro or Azure until a recording in the language is aligned |

Listening in another language uses whisper.cpp's multilingual model, which
`voice setup` fetches. It hears less well than the English one: add brand
names to `voice.names`.

### Hooks

```json
"hooks": [
  {"say": "Lost track of your spending again?"},
  {"say": "Your [money], all in one place.", "do": {"money": {"focus": {"type": "TotalCard"}}}},
  {"lines": [{"say": "Receipts pile up.", "screen": "add"}, {"say": "Not any more."}], "replaces": 1}
]
```

A hook is a line that replaces the first line, or `{"lines": [...],
"replaces": N}` that replaces the first N. A hook line without a `screen`
starts on the replaced line's, and the first takes its `chapter`.

| Command | |
| --- | --- |
| `render <reel> --hooks` | one video per hook: `<reel>-wide-hook1.mp4`, `-hook2`, …; with `--lang fr`, the French hooks |
| `voice <reel> --hooks` | voices only each hook's own lines; the rest keep the times they were heard at, moved by what the hook's length changes |
| `stills <reel> --hooks --at 1` | stills of each hook |
| `draft <reel> "…" --hooks 3` | drafts three openings (1 to 5) of different kinds beside the script |

Variants are named with dots: `tour.fr`, `tour.hook2`, `tour.fr.hook2`.
That name works anywhere a reel's does (`voice tour.fr`). In the studio a
hook is previewed, not edited.

## Hero clips and device clips

### 3D hero clips

A hero clip is a few seconds of the app's own screens and parts on simple
3D objects (a phone, thick cards, coins with the app's mark, frosted glass,
thin rings), lit and filmed with real depth of field, soft shadows and
motion blur. It renders in headless **Chrome** with vendored three.js (no
Node, no npm, no network); `doctor` says whether Chrome is found
(`BLAQ_REEL_CHROME` or `CHROME` for an unusual path,
`BLAQ_REEL_CHROME_FLAGS` for flags).

| Command | |
| --- | --- |
| `hero new <name> [--mood studio\|orbit\|desk\|macro] [--force]` | starts `app_reels/hero/<name>.json` from a mood, with the first screen that has parts on the phone |
| `hero render <name> [--draft] [-f vertical] [--spp 64] [--frames 0,60] [--catalogue dir] [--out dir] [--open]` | frames, then the MP4; `--draft` is 16 samples a pixel instead of 128 |
| `hero list [-f vertical]` | the scenes and whether each is rendered |

```json
{ "mood": "orbit",
  "objects": [
    { "id": "phone", "face": "home" },
    { "id": "card", "face": "home/BalanceCard" },
    { "id": "card2", "face": "home/BillCard" } ] }
```

| Scene key | |
| --- | --- |
| `mood` | `studio`, `orbit`, `desk`, `macro` (required; the rest comes from its preset) |
| `length`, `fps`, `size` | seconds (default 4), 1 to 120 (30), a format or `[w, h]` |
| `transparent` | a clear background: only the objects, their shadows and glow; also writes ProRes 4444 `.mov` |
| `objects` | merged with the preset's by `id`: `kind` (`phone`, `card`, `coin`, `glass`, `ring`), `face`, `back`, `size`, `material`, `keys` (`at`, `pos`, `rot`, `scale`, `show`, `ease`), `float`, `off`; a phone's `holes` (its screen's parts that have left it, drawn as empty slots); a card's `from` (the phone it rises out of: it starts exactly on its part's place on that screen, at the part's size, and its keys move it from there) |
| `camera` | `{"keys": [...], "aspect"}`: keys take `pos`, `look`, `fov`, `roll` |
| `focus` | `{"target", "aperture", "distance"}` |
| `quality` | `{"spp": 1 to 4096}` (128) |
| `world` | the mood's world: `color`, `glow`, `floor`, `wall`, `curve`, `env`, `exposure`, `bloom`, `contact`, `contactHeight`, `key`, `keyRadius`, `keyIntensity`, `halo`, `haloIntensity`, `wash`, `washStrength` |
| `tall` | `{objects, camera, focus, world}` for tall frames |
| `note` | free text |

A face is a screen id (`home`), a part (`home/BalanceCard`, `#2` for the
second), a component id, or `logo/mark`. Colours are `#rrggbb`, the brand's
`accent`, `ink`, `paper`, their shades (`accent-deep`, `accent-soft`,
`ink-soft`, `paper-deep`), the app's palette (`base`, `base-deep`,
`surface`, `tint`, `glow`, `companion`, `companion2`; `paper-deep`, a
world's floor, is the palette's `base-deep`), `white`, `black` or
`mix(a, b, t)`. Eases: `out`,
`arrive`, `inOut`, `leave`, `linear`, `drift`, `pop`.

Placing one:

- **On a word**: `"do": {"come together": {"hero": {"scene": "studio",
  "box": "full" or [l, t, w, h], "behind": false}}}`, or `{"hero": "studio"}`.
- **As the opening**: `"open": {"hero": "orbit"}` plays it full frame
  before the voice.
- **In any spec**: a `media` entry `{"hero": "orbit", "at": 1.5, "box": [50, 0, 50, 50]}`.

The 3D phone is the kit's `device` (the one the 2D phone is drawn from),
read from the catalogue's `map.json`; a screen picture that does not fit
that device's screen stops the render, naming the sizes. A reel naming a clip that is not rendered, or is stale, stops with the
command to run. Wear `"look": "hero"` between clips so the 2D stretch
matches. Render times on an Apple M4: 0.3 to 0.8 s a frame at 128 samples,
so a 4 s clip takes 40 to 90 s. If Chrome falls back to software rendering,
expect 20 to 50 times slower.

### Device clips

A device clip is a recording of the real app on an **iOS simulator** or an
**Android emulator**, played inside the phone's screen on a word: for what
widgets cannot draw in a test (a camera, a map, the share sheet, a
permission dialog, the system keyboard). It is driven by a
[**Maestro**](https://maestro.mobile.dev) flow written from the script.
`doctor` lists Maestro, `xcrun simctl` and `adb` under "Device clips
(optional)".

| Command | |
| --- | --- |
| `clip new <name> --from <reel> --line <n> [--app-id id] [--force]` | writes `app_reels/clips/<name>.yaml`, a Maestro flow from the line's anchors, the first step labelled `clip starts`; TODOs for how to reach the screen and for permissions |
| `clip record <name> [-d ios\|android] [--app build or id] [--on simulator] [--by-hand] [--force] [--keep-raw] [--open]` | boots the simulator if needed (an Android emulator must be running), installs a build if told, sets a clean status bar, records, runs the flow, cuts the dead time, and shuts down what it booted |
| `clip import <video> [--no-trim]` | a video recorded any other way, cut from where it first moves to where it settles |
| `clip list` | the clips, and whether each is recorded |

```json
"Share": { "tap": {"type": "ShareButton", "text": "Share"},
           "clip": {"flow": "share", "speed": "fit", "hold": true} }
```

| Key | |
| --- | --- |
| `flow` or `file` | the flow `app_reels/clips/<name>.yaml`, or a video (`app_reels/clips/map.mp4`) |
| `fit` | `screen` (default: covers the phone's screen) or `frame` (the whole recording, on black) |
| `speed` | `fit` (fills the rest of its line, between 0.75× and 1.5×, with a note when it cannot) or a rate (1; 0.25 to 4) |
| `from`, `to` | seconds into the clip |
| `hold` | `true`: keep the last frame until the next screen change |

It plays inside the screen (masked, moving with the phone and the camera,
under the fingertip and the focus), under BlaqReel's own status bar (the
device's own bar is filled in when the clip is cut, so the reel's is the
only one), fades in and out over two frames, and stops at the next screen
change.
reel.yaml takes `clips: {device, id, ios: {app, simulator}, android: {app,
emulator}}`. Maestro is found at `BLAQ_REEL_MAESTRO`,
`~/.maestro/bin/maestro` or the `PATH`. Android was not tried live when this
was built.

## Product diagrams

A `diagram` action draws what the product does beside the phone, out of the
app's own widgets: copies of real parts lift out of the screen and take a
form. One form per action:

```json
"do": {
  "squares it all up": { "diagram": { "collapse": {
    "from": "home/PaymentRow", "to": "settle/TransferRow",
    "label": "8 payments → 3 transfers", "merge": "three" } } },
  "Add it": { "diagram": { "flow": [
    { "part": "add/AmountField", "label": "Add it" },
    { "screen": "split", "label": "Split it" }, "Settle it" ] } },
  "adds up": { "diagram": { "total": {
    "rows": [ { "part": "home/PaymentRow", "nth": 0 }, { "text": "Rent", "amount": 4200 } ],
    "label": "This month" } } },
  "all settled": { "diagram": { "compare": {
    "before": "home/HouseCard", "after": "settled/HouseCard", "style": "side" } } }
}
```

| Form | Keys | What happens |
| --- | --- | --- |
| `collapse` | `from`, `to` (pieces, or a count of chips, at most 8), `label`, `merge` (a word of the line) | the rows rise out of the phone and fan into a stack beside it, a count on them; on `merge` (else 1.5 s after the anchor) they gather into one point and come apart as fewer, the count running down, the label landing under them |
| `flow` | `nodes` (2 to 6 pieces; a list alone is the nodes), `direction` (`auto`, `row`, `column`) | the path arrives faint; each node lights as its label is said, the arrow into it drawing itself first |
| `total` | `rows` (up to 8 pieces; a list alone), `label` (`Total`), `to`, and a count's `prefix`, `suffix`, `decimals`, `group`, `point` | the rows stack one by one, a rule draws under them, and the total counts up to `to`, else the chips' amounts and the figures the copied rows show, added up |
| `compare` | `before`, `after` (one piece each), `labels` (`["Before", "After"]`), `style` (`side`, `wipe`) | the before arrives under its label; as the second label is said the after comes beside it with an arrow, or a divider wipes across it |

A **piece** is one of:

| Written | |
| --- | --- |
| `"home/PaymentRow"` | every `PaymentRow` the kit's `home` screen builds, in order (at most 12) |
| `{"part": "home/PaymentRow", "nth": 2}`, `{"screen": "home", "type": "PaymentRow", "text": "Rent"}` | one of them |
| `{"screen": "check"}` | the whole screen, as a thumbnail |
| `"Check it"`, `{"text": "Rent", "amount": 4200}`, `300` | a chip in the look's colours |
| `{}` | a blank chip: the shape of a row |

Any piece may add `"label"` (a caption, and the words it lights on) and
`"amount"`. A piece's screen need not be one the reel shows; only widgets
the screen has built can be copied. Every form takes `hold`; else it stays
to its line's end + 0.6 s, never shorter than its moves need, and leaves
(0.4 s) before the next diagram and the end card.

While one shows, the phone makes room (wide: 0.9 and to the left, the
diagram in the column on its right; vertical: 0.6 under its top edge, the
diagram in the band under it; portrait 0.7; square 0.78 in its top right
corner), the camera does not close in, and the diagram keeps clear of every
spoken line and step label. Colours, type and shadows are the look's; a
look with props of its own, or a screen that fills the frame, puts it on a
frosted panel. A `pop` sounds as each comes, a `whoosh` on a merge. Wrong
diagrams fail when the spec is read, saying what is wrong
(`diagram: unknown form "pie"; the forms are collapse, flow, total,
compare`); a part that matches nothing fails the render, naming it.

With looks that place things themselves:

- A look that sets the phone's place (`steps`, `data`) makes room from
  there; a phone set well to the right may go out to the frame's edge
  instead, whichever leaves the larger place.
- A screen that fills the frame (`bleed`) stays; the diagram goes on a
  panel clear of the words.
- A flying look (`tunnel`, `macro`) makes room by moving the camera, and the
  screens waiting along the path move with it.
- A lift during a diagram rises in place, rather than flying out as a
  callout (`data`) or fanning out as a card (`orbit`).
- Words a look's props set (the step card of `steps`, the column of steps
  of `tilt`) are declared with `LookProps.keep`, and a diagram keeps clear
  of them as of the spoken line.
- Diagrams are drawn after the lens, so they stay sharp in a lensed look.

Limits: at most 12 pieces from one name, 8 targets in a collapse, 6 nodes
in a flow, 8 rows in a total; only widgets a screen has built can be copied.
Word Cards' full-frame chapter card does not declare `keep`, so a diagram
on a chapter's first word is drawn over it; an `orbit` at the same time as a
diagram can cross it; `translate` does not carry diagram labels and chip
words yet.

## Drafting and checking

`dart run blaq_reel draft` and the studio's **Draft the script** hold a
script to the rules below (`checkNarration` in
`lib/cli/narration_check.dart`, pure Dart: the command line cannot run
Flutter). A draft that breaks one goes back to Claude once with the
problems; `POST /api/n/check` runs the same rules on a saved reel. Each
problem is `{line, rule, message}`.

| Rule | |
| --- | --- |
| `shape`, `screen`, `continuity`, `brackets`, `anchor` | lines read; screens are the kit's; a line starts where the one before left; brackets pair; every `do` key is an anchor |
| `action` | drafted actions are `tap`, `type`, `hear`, `focus`, `lift`, `go`, `camera`, `lens`, `move`; each with its text |
| `motion` | a `camera`, `lens` or `move` written wrongly; the message says what it can change and how to write it |
| `target` | a part the screen has, copied exactly; or a point or box inside the screen, on or beside a part |
| `part` | a box on a `tap`, `focus` or `lift` sits on a listed part: the tightest part that covers at least 80% of the box and is at most three times its size. The message names the part to use instead |
| `cue` | a `hear` feeds a cue the host does not offer. Read from `app_reels/host.dart`: `cues: {'speech': …}` written out there gives the names, a `ReelHost` with no `cues` offers none. When the file cannot tell (no file, `cues: someMap`, a spread) this rule is skipped |
| `unseen` | a line names a part of a screen it shows (a part's text, three letters or more, as a phrase of its own) but no `tap`, `focus`, `lift` or `type` into a target is on the line: the camera should look at what is talked about. The hook and the end line are free |
| `go` | a screen of the app, or `end` |
| `typed` | a `type` or `hear` text spells out a number the anchor says: it is written as the app (or the phone's recogniser) writes it |
| `speech` | digits or symbols in `say` |
| `long`, `hook`, `end`, `chapter`, `hold` | at most 22 words a line, 14 for the hook, 12 for the end line; chapters of two to four words; holds of 0 to 3 s |
| `lines`, `budget`, `length` | with a target length: the lines, words and estimated seconds fit it |

The drafter's prompt asks for the same: targets are named parts, boxes only
where nothing can be named; the camera looks at what each line names; a line
where the person speaks or types carries a `hear` (when the host offers a
cue) or a `type`, so the app makes the result itself, never a screen staged
in its end state; spoken input is written in the order the app reads it.

## The plan

`narrationPlan(spec, timing, {format, name, labels})` in `plan.dart`:
everything the engine draws and the studio shows, from one function, on the
video's clock. `timing` may be null (the estimate). Example (the Say it test
run): [`narration-plan.example.json`](narration-plan.example.json).

| Key | |
| --- | --- |
| `reel`, `format` | its name (when given) and frame |
| `length` | seconds, end card included |
| `intro` | seconds before the voice starts (the `open`) |
| `pointer` | `finger`, `cursor` or `hand` |
| `timing` | `{source, audio, matched, total, stale}` |
| `lines` | `{i, s, e, show: {s, e}, screen, say, text, hold, chapter, reveal, words: [{w, s, e, anchor}], anchors: [{label, s, e}]}` |
| `scenes` | `{i, s, e, screen, label, via?, beat?}`: a run on one screen |
| `actions` | `{t, kind, line, anchor, …}` and by kind (below); `n` when its word has several of its kind, its place in the list |
| `looks` | `{s, e, look, part, borrow?, beat?}`: a band per run of lines in one look with the same borrows, from its first line's `show.s`; `part` is `Intro`, `Hook`, `Steps`, `Payoff`, `End card` |
| `captions` | `{s, e, text}` |
| `speech` | `{s, e}`: someone speaking (gaps under 0.6 s merged), for ducking |
| `sfx` | `{t, sound, beat?}`: `tap`, `whoosh`, `pop`, `chime` |
| `chapters` | `{t, n, name}` |
| `end` | `{s, card, morph, cta?: {text, url?, at, press}}` |
| `beats` | when synced: `{snap, within, bpm, confidence, barConfidence, beatsPerBar, offset, endOnBeat, moved, notes}` |

| Action kind | Adds |
| --- | --- |
| `tap` | `box` or `part`, `press` |
| `type` | `text`, `into`, `words: [{w, t}]` (each typed word appears 0.04 s before it is said) |
| `focus` | `box` or `part`, `style`, `e` (when it lets go) |
| `lift` | `box` or `part`, `e` |
| `camera`, `lens`, `move` | what it changes as written (a number or a list), `for`, `back` (worked out), `ease`, `stay`, `e` (when it starts back); a `move` its `box` or `part` |
| `go` | `screen`, `via` (when not the push), `implicit` (a line's own screen), `beat` (`{was, n, bar}` when snapped) |
| `scroll` | `to` |
| `count` | `e`, `box` or `part`, `from`, `to`, `prefix`, `suffix`, `decimals`, `group`, `point`, and `bg`, `color`, `hold` when given |
| `pill` | `e`, `text`, `at` or `part`, `tick`, `glow`, `place`, `hold` |
| `tip` | `e`, `text`, `at` or `part`, `place`, `hold`, `implicit` (the look added it) |
| `orbit` | `e`, `items: [{text, icon}]`, `lines`, `around`, `hold` |
| `hero` | `scene`, `box`, `behind`, `e`, `frames`, `fps` |
| `hear` | `text`, `cue`, `words` (`{w, t}`: each written word and when the app hears it) |
| `clip` | `flow` or `file`, `fit`, `from`, `to`, `speed`, `e`, `hold`, `frames`, `fps`, `note` |
| `diagram` | `e`, `form`, `labels`, its pieces (`{kind, screen, part, every, text, label, amount}`), `hold`; collapse `from`, `to`, `merge`; flow `nodes` (each with `t`), `direction`; total `rows` (each with `t`), `count: {s, e}`, `to`; compare `before`, `after`, `style`, `swap` |

Also public in `package:blaq_reel/narration.dart`: `usableTiming`,
`introLength`, `typedWords`, `wrapRows`, `captionCues`, `voiceScript`,
`ttsText`, `revealOf`, `viaOf`, `ctaOf`, the diagram model (`DiagramForm`,
`DiagramItem`, `DiagramSpec`, `diagramPlan`), and the timing constants
(`actionLead` 0.08, `goAfterTap` 0.34, `pushLength` 0.42, `focusHold` 0.7,
`liftHold` 1.0, `liftLand` 0.5, `focusLand` 0.45, `motionFor` 1.0, `speechGap` 0.6, `endCardMin` 3.2, `endCardAfter` 3.0,
`lineLead` 0.3, `lineLinger` 0.25, `typedLead` 0.04, `countMin` 0.8,
`pillHold` 0.6, `tipLead` 0.45, `tipHold` 0.5, `heroLength` 4,
`morphLength` 0.7, `endMorphLength` 0.75, `endMorphCard` 0.33, `ctaRise`
2.0, `ctaPress` 3.1, `endCardCta` 4.4, `orbitHold` 0.8, and for diagrams
`diagramHold` 0.6, `diagramLeave` 0.4, `collapseMerge` 1.5,
`collapseMergeLength` 1, `totalStagger` 0.22, `totalCount` 0.9,
`compareAfter` 1).

## Files on disk

```
app_reels/specs/<reel>.json            the spec
app_reels/specs/<reel>.<lang>.json     a translation, laid over it
app_reels/hero/<name>.json             a hero scene
app_reels/clips/<name>.yaml            a device clip's Maestro flow
app_reels/voice/<reel>/
  take.wav            the voice, holds included: mono, 16-bit PCM
  timing.json         every word's time
  lines/<hash>.wav    one voiced line, trimmed (shared by a reel's languages and hooks)
  lines/<hash>.json   what it is, and for ElevenLabs its word times
  voice-script.txt    for a person or a voice model (from `script`)
  tts.txt             one block for a voice tool (from `script`)
app_reels/voice/<reel>.fr/, <reel>.hook2/   a language's or a hook's take and timing
app_reels/out/
  <reel>[-<format>][-4k][.<lang>].mp4  the finals, with .srt, .vtt, .chapters.txt, .jpg beside
  <reel>[-<format>]-loop[.<lang>].webp|gif|mp4   loops
  stills/, looks/, studio/, last.log
  beats/<file>.beats.json              a track's beats
  hero/<name>/<format>/frame-0001.png  a hero clip's frames, and <name>-<format>.mp4
  clips/<name>/clip.mp4, frames-<key>/, clip.json   a device clip
~/.blaqreel/kokoro/, models/, bin/     the free local tools (`voice setup`)
```

The voice folder can be deleted at any time; it is made again. `clean`
keeps a final's captions, chapters, poster and loops with it and removes
them with it.

## The studio's endpoints

`dart run blaq_reel studio` opens on the editor (`/`, also `/editor`;
`?reel=<name>` opens that reel): the React app built into
`blaq_reel/lib/editor/` (its files at `/assets/`), or with `--old-editor`
or no build the hand-written page, which is always at `/old` (`/old?fixture=1`
opens the example plan with no app). Beside the studio's
`/api/spec`, `/api/still`, `/api/final`, `/api/catalogue` and the rest:

| Endpoint | |
| --- | --- |
| `GET /api/n/plan?reel=&format=` | the plan, on `timing.json` when it still fits, else the estimate with `timing.stale`; adds `studio: {reel, format, voiceAt, take, preview, cues, unknownLooks}` (`cues`: the host's cue names for `hear`, or null when `host.dart` cannot tell) |
| `GET /api/n/looks` | `{default, looks, slots, parts, moves}` |
| `POST /api/n/script {reel}` | writes the voice script and TTS text |
| `POST /api/n/voice {reel, line?, provider?, voice?, speed?}`, `POST /api/n/align {reel, audio?}` | jobs: voice the reel or a line; time a recording |
| `POST /api/n/draft {reel, brief, arc?, seconds?, pace?, tone?, format?, revise?, hooks?}` | a job: draft the script with Claude Code |
| `POST /api/n/check {reel, seconds?, pace?}` | the saved spec checked against the drafter's rules ([Drafting and checking](#drafting-and-checking)) |
| `POST /api/n/translate {reel, to, force}`, `GET /api/n/variants?reel=` | a job: translate; the reel's languages and hooks |
| `GET /api/n/job?id=` | `{id, kind, reel, state: queued\|running\|done\|failed, log, result?, error?}` |
| `GET /api/n/audio?reel=`, `GET /api/n/peaks?reel=&n=480` | the take; its waveform |
| `GET /api/n/beats?reel=` | the music's beats, or why not |
| `GET /api/n/preview?reel=&format=`, `POST /api/n/preview {reel, format}` | the preview video's state; render it |
| `POST /api/n/frame {reel, format, t, scale}` | the real frame at `t` (seconds in the video), drawn by the renderer at `scale` of the format's size (0.5 by default) into `out/studio/frames/`; `{ok, url, marks}`, `marks` where the intro's logo and words (`open.logo`, `open.lines`), the end card's logo, line and address (`end.logo`, `end.line`, `end.url`) and the spoken line (`words`) were drawn: `[{id, rect: [left, top, width, height]}]` in fractions of the frame. Asks that arrive while one waits replace it: the older answers `{ok: false, superseded: true}` |
| `POST /api/n/lookframe {reel, format, t, look}` | the real frame at `t` with the reel wearing `look` alone (`specWearing`), small, into `out/studio/looks/`; `{ok, look, t, url}`: the look picker's comparison |
| `POST /api/n/range {reel, format, from, to, label}` | that stretch of the video rendered on its own, half size and silent, into `out/studio/ranges/`; `{ok, url, from, to, seconds}` |
| `GET /api/n/outputs?reel=` | the finals and what sits beside them |
| `GET /api/hero?format=`, `POST /api/hero/render`, `GET /api/clips`, `POST /api/clips/record` | hero clips and device clips |
| `GET /api/brand` | reel.yaml's `ink`, `accent`, `paper` and `fonts`, with `palette` (the roles on each side in each mood, and the `source` tokens) and `grounds` (the named palettes the ground editor offers: Match, Lifted, Deep, Deep lifted, Bold), from the kit's theme when the catalogue has written `out/studio/catalogue/palette.json`, else from reel.yaml |

Errors are JSON, `{ok: false, error}`: 400 not narrated, 404 no such reel
or take, 409 a draft or translation already running, 422 a request that
does not read. Voicing and aligning jobs queue and run one at a time.
