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
| `look` | a look id | the reel's look (see Looks) |
| `borrow` | `{camera, reveal, type, transition}` look ids | one move taken from another look |
| `formats` | `{"vertical": {"look": "wall"}}` | a look per format |
| `format`, `music`, `sound`, `ground`, `media`, `hand`, `fps`, `motionBlur` | as today | |
| `open` | as today | an intro before the voice; the voice starts after it |
| `end` | as today, plus `look` | the end card; a `go: "end"` action brings it in |

### A line

| Key | | |
| --- | --- | --- |
| `screen` | kit id | the screen the line starts on |
| `say` | text | what is said; `[brackets]` mark anchors |
| `do` | `{anchor label: {action: target}}` | what each anchor does |
| `hold` | seconds | silence after the line |
| `chapter` | text | a chapter starts here: a step label, a YouTube chapter |
| `look` | look id | the look changes from this line (mix and match) |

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

## Moves (reveals, morphs, CTA, orbits)

What the spec can add beyond the actions above. Details and timings:
[`fragments/moves-b.md`](fragments/moves-b.md).

| Key | Where | Values | |
| --- | --- | --- | --- |
| `reveal` | spec, or a line | `spoken` (default), `type`, `mask`, `swap` | how the spoken line's words arrive as they are said; a line's wins over the spec's |
| `via` | a `go`: `{"screen", "via"}`, or beside `go` | `push` (default), `morph` | `morph`: the phone floods with the accent, shrinks through a rounded square into a circle and opens out as the next screen (0.7 s) |
| `end.morph` | `end` | `true` | the phone folds into the logo's box and flies to the end card's logo, which crossfades in from under it (0.75 s); the card starts 0.33 s later |
| `end.cta` | `end` | text, or `{"text", "url"}` | a button under the card's line that rises in (card 2.0 s) and is pressed (3.1 s, a `tap` cue); `url` replaces the card's address, drawn once under it |
| `orbit` | an action | `{"items": [text or {"text", "icon"}], "lines": true\|"solid"\|false, "around": "phone"\|part\|[x, y], "hold"}` | chips come out of the hub one by one, orbit it, joined by flowing lines, and fold back at the line's end + 0.8 s |

The plan adds: `reveal` on each line; `via` on a morph's `go` and on the
scene it brings; on an `orbit` action its `items`, `lines`, `around` and
`e`; and `end`: `{s, card, morph, cta?: {text, url?, at, press}}`. Sounds:
a morph's `go` whooshes; an end card by morph whooshes as it folds and
chimes as it lands; a CTA's press taps.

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
| `looks` | `{s, e, look, part}`: bands, from `look`, line `look`s and `end.look` |
| `captions` | `{s, e, text}`: at most two rows of 42 characters, breaking at full stops |
| `speech` | `{s, e}`: when someone is speaking (word gaps under 0.6 s merged), for ducking |
| `sfx` | `{t, sound}`: `tap` on taps, `whoosh` on screen changes, `chime` on the end card |
| `chapters` | `{t, n, name}` |

## The engine

`lib/src/narration/narrated.dart` builds a `Reel` from a narrated spec: the
plan, the kit and the look. `ReelSpec.build` sends specs with `lines` there.

- **Scenes** are the plan's scenes: the kit's screen on a device, changing by
  a push (0.42 s) on `go`.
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
- The look decides colours, type and camera (wave 4). Until then every
  narrated reel uses one default look, close to Clean Studio.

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

## Looks (wave 4)

Ids: `glass`, `kinetic`, `glow`, `story`, `clean`, `steps`, `type`, `bleed`,
`saas`, `violet`, `blocks`, `wall`, `spot`, `tilt`, `pills`, `macro`,
`words`, `shapes`, `neon`, `data`, `tunnel`, `drawn`, `orbit`, `hero`. A look
sets the ground, the type, how the words arrive, the camera's habits and the
transitions. Mixing: `look` for the reel, a line's `look` from that line on,
`end.look`, `formats.<f>.look`, and `borrow` for one move.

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
