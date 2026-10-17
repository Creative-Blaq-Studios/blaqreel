# Fragment: delivery, chapters, poster images and loops

For the integration step: what changed for users, to merge into
`reference.md` (the spec, the command line, Output), `README.md` (Reels as
data, the command line, the studio, Output), `SKILL.md` (finishing a reel)
and the changelog. Nothing here edits those files.

## What a render now leaves beside the video

Every `render` (also `--quick`, `--half`, `--4k`) writes, beside each MP4:

| File | What | When |
| --- | --- | --- |
| `<stem>.chapters.txt` | the chapters in YouTube's description format | a narrated reel, when YouTube would show them |
| `<stem>.jpg` | a poster image | always (any reel) |
| `<stem>-loop.webp`, `<stem>-loop.gif`, `<stem>-loop.mp4` | a short silent loop | when the spec has `loop` or `--loop` is given |

`<stem>` is the video's name without `.mp4`: `promo.mp4` in the app's own
format, `promo-wide.mp4` in another, with `-4k` for a 4K render
(`promo-wide-4k`). The chapters are also written **into the MP4**, for
players.

```
app_reels/out/habit-wide.mp4
app_reels/out/habit-wide.srt            (as before)
app_reels/out/habit-wide.vtt
app_reels/out/habit-wide.chapters.txt
app_reels/out/habit-wide.jpg
app_reels/out/habit-wide-loop.webp
app_reels/out/habit-wide-loop.gif
app_reels/out/habit-wide-loop.mp4
```

`render` lists each under the video it made, with sizes, and says why
something was left out (`blaq_reel: habit no chapters file: YouTube needs
at least 3 chapters, and there are 2`). A failure to make one of them is
reported the same way and does not fail the render: the video is made.

## Chapters

Chapters come from the narrated plan's `chapters`: each line with a
`"chapter": "Name"` starts one. Their times are on the video's clock, so an
intro (`open`) has already moved them.

- **`<stem>.chapters.txt`**, one `0:00 Name` a line, for pasting into a
  YouTube description. Times are to the nearest second (`1:05`, `1:02:03`
  from an hour). It is written **only when YouTube would show the
  chapters**: at least three, the first at 0:00, each at least 10 s long
  (the last counted to the end of the video, all measured on the times as
  written). Otherwise nothing is written, an older file of the same name is
  removed (it would be wrong for this video), and the output says which rule
  failed: `the chapter "Check it" is 8 s long, and YouTube needs each to be
  at least 10 s`.
- **In the MP4**: the same chapters as chapter marks (FFmpeg `[CHAPTER]`
  metadata, the streams copied, nothing encoded again, `+faststart` kept),
  at millisecond times, when there are **two or more**: a list of one says
  nothing. The YouTube rules do not apply to this. `ffprobe -show_chapters`
  lists them; the MP4 gains one small data track that holds them, which is
  how the format stores them.
- **The first chapter is moved to 0:00** whatever line carries it (a list
  has to begin at the start; the intro and anything before the first
  labelled line belong to it).
- Turn off with `--no-chapters` (or the studio's box).

## The poster image

`<stem>.jpg`: 1280x720 for a wide (16:9) reel, which is YouTube's size, and
the format's own size for the others (1080x1920, 1080x1080, 1080x1350). JPEG
at high quality (FFmpeg `-q:v 2`). It is **drawn by the engine** as a still
at the chosen moment, at that size, not a frame taken out of the compressed
video, so type and edges are sharp; a 4K render writes the same size, as
`<stem>-4k.jpg`.

Which frame comes from the spec's `thumbnail`:

| Key | Frame |
| --- | --- |
| `"thumbnail": 12.4` | that second of the video |
| `"thumbnail": {"line": 3}` | when line 3 (**counted from 1**, as the studio and `--line` count) has landed its first action: a tap pressed (+0.25 s), a focus or lift closed in (+0.6 s), a screen arrived (+0.42 s), typing under way (+0.5 s), a scroll done (+0.8 s); the middle of the line when it has no action |
| `"thumbnail": {"at": 12.4, "title": "Say it, done"}` | that second, with a title (also with `line`) |
| `"thumbnail": {"title": "Say it, done"}` | the default frame, with a title |
| no key | the first `focus` or `lift` action's moment plus 0.6 s, else 40% of the way in |
| `"thumbnail": false` | no poster image |

**A narrated reel is drawn again for its poster image**, not taken as the
video shows it:

- **Never the spoken line.** A frame caught mid-sentence reads as a caption,
  so the karaoke line is left off every poster. The phone, the ground and
  any `focus` or `lift` state at that moment stay.
- **No title:** the frame is otherwise as the video has it, step label
  (`STEP 02  ADD ONE`) included.
- **With a title:** no step label either, and the frame is laid out as a
  thumbnail. The title takes one side, the phone a little larger on the
  other: **the left** in wide (16:9) and square frames (the phone pushed
  right), **the top** in vertical (9:16) and portrait (4:5) frames (the
  phone sat lower). The title is set large in the brand's display face
  (`brand.fonts.display`) and paper colour, with a short accent bar above it,
  and shrinks to fit (four rows beside the phone, three across the top). The
  scrim is a soft panel of the brand's ink only as big as the title block,
  bleeding off the edge the title leans on, so the rest of the frame is
  untouched.

A reel that is not narrated (a pack or a Dart reel) has no layout to leave a
side free, so its poster is the frame as drawn, and a title is set at the
foot of it over a scrim that fades up from the bottom edge. `{"at"}` and
`{"line"}` together are an error, as is a time outside the video or a line
that is not there; the output says so and no image is made.

The reel is walked to the moment the way a render plays it (a tenth of a
second at a time), so real presses (`"press": true`) have been made and the
app's own animations have run by then. Turn off with `--no-thumbnail`.

## Loops

`dart run blaq_reel render <reel> --loop 4.5-9.2` (or, in the spec,
`"loop": {"from": 4.5, "to": 9.2}`) cuts that stretch of the video as a
silent loop, in three files:

- `<stem>-loop.webp`, an animated WebP (lossy, quality 75);
- `<stem>-loop.gif`, a GIF with its own 256-colour palette from the frames
  and an ordered (bayer) dither, which does not shimmer from frame to frame
  and came out 2.5 times smaller than Sierra dithering (and a third smaller
  than Floyd-Steinberg) on a soft ground;
- `<stem>-loop.mp4`, H.264 with no sound, for a site that prefers
  `<video loop>` (CRF 18, the same colour handling as the final).

The loop is 800 px on its long side at 20 fps (`--loop-width`,
`--loop-fps`; 160 to 3840 px, 5 to 60 fps), drawn by the engine at that
size, not shrunk from the final. **The last 0.3 s are blended into the
first**: the clip is the span less those 0.3 s, and it ends one frame
before what it starts with, so it does not jump where it starts over. (A
clip that never repeats, such as a block crossing the screen, shows a
0.3 s dissolve there, as any crossfaded loop does.) `loop` has the same name
at any size of final, so `promo-wide-4k.mp4` and `promo-wide.mp4` share
`promo-wide-loop.gif`.

Rules: the span is at least 1 s and inside the video; `--loop 9-4`,
`--loop 4-4.5` and a span past the end are refused (before rendering for a
flag, with a message for a spec). Times may be written `4.5-9.2`,
`0:04.5-0:09`, with `s`. `--loop off` makes none, even when the spec has a
`loop`; with no `--loop`, the spec's is made.

**Sizes** (a 5 s loop at 800 px and 20 fps of a screen recording with a soft
gradient ground; a busier picture is larger): about 1.3 MB as a GIF, 0.2 MB
as a WebP and 0.15 MB as an MP4. A GIF over 8 MB is reported as heavy, with
what to change (`--loop-width`, `--loop-fps`).

**The WebP needs an encoder.** FFmpeg's `libwebp_anim` when its build has
libwebp, else libwebp's own `img2webp` (`brew install webp`). Homebrew's
FFmpeg is built **without** libwebp, so on a Mac the second is what is used.
With neither, the WebP is left out, with a note, and the GIF and MP4 are
still made. `doctor` reports which is there.

## `render` (the command line)

| Flag | |
| --- | --- |
| `--[no-]chapters` | on by default |
| `--[no-]thumbnail` | on by default |
| `--loop FROM-TO\|off` | the loop; the spec's `loop` when not given |
| `--loop-width PIXELS` | default 800 |
| `--loop-fps N` | default 20 |

The runner reads them as dart-defines: `BLAQ_REEL_CHAPTERS` and
`BLAQ_REEL_THUMBNAIL` (`off` for none), `BLAQ_REEL_LOOP` (`4.5-9.2`, `off`,
or empty for the spec's), `BLAQ_REEL_LOOP_WIDTH`, `BLAQ_REEL_LOOP_FPS`. A
worker job (`<out>/studio/jobs/<id>.job`, task `video`) takes the same as
`"chapters"`, `"thumbnail"` (booleans), `"loop"` (a string), `"loopWidth"`,
`"loopFps"`; a job without them makes the defaults.

`doctor` has a new optional section, `Loops`, saying whether an animated
WebP can be made.

## The studio

The render dialog (editor, **Render**) has three boxes under the quality
and loudness choices:

- **Chapters**, **Poster image**: on.
- **Loop**: off unless the spec has `loop`. Ticking it shows a **from** and
  **to** in seconds, starting as the spec's, else the selected line, scene,
  look band or action, else the first chapter (0 to the second chapter's
  start); **Selection** and **First chapter** set them again. A span under
  a second or outside the video is flagged and **Render** is held.

They go to the server on `POST /api/final` as `chapters=0|1`,
`thumbnail=0|1`, `loop=4.5-9.2` (or `loop=off` with the box unticked, so a
spec's `loop` is not made against the wish), and optional `loopWidth`,
`loopFps`; a bad `loop`, `loopWidth` or `loopFps` is a `400` with
`{ok: false, error}`. They reach the render worker as job keys, and the
renderer that is not the worker as the `BLAQ_REEL_*` defines.

`GET /api/n/outputs?reel=` now lists, for the reel, the finals and what sits
beside them, each final first and then its captions, chapters, poster
image, and loops last: `.mp4`, `.srt`, `.vtt`, `.chapters.txt`, `.jpg`,
`-loop.gif/.mp4/.webp`. The dialog shows each with **View**, **Open** and
**Reveal** as for videos, and a small picture beside a `.jpg`. `/out/` serves
`.webp` and `.gif` with their types. A loop's `-loop.mp4` is **not** a final:
the Library does not list it.

## Clean

`blaq_reel clean` (and the studio's clean-up) keeps the chapters, poster
image and loops beside their final and removes them with it, as it does the
captions: with `--finals` an older final's go with it, and any whose video
is gone are removed. A loop belongs to the video at either size: it stays
while the HD or the 4K final does. A reel whose own name ends in `-loop`
(`spin-loop.mp4`) is a final unless a `spin.mp4` is there to be the loop's.
That ambiguity is the cost of the agreed name `<stem>-loop.mp4`.

## Engine and library (Dart API)

Pure, in `package:blaq_reel/narration.dart` (no Flutter), `deliver.dart` and
`deliver_ffmpeg.dart`:

- `Chapter`, `chaptersOf(plan)`, `chapterTime`, `chaptersText`,
  `chaptersFfmetadata(chapters, length)`, `youtubeChaptersProblem(chapters,
  length)` (null, or why not), `youtubeMinChapters`,
  `youtubeMinChapterLength`.
- `ThumbnailPick`, `pickThumbnail(key, plan:, length:)`, `thumbnailSize`,
  `PosterStyle` (`titled`), `PosterSide` and `posterSide(width, height)`.
- `LoopSpan`, `parseLoopSpan(value, length:)`, `LoopFrames` (the frame
  maths: how many are drawn, which are blended and with what weight),
  `loopSize`, `loopMinLength`, `loopCrossfade`, `loopGifBudget`.
- `DeliverOptions` (what a render is asked for; reads and writes defines,
  worker jobs and the studio's query; `validate`).
- `videoStem`, `chaptersPath`, `thumbnailPath`, `loopPath`.
- `embedChapters`, `pngToJpeg`, `encodeLoop` (frames to the three files),
  `webpEncoder`, `hasImg2webp`, `ffmpegEncoders`, `runTool`, `LoopFiles`.

Engine, in `package:blaq_reel/blaq_reel.dart`:

- `ReelRenderer.thumbnail(jpg, at:, title:, brand:, side:)` (`side` puts the
  title on that side of a frame that was drawn to leave it free, else it is
  at the foot),
  `ReelRenderer.loop(span, webp:, gif:, mp4:, width:, fps:)` and
  `ReelRenderer.walkTo(video)`, an extension (`ReelDelivery`). Use them on a
  renderer that has just been mounted: a reel can press real buttons as it
  plays, so one that has played is not where a fresh one is.
- `deliverBeside(tester, video, reel:, host:, config:, options:, spec:,
  poster:)` does all of the above for a final and prints the `blaq_reel:`
  lines; the runner calls it after each `video` job. `poster` builds the
  reel as a poster image's frame (null for a reel that is drawn the same).
- `NarratedReel(poster: PosterStyle(titled: ...))` and
  `ReelSpec.build(..., poster:)` build a narrated reel as a poster image's
  frame; any other spec ignores it.

In `package:blaq_reel/cli/files.dart`: `renderExts`, `deliverExts`,
`isRenderOf(..., loops:)`, `compareOutputs`, `isLoopClip`.

## Decisions made

- Chapters and the poster image are on by default for every render, the loop
  only when the spec asks, so nothing surprising is slow to make; all three
  are cheap beside the render itself, so quick and half-size renders make
  them too.
- The poster image works for any reel; chapters need `lines`.
- `{"line": n}` counts from 1, like `voice --line` and the studio.
- A GIF is a bayer dither at 256 colours, over error diffusion: smaller and
  steady between frames; the loss on a soft ground is slight.
- The chapters file is not written when YouTube would ignore it, rather than
  written and ignored, and a stale one is removed.

## Limits

- Chapters need a narrated reel; a reel with no `lines` has no chapters.
- The chapters come from the plan built from the timing on disk at render
  time; with no voice yet (or a timing that no longer fits the words) they
  are on the estimate's clock, which is also the video's.
- A WebP needs FFmpeg with libwebp or `img2webp`.
- GIF is 256 colours; a photo-heavy loop is large as a GIF (see the
  warning) and looks best as the WebP or the MP4.
- A loop is as sharp as `--loop-width` says; it is not re-rendered for 4K.
- Loops are drawn without motion blur, at their own frame rate.
- The playback loop and the `loop` key are different things: the editor's
  loop button (L) loops the scene's preview in the page.

## `init`'s first cut

The generated `app_reels/cuts/first.dart` had its `// TODO` note after the
screen on the same line, which swallowed the comma that ends the argument,
so the file did not compile. The notes are now on lines of their own.
`test/init_generated_test.dart` initializes scratch apps (each state
management, with and without a screen found) and has `dart format` read every
Dart file `init` writes, which stops at a syntax error.

## Tests

`test/deliver_test.dart` (chapter text and the YouTube rules, the metadata
file, the poster pick for each spec form, span parsing, the loop's frames,
options, names), `test/deliver_ffmpeg_test.dart` (chapters really in an MP4
by `ffprobe -show_chapters`, the JPEG's size, the three loops' frames and
the missing-WebP case), `test/deliver_render_test.dart` (the engine draws a
poster image and a loop of a real reel; a title's scrim is behind the title
only, on the left or on top; the seam of a loop of a moving clip is no
bigger a step than any other), `test/deliver_poster_test.dart` (a narrated
reel drawn as a poster image: no spoken line, no step label with a title,
the phone larger and on the side away from the title), `test/deliver_files_test.dart`
(file names, listing, cleaning, the render command's flags, the studio's
outputs and its refusal of a bad loop). The FFmpeg ones are skipped where
FFmpeg or FFprobe is missing.
