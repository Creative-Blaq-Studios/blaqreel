# Fragment: the studio's editor

For the integration step: what changed in `blaq_reel studio`, to merge into
`README.md` (The studio), `reference.md` (The command line, the studio's
endpoints), `SKILL.md` (working on a narrated reel with a person) and the
changelog.

## What it is

`dart run blaq_reel studio` now opens on the **editor** for narrated reels
(specs with `lines`). The script is the timeline: everything the editor
shows comes from the narration plan (`GET /api/n/plan`), and every change
is saved to the spec (`PUT /api/spec`), after which the plan is read again.

- **Left: a rail and a library.** Screens (the catalogue, with *Add from the
  app* to stage more with Claude Code), Script (every line; click to edit),
  Looks (the 24 looks as moving previews; choosing one sets the look of the
  selected band or line), Motion (actions to add on a word; camera habits
  and transitions to borrow), Text styles (how words arrive, borrowed from a
  look), Voices (Kokoro, ElevenLabs, a recording, and Apple voices labelled
  *drafts only*), Audio (music and sound), Media (what is over the reel), AI
  (write the intro, find a screen, read the app, with the Claude Code panel).
- **Middle: the preview**, in 16:9, 9:16, 1:1 or 4:5, with a safe zone and
  sound. *Sketch* draws the reel live in the page from the plan (screens,
  the karaoke line, taps, typing, focus, lift, the camera, the end card).
  *Render* plays the rendered preview video in step with the timeline. When
  the spec, the timing or the take changed since that video, it is marked
  **stale** and offers **Render preview**; while watching the render, each
  save renders it again (the eye button on the timeline turns this off).
- **Right: the inspector** for what is selected. Nothing selected: the reel
  (arc, timing, voice, pace, speed, tone, the take and voicing it, the voice
  script, the look, a look per format, format, sound). A line: its words
  with `[anchors]`, the actions on each anchor, its screen, pause, chapter
  and look, and *Re-voice this line*. An action: its kind, its anchor word,
  where it lands (a point or a box in fractions of the screen, or a part from
  the catalogue; with Sketch on, press on the phone to place it or drag to
  draw the box), what it types, the next screen, the scroll. A scene: its
  screen, its lines, and the camera and transition borrowed for the reel;
  the end card: its line, logo, address and look. A look band: what sets it
  and the moves borrowed from other looks. Music and effects.
- **Foot: the timeline**, tracks Look, Scenes, Voice (one clip per line, with
  the take's waveform), Words, Actions (diamonds), Music (the duck drawn
  from the plan's `speech`) and Effects, chapters on the ruler, the playhead
  in BlaqReel orange. Zoom, scrub on the ruler, click to select, right-click
  for a menu, dim or lock a track.
- **Top: the reel menu** (narrated reels, a new one, the others in the
  classic studio), what the studio is doing, the Claude Code panel, a link
  to the classic studio, and **Render**: formats, Quick or Full 1080p (4K
  waits for 4K renders), progress, and the files made (MP4s with their
  `.srt` and `.vtt`), each to view, open or reveal.

Until `narrationPlan` exists, the plan endpoint answers 501 and the editor
draws a **rough timeline** from the script's estimated times (lines and
scenes; no actions, looks or effects), saying so.

## Routes

| Path | |
| --- | --- |
| `/` (also `/editor`) | the editor; `?reel=<name>` opens that reel |
| `/?fixture=1` | the editor on the contract's example plan and spec with placeholder screens, no app needed (`&t=<seconds>`, `&sel=<type>:<i>`) |
| `/classic` | the Library and builder, exactly as before |

## Keys

| Key | |
| --- | --- |
| Space | play, pause |
| ← / → | a frame back, forward |
| ⇧← / ⇧→ | a second back, forward |
| `[` / `]` | previous, next scene |
| S | render a full-size still at the playhead |
| C | copy the playhead's time |
| R | render the preview |
| L | loop the scene |
| ⌫ | delete the selected action or line |
| ⌘Z | undo |
| Esc | clear the selection, close a menu or dialog |

## Endpoints (`/api/n/*`)

Beside the studio's existing `/api/spec`, `/api/still`, `/api/final`,
`/api/catalogue`, `/api/ai*`, `/api/inventory*` and the rest. Errors are
JSON: `{ok: false, error}` (400 not narrated, 404 no such reel or take, 422
a name or spec that does not read, 501 not built yet with
`unimplemented: true`).

| Endpoint | |
| --- | --- |
| `GET /api/n/plan?reel=&format=` | the plan from `narrationPlan`, on `timing.json` when it still fits the script, else the estimate (`timing: read`: the reading pace) with `timing.stale: true`. Adds `studio: {reel, format, voiceAt, take: {exists, url, source, length, stale}, preview}`; `voiceAt` is where the take starts on the video's clock. 501 carries `timing` and `studio` for a rough timeline |
| `POST /api/n/script {reel}` | writes `voice-script.txt` and `tts.txt` (and an estimated `timing.json` only when there is none) under `app_reels/voice/<reel>/`; answers `{script, tts, files}` |
| `POST /api/n/voice {reel, line?, provider?, voice?, speed?}` | starts a job that voices the reel or one line (`voiceReel`); answers `{id, state}` |
| `POST /api/n/align {reel, audio?}` | starts a job that times a recording (`alignReel`) |
| `GET /api/n/job?id=` | `{id, kind, reel, line?, state: queued\|running\|done\|failed, log, result?, error?}`; voicing and aligning run one at a time |
| `GET /api/n/audio?reel=` | the take (`timing.json`'s audio, else `take.wav`), with range requests |
| `GET /api/n/peaks?reel=&n=480` | `{length, sampleRate, peaks}`: the loudest sample in each of `n` stretches, 0 to 1, read from the WAV in Dart (PCM 16, 24 or 32 bits, 32-bit float) |
| `GET /api/n/preview?reel=&format=` | the preview video's state: `{exists, url, rendered, changed, stale, rendering, version}` |
| `POST /api/n/preview {reel, format}` | renders the preview on the render worker (as the reel being worked on); answers its URL and state; `/api/state`'s `version` moves when it is done |
| `GET /api/n/outputs?reel=` | the reel's `.mp4`, `.srt` and `.vtt` files in `app_reels/out/` |

## How edits map onto the spec

The editor writes only keys the contract defines. Scene camera and
transition, and text styles, are reel-wide: they set `borrow.camera`,
`borrow.transition`, `borrow.reveal` and `borrow.type` to a look's id.
Looks: a band's look is `look`, a line's `look` or `end.look`; a look per
format is `formats.<format>.look`. Editing a line's words drops the actions
of anchors that are gone (⌘Z brings them back).
