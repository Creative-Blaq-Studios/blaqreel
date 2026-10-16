# Audio workstream: what changed for users

For the integration step to merge into `reference.md`, `README.md`,
`SKILL.md` and `blaq_reel/CHANGELOG.md`. Nothing here edits those files.

## Music ducks under exactly the words

A reel that has speech times (a narrated reel; in Dart, `Soundtrack.speech`)
now ducks its music under those stretches, instead of by a compressor that
only reacts once the voice is loud.

- The music drops **14 dB** (`Soundtrack.duckDepth`), so speech sits well
  over 10 LU above the bed.
- It starts to fall **0.2 s before** each stretch (`duckLead`), so it is
  already down when the first word lands, and takes **0.6 s to come back**
  after the last (`duckRelease`). Both are straight lines in dB, which sound
  even.
- Stretches whose padding overlaps, or that would let the music up at full
  level for less than a quarter of a second between them, are one stretch,
  held down throughout. A bed that swells for a blink between two sentences
  pumps.
- Only the **music** ducks. Cues (taps, whooshes) and the voice do not.
- With no `speech`, nothing changes: voice-over still ducks the music with
  the compressor, as before. `Soundtrack.duck: false` switches both off.

## The master level

A render brings the whole mix to one level, and the level is now met:

| | |
| --- | --- |
| `-16` LUFS | the default, as before |
| `-14` LUFS | for social platforms: set `loudness: social` |

Where to set it, most specific first:

1. `dart run blaq_reel render <reel> --loudness social` (or a number of
   LUFS, `--loudness -18`): this render only.
2. `Soundtrack(loudness: socialLoudness)` in a Dart reel: that reel.
3. `loudness: social` (or `-14`, `-16`, any number from -30 to -6) in
   `app_reels/reel.yaml`: every reel of the app.

How it is done: a first pass listens to the mix (the `ebur128` filter), a
second applies one steady gain and a limiter at -1 dB. That lands within
about a quarter of a LU of the target, keeps the ducking exactly as it was
made, and keeps true peak at about -1 dBTP, where the one-pass `loudnorm`
used before was a LU or more off either way and peaked at -0.5 dBTP. A mix
whose peaks stand so far over its average that it would need more than 6 dB
of limiting stays a little under its target rather than sound squashed.

## Captions files

A reel with captions (a narrated reel; in Dart, `Reel.captions`) writes
`<video>.srt` and `<video>.vtt` beside every final MP4, with the same name:

```
app_reels/out/promo-wide.mp4
app_reels/out/promo-wide.srt
app_reels/out/promo-wide.vtt
```

- **Caption times are on the video's clock**, whatever the reel's `pace`:
  they are written as given, not scaled. Cues that start after the video
  ends are left out; a cue running past the end is cut to it.
- Written for `render` (also `--quick`, `--half`, `--4k`), not for the
  studio's previews. A reel without captions writes none, and leaves any
  existing `.srt` and `.vtt` alone.
- `render` lists them under the video it made.

## Sharper video

- `dart run blaq_reel render <reel> --4k`: the final at **twice the
  format's size each way**: 3840x2160 wide, 2160x3840 vertical, 2160x2160
  square, 2160x2700 portrait. The screens are painted again at that size,
  not enlarged. Expect about 4 times the render time and 4 times the file
  size; the encode uses `medium` instead of `slow` (3 times quicker at that
  size, about 2% larger). The file has the same name as an HD render, so a
  4K render replaces it.
- **Previews are full size now.** The studio's previews were half size and
  looked soft; they are the format's own size, encoded at CRF 22 with
  `veryfast`. The cost is about 1.5 times the render time of a half-size one
  (measured: 4.0 s against 2.6 s for a 4 s wide reel).
- `--quick` renders the final quickly at preview quality (full size).
  `--half` is a quick render at half size (a quarter of the pixels): the
  quickest look, but soft. `--4k` cannot be combined with either.
- The builder's **screen catalogue** and the **settled logos** are captured
  at 4x (they were 2x and 1.5x); each logo's animation frames, which play
  small, at 2x. Building the catalogue takes about twice as long and the
  files are about twice as large (6 screens and 2 logos: 1.2 MB to 2.0 MB;
  measured on a small kit).

## Command line

| Option of `render` | |
| --- | --- |
| `--4k` | 2160p: twice the format's size each way |
| `--loudness LUFS\|social` | the master level: a number from -30 to -6, or `social` (-14). Default -16, or `loudness` in reel.yaml |
| `--quick` | a quick encode at preview quality, full size |
| `--half` | `--quick` at half size |

`render_test.dart` dart-defines behind them: `BLAQ_REEL_4K=true`,
`BLAQ_REEL_LOUDNESS=<LUFS or social>`, `BLAQ_REEL_QUICK=true`,
`BLAQ_REEL_HALF=true`.

## reel.yaml

```yaml
loudness: social     # or -14, -16 (default), any number from -30 to -6
```

## Dart API

- `Soundtrack`: new `speech`, `duckDepth` (14), `duckLead` (200 ms),
  `duckRelease` (600 ms), `loudness` (null: the render's), and `copyWith`.
  `socialLoudness` (-14) and `standardLoudness` (-16) constants.
- `ReelRenderer.video(path, {audio, fourK})`;
  `ReelRenderer.preview(path, {scene, half, captions})`;
  `ReelRenderer(loudness:, defaultLoudness:)`: the render's level, which
  beats the soundtrack's, and the fallback below it.
- `ReelConfig.loudness`.
- Pure helpers, tested without FFmpeg: `duckStretches`,
  `duckVolumeExpression`, `mixArgs` (new `measured:`), `measureArgs`,
  `LoudnessStats`, `parseLoudness`, `videoSize`, `captionsWithin`,
  `writeCaptions`.

## For the studio (`studio.dart`, not changed here)

The render worker's job file (`<out>/studio/jobs/<id>.job`) takes three new
optional keys, read by `_job` in `runner.dart`:

| Key | |
| --- | --- |
| `"half": true` | previews and quick finals at half size (the old look) |
| `"fourK": true` | finals at 2160p |
| `"loudness": -14` or `"social"` | the master level of this render |

`Studio._run` builds the job from the defines it is given, so to use them it
forwards `BLAQ_REEL_HALF`, `BLAQ_REEL_4K` and `BLAQ_REEL_LOUDNESS` next to
`BLAQ_REEL_QUICK`:

```dart
'half': defines['BLAQ_REEL_HALF'] == 'true',
'fourK': defines['BLAQ_REEL_4K'] == 'true',
if (defines['BLAQ_REEL_LOUDNESS'] != null)
  'loudness': defines['BLAQ_REEL_LOUDNESS'],
```

Without that, nothing breaks: previews are simply full size, which is the
point. The preview JSON's `width` and `height` were always the format's;
the video now matches them.

## Changelog lines

- Added: music ducks under exactly the words of a narrated reel (14 dB, 0.2 s
  ahead, 0.6 s release); `loudness` (reel.yaml, `--loudness`,
  `Soundtrack.loudness`) with `social` for -14 LUFS; `.srt` and `.vtt` beside
  each final of a captioned reel; `render --4k`, `--quick`, `--half`.
- Changed: previews are full size (they were half); the master lands within a
  quarter of a LU of its target, with true peak about -1 dBTP (it was a LU or
  more off, peaking at -0.5); the catalogue and logos are captured at 4x.
