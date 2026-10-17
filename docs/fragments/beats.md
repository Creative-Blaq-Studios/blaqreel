# Beats: sync a reel to its music (for the integration step)

What users can now do, to merge into `reference.md`, `README.md`,
`SKILL.md`, `narration.md` (the plan's new `beats` key and the `beat` field)
and the changelog.

BlaqReel listens to a music track once, finds its tempo, beats and bar
starts, and keeps them. A reel can then move its scene changes onto the
beats, and start its music so a bar lands where it matters. Nothing changes
for a reel that does not ask.

## Listen to a track: `dart run blaq_reel beats <track or reel>`

```
$ dart run blaq_reel beats app_reels/music/bed.mp3
Listening to bed.mp3…
bed.mp3  3:12
  tempo   120.0 BPM  (could also be 60.0)   confidence 0.92 (high)
  beats   0.32  0.82  1.32  1.82  2.32  2.82  3.32  3.82  … (384 in all)
  bars    4/4 · 0.32  2.32  4.32  6.32  8.32  10.32  12.32  14.32  … (96 in all)   confidence 0.71 (high)
  ✓ app_reels/out/beats/bed.mp3.beats.json
```

| Argument | |
| --- | --- |
| `<track>` | a file FFmpeg reads (MP3, WAV, M4A…) |
| `<reel>` | a spec in `app_reels/specs/`: the music it plays (its `music`, else reel.yaml's) is the track; the output also says what the reel asks of the beats |
| `--force` | listen again, whatever the cache says |
| `--json` | print the whole result as JSON |

- **Listening takes a second or two** (a 4-minute track: about 0.2 to 1.6 s,
  plus FFmpeg's decode) and happens once. The result is kept in
  `<out>/beats/<file>.beats.json` (`app_reels/out/beats/`; beside the track
  when run outside an app), keyed by a hash of the file's bytes: a changed
  track is heard again, an unchanged one never. `render`, stills and the
  studio read the same cache, and listen themselves when it is not there, so
  running the command first is a choice, not a step.
- **It says when it is unsure.** `confidence` (0 to 1) is how steady the
  pulse is and how well the beats sit on real hits: 0.5 and over is sure.
  `bars` has its own: bar starts are found by which beat of the bar carries
  the accent (the bass, the loudness, the change of harmony), and 0.35 and
  over is sure. Music with no steady accent (an even kick; a snare on two
  and four, where two beats are equally good answers) gets the beats but
  says "Bar starts are a guess". A track with no beat (a pad, speech, noise,
  silence, under 4 s) gets none, and says why.
- **Half and double.** The tempo is always between 70 and 180 BPM, chosen
  with a tilt toward 120. A slow track whose hats run in eighths can read
  as double (70 as 140), and a very fast one as half (200 as 100): the other
  reading is named in `alternatives` and in the output, "could also be".
- **Time signature:** 4/4, or 3/4 where the accents clearly say three.
  Anything else (6/8, 5/4) is read as 4/4 and the bars come out unsure.
- **The file** (`<file>.beats.json`): `version`, `file`, `hash`, `length`,
  `bpm`, `confidence`, `beatsPerBar`, `barConfidence`, `alternatives`,
  `notes`, `beats` and `downbeats` in seconds from the start of the file.

## In a spec

```json
{ "beats": true, "music": {"file": "app_reels/music/bed.mp3", "offset": "auto"} }
```

| Key | Where | Values | |
| --- | --- | --- | --- |
| `beats` | narrated reel | `true`, or `{"snap": "beat"` (default) `\| "bar", "within": 0.12, "at": "end"}` | screen changes, look changes and the end card move onto the nearest beat (or bar start) within `within` seconds |
| `beatSync` | any reel | as `beats` | the same switch for a pack, whose `beats` already lists its scenes; with `within` 0.15 s unless told. Where both are written, `beatSync` wins |
| `music` | reel | a path, `"none"`, or a map | the map takes the keys below; a map without `file` plays the app's music from reel.yaml |
| `music.file` | map | a path | the track, relative to the app |
| `music.offset` | map | seconds, or `"auto"` | seconds: how far into the file the reel starts (it was not a key before). `"auto"`: start the music so a bar of it begins on the reel's first scene change |
| `music.endOnBeat` | map | `true` | narrated reels: start the music so a bar of it begins as the end card arrives |
| `at` | in `beats` | `start`, `middle`, `end` (default) | packs: which moment of a transition lands on the beat |

`within` is held between 0.01 and 0.5 s. A bad value is an error that says what
is accepted. With no music, the placeholder pad (`music: pad`), a missing file
or no FFmpeg, the render goes on without syncing and says why in its log.

## What syncing does

### A music-led reel (the packs)

- A **scene change** is one moment of the transition into the next scene:
  where it ends by default (the new scene has landed; `at: "start"` is where
  the whoosh sounds, `"middle"` where one scene gives way to the other). It
  moves to the nearest beat (`snap: "bar"`: bar start) within `within`.
- The scene before it grows or shrinks and the scene after it takes the
  difference, so **the reel keeps its length and every change that did not
  move stays exactly where it was**. A move that would leave a scene less
  than half a second to itself (outside its two transitions) is not made.
- It works on the video's clock, so `length`, `pace` and the steady
  opening and end card are respected: the beats are where the music plays.
- `music.offset: "auto"` takes the first bar start at or after the first
  scene change and starts the music that far in (never negative: it trims
  the track's first moments, up to a bar, instead of delaying it). Snapping
  then uses the music as placed.
- `music.endOnBeat` is for narrated reels; a pack ignores it.

### A narrated reel (the plan)

Done inside `narrationPlan`, so the studio and the render agree. What moves:
screen changes (`go`, written or implied by a line's `screen`), look changes
(a line's `look`) and the end card (written `go: "end"`, or the one that
follows the voice). **Nothing else moves, no spoken word moves, and the
script's contract holds**:

- A tap, focus, lift, count, pill, type or scroll is never moved.
- A screen change with no tap stays **before the word** it is anchored to
  (at least 0.02 s), or before the line's first word when a line cuts to its
  screen; it may move earlier, within the tolerance.
- A screen change that follows a tap on the same anchor stays at least
  **0.25 s after the tap**, so the press is seen to land.
- Two screen changes keep their room: never closer than a push (0.42 s)
  unless they began closer.
- Where the nearest beat breaks one of these, the nearest beat that does
  not is used; where none does, the change stays.
- With `music.endOnBeat` the end card is **not** snapped: the music is
  placed so a bar of it begins as the card arrives (at the first bar start at
  or after it, so up to a bar of the track's start is trimmed), and the
  other changes snap to the music as placed. `endOnBeat` over `"offset":
  "auto"` when both are written. `"offset": "auto"` alone puts a bar on the
  reel's first screen change.

In the plan (`GET /api/n/plan`, `narrationPlan`):

- `beat`, on a moved `go`, scene, `sfx` entry (the whoosh or chime) or `looks`
  band: `{"was": 4.8, "n": 3, "bar": true}`: where it was, which beat of
  the music (counting from the reel's start) and whether it is a bar start.
- `beats`, on the plan: `{snap, within, bpm, confidence, barConfidence,
  beatsPerBar, offset, endOnBeat, moved, notes}`. `offset` is where in the
  file the music starts (the engine plays it from there), `moved` how many
  things snapped, `notes` anything to know (bar starts are a guess, the
  music has no bar after the end card…).
- The plan is pure, so it reads no files: whoever has the beats puts the
  grid in the spec under `beatGrid` (`withBeatGrid(spec, grid)`; the studio
  and the engine do). It is not a key to write by hand.

## The studio

- The **music track** of the timeline shows the beats as thin ticks and the
  bars as taller, brighter ones, on the video's clock (shifted by the music's
  offset), the tempo beside the name. When the beats are closer than 7 px
  only the bars show.
- The **music inspector** (click the track) has **Snap screen changes to the
  beat** (writes `beats`), **A bar lands on the end card** (writes
  `music.endOnBeat`), and says what was heard and how many things moved. The
  Track field and the Audio library keep working when `music` is a map.
- A screen change that snapped wears a ring on the **Actions** track, with
  "on the beat (was 4.80 s)" as its tooltip.
- `GET /api/n/beats?reel=` answers `{available: true, ...the file above,
  snap, within}` for the reel's music, or `{available: false, reason}` (no
  music, the pad, a missing file, no FFmpeg). It listens off the server's
  thread the first time.
- `GET /api/n/plan` carries `beats` and the `beat` fields when the spec
  asks.

## Dart API

- `package:blaq_reel/beats.dart` (no Flutter): `analyzeBeats(samples)`,
  `BeatGrid` (`beats`, `downbeats`, `nearestBeat`, `nearestBar`,
  `nearestWithin`, `barAtOrAfter`, `shifted`, `isConfident`, `barsTrusted`,
  JSON), `loadBeatsSync(track, {ffmpeg, cacheDir, force, decode})`,
  `decodeTrack`, `fileHash`, `beatsCachePath`, `BeatsException`,
  `BeatSetup.fromSpec(spec, {narrated})` (`BeatUnit`, `BeatAt`),
  `specMusicFile`, `specMusicOff`, `withBeatGrid`, `PlanBeats`.
- `package:blaq_reel/blaq_reel.dart` also: `beatSynced(reel, setup, grid)`,
  `beatGridFor(music, config)`; `Music.withOffset`, `Scene.withLength`,
  `Reel.copyWith(scenes:)`.

## Decisions

- **`beatSync` for packs.** A pack's spec already has `beats`: the list of
  its scenes. So the switch is `beatSync` there; narrated reels, which have
  no such list, may write `beats` (as the studio's switch does).
- **A scene change lands at the end of its transition** (the new scene
  arrives on the beat, the whoosh building into it); `at` chooses another.
  A narrated screen change is its `go` time, the start of the push, because
  that is where the plan already puts every action.
- **The music is moved, not the reel,** to put a bar on the end card or the
  first change: the voice, the taps and the words have times of their own.
- **Offsets are never negative.** There is no delay in the mix: the music
  starts into its file or at its start.
- **Beats are put on the hit.** The spectrogram finds a beat to within a
  frame or two (11.6 ms); each is then moved to the sharpest rise in the
  signal beside it, with the spectrogram's usual lag (7 ms) used where there
  is no clear rise.
- A **bad analysis is not an error.** A track with no beat, or that cannot
  be read, leaves the reel as it was and says so on the render's log.

## Measured

On synthetic tracks (clicks, a kick drum, a kit with hats and a snare, a
pad under it, an intro that does not keep time, hits wandering by 12 ms, a
tempo drifting 118 to 124, a fade-in, noise): tempo within 0.1 BPM at 90,
120 and 128 (and 60 to 200 read as 120 and 100), every beat within 1 ms of
its hit (within 30 ms under a pad louder than the kick), bar starts right on
every accent pattern tried and called a guess on the ones without. No music
ships with BlaqReel or its sound pack, so no real track was analysed: the
only audio the repository's apps hold is the synthesized pad and the
voice, and both come out "No steady pulse", as they should.

## Not done

- No negative offset (a delayed start) and no `endOnBeat` for packs.
- Tempo changes within a track are followed beat by beat, but the tempo
  shown is the median.
- The builder (`/classic`) has no beat controls.
- `ground.beat` (the pulse of a ground) still takes a number: read it from
  `beats`.

## Changelog lines

- Added: `blaq_reel beats <track or reel>` finds a track's tempo, beats and
  bars (cached under `app_reels/out/beats/`); `beats` / `beatSync` in a spec
  snap scene changes to them (a narrated reel keeps every tap before its
  word); `music` as a map, with `offset` (seconds or `"auto"`) and
  `endOnBeat`; beat and bar ticks on the editor's music track and a switch
  to snap; `GET /api/n/beats`; `package:blaq_reel/beats.dart`.
