# Core: narrated reels (for the integration step)

What users can now do, to merge into `reference.md`, `README.md`,
`SKILL.md` and the changelog.

## Narrated specs build and render

A spec with `lines` is narrated: `ReelSpec.build` hands it to
`NarratedReel`, so `dart run blaq_reel render <reel>` and stills work on it
as on any spec. Its times come from `app_reels/voice/<reel>/timing.json`
(relative to the app's folder). When that file is missing, or no longer
fits the script (the words changed), the reel is paced by the estimate at
`voice.pace` (or for reading when `timing` is `read`), and the take is left
out until it is voiced again.

Keys it reads: `lines` (`screen`, `say`, `do`, `hold`, `chapter`, `look`),
`timing`, `voice.pace`, `look` (default `clean`), `ground`, `music`,
`sound`, `media`, `hand`, `fps`, `motionBlur`, `open`, `end`, `end.look`.
`format` is the render's, as today. `length` and `pace` are not used: the
voice sets the length. `borrow` and `formats` wait for looks (wave 4).

## What each action does on screen

Every action fires 0.08 s before its anchor's first word.

| Action | Target | On screen |
| --- | --- | --- |
| `tap` | part, or `[x, y]` in fractions of the screen; `"press": true` makes it real | an ink fingertip arrives, presses, ripples |
| `type` | `"text"`; or `{"text", "into": box}` | the words drawn into the box over the screen as they are said, in quotes, behind a caret until the last; a word not said as typed (`R760` for "seven hundred and sixty rand") appears between its neighbours |
| `type` | `{"text", "into": part}`, or text alone | typed into the real field (the part, or the screen's first) key by key, through its formatters, over the time the anchor is said |
| `focus` | part or `[l, t, w, h]` | the camera closes in ×1.55 on it, pulling it toward the middle; the rest of the screen dims, the part ringed; held until the next focus in the line, the line's end + 0.7 s, or the next screen |
| `lift` | part, or a box (a cut of the screen) | it rises toward the camera with its shadow while the screen dims; the camera closes in ×1.28; held until the line's end + 1 s or the next screen |
| `go` | screen id, or `end` | the next screen pushes in over 0.42 s inside the same phone (0.34 s after a tap on the same anchor); `end` fades the end card in |
| `scroll` | offset, or `{"to"}` | the screen's first list scrolls there over 0.8 s |

A line whose `screen` differs from the one showing, with no `go` bringing
it, cuts to it as the line starts. With `end` set and no `go: "end"`, the
end card follows the voice for 3 s.

## Layout by format

- **wide** (16:9): the phone right of centre; the spoken line large on the
  left, each word lighting as it is said, short anchors (up to four words)
  marked in the brand accent as they are said; a step label above it
  (`STEP 01  SAY IT`) from the line's chapter.
- **vertical** (9:16): the phone above, the line on a plate at the foot of
  the safe area, the step label at the top. Zooms are damped to 0.45 of
  the way.
- **square**: as wide, the phone smaller (zooms damped to 0.6).
- **portrait** (4:5): as vertical (zooms damped to 0.6).

A line comes on 0.3 s before its first word and stays until the next
line's turn, but never leaves before its own last word has lit.

## Sound and captions

- The take (`timing.json`'s `audio`) plays as one voice-over line from the
  voice's start (after any intro).
- Music ducks under exactly the plan's `speech` stretches.
- Cues: `tap` on taps, `whoosh` on screen changes, `chime` as the end card
  comes. `"sound": "effects"` drops the music, `"silent"` everything.
- `Reel.captions` are the plan's captions: at most two rows of 42
  characters, breaking at full stops.

## The look

Until looks arrive, every narrated reel uses one default look close to
Clean Studio: a pale paper ground from the brand with soft fields of the
accent and a lilac, ink type, the phone in an ink body with a soft shadow,
anchors and the step label in the accent. A spec's `ground` replaces the
ground (a dark one turns the type light).

## The intro and the end card

`open` plays before the voice exactly as in Glass Layers (logo, lines),
handing over by a zoom; the voice starts when it ends. The end card is the
spec's `end` drawn as Glass Layers draws it (logo, line, address, the
reel's screens fanned behind), at least 3.2 s so its line and address
arrive.

## The plan (`narrationPlan`)

`narrationPlan(spec, timing, {format, name, labels})` in
`package:blaq_reel/narration.dart` (no Flutter). `timing` may be null (the
estimate). Keys as in `docs/narration.md`, plus:

- `intro`: seconds before the voice starts (the `open`); every time in the
  plan is on the video's clock, so it includes this.
- each line's `show`, `{s, e}`: when its words are on screen.
- `e` on `focus` and `lift` actions: when they let go.
- `words`, `[{w, t}]`, on `type` actions: when each typed word appears
  (0.04 s before it is said).
- `"implicit": true` on a `go` a line's `screen` caused.
- `labels` names scenes from the kit (`{"say": "Say it"}`); `reel` is
  written when `name` is given.

Also public: `usableTiming`, `introLength`, `typedWords`, `wrapRows`,
`captionCues`, and the timing constants (`actionLead`, `goAfterTap`,
`pushLength`, `focusHold`, `liftHold`, `speechGap`, `endCardMin`,
`endCardAfter`, `lineLead`, `lineLinger`, `typedLead`).

## The voice script and TTS text

- `voiceScript(script, estimate, title:)`: a header (pace, length, word
  count, tone), then each line numbered with its target window, length and
  screen, wrapped at 58 characters, anchors of up to three words in
  CAPITALS, an `on "anchor" → actions` row and `pause N s` for holds.
- `ttsText(script, provider:, tags:)`: one line per row; for `elevenlabs`
  each hold becomes `<break time="0.3s" />`, or with `tags` `[short pause]`
  (`[long pause]` from a second); other providers get plain lines.

## Engine additions (Dart API)

- `NarratedReel` (builds the reel; `plan(name)` returns its plan),
  `NarratedLook` (`NarratedLook.clean`), `loadTiming(reel, {path})`,
  `timingPath(reel)`.
- `Tap.onScreen(Offset spot, …)`: a tap on a place in fractions of the
  screen; `Tap.ink`: an ink fingertip for light screens.
- `Lift.box(Rect)`: lifts a cut of the screen (fractions).
- `Spotlight`: on `Layer.screen(spotlights:)`; the camera closes in on a
  part or box with the rest dimmed.
- `TypeBox`: on `Layer.screen(boxes:)`; words drawn into a box as said.
- `Layer.screen(slide:)`: moves the app inside its device (a push).
- `Device.shadow` / `Device.unshadowed`: a framed device without its own
  shadow.
- `Reveal.spoken` with `Words.times` and `Words.unspoken`: a line shown
  faint, each word lighting at its time; `Words.markerBox`: the marker as
  a badge behind the accented part.
