# Narration: the contract

How BlaqReel makes narrated walkthroughs, tutorials, explainers and feature
drops: **the script is the timeline.** Each line names its screen; words in
`[brackets]` are anchors, and actions (a tap, typing, a focus, a lift, the
next screen) fire on them. Whatever audio arrives — a free local voice, a
voice model, a recording — BlaqReel finds when each word is spoken and moves
every anchor onto its word. With no voice, the same script paces itself for
reading.

This file is the agreement every part of the build works to. Change it
first, then the code.

## Principles

1. **One core, no Flutter.** `lib/src/narration/` (`model.dart`, `plan.dart`,
   `outputs.dart`) is pure Dart, exported by `package:blaq_reel/narration.dart`.
   The command line (which must not import Flutter), the engine and the
   studio all use it, so a moment means the same thing everywhere.
2. **Times are seconds on the video's clock**, as doubles, in JSON and in the
   core. The engine converts to `Duration` at its edge.
3. **The command line makes files; the engine reads them.** Synthesis,
   listening and alignment happen in `dart run blaq_reel …`; the engine,
   inside `flutter test`, only reads `timing.json` and the take.
4. **Old reels keep working.** A spec without `lines` builds exactly as
   before.

## The narrated spec

A spec is narrated when it has `lines`. Full example:
[`narration-spec.example.json`](narration-spec.example.json).

| Key | Values | |
| --- | --- | --- |
| `lines` | list of lines (below) | makes the spec narrated |
| `arc` | `walkthrough`, `tutorial`, `explainer`, `feature`, `launch` | structure hints for the AI and the studio; layout defaults |
| `timing` | `voice` (default), `audio`, `read`, `music` | where the times come from |
| `voice` | `{provider, voice, speed, pace, tone, audio, gain}` | `provider`: `kokoro` (default), `elevenlabs`, `say` (drafts only), `file`; `pace` words a minute (150); `audio` a recording for `timing: audio` |
| `look` | a look id | the reel's look (`clean` when none); see Looks and mixing |
| `borrow` | `{slot: look id}` | one slot taken from another look: `camera`, `reveal`, `transition`, `focus`, `hand`, `captions`, `ground`, `type`, `device` |
| `formats` | `{"vertical": {"look": "story", "borrow": {…}}}` | a look (and borrows) per format |
| `chapters` | `{"<chapter or part>": {"look", "borrow"}}` | a look per chapter: by its name, or by `intro`, `hook`, `steps`, `payoff`, `end` |
| `format`, `music`, `sound`, `ground`, `media`, `hand`, `fps`, `motionBlur` | as today | |
| `open` | as today | an intro before the voice; the voice starts after it |
| `end` | as today, plus `look` and `borrow` | the end card, drawn by its look's card; a `go: "end"` action brings it in |

### A line

| Key | | |
| --- | --- | --- |
| `screen` | kit id | the screen the line starts on |
| `say` | text | what is said; `[brackets]` mark anchors |
| `do` | `{anchor label: {action: target}}` | what each anchor does |
| `hold` | seconds | silence after the line |
| `chapter` | text | a chapter starts here: a step label, a YouTube chapter |
| `look` | look id | the look changes from this line until another line sets one or the next chapter starts |
| `borrow` | `{slot: look id}` | slots borrowed from this line, held the same way; `{}` clears the line borrows carried |

### Actions (`do`)

Targets name parts the way the rest of a spec does (`{"type", "text", "nth"}`),
or, where there is nothing to name, a place in **fractions of the screen**:
a point `[x, y]`, a box `[left, top, width, height]`.

| Action | Target | What happens |
| --- | --- | --- |
| `tap` | part or `[x, y]`; `"press": true` makes it real | fingertip arrives, presses at the anchor, ripples |
| `type` | `"text"`, or `{"text", "into": part or box}` | into a real field (part) key by key, or drawn into a box over the screen, word by word with the voice |
| `focus` | part or box | camera closes in, spotlight on the part, held until the next focus in the line, the line's end + 0.7 s, or the next screen |
| `lift` | part or box | the part lifts toward the camera (a box lifts a cut of the screen) |
| `go` | screen id, or `end` | the next screen arrives (0.34 s after a tap on the same anchor, else on the anchor) |
| `scroll` | offset, or `{"to"}` | the screen's list scrolls |

Every action fires **`actionLead` (0.08 s) before** its anchor's first word.

## Moves (cursor, brackets, counters, pills)

Reel-wide: `"hand": "cursor"` (a desktop pointer clicks and types instead
of the fingertip) and `"focusStyle": "ring" | "brackets" | "spot"`. Without
them, each comes from the look in force (its `hand` and `focus` moves).

| Action | Target | What happens |
| --- | --- | --- |
| `focus` + `style` | `{"type", "style"}`, `{"box", "style"}`, or `"style"` beside `"focus"` | `brackets`: four corner brackets close in on the part, with the zoom and dim as before |
| `count` | `{"to", "from", "box" or "part", "prefix", "suffix", "decimals", "group", "point", "bg", "color", "hold"}` | a patch in the colour behind the figure covers it, and the number counts up over the anchor (at least 0.8 s), easing out, in the figure's own type |
| `pill` | `"text"`, or `{"text", "at": part, [x, y] or box, "tick", "glow", "place", "hold"}` | a pill pops beside the target with a glow, a tick drawing itself if asked; holds to the line's end + 0.6 s |

In the plan: every `focus` has `style` (the action's, else `focusStyle`,
else the look's); `count` has `e` and its settings;
`pill` has `e` and its settings, and a `pop` in `sfx`; the plan has
`pointer` (`finger`, `cursor`, `hand`; else the reel look's hand). Details:
[`fragments/moves-a.md`](fragments/moves-a.md).

## Moves (reveals, morphs, CTA, orbits)

What the spec can add beyond the actions above. Details and timings:
[`fragments/moves-b.md`](fragments/moves-b.md).

| Key | Where | Values | |
| --- | --- | --- | --- |
| `reveal` | spec, or a line | `spoken`, `type`, `mask`, `swap` | how the spoken line's words arrive as they are said; a line's wins over the spec's, which wins over the look's (default `spoken`) |
| `via` | a `go`: `{"screen", "via"}`, or beside `go` | `push`, `morph`, `zoomThrough`, `cut` | how the next screen arrives, over the look's transition (default `push`); `morph`: the phone floods with the accent, shrinks through a rounded square into a circle (or the look's star) and opens out as the next screen (0.7 s) |
| `end.morph` | `end` | `true`, `false` | the phone folds into the logo's box and flies to the end card's logo, which crossfades in from under it (0.75 s); the card starts 0.33 s later. Unset, a reel whose last line's look morphs between screens folds |
| `end.cta` | `end` | text, or `{"text", "url"}` | a button under the card's line that rises in (card 2.0 s) and is pressed (3.1 s, a `tap` cue); `url` replaces the card's address, drawn once under it |
| `orbit` | an action | `{"items": [text or {"text", "icon"}], "lines": true\|"solid"\|false, "around": "phone"\|part\|[x, y], "hold"}` | chips come out of the hub one by one, orbit it, joined by flowing lines, and fold back at the line's end + 0.8 s |

The plan adds: `reveal` on each line, resolved; `via` on a `go` and on the
scene it brings, resolved, when it is not the push; on an `orbit` action
its `items`, `lines`, `around` and `e`; and `end`: `{s, card, morph, cta?:
{text, url?, at, press}}`. Sounds:
a morph's `go` whooshes; an end card by morph whooshes as it folds and
chimes as it lands; a CTA's press taps.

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
| `collapse` | `from`, `to` (pieces, or a count of chips), `label`, `merge` (a word) | the rows lift out and fan beside the phone, a count on them; on `merge` they gather into one point and come apart as fewer, the count running down, `label` landing under them |
| `flow` | `nodes` (2 to 6 pieces; a list alone), `direction` (`auto`, `row`, `column`) | the path arrives faint; each node lights as its label is said, the arrow into it drawing itself first |
| `total` | `rows` (up to 8 pieces; a list alone), `label` (`Total`), `to`, and a count's `prefix`, `suffix`, `decimals`, `group`, `point` | the rows stack one by one, a rule draws under them, the total counts up to `to` (else what the rows show, added up) |
| `compare` | `before`, `after` (one piece each), `labels` (`Before`, `After`), `style` (`side`, `wipe`) | the before arrives under its label; as the second label is said, the after comes beside it with an arrow, or wipes across it |

A **piece** is `"screen/Type"` (every match on that kit screen, in order),
`{"part": "screen/Type", "nth": 2}` or `{"screen", "type", "text", "nth"}`
(one), `{"screen": "id"}` (the whole screen), or words or `{"text",
"amount"}` (a chip in the look's colours); any may add `"label"` and
`"amount"`. Every form takes `hold`; else it stays to its line's end + 0.6 s,
never shorter than its moves need, and leaves (0.4 s) before the next
diagram and the end card.

While one shows, the phone makes room (wide: smaller and to the left, the
diagram in the column on its right; 9:16: smaller under its top edge, the
diagram in the band under it), the camera does not close in, and the
diagram keeps clear of every spoken line and step label. Colours, type and
shadows are the look's; a look with props of its own, or a screen that fills
the frame, puts it on a frosted panel. In the plan: `form`, the pieces,
`e`, and `merge`, nodes' and rows' `t`, `count`, `swap`; a `pop` in `sfx`
(and a `whoosh` on a merge). Details:
[`fragments/diagrams.md`](fragments/diagrams.md).

## Timing: `app_reels/voice/<reel>/timing.json`

Written by the command line, read by the engine and the studio. Model:
`Timing` in `model.dart`.

```json
{ "version": 1, "source": "kokoro:af_heart", "audio": "app_reels/voice/say-it/take.wav",
  "length": 27.3, "matched": 61, "total": 67, "heard": "Paid for the groceries again…",
  "words": [ { "w": "Paid", "s": 0.0, "e": 0.21, "l": 0, "i": 0 } ] }
```

`source`: `estimate`, `read`, `kokoro:<voice>`, `elevenlabs:<voice>`,
`say:<voice>`, `file:<name>`. A timing that no longer `fits` the script (the
words changed) is stale: the engine falls back to `estimateTiming`, and the
studio marks the voice for re-voicing.

### Files

```
app_reels/voice/<reel>/
  take.wav            the voice, holds included
  timing.json         every word's time
  lines/<hash>.wav    cached lines (hash of text + provider + voice + speed)
  voice-script.txt    for a person or a voice model: target times, anchors in capitals, pauses
  tts.txt             one block to paste into a voice tool
app_reels/out/<reel>-<format>.mp4  +  .srt  +  .vtt
```

## The plan

`narrationPlan(spec, timing, format:)` in `plan.dart`: everything the engine
draws and the studio shows, from one function. Example (the Say it test run):
[`narration-plan.example.json`](narration-plan.example.json).

| Key | |
| --- | --- |
| `length` | seconds, end card included |
| `timing` | `{source, audio, matched, total, stale}` |
| `lines` | `{i, s, e, screen, say, text, hold, chapter, words: [{w, s, e, anchor}], anchors: [{label, s, e}]}` |
| `scenes` | `{i, s, e, screen, label}`: a run on one screen, split by `go` |
| `actions` | `{t, kind, line, anchor, box?, part?, text?, into?, screen?, to?, press?}` |
| `looks` | `{s, e, look, part, borrow?}`: a band per run of lines in one look with the same borrows, starting when its first line comes on screen (its `show.s`); the intro's and end card's apart. `part`: `Intro`, `Hook`, `Steps`, `Payoff`, `End card` |
| `captions` | `{s, e, text}`: at most two rows of 42 characters, breaking at full stops |
| `speech` | `{s, e}`: when someone is speaking (word gaps under 0.6 s merged), for ducking |
| `sfx` | `{t, sound}`: `tap` on taps, `whoosh` on screen changes, `chime` on the end card |
| `chapters` | `{t, n, name}` |

## The engine

`lib/src/narration/narrated.dart` builds a `Reel` from a narrated spec: the
plan, the kit and the look. `ReelSpec.build` sends specs with `lines` there.

- **Scenes** are the plan's scenes: the kit's screen on a device, changing on
  `go` by the scene's `via` (a push, 0.42 s, when it names none).
- **Wide** (16:9): the phone right of centre, the spoken line large on the
  left with its words lighting as they are said (anchor words marked in the
  accent), a step label above it from the line's chapter. **Vertical**
  (9:16): the phone above, the line on a plate below. **Square** and
  **portrait** in between.
- **Focus** zooms the camera onto the part (×1.55) and dims the rest;
  **lift** zooms less (×1.28). In 9:16 the zoom is damped (×0.45 of the way).
- **Typing into a box** draws the words over the screen as they are spoken,
  with a caret until the last.
- **The end card** is the spec's `end`, faded in on `go: "end"`.
- **Sound**: the take as one `VoiceLine`; `Soundtrack.speech` from the plan's
  `speech` (music ducks under exactly those); the plan's `sfx` as cues;
  `Reel.captions` from the plan's captions.
- The plan's `looks` bands decide colours, type, the phone, the camera,
  the moves and the end card (see Looks and mixing).

## The command line

| Command | |
| --- | --- |
| `dart run blaq_reel script <reel>` | writes `voice-script.txt`, `tts.txt` and an estimated `timing.json` (`--pace`) |
| `dart run blaq_reel voice <reel>` | voices the script and times it: `--provider kokoro\|elevenlabs\|say`, `--voice`, `--speed`, `--line N` (one line again). The old `--text`/`--script` placeholder use stays |
| `dart run blaq_reel voice setup` | the free local tools, once per machine (below) |
| `dart run blaq_reel align <reel> [--audio file]` | times a recording you bring |
| `dart run blaq_reel render <reel>` | as today; a narrated reel also writes `.srt` and `.vtt` beside each MP4; `--4k` renders 2160p |
| `dart run blaq_reel doctor` | also reports whisper.cpp, its model, the Kokoro environment, and whether `ELEVENLABS_API_KEY` is set (never its value) |

### The free local tools

- **Timing: whisper.cpp** (`brew install whisper-cpp`, MIT), model
  `ggml-base.en.bin` in `~/.blaqreel/models/`, run with word timestamps and
  JSON output. Prompt it with the reel's names only (app name, brands), never
  the whole script: given the script, it treats it as already said and skips
  ahead.
- **Voice: Kokoro** (Apache-2.0) in `~/.blaqreel/kokoro/`: a Python venv with
  `kokoro-onnx`, `soundfile` and **`phonemizer-fork`** (not `phonemizer`),
  and the model files `kokoro-v1.0.int8.onnx` and `voices-v1.0.bin` from the
  `thewh1teagle/kokoro-onnx` releases (`model-files-v1.0`). espeak-ng ignores a
  data path over 160 characters and silently uses its built-in one, so pass
  a short real directory (copy, not a symlink: phonemizer resolves links).
- **ElevenLabs**: `ELEVENLABS_API_KEY`; `/v1/text-to-speech/{voice}/with-timestamps`
  gives character times, grouped into words. Its free plan does not allow
  commercial use: say so.
- **Apple voices** (`say`): drafts only. The macOS licence limits system
  voices to personal, non-commercial use: label them so everywhere.

## The studio

The new editor replaces the builder as the studio's main page (`/`); the old
pages stay at `/classic` until the editor does everything they do. Its
shape is the prototype: a rail and library on the left (Screens, Script,
Looks, Motion, Text styles, Voices, Audio, Media, AI), the preview in the
middle (format switch, safe zone, transport), the inspector on the right,
the timeline across the foot with tracks Look, Scenes, Voice, Words,
Actions, Music, Effects. Dark rounded panels; BlaqReel orange for the
playhead and primary actions.

Endpoints it adds (beside today's `/api/spec`, `/api/still`, `/api/final`,
`/api/catalogue`, …):

| Endpoint | |
| --- | --- |
| `GET /api/n/plan?reel=&format=` | the plan (from `narrationPlan`, `timing.json` or the estimate) |
| `POST /api/n/script {reel}` | writes and returns the voice script and TTS text |
| `POST /api/n/voice {reel, line?, provider?, voice?, speed?}` | a job: voices the reel or one line |
| `POST /api/n/align {reel, audio?}` | a job: times a recording |
| `GET /api/n/job?id=` | `{state: queued\|running\|done\|failed, log: [...], result?}` |
| `GET /api/n/audio?reel=` | the take |
| `GET /api/n/peaks?reel=` | the take's waveform, 480 values 0–1 |
| `POST /api/n/preview {reel, format}` | renders the preview video for the editor (the render worker) |

The preview plays the rendered preview video in step with the timeline;
editing marks it stale and offers **Render preview** (and re-renders on save
while watching).

## Looks and mixing

A look decides everything about how a narrated reel looks: the ground and
its colours, the type, the phone (body, shadow, size, pose), the camera's
habits (drift, how far it closes in, depth blur), its moves (how taps are
shown, how a focus marks a part, how words arrive, how screens hand over,
where the spoken line sits) and the end card. Any look plays any arc.

Looks today: `clean` (Clean Studio, the default), `glass` (Glass Layers),
`kinetic` (Kinetic Launch), `glow` (Dark Glow), `story` (Story Ad), `bleed`
(Full-bleed UI), `saas` (SaaS Motion), `violet` (Violet Glow), `blocks`
(Colour Blocks), `wall` (Type Wall), `tilt` (Brand Tilt), `shapes` (Shape
System), `drawn` (Drawn World), `hero` (Hero 3D). `blaq_reel looks
--narrated` lists them (`--json` for the full entries); the studio reads
them from `GET /api/n/looks`. The other
planned ids are `steps`, `type`, `spot`, `pills`, `macro`, `words`, `neon`,
`data`, `tunnel`, `orbit`; until each is built, naming it fails. How to add
one: [`fragments/looks-arch.md`](fragments/looks-arch.md).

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
`end.look`, else `chapters.end.look`, else 4–5 (not the last line's).

**Borrow** replaces one slot of whichever look is in force with another
look's. Slot by slot, a line's `borrow` (held like its `look`) wins over the
chapter's (name over part), over the format's, over the reel's; the end card
adds `end.borrow`, the intro `chapters.intro.borrow`.

| Slot | Brings |
| --- | --- |
| `camera` | drift, zoom onto a focus and a lift, lift height, dim, depth blur |
| `ground` | the ground, the type's colours and plate, the props |
| `type` | faces, weight, case, tracking, sizes |
| `device` | the phone's body, shadow, size, pose and sway |
| `hand` | `finger` or `cursor` (a spec's `hand` still wins) |
| `focus` | `ring`, `brackets` or `spot` (`focusStyle` and an action's `style` still win) |
| `reveal` | `spoken`, `type`, `mask` or `swap` (a line's own `reveal`, then the spec's, still win) |
| `transition` | `push`, `morph`, `zoomThrough` or `cut` (a `go`'s own `via` still wins) |
| `captions` | `beside` (beside the phone, on a plate in tall frames), `plate`, `pill`, `cards` |

**Changing look.** The ground, the phone's body and the camera blend over
0.5 s centred on the band's start (when its first line comes on screen); the
type, the captions and the moves change with that line, never mid-word. A
light ground and a dark one (middles 3:1 apart) never crossfade, which
would pass through grey: the new ground wipes in from the phone in a
soft-edged circle over 0.64 s, and the props of the one look leave before
the other's come. A look may end on other colours (Violet Glow's white end
card), handed over the same way as the card comes. A screen arrives by the
transition of the look in force at its `go`'s line, unless the `go` names
its own `via`; a line's words arrive by its own `reveal`, else the spec's,
else the look's. See [`fragments/looks-g2.md`](fragments/looks-g2.md).

**Unknown ids fail**: the render refuses a spec naming a look that does not
exist, saying where and listing the looks there are; the studio's plan
lists them as `studio.unknownLooks`. An unknown slot fails the same way.

**The studio** lists the looks from `GET /api/n/looks` (`{default, looks:
[{id, name, about, suits, origin, preview, moves}], slots, parts, moves}`).
A scene's look, camera and transition are written on its lines (`look` and
`borrow` on the first, the line after keeping what it had); a line's text
style and type on that line; with nothing selected, borrows are the reel's.

**Comparing**: `blaq_reel looks <reel> --narrated` renders the reel in each
look (`BLAQ_REEL_LOOK`), every other choice of look left out.

## Who owns what (parallel build)

Each workstream edits only its own files; shared files are touched only as
listed. Documentation for a workstream goes in `docs/fragments/<workstream>.md`
(what changed for users, commands, keys); the integration step merges the
fragments into `reference.md`, `README.md`, `SKILL.md`, `INSTALL.md` and the
changelog.

| Workstream | Owns |
| --- | --- |
| core | `lib/src/narration/plan.dart`, `outputs.dart` (voice script, TTS text), `narrated.dart`; narrated routing in `spec.dart`; stage additions it needs (point taps, box typing, focus spotlight, karaoke line, step label) in `stage.dart`/`words.dart`/`layer.dart` |
| voice | `lib/cli/voice/*`; the `script`, `voice`, `align`, `voice setup` commands and doctor lines in `cli.dart` |
| audio | `audio.dart` (keyframed ducking from `speech`), `render.dart` (captions files, 4K, full-size previews), the catalogue and logo scales in `runner.dart`, `--4k` in `cli.dart`'s render command |
| studio | `lib/cli/editor_page.dart` (new), `studio.dart` (routes, `/api/n/*`), `studio_page.dart` only to link to `/classic` |

`model.dart` belongs to no one: change it only by agreement, and keep its
tests passing.
