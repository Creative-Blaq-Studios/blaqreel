# The scene script (`.reel`)

A scene for BlaqReel's Mac editor is a plain-words script, made for reading: one thing per line, indented under what it belongs to. The `.reel` file is the project. The editor saves straight into it and reads it back, and a change made by hand (or by an agent) is picked up while the editor is open. JSON scene files (`"format": 2`, and step 1's shot files) are only a way in: opening `name.reel` when only `name.json` exists imports it.

Every word the script knows comes from one list, `ReelSchema` (`blaq_reel/lib/src/script/schema.dart`). That list is built from the same registry that drives the editor's inspector, its presets and its eases (`Prop`, `DocEase`, `LeaveBehind`, `PartKind`, `ScreenFocus`, `ActionKind`, `Presets`). The parser, the writer, autocomplete, hover help, the diagnostics and the VS Code grammar all read that list. Nothing else names a word.

## An example

```
// The request: words alone on a moving ground, then the asker's initial
// held in the line goes on alone and grows into the request card.
scene "the-request" 7.6s
  size 1080×1920
  fps 30
  ground silk #0E0F11 #1B1D22 #FFD97A #B07D00 #3B3F4A speed 0.7 grain 20%

  camera
    at 0s turn -8° tilt 4° distance 24 fov 35° aim x 0 aim y 0 ease cinematic
    at 7.6s turn 10° tilt 8° distance 21 fov 35° aim x 0 aim y 0 ease cinematic
  phone join-request
    hidden
    part AppCard
      id request
      kind card
      alone at 4.2s for 0s place centre
      at 4.2s scale 200%
      at 5.2s move 0 0 0
      at 7.6s move 0 -20 160 ease cinematic
    part AppAvatar
      id who
      kind photo
      lift at 1.8s
      alone at 3.4s for 0s place centre
      at 3.4s scale 150%
      at 4.2s scale 400% ease cinematic
      becomes request at 4.2s for 0.9s
  text "Money, {together}."
    size 64
    colour #FFFFFF
    accent #FFD97A
    shows from 0.1s to 1.8s
    reveal word at 0.1s each 0.22s
    blur out at 1.4s for 0.4s
  text "[who] wants to join."
    size 46
    colour #FFFFFF
    shows from 1.8s to 3.4s
    reveal word at 1.8s each 0.2s
  text "You {let them in}."
    size 36
    colour #FFFFFF
    accent #FFD97A
    at 0s y 220
    shows from 5.3s to 6.8s
    reveal word at 5.3s
```

## A film of scenes

A file can hold a whole film instead of one scene (decisions Q7 and Q8): scenes in order, each on its own clock from 0 s, the join between each pair, and a film level above them, on the film's own clock, for what spans scenes. A lone scene's file stays a scene's file; adding a second scene in the editor makes it a film.

```
film "khumio-promo"
  size 1080×1920
  fps 30
  ground #F4F1EA #E4DED2

  title "Share a wallet. Then just say it."
    shows from 0.8s to 13.6s
    at 0s y 410
    rise in at 0.8s for 0.6s
    fade out at 13s for 0.5s

  scene "invite" 10s
    ground #FFF6DC #FFE3A3

    camera
      at 0s turn 28° tilt 14° distance 31 fov 35° aim x 0 aim y 0.3 ease cinematic

    phone invite
      part AppCard
        morph appcard

  crossfade for 0.8s

  scene "say-it" 12s
    ground #E9ECF1 #CDD2DB

    phone say-it-live
      …

    phone invite
      hidden

      part AppCard
        morph appcard
        at 0s move 0 0 300
        at 0s scale 175%

  push left for 0.6s

  scene "goals" 9.4s
    …
```

### Under `film`

| Line | Means |
| --- | --- |
| `size <w>×<h>`, `fps <n>` | Every scene's frame and rate (a scene in a film writes neither). |
| `ground <colours> [from <time>] [to <time>]` | The film's ground, behind every scene with none of its own, on the film's clock. |
| `ground image "<path>" [from …] [to …]` | A picture (from the app's folder) for the film's ground. |
| `ground <pattern> <colours> [speed …] [grain …] [beat …] [seed …] [from …] [to …]` | A moving ground for the film (below). |
| `title "<words>"` | Words over every scene, on the film's clock: a title that stays up across a join. Its lines are a `text`'s; its `shows`, keys and presets are in film seconds. Ids are `title-<n>`. |
| `music "<file>" [from …] [to …]` | Music under the film, its settings indented under it (see Sound, below). |
| `cue …`, `voice "<words>" at <time>` | Sounds at moments and voice-over, on the film's clock (see Sound). |
| `export` | How the film is exported, its lines indented under it (see Export). Kept for step 6. |
| `note "<words>" [by <name>]` | A note pinned to the film level (see Notes). Kept for step 7. |
| `scene "<name>" <length>` | A scene, on its own clock from 0 s; names are unique in the film. |
| `crossfade for <time> [ease …]` | A join between the scenes either side of it: this one fades out over the next. Both are seen through one camera, eased from this scene's framing to the next's, so the phone stays one phone and only its screen, its parts and the ground dissolve. |
| `push left\|right\|up\|down for <time> [ease …]` | Both scenes travel that way: the next pushes this one off. |
| `zoom-through for <time> [ease …]` | The frame flies on into this scene as it fades; the next comes up from further back. The enlarging is the camera's (its field of view narrows), so the screens stay sharp. |
| `blur for <time> [ease …]` | This scene goes out of focus (to a blur of 22 points) and a touch closer as it fades; the next comes sharp out of a blur, settling from a touch further back. The two are softest as they cross, so neither reads as doubled. |
| `whip left\|right\|up\|down for <time> [ease …]` | A whip pan: both scenes travel that way as a push does, on a sharp ease (slow away, very fast through the middle, slow onto the next), smeared along the way by up to 46 points as they pass fastest. Short: 0.3s to 0.5s. |
| `iris through <part> for <time> [ease …]` | The next scene opens out of a part of this one (by its id), as if through it: drawn on top through the part's own rounded box, which grows about its middle, keeping its shape, until it is past the frame's edges, while this scene presses a touch closer. The box follows the part as this scene draws it. |
| `wipe circle\|star\|diamond [from <part or words>] for <time> [ease …]` | A shape grows from the frame's middle (or from a part or words of this scene, by id) until it covers the frame, and the next scene is inside it: a circle, a four-pointed sparkle (its sides curving in, turning a quarter as it grows), or a square on its point. From words, it grows from the middle of their first `✦`, or from the middle of the words when they have none: write the sparkle in the line (`text "Who paid ✦ who owes"`) and `wipe star from text-0` makes the glyph the way through. |
| `pour left\|right\|up\|down [<colour> <colour>…] for <time> [ease …]` | A thick, glossy band of colour flows in from the side it comes from, covers the frame and flows on that way: this scene is under its leading edge, the next opens behind its trailing edge, and both edges roll like a liquid. The colours are the band's, leading edge first (left out, the kit's accent with a lighter and a darker tone of it). 0.8s to 1.2s. |
| `rings left\|right\|up\|down for <time> [ease …]` | Three large thin rings of the accent slide across the frame that way, each at its own size and pace; this scene slips a little that way and fades under them, and the next rides in on one from the other side, tilted 12° and straightening as it lands. 0.7s to 1s. |
| `cut` | The next scene simply starts. It is also what no join line means, so the editor leaves it out. |

A join's length is how long its two scenes overlap: scene B starts that long before scene A ends, and both play, each on its own clock. Scene i+1 starts on film frame `start(i) + frames(i) − joinFrames(i)`.

### New in a scene

| Line | Means |
| --- | --- |
| `ground image "<path>"` | A picture to stand on. In a film, a scene with no `ground` line stands on the film's. |
| `phone <screen>` (several) | Phones back to front, each with its own screen. The first is `phone`, then `phone-1`, `phone-2` (`id` to name one otherwise). Parts sit under their phone. |
| `morph <name>` (under a part) | Across the join into the next scene, this part flies and resizes from its spot here to the spot of the part there with the same morph name, while the join plays. |
| `music`, `cue`, `voice`, `note` | A scene's own sound and notes, on the scene's clock: they move with the scene (see Sound and Notes). |

The parser says plainly when a join is not between two scenes, two joins sit in a row, two scenes share a name, a scene in a film writes its own size or fps, a scene has two grounds, or a morph name has no partner in a neighbouring scene (a warning).

## Sound (step 5)

Under `film`, on the film's clock, or under a `scene`, on the scene's clock (it moves with the scene). Placed on the film's clock (`FilmDoc.sounds`), mixed to the sample under the render's frames (music ducked under the voice-over, the whole at -16 LUFS), edited in the editor's Music, Cues and Voice lanes and its Sound inspector, and heard there on Play.

```
  music "media/bed.m4a" from 0s to 30s
    trim 12s to 42s
    gain -8dB
    fade in 1s
    fade out 2.5s
    duck off

  cue sound whoosh at 9.2s auto join-0
  cue "media/click.wav" at 12s gain -3dB

  voice "Share a wallet with the people you live with." at 1.2s
    by kokoro:af_bella
    take "app_reels/voice/promo/1.wav"
    gain -2dB
    captions off
```

| Line | Means |
| --- | --- |
| `music "<file>" [from <time>] [to <time>]` | Music (a path from the app's folder), from and to on its clock (0 s to the end when left out). |
| `trim <time> [to <time>]` (under `music`) | The part of the file that plays: from that far into it, to that far (0 s to its end). |
| `gain <level>` (under `music`) | Its level (-6dB). |
| `fade in <time>`, `fade out <time>` (under `music`) | How long it fades in (0.6s) and out (2s). |
| `duck on\|off` (under `music`) | Whether it dips under voice-over (on). |
| `cue "<file>" at <time> [gain <level>] [auto <origin>]` | A sound from a file at a moment, at a level from its own (0dB). |
| `cue sound <name> at <time> [gain …] [auto …]` | One of BlaqReel's own sounds (`Sfx.sources`): `tap`, `tick`, `key`, `pop`, `rise`, `whoosh`, `chime`. An app's own `app_reels/sound/<name>.wav` plays in its place when there is one. |
| `auto <origin>` (on a cue) | A cue BlaqReel suggested, and what from: `<layer id>.action-<n>` (that layer's nth app action, from 0), `<part id>.lift` (the part leaving the glass) or `join-<n>` (the film's nth join). Left out, the cue was placed by hand. A cue suggested from a Type action plays once a letter (at most every 45 ms), moved with the cue. |
| `voice "<words>" at <time>` | A line of voice-over: what it says, and when it starts. |
| `by <provider>:<voice>` (under `voice`) | Who says it (`kokoro:af_heart`). |
| `take "<file>"` (under `voice`) | A recording of the line, played instead of voicing it. |
| `gain <level>` (under `voice`) | Its level (0dB). |
| `captions on\|off` (under `voice`) | Whether its words show as captions (on). |

What BlaqReel suggests: a tap is a `tick`, a run of typing a `key` click a letter, a part that rises off the glass a `rise` at its lift (not a part that arrives by a morph), and each join (not a cut) a `whoosh` centred on the join's middle. A voice line is said by Kokoro (`kokoro:<voice>`, free and publishable) unless it names another provider (`say:<voice>` is macOS's, for drafts only) or brings a `take`; whisper.cpp then times its words for the captions and the ducking. Voiced lines are kept in `app_reels/voice/film/<film>/lines/`.

The writer puts music first, then the cues (one run, a blank line before it), then the voice-over. The parser warns when a scene's sound starts after the scene ends, and says `Write the level with its unit: -8dB.` (with the fix) for a bare level.

## Export (step 6)

Under `film` (or the `scene` of a lone scene's file; a scene inside a film is told `A film is exported as a whole: write export under film, not here.`). Read, written, kept in the JSON, set in the editor's Export inspector, and made by the Export dialog and `blaq_reel export <film.reel>` (`--list` shows the files, `--only <ids>` makes some). Left out, an export is the film alone, as an MP4, at the film's frame and rate, final quality.

```
  export
    quality draft
    fps 60
    format 9:16
    format 16:9 size 3840×2160
      scene invite y -40 scale 90%
      scene say-it scale 110%
    output film
    output clips handles 1.5s
    output alpha prores
    output alpha webm
    output layers ground phone app text as webm scene say-it
```

| Line | Means |
| --- | --- |
| `quality draft\|final` | How good (final). |
| `fps <n>` | The export's rate (the film's). |
| `format <shape> [size <w>×<h>]` | A shape to make the film in: `9:16` (1080×1920), `16:9` (1920×1080), `1:1` (1080×1080), `4:5` (1080×1350), or the size given. Each shape once. With no `format`, the film's own frame. |
| `scene <name> [x <n>] [y <n>] [scale <percent>]` (under `format`) | A nudge to that scene's framing in that shape: moved right and down in that frame's points (half its pixels), and sized (100%). A scene once per shape; a name that is no scene's is a warning. |
| `motion blur [shutter <angle>] [samples <n>]` | Real motion blur in the final render: each frame is drawn across the time its shutter is open, `shutter` degrees of a frame (180°: half its time, as film cameras shoot; above 0° and at most 360°), centred on the frame's moment, in time order: at least `samples` times (8, from 2 to 32), and where things move fast closer together, so no phone screen or part moves more than about 3 pixels from one drawing to the next (64 drawings at most). The drawings are averaged by the time each stands for (colour weighted by alpha in a see-through render). A fall from above the frame smears rather than steps (its very fastest frame, seen still, can show faint repeats of thin text). Everything that moves smears by exactly as far as it moved: the camera, the 3D phone, parts and the app's own animation. A frame where nothing changed since the frame before, or whose first two drawings (a fourteenth of a frame apart, at 180° and 8) look the same at a quarter size while no phone screen or part moves 2 pixels across the shutter, has nothing to smear: its first drawing is the frame (a drifting ground, a slow camera, words holding still; in a test film over half the frames). Others cost that many drawings, averaged on the GPU and read back once (`BLAQ_REEL_BLUR_BLEND=cpu` averages them in Dart, the slower first way, to compare); a `quality draft` export and the editor's preview have none. |
| `output film` | The whole film, as an MP4. |
| `output clips [handles <time>]` | A clip per scene, keeping that much film either side (1s). |
| `output alpha prores\|webm` | The film see-through: ProRes 4444 in a `.mov`, or VP9 with alpha in a `.webm`. |
| `output layers <words> [as prores\|webm] [scene <name>]` | The frame's layers each on its own, see-through: `ground` (the background), `phone` (the 3D phone and its shadow), `app` (the app's screens, lifted parts and morphs), `text` (titles and words). Encoded as ProRes (left out) or WebM. Of the whole film, or of one scene over its clip's frames (handles and all); a name that is no scene's is a warning. |

What an export makes, and where (`app_reels/out/export/<film>/`):

- `output film` makes the film in **every** shape: `<film>-9x16.mp4`, `-16x9`, `-1x1`, `-4x5` (`<film>.mp4` with no `format`).
- `output clips`, `output alpha` and `output layers` are made in the **first** shape: `clips/<film>-01-<scene>-9x16.mp4`, `<film>-9x16-alpha.mov|webm`, `layers/<film>[-<scene>]-9x16-<layer>.mov|webm`.
- A shape keeps the film's layout: the film's frame in points (half its pixels) is kept whole, and the stage grows around it to the new shape, drawn at that shape's own pixels a point (16:9 of a 9:16 film is 1,707 × 960 points at 1.125 pixels a point). Nothing is cut and nothing shrinks; a nudge moves and sizes the scene's picture (its phones and words; its ground stays) from there.
- A clip is its scene alone, on its own clock, with no join and no morph, under the film's titles. The head handle holds the scene's first frame (a scene has nothing before its 0 s); the tail handle runs the scene on past its end.
- Each file is a launch of the built app of its own, one at a time, and is checked with ffprobe (size, frames, length, alpha) when written.

## Notes (step 7)

Note pins, under `film` (pinned to the film level, on its clock, naming its titles) or under a `scene` (on its clock, naming its layers). Read, written, kept in the JSON, placed on the film's clock (`FilmDoc.pinnedNotes`) and shown as pins over the film ruler, on the canvas and in the Notes inspector. The editor writes them: you pin a note on a layer, a box or a moment, and Claude answers it by editing the script (see `docs/step7/step7.md`). Its reply goes in the thread with the id of the change it made, and the note's `change` names the latest.

```
    note "The card lands too hard." by dan
      on part-0 at 4.2s
      status resolved
      change c-0142
      reply "Eased it with a spring." by claude change c-0143

    note "Something odd here." by "Dan M"
      box 120 300 200 140 at 6s

    note "Hold this beat longer."
      id hold
      at 9.2s
```

| Line | Means |
| --- | --- |
| `note "<words>" [by <name>]` | A note, and who wrote it. Ids are `note-<n>` (its place among its film's or scene's notes, from 0). |
| `id <id>` | Its id, written only when it is not `note-<n>`. |
| `on <layer id> [at <time>]` | Pinned to a layer (`part-0`, `text-1`, `phone`, `camera`; a title on the film level), maybe at a moment. An id that is no layer's there is a warning. |
| `box <x> <y> <w> <h> at <time>` | Pinned to a box of the frame at a moment: left, top, width and height in the frame's pixels, from its top left. |
| `at <time>` | Pinned to a moment. |
| `status open\|resolved` | Whether it still wants something done (open). |
| `change <id>` | The change it made, by id, so it can be undone. |
| `reply "<words>" [by <name>] [change <id>]` | A reply in its thread, oldest first, and the change it made. |

A note with no `on`, `box` or `at` is pinned to its film or scene as a whole. A second one is an error: `This note is pinned already (line 12): a note is pinned to one layer, box or moment.`

Notes are a conversation about the film, not a part of it: adding, replying, resolving and reopening are not undo steps, and Undo and Redo leave the notes as they are (a reply saying what Claude did stays when its change is undone; the note then shows it undone). Claude is shown the script without its `note` blocks and may not change them: an answer whose edits touch a note is refused.


## How it is written

- **Indent:** two spaces for each step in. A tab, an odd indent, or a line indented under something that holds no lines is an error.
- **A line** starts with its words (`at`, `lift at`, `rise in`), then its own values, then any clauses (`ease smooth`, `turn x 45°`) in any order. The editor writes clauses in one fixed order.
- **Remarks:** a line starting with `//` is a remark (the code calls these notes). Nothing reads it. When the canvas rewrites the script, each remark stays above the line it sat above (if that line goes, above the next one that stays). A `note` line is something else: a note pin, read into the film (see Notes, below).
- **Words in quotes:** `"…"`, with `\"`, `\\`, `\n` and `\t`.
- **Names** (a screen, a widget's type, an id, a seam, a voice) are written bare when they start with a letter or `_` and hold only letters, digits, `_`, `.`, `-` and `:` (`kokoro:af_heart`), else in quotes.
- **Defaults are left out.** A setting is written only when it is not its default: `shadow` (18%), `ghost` (30%, blur 9, saturation 10%), `lift at` (0s), `size` and `weight` of words (44, 800), `colour` (#111114), `shows` (all along), `focus` (unchanged), `ground` (#EDEFF3 #D5D9E1), a key's `ease` (smooth).

### Values

| Kind | Written | Read as |
| --- | --- | --- |
| time | `1.2s` | seconds (the `s` is required) |
| angle | `18°`, `18deg` or `18` | degrees (the editor writes `°`) |
| percent | `110%` | a factor, 1.1. Read by moving the decimal point, so it is exact |
| number | `-40`, `22.5` | points, or world units for the camera (1 is 100 points) |
| colour | `#FF6B00`, `#FF6B0080` | RGB, or RGB plus alpha |
| tint | `#FF6B00 40%` | a colour and how strong it is (its alpha, kept to a tenth of a percent, which gives the same alpha back) |
| size | `1080×1920` or `1080x1920` | pixels |
| match | `#2` | the second widget of that type |
| vector | `0 -10 120` | x, y, z |
| level | `-6dB` | decibels (the `dB` is required) |
| shape | `9:16` | a frame's width to height: `9:16`, `16:9`, `1:1` or `4:5` |
| words | `ground phone app text` | one or more words from a list, each once |

Every number is kept to a millionth, as the JSON form keeps it, and written with no trailing zeros and no `-0`.

## The lines, block by block

### The file

| Line | Means |
| --- | --- |
| `scene "<name>" <length>` | The scene: its name (its renders are named after it) and how long it runs. First, against the left edge, once. Or `film "<name>"` for a film of scenes (below). |

### Under `scene`

| Line | Means |
| --- | --- |
| `size <w>×<h>` | The frame in pixels (1080×1920 when left out, but the editor always writes it). |
| `fps <n>` | Frames per second (30 when left out; always written). |
| `ground <colour> …` or `ground none` | The ground behind the phone, top to bottom; `none` for a see-through render. |
| `ground <pattern> <colours> [speed <n>] [grain <%>] [beat <n>] [seed <n>]` | A moving ground (below). |

### Moving grounds

`ground <pattern> <top> [<bottom>] [<moving colours…>]`: the gradient (one or two colours), then up to three colours that move (left out, tones of the gradient). It is drawn from the clock, a scene's ground on the scene's and the film's on the film's, so every render of a moment is the same.

| Pattern | Looks like |
| --- | --- |
| `drift` | soft fields of colour wandering slowly |
| `aurora` | wide bands of light sweeping across |
| `breathe` | glows that swell and settle |
| `orbit` | three glows circling the middle, each at its own pace |
| `sweep` | a band of light crossing every few seconds |
| `bokeh` | soft discs of light rising in depth |
| `grid` | a floor of lines in perspective, flowing toward the eye |
| `mesh` | four colours melting into each other (a GPU shader) |
| `silk` | slow folds of colour, like light through silk (a GPU shader) |
| `ribbons` | silk ribbons waving through the frame |
| `rays` | beams fanning down from above, turning slowly |
| `studio` | a seamless studio sweep: the wall (top) curving into the floor (bottom), a white key light drifting across; the room's colours, not the brand's |
| `horizon` | the lit edge of a planet curving across the frame |
| `edge` | a fine dot grid, one edge glowing as if lit from off frame |
| `corners` | two corners glowing softly, the middle clean |
| `tiles` | faint glass tiles, a few lighting in a slow wave |
| `split` | a block of colour down one side, the rest the gradient |
| `bloom` | a small glowing orb on the dark gradient that blooms, at its `at`, over its `for` (0.9s), until its own gradient (the moving colours, the first at its heart) fills the frame: from a dark act into a light one |
| `sky` | a saturated sky with soft, slow clouds of the moving colours drifting across it at their own heights and paces |
| `frost` | pale colours blurred under frosted glass, barely moving, with the glass's fine speckle |
| `set` | a small built set, lit softly from the upper left: the wall (the gradient's top) meets a floor (its bottom); an arch stands behind the middle, a sphere to its left and a round plinth under where the phone stands, each shaded as a solid from the moving colours (its body, its shade, its light), swaying very slowly |
| `stage` | a dark stage with a bright edge of light across its lower part (a white core on a glow of the first moving colour), its light rising into the gradient above and reflected, fainter, on the floor below: a stage the phone stands on |

`speed` (1, the pattern's own pace; grounds move slower than the app), `grain` (film grain, 0% to 100%), `beat` (a soft pulse of the first moving colour on every beat, at that tempo), `seed` (another variation of the discs, folds, tiles or clouds). A `bloom` also takes `at <time>` (when it blooms, on its ground's clock; left out, it stays a small orb) and `for <time>` (how long it takes, 0.9s); give it a dark gradient of two colours and three moving colours, as `ground bloom #0B0B0F #15151C #FFF6DC #FFD97A #F6F1E4 at 1s`. A plain `ground #F4F4F6` is still right whenever the app or the words carry the beat.

```
ground silk #0B1020 #1E1B4B #4338CA #DB2777 #22D3EE speed 0.6 grain 30%
ground studio #F4F4F6 #E3E3E8
ground corners #FFFFFF #F7F7FA #EC4899 #F59E0B
ground bloom #0B0B0F #15151C #FFF6DC #FFD97A #F6F1E4 at 1s for 0.9s
ground sky #E0A100 #F5C842 #FFF1C2 #FFE08A #FFFFFF
ground frost #F5F7FF #EEF1FA #BFDBFE #FBCFE8 #DDD6FE
ground set #F6EEDD #EADBB9 #FFD97A #C99A1E #FFF6DC
ground stage #0B1020 #1E1B4B #6D7CFF #3B3F9E #C7D2FE
```
| `camera` | The camera. Its lines are its keys. |
| `text "<words>"` | Words over the frame, placed from its centre. Any number of them, back to front. |
| `phone <screen>` | A phone, showing the kit's screen. At least one; several stand back to front. Its parts are indented under it. |

### Keys: `at <time> …`

A key line keys every property it names at that time, arriving along its `ease` (smooth when left out). **A property's first key holds back to the start**, and its last holds on to the end: `at 3.5s opacity 0%` alone is invisible from 0 s, so a phone that should show first and fade later needs `at 0s opacity 100%` too. The editor writes one line per time and ease, its properties in this order:

| Clause | Property | Value | Where |
| --- | --- | --- | --- |
| `x`, `y`, `z` | position (right, down, toward the viewer) | points: the frame's for words; the stage's for a phone, which the camera's `distance` scales (at 26 to 28, about half: two phones at `x ±235` stand side by side) | the phone, words, a preset's keys |
| `turn x`, `turn y`, `turn z` | rotation, about the layer's middle, applied x, then y, then z: `turn x` + tips the top edge away from the camera; `turn z` + rolls clockwise as seen (a phone at `turn z 90°` has its top edge to the right) | angle | the phone, words, parts, presets |
| `scale` | size | percent | |
| `opacity` | how much shows | percent | |
| `tint` | a colour washed over it | tint | |
| `blur` | a blur's sigma | points | |
| `corners` | corner radius (0 keeps its own) | points | parts; on the phone or words a warning says it does nothing |
| `turn` | the camera's turn about the phone (yaw) | angle | the camera |
| `tilt` | its tilt above the phone (pitch) | angle | the camera |
| `distance` | to what it looks at | world units | the camera |
| `fov` | its vertical field of view | angle | the camera |
| `aim x`, `aim y` | what it looks at: a larger `aim y` moves the phone down in the frame, a larger `aim x` moves it left | world units | the camera |
| `ease` | `smooth`, `cinematic`, `spring` or `linear` | | every key |

### Under `phone`

| Line | Means |
| --- | --- |
| `name "<name>"` | What the editor calls it (the screen's name when left out). |
| `hidden` | Not drawn, in the preview or the render. |
| `touches press\|fingertip\|ripple\|cursor\|none [colour <colour>] [label "<words>"]` | The mark drawn on this screen wherever a `tap` presses, a `touch` points or a seam presses through `ReelSeams`, under the camera so it moves with the phone. `press` (left out): a soft disc that presses in over the first fifth, then a ring that spreads as the finger lets go, 0.52 s. `fingertip`: a grey fingertip with a white rim, held for the press, gone 0.15 s after. `ripple`: a thin ring that opens and fades, 0.5 s. `none`: no mark. `colour` is the mark's (ink, #17181A, when left out); white reads on a dark screen. With `cursor`, `label` is a small pill of words the pointer carries just below its tip, in the kit's accent (`label "You"`: every press reads as the viewer's own). |
| `fan at <time> [for <time>] [spread <angle>]` | Its parts rise and fan out in depth like a hand of cards, each turned about a pivot far below the hand and a little after the last, then settle back: out over the first 35% of `for` (1.6s), held, back over the last 35%. `spread` is how wide the hand opens across them all (24°). |
| `deal in at <time> [for <time>] [each <time>]` | Its parts arrive from above the glass (420 points up, 60 back) and land in their slots one after another, `each` apart (0.18s), each over `for` (0.6s) with a small bounce; none shows before its turn (its slot shows what it leaves). |
| `explode at <time> [for <time>] [depth <n>]` | An exploded view: its parts separate into depth, each `depth` points (90) above the last, then come back together, out and back as a fan. Turn the phone (or the camera) to show the layers. |
| `wipe in [from left\|right] at <time> [for <time>]` | Its screen is wiped in across from one side over `for` (1.2s), behind a lit edge (a white line with a soft shade either side): over a phone standing in the same place showing the screen before (give this one `frame none`), it is before and after. |
| `carousel at <time> [for <time>] [radius <n>]` | Its parts leave their slots and circle round the middle of the phone on a tilted ring `radius` points out (300) once over `for` (4s), easing onto the ring over the first 15% and back into their slots over the last; on the far side of the ring a part passes under the phone's screen. |
| `wireframe at <time> [for <time>] [until <time>]` | Its screen dissolves into a blueprint over `for` (0.8s): a deep blue (#0B1020) in place of the screen, and the screen's own shapes (each box it paints, with its corners, and each line of its words) drawn as glowing outlines in the kit's accent (made light enough to read on the blue). From `until` the screen comes back the same way; left out, it stays a blueprint. How the app is built, then the app. |
| `frame phone\|none` | The phone's body round its screen. `none` shows the screen alone, its own corners, standing on a soft shadow (a wide faint shade and a closer one at its foot): a cleaner shot, or a web or tablet look. Left out, `phone`. |
| `focus dim` / `focus blur` | What the rest of the screen does while parts are lifted. Left out, it stays as it is (the default, and usually best). `dim` lays a 38% dark wash over it, which turns a light screen grey; `blur` softens it. Either covers what the parts leave in their slots too. |
| `at …` | A key (above). Its `opacity` fades the whole phone, its body with its screen and its lifted parts (a `rise in` on a phone brings in the phone, not a black slab round a fading screen); a crossfade between scenes still keeps one phone. |
| presets, actions | (below) |
| `part <Type> [#n]` | A widget of the screen detached as a part: the first of that type, or the nth. |

### Under `part`

| Line | Means |
| --- | --- |
| `id <id>` | Its id, written only when it is not `part-<n>` (its place among the parts, from 0). |
| `name "<name>"` | What the editor calls it (its type when left out). |
| `kind row\|card\|button\|text\|field\|photo` | What kind of widget it is, which picks its default look. |
| `hidden` | Not drawn. |
| `lift at <time>` | When it leaves the glass. The part has to be on the screen only from then: one the app builds later (a row as speech is heard, a chart once an answer comes) is looked for every frame until its lift, and a render fails naming it only when it is still missing at its lift. |
| `leave original\|ghost\|gap\|well\|skeleton` | What it leaves in its slot. Left out: its kind's default (rows and cards a ghost; buttons, text and fields the original; photos a gap), except that a part that moves off its slot (any `move` key with x, y or z not 0) never leaves its original, which would show it twice: it leaves a ghost (a photo a gap). `lsp --check` warns when `leave original` is written on a part that moves. What it leaves keeps the part's shape: a card's own corners, or for a part that draws no background of its own (a row of a list) its slot inside the corners of the card that holds it. Such a part lifts on a background of the colour it sat on, in that card's corners (else the kit's `liftRadius`). |
| `copies <n> at <time> [for <time>] [seed <n>]` | The part copies itself: `n` live copies pop in one after another over `for` (1.2s), scattered through the frame and its depth (a seed picks another scatter, 7), until they are a wall: many of one thing, made visible. The copies are drawn behind the part. |
| `becomes <part> at <time> [for <time>] [as morph\|flip\|drag]` | `as drag`: the pointer carries it: an open hand comes onto the part 0.4 s before `at`, closes on it, carries it there as a morph would (to another phone's part, a hand-off between phones), and opens and goes 0.4 s after it lands; pair it with `touches cursor` so the same pointer is the one pressing. `as flip`: the part turns over where it is (to edge on over the first half) and the other part is on its back (from edge on over the second), laid on the first's place at its width, where it stays: a code and who used it, before and after. A part of another phone of the scene works too: the part travels there through space and lands in that phone's place (a hand-off between phones); that phone's part comes in as it lands. Otherwise (`morph`): | The part becomes another part of its own phone (by its id) over `for` (0.8s, a camera operator's ease): it flies so its middle lands on the other's, sized evenly to the other's width (never stretched), and the two are seen through one rounded box that changes from the first part's size and corners to the other's while their contents crossfade through the middle of the way. The other part grows out of the first's place the same way (when exactly one part becomes it) and shows nothing before; its slot shows what it leaves (a soft ghost for a card or row) while it arrives. Several parts becoming one fly into it and fade, and it comes in where it is: rows folding into their total. Both are off the glass from when it starts. The script warns when no part of the phone has that id. |
| `alone at <time> [for <time>] [until <time>] [place slot\|centre]` | The part goes on alone: from `at`, over `for` (0.6s), everything else of its phone fades: the body first (in the first 45% of the way, so the screen fades over the ground, not over the black glass), the screen with what parts leave and their marks, and its other parts. The part stays, on a wide soft shadow of its own close under it. From `until` the rest comes back over the same length (the screen first, then the body). `place centre` glides it to the middle of the screen as the rest goes (and back to its slot as it returns). A part that goes alone before its `lift at` leaves the glass then. |
| `step in [from top\|bottom\|left\|right] at <time> [for <time>] [until <time>]` | The part steps in over its screen: it waits 1,200 points off its slot toward that edge of the frame (top, left out), past the frame whatever the camera does, and arrives in its slot over `for` (0.6s) on an ease with no jolt at either end, standing 24 points over the screen; from `until` it goes back the way it came. It is off the glass from the scene's start (its slot shows what it leaves). On a `hidden` phone laid where another stands, it steps in over that phone's screen: an alert, a reminder, a suggestion arriving. |
| `converge on <part> at <time> [for <time>]` | The part converges on a hub (another part of the scene, on any phone, by id): it waits 1,200 points off the frame beyond the hub and flies in over `for` (0.8s) to settle in a ring round it, at 0.55 of its size, 30 points over it. The parts converging on one hub share the ring between them, in the order of their ids, starting at the upper right; put them on `hidden` phones and give the hub `alone … place centre`. It is off the glass from the scene's start. Everything in one place. |
| `flows into <layer> at <time> [for <time>]` | The part flows into words or a logo over the frame (by id; the app's mark): over `for` (0.8s) it travels onto the layer's middle, shrinking to an eighth of its width, and fades over the last fifth of the way; a dashed line of the accent runs from it to the layer while it goes (drawn when the part is on the phone that draws the words). What goes into the app. |
| `flows out of <layer> at <time> [for <time>]` | The other way: the part waits in the layer, small, and grows out of it to its own place over `for` (0.8s) along a dashed line. What comes out of the app. Off the glass from the scene's start. |
| `label "<words>" at <time> [place above\|below\|left\|right]` | A small label pops onto the part at its time (a dark pill of white words, with a small spring) and moves with it from then on, overlapping its top edge at its left (above, left out), its bottom edge, or its side: naming it, or what it asks of you. |
| `shadow <percent>` | How dark its shadow gets (18%). |
| `ghost <percent> [blur <n>] [saturation <percent>] [patch <colour>]` | How a ghost looks. |
| `at <time> move <x y z> [bend <x y z>] [in <x y z>] [out <x y z>] [ease …]` | A key of its path: x and y from its slot, z above the glass. `bend` is a smooth handle (it leaves along it and arrives along its opposite); `in` and `out` set the two sides apart. Without `ease`, the path keeps its own even timing. Path keys go in time order. |
| `at <time> turn … scale … …` | A key of its turns and look. Turns and look go on their own line, not with `move`. |
| presets, actions | (below) |

The editor writes a part's `at` lines in time order, a path key first when both fall at once.

### Under `camera`

Its key lines (above), and:

| Line | Means |
| --- | --- |
| `into screen\|<phone>\|<part> at <time> for <time> [to fill\|fit] [ease …]` | Each move starts from wherever the moves before it left the camera, so a run of them is one flight (fly · one take). Into a phone (by its id: `phone`, `phone-1`): the camera faces that phone whole, its body and some room round it, fitted to the frame; several phones placed along a path and a move into each is a flight from one to the next. Into a part (by its id): the camera turns to face the part straight on, from as close as makes it fill (or fit) the frame, the phone staying as it is; cut there and come `out of` a part of the next scene for a match cut. Into the `screen`: the camera goes into the first phone's screen: from its keyed pose to one looking straight at the glass (following the phone's turns about x and y, its place and size), as close as makes the screen fill the frame (`fill`, left out: it covers the frame, cut at top and bottom in a tall one) or show whole (`fit`). The phone's body goes over the second half of the way; with `fill` the screen's corners square off as it arrives, so once in the frame is the app itself. While in, the camera's keys wait. `ease` is `cinematic` when left out. |
| `out of screen\|<part> at <time> for <time> [ease …]` | Back out to the keys (from facing the part, for a part), the body coming back over the first half of the way, the screen leaving the frame as the way in left it. |

The moves are kept in time order; a phone turned about z keeps that turn on screen (an orbiting camera cannot roll).

| Line | Means |
| --- | --- |
| `focus on <layer> at <time> [for <time>] [blur <n>] [ease …]` | The lens focuses on a layer (`phone`, `part-0`, `text-1`): from then on what is nearer or further than it goes soft by how far it is, a blur of `blur` points (10) at half a phone's height (4 world units) off the focal plane, twice that at most. A later `focus on` racks the focal plane from one layer to the other over `for` (0.6s, `cinematic` when no ease is given); the first one brings the blur in over its `for`. Words over the frame stand on the plane the camera looks at, moved toward it by their `z`. The phone's body is softened with its screen; the ground never is. The focus works within one phone and the words: in a scene of several phones, only the phone holding the layer goes soft. |
| `focus off at <time> [for <time>] [ease …]` | The lens lets go: everything comes sharp over `for`. |
| `dolly to <angle> at <time> for <time> [ease …]` | A dolly zoom: from where the keys have the camera as it starts, the field of view goes to the angle while the distance changes so the frame keeps its size where the camera looks: wider moves in and stretches the perspective, narrower moves out and flattens it. It holds once done (the keys' own distance and field of view wait). Once a film, at most. |
| `follow <part> at <time> [until <time>]` | The camera's aim follows a part as it moves (where it meets the glass's plane, along the way the camera looks), coming onto it over 0.4s and off it as smoothly from `until`; the camera's turn, tilt and distance stay its keys'. |

### Under `text`

| Line | Means |
| --- | --- |
| `id <id>`, `name "<name>"` | As for a part (`text-<n>`; the words in curly quotes). |
| `size <n>`, `weight <n>`, `colour <colour>` | The type: size in the frame's points (the frame is 540 wide), weight 100 to 900, colour. |
| `font headline\|body\|"<family>"` | The face. `headline` (left out) and `body` are the app's own faces, from its kit (`ReelKit.type`: Khumio's are Gabarito and Plus Jakarta Sans); anything else is a font family by name, in quotes. A kit with no type sets words in BlaqReel's bundled Anton. |
| `shows from <time> [to <time>]` | When the words are on screen. |
| `reveal word\|letter\|type\|mask\|spoken\|drop\|turn\|roll\|impact\|lead\|cloud\|loader\|light\|none [at <time>] [each <time>]` | How the words arrive. `word`: a word at a time, each rising a little out of a blur. `letter`: the same, a letter at a time. `type`: typed behind a caret at a person's pace (keys `each` apart on average, uneven but the same every render, a longer pause after a space, a comma, a full stop; the caret solid while typing, then blinking, then gone). `mask`: each word rising from behind its line. `spoken`: all faint, each word lighting in turn. `drop`: each letter falling into place with a small landing. `turn`: each word turning up into place in 3D on its own baseline. `cloud`: the line's lines (each a word or a phrase: `"Bills\nBudgets\nGoals"`) hang in depth round the middle, and the cloud flies by: each comes from far off and soft, `each` apart (0.45 s), is sharp as it passes the middle and goes on past the camera, 1.6 s each; the last one stays. `loader`: small squares of the accent bounce in a row like a loader for 0.9 s, then each flies into its letter's place and becomes it, a letter `each` (0.03 s) after the last. `light`: a point of the accent's light falls from above for half a second; where it lands the words open outward from it, the nearest first, each coming out of the light. A light leads in once a film: the script warns at a second one. `impact`: the whole line lands at once, from 1.7 times its size springing down to it over 0.45 s, and one thin ring of the accent spreads from it once and fades (1 s); the moment a film turns. `lead`: the accent words lead: they arrive first, 2.6 times their size and soft, in the middle of the line, hold, then shrink into their place in it from 0.8 s over 0.7 s, and the rest of the words build round them a word at a time (`each` apart, 0.1 s) once they have mostly shrunk. `at` is when it starts (when the words come on, left out); `each` the time between units (the reveal's own, left out: 0.12 s a word, 0.035 s a letter, 0.075 s a key). |
| `accent <colour> [to <colour>]` | The colour of the words in `{braces}`: `text "See {who paid} what"`. Left out, the kit's accent. With `to`, a gradient across the accent words. |
| `emphasis box\|underline\|glow\|sheen\|frame [at <time>]` | What marks the accent words: a box wiping in behind them (the words turn white on a deep box, dark on a light one), a pen stroke drawing itself under them, a soft glow that swells once, a band of light passing across, or a thin outline in the accent drawing itself round them from the top left, clockwise (0.7 s). `at` is when it plays (once the accent words are in, left out). |
| `swap each <time> [at <time>] [then loop\|stay]` | Words in a slot `{Collect\|Organize\|Prioritize}` swap in place: the old word goes up into a blur, the new one comes up out of it, and the words round it glide to their new places over half a second. `each` is how long each word stays (1.2 s); `at` when the first swap happens (one `each` after the words are in, left out). After the last word, `then loop` (left out) goes round them again; `then stay` stays on the last: right when each word is shown in turn by its own beat, so the line ends on the last one. |
| `stretch "<letter>" to <n> [at <time>] [for <time>]` | One letter repeats and its word grows longer, the line gliding wider round it: a joke in the type. The letter's first place in the words (outside a held part) is the one that repeats, until there are `n` of it, over `for` (0.8s) on an ease that slows as it lands; each new letter opens in the word as what follows it slides on. `at` is when it starts (once the words have arrived, left out). The script warns when the words have no such letter. |
| `count to <n> [from <n>] [as "<format>"] at <time> for <time>` | On words, a count counts their figure: the one in the first accent words (or, with none, the first figure in the line) shows `from` (0) until `at`, then counts to `n` over `for`, written as `as` says (`"R#,##0"`, `"#%"`) or as the figure is written, in figures of one width so the line holds still. With `emphasis frame` and the figure in braces, a phrase in a drawn frame; with `reveal lead`, a number that leads. |
| `callout <layer> at <time> [for <time>]` | A thin dashed line in the accent draws from the words to the layer they name (a part, by id, wherever it is drawn, on its screen or off it; the phone the words are drawn with, `phone`; other words), from the words' edge that faces it to its edge that faces them, over `for` (0.5s), and a dot lands at its end; both hold together. Both ends are found where they are drawn, so the line follows a part turned in 3D or words that move. The script warns when no layer has that id. |
| `push <n>` | While the words show, the scene's phones move down `n` points (up, negative) to make room, easing there over 0.5s as the words come on and back over 0.5s after their `to`: words and product as one composition. |
| `behind` | The words are drawn behind the phone and its parts, over the ground: a huge word the app stands in front of. With a `focus on` a part and a negative `z`, it goes soft like a watermark. On a film's `title`, behind every scene. |
| `hidden`, `at …`, presets, actions | As for the phone. |

**A logo.** `logo <name>` (under a scene, in place of `text "<words>"`) draws one of the kit's logos (`ReelKit.logos`, `mark`, `wordmark`) where words would be, with all of a text's lines: `size` is its height in points, `colour` its colour, and `shows`, keys, presets, `behind` and `push` as for words. `appear bloom|echo|pieces [at <time>]` is how it arrives (when it comes on, left out): `bloom`, a soft light in the accent opens behind it, flares and settles as it scales in (1.2s); `echo`, copies of it in the accent spread outward behind it and fade, like ripples, as it springs in (1.4s); `pieces`, its quarters fly in from the frame's edges, far too big, and close into the mark (1s); `from <layer>`, it grows out of another layer of the scene (an icon, words or a part, by id: `appear from text-0 at 0.85s`), from that layer's middle at its height to its own place and size over 0.8 s, showing over the first third: a check that becomes the mark. Give the layer it grows from a `shows … to` that ends as the logo comes on.

`dock into <part> at <time> [for <time>]` (on a logo) is the other way: the logo flies and shrinks onto a part of the app's screen (its own mark or logotype there, by id) over `for` (0.8s), at that part's middle and height, and fades over the last fifth as the part takes over. Start close on where the part will be and pull the camera out after, so the app builds out round the mark. A mark drawn to its box's edges hides the colour it sits on: give the part `ghost … patch <colour>` with its screen's colour.

**Icons, a clock, a curve.** Three more lines draw in place of words, each with all of a text's lines (`size`, `colour`, `accent`, `shows`, keys, presets):

| Line | Means |
| --- | --- |
| `icon <name> [<name> …]` | The app's own icons (`ReelKit.icons`: the kit's, never a stock set), `size` points tall in its `colour`; several stand in a row, 0.45 of a size apart. An icon the kit lacks draws nothing. |
| `working at <time> for <time>` (on an icon) | An arc of the accent turns round it on a faint ring, a turn and a half a second, fading in and out over 0.2 s: a loader at work. |
| `light at <time> each <time>` (on icons) | They sit dim (a third of their strength) until their turn; at its turn each lights in the accent with a small pop and goes back to its own colour as the next lights; the last stays lit. Pair it with a swap (`{Say it\|Snap it}` with `swap each` the same) so each lights as the line names it. |
| `clock` | A clock face, `size` points across, in its `colour`: twelve ticks, its hands at ten past ten, a faint ring round it. |
| `run at <time> for <time> [turns <n>]` (on a clock) | Its minute hand races round `n` times (12), the hour hand a twelfth as fast, easing in and out, while the ring fills with the accent: time passing. |
| `curve "<label>\|<label>…"` | A thick line in the accent rising across the frame (0.86 of its width, 0.55 of that tall) on a gentle S through a point a label, the points evenly along it, each label above its point in the words' type, `size` and `colour`. |
| `draw at <time> for <time>` (on a curve) | The line draws itself across, on an ease with no jolt at either end, and each point and its label pop on as the line reaches it. Left out, the curve is drawn whole. |
| `ribbon` | A thick ribbon of the accent (`size` 0.6 its thickness) weaving across the frame on a slow wave, under the words and over the phone. |
| `into <part> at <time> [for <time>]` (on a ribbon) | It straightens and narrows onto a part of the scene (by id: a progress bar, a meter) over `for` (0.8s), arriving at the part's own height along its length, lies on it for 0.2 s and fades into it over 0.4 s: an abstract line that becomes the product. |

The script warns when `working` or `light` is on anything but an icon, `run` on anything but a clock, `draw` on anything but a curve, `into` on anything but a ribbon, `dock` on anything but a logo, and when the part `into` or `dock` names is not a part of the scene.

**A part in a sentence.** `[<part id>]` in the words holds that part in the line: `text "Share [part-0] one code"`. The words make room for it, the part's shape, 1.9 times the words' size tall, centred on the line, and the part is drawn there, flat in the frame whatever the camera does, moving with the words' place and size. It is a unit of the reveal (it comes in with its turn, rising out of a blur), and it does not take the words' opacity: when the words fade, it stays. Once the words' `to` has passed it glides on to its own place (its slot, its keys) over 0.7 s, so a beat can go from a sentence to the part alone (with the phone `hidden`) or back into its screen. It is off the glass from when the words come on. The part must be on the phone drawn last (the one that draws the words); a line holds each part once. `\[` is a bracket. Swaps glide it with the words; a rolling list holds no parts.

The words are laid out once, as the font sets them (kerning, ligatures, wrapping and alignment are the font's), and every unit moves from that layout: at rest a line is exactly plain text, to the pixel, and a unit lands exactly where the whole line puts it (`test/kinetic_text_test.dart` checks both). `\{` is a brace.

### Presets

| Line | Means |
| --- | --- |
| `rise in`, `fade out`, `pop`, `slide`, `fly in`, `lift off`, `blur in`, `blur out`, `turn in`, `drop in` + `at <time> for <time>` | A saved preset dropped on the layer. `blur in` arrives large and out of focus and sharpens into place; `blur out` goes soft and fades; `turn in` turns in from the side (70° about y, 90 points right), edge first, and settles flat facing the camera; `drop in` falls from 1,100 points above, tipped back, and settles with a spring on its shadow (a phone arriving). |
| `preset "<name>" at <time> for <time>` | A preset of your own, by name. |
| indented `at <percent> …` | The preset's own keys on its own clock (0% is its start, 100% its end). They replace the saved ones. Moves, turns, blur and corners add to the layer's; scale and opacity multiply; a tint washes over. |
| indented `no keys` | All its keys were taken away. |

A preset that still has the saved keys is written by name alone.

### Actions

| Line | Means |
| --- | --- |
| `type "<words>" [into <seam>] [on "<widget>"] at <time> for <time>` | Words typed, a character at a time, into one of the host's seams (`speech` when left out). |
| `tap ["<widget>"] at <time> for <time>` | A press on a widget (by its exact words, then words that contain them, then its type; left out, the layer's own), down as the clip starts and up as it ends. It is hit-tested in the screen's own points, against the app's screen alone, so nothing drawn over the stage takes it and the app's own gesture code decides what it does. Its touch mark is drawn (see `touches`). |
| `touch ["<widget>"] at <time> for <time>` | A touch mark on a widget, found as a tap's is, without pressing it: the film shows a press the app is not asked to act on (a button whose press would leave the screen). |
| `scroll ["<list>"] by <points> at <time> for <time>` | A list moved by that many points (down is positive). |
| `drag ["<widget>"] [right <points>] [down <points>] at <time> for <time>` | A press on a widget, moved and let go through the app's own gestures: still for the first fifth (a long press has its moment), moving on a smooth ease, let go at the end. |

#### Pointing at the action

Drawn on the phone's screen, under the camera, each in the kit's accent (deepened, or lifted, until it reads on what is behind it: a pale yellow marks a white screen in amber). A widget is named as for a tap: by its words, then words that contain them, then its type. Named by its words, a check, a pulse or a pill is about the button that holds them. A widget in a list that sits under the status bar or the tab bar, or below the screen, is scrolled to the middle of the screen as its mark starts (0.45 s, smooth), so the mark lands on it.

| Line | Means |
| --- | --- |
| `point ["<widget>"] [as ring\|brackets\|spot] at <time> for <time>` | A ring closing on the widget (left out), corner brackets sliding in, or a spotlight; the rest of the screen dims (hard for a spot). |
| `count ["<widget>"] to <n> [from <n>] [as "<format>"] [on <colour>] at <time> for <time>` | The figure in the widget counts from `from` (0) to `to` over the clip, in the widget's own type, on a plate of the colour behind it (or `on`). `as` is how it is written (`"R#,##0.00"`, `"#%"`); left out, the widget's own way (`R1,028.50` gives a prefix, grouping and two decimals). |
| `badge ["<widget>"] to <n> [from <n>] at <time> for <time>` | A round badge pops onto the widget's top right and climbs from `from` (1) to `to` (99+ past 99). |
| `pill "<words>" [on "<widget>"] [place above\|below\|left\|right] at <time> for <time>` | A pill pops beside the widget to say what happened. |
| `tip "<words>" [on "<widget>"] [place …] at <time> for <time>` | A tooltip names the widget, its arrow pointing at it. |
| `mark "<words on the screen>" [on "<widget>"] at <time> for <time>` | A highlighter stroke runs across those words, left to right, line by line. |
| `scan ["<widget>"] at <time> for <time>` | A line of light sweeps down the widget as the app reads it, washing what it has read. |
| `check ["<widget>"] at <time> for <time>` | A ring draws itself, fills, and a tick draws in it: over a small widget, at a wide one's right end. |
| `pulse ["<widget>"] at <time> for <time>` | Rings spread from the widget's own outline: live, syncing, listening. |
| `burst ["<widget>"] at <time> for <time>` | A celebration: pieces of colour (the kit's accent, its ink, white and the accent's opposite) are thrown up and out from the widget, fall under gravity, turn as they go, spill past the phone and fade over the last third of the clip. Once a film, on its one true completion: the script warns at a second. Off in calm films. |
| `clip <name> at <time> for <time> [from <time>] [speed <n>] [as fill\|frame]` | A device clip: a recording of the real app (`dart run blaq_reel clip record <name>` from a flow, or `clip import <video>`, kept in `app_reels/out/clips/<name>/`) plays over the phone's screen from `at` to its end, `from` that far into the recording, at `speed` (1), filling the screen (`fill`) or whole on black (`frame`), masked to the screen's corners and under the marks: for what no seam can drive (a camera, a map, a system sheet). Its frames are decoded before each frame of a render is captured. A clip not recorded yet draws nothing and says what to run. |
| `select "<words on the screen>" [on "<widget>"] at <time> for <time>` | A selection grows across those words, left to right over the clip, line by line (the accent at 28%), with a handle at each end (a stem and a round knob, as a phone draws them); it holds a second after and lets go. With `touches cursor`, the text cursor drags across them, pressed. |
| `redact "<words on the screen>" [on "<widget>"] at <time> for <time>` | Bars (the ink on a light screen, near white on a dark one) sweep across every place those words show, one a little after another, top to bottom, hold while the app changes what is under them (a seam's action in the same clip), and sweep off to the right over the last 0.3 s, showing what is there now. A paragraph that held the words stays barred when its words change. |
| `wave ["<widget>"] [place above\|below\|left\|right] at <time> for <time>` | A voice message plays beside the widget (above, left out): a dark bubble with a play button in the accent and a wave of bars, moving while it plays and filling with the accent from left to right over the clip; it holds a moment after and fades. Pair it with a `type` into the same field: the message is heard and the app writes it. |
| `timer ["<widget>"] [place …] at <time> for <time>` | A pill in the accent on the widget's top right corner (or beside it, with `place`) counting the clip's own time, `0:00.0` up, a dot beating while it runs; it holds at the end a moment, then fades. It counts the action's real seconds in the film. |
| `hover ["<widget>"] at <time> for <time>` | The pointer rests on the widget (with `touches cursor`, it glides there and does not press) and it rises a little: a soft shadow spreads under it, a light wash and a thin accent edge lift it, settling back as the clip ends. A run of them is a pointer touring a row. |
| `glow ["<widget>"] at <time> for <time>` | A soft light fills the widget from its middle out to its edges over the first half of the clip and fades, a thin accent edge round it: a press answered. Pair it with a `tap` (or a `touch`, for a press the app must not act on) at the same time; named by its words, it is about the button that holds them. |
| `orbit ["<widget>"] at <time> for <time>` | A streak of light rings the widget once, like a ring round a planet on a tilted ellipse: behind it, then in front, a faint trace of the ring while it runs, and as it ends the widget's edge lit, fading over a second. On a part, it rings the part itself wherever it has gone, its far half just behind the part and its near half just in front, both moving with it. The light is the kit's accent, deepened until it reads on what is behind. |

`touches cursor` on a phone draws a pointer instead of a touch mark: it enters from the lower right, glides into each tap, touch, drag, hover, select and `type … on "<widget>"` in time (0.6 s at most), a select drawn as the text cursor dragging from the start of its words to their end, and takes its true shape from what it is over: the arrow, a pointing finger on what can be pressed, an open hand on what can be dragged (closed while it drags), a text cursor in a field.

A `text` with `reveal roll` is a rolling list: each line an item on a drum turning past, the middle line sharp, a little larger and in the accent, the others curving away, softer and fainter. Each line holds, then the drum glides on (`each`, 1.5 s a line).

## Problems

The parser places every problem on the words it is about, says it plainly, and offers a quick fix where it can guess what was meant:

- `Unknown ease “smoth”. Did you mean smooth?` (fix: change to smooth)
- `Unknown “leav” in a part. Did you mean leave?`
- `Unknown look “nothing”: write one of original, ghost, gap, well or skeleton.`
- `Write the time with its unit: 2s.` (fix: add the s) · `Write it as a percent: 40%.` · `Put the words in quotes: "x".`
- `“turn” goes on: turn x, turn y or turn z.` · `“lift” goes on: lift at or lift off.`
- `“x” is set twice on this line.` · `There is a “fps” line here already (line 2).`
- `The path's keys go in time order: …` · `“bend” bends the path, so it goes on a line with move.`
- `A scene needs its phone: …` · `Two layers have the id “same” …`
- Warnings, which do not stop the scene being read: a key after the scene ends; corners on the phone or on words; `leave original` on a part that moves off its slot; a figure's play on another kind of layer (`working` on words); a `stretch` of a letter the words do not have; a `callout` to an id no layer has; a `converge on` that names no part, or a `flows into` or `flows out of` that names no words or logo; an `into` or `dock` that names no part; `appear from` with no layer; a second `reveal light` in a film; a wipe `from` that names nothing in the scene before.
- The variety rules the script can see (`skill/blaq-reel/TECHNIQUES.md` → Variety), as warnings: a second dolly zoom in a film, a second `burst` in a film. Repeated joins and one way of revealing words are not warned about: a film keeps one reveal language and carries most of its changes.

## Tools

- **The Mac editor's Script pane** (Canvas | Split | Script in the top bar) colours the words, underlines problems (red for an error, amber for a warning) with the message under the line and **Quick fix ⏎** (or ⌘.), and offers autocomplete as you type (⌃Space to ask): what can start a line, the clauses still open, and the words a value allows, each with its help. A pause of about a fifth of a second after typing, and the scene follows. A drag on the canvas rewrites the lines it touches and lights them. Clicking a line selects its layer, key, preset or clip; selecting elsewhere finds the line. One undo history covers both.
- **The language server**, `dart run blaq_reel lsp` from the app's folder: pure Dart, LSP over stdio, with full-text sync, `publishDiagnostics`, `completion`, `hover` and `codeAction` (the quick fixes). `--check <file.reel> …` prints the problems and exits 1 on an error.
- **VS Code**: `editors/vscode/` in the BlaqReel repository. Run `npm install` there, then **Developer: Install Extension from Location…** and pick that folder. It colours `.reel` files with a grammar written from the schema (`dart run tool/vscode_grammar.dart` in `blaq_reel/` writes it again; a test fails when it is out of date) and starts the language server in the nearest folder above the file that has a `pubspec.yaml`. Settings: `blaqreel.server.command`, `blaqreel.server.args`, `blaqreel.server.cwd`.

## Round trips

Writing a scene and reading it back gives the very same scene, and canonical text reads and writes back unchanged. `test/scene_script_test.dart` checks both for Say it and for 400 random scenes that use every field, comparing the scenes' JSON and everything `evaluate` gives at several moments to the last bit. The random scenes and films carry sound, notes, an export and faces too, and `test/slots_test.dart` covers those lines: the full example above, their problems, autocomplete, the language server, the film's clock and the editor's read-only views. `test/script_test.dart` covers the grammar, the problems, autocomplete, hover and notes; `test/lsp_test.dart` covers the language server, both in process and as `dart run blaq_reel lsp`.
