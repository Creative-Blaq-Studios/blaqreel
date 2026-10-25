# The studio

```bash
dart run blaq_reel studio [<reel>]     # http://localhost:4455
```

| Option | Default | |
| --- | --- | --- |
| `--format`, `-f` | the reel's | the format to preview |
| `--port` | 4455 | |
| `--[no-]watch` | on | render again when a file under `app_reels/` or `lib/` changes |
| `--[no-]open` | on | open the browser |
| `--old-editor` | off | serve the hand-written editor at `/` (it is always at `/old`) |

**The editor** (`/`) is the studio: a React app (`blaq_reel/editor/`,
built into `blaq_reel/lib/editor/`, so an app needs no Node). The
hand-written editor it replaces is still at `/old`, and at `/` with
`--old-editor`. Every edit shows in the live preview as you make it, saves
itself a moment later, and undoes with ⌘Z (⇧⌘Z redoes); a drag of any
kind is one undo step.

- **Left**, a library: Screens, Script (every line, its anchors marked and
  the drafter's notes on it; drag a line's grip to move it), Looks (all 24
  as moving thumbnails, with **Real frames**: the playhead's moment in each
  look, drawn by the renderer), Motion (add any action on the anchor at the
  playhead; borrow a look's camera or transition), Text styles, Voices,
  Audio, Media (the app's logos and your pictures, what is over the reel,
  hero and device clips with Draft, Record and Play), and AI.
- **Screens** is everything in the app. On top, what the kit stages:
  click one to put the selected line or scene on it, or to go to it.
  Below, the rest of `app_reels/inventory.json`, searched and filtered by
  kind: tick some and **Stage with Claude** puts them in the kit with the
  demo state each needs; **Ask Claude to find it**, **Read the app again**
  and **Draw the screens again** do what they say.
- **Middle**, the preview in 16:9, 9:16, 1:1 or 4:5 with a safe zone.
  **Live** is the real reel drawn in the page: the studio builds the app's
  `app_reels/live.dart` for the web and shows its own screens, the look
  and every move as you play and edit. **Rendered** shows the renderer's
  own frame at the playhead instead, as a check, with **Render line** and
  **Render all** to watch it moving. Paused, the intro's words and logo,
  the end card's line, address and logo, the spoken words and every
  picture are outlined: click one to edit it, drag it to move it in this
  format, drag its corner to size it. **Parts** (P) turns the screen into a
  stage of its widgets, cards down to chips, buttons and lines of text:
  click one to pick it, Shift-click to pick more, drag to place where it
  moves to, drag the corner to size it, nudge with the arrow keys. Each
  picked part is a `move` on one word of the line, with its own timing;
  the inspector arranges them (Lift, Spread, Fan, Pop, Zoom, Stack, with a
  stagger), orders them front to back and sets each one's place, height,
  size, angles, delay and length. Right-click a part to lift, focus, tap
  or press it instead. Drag a logo or picture from Media
  onto the frame, or drop pictures from your computer: each lands where
  you let go, at the playhead, for three seconds.
- **Right**, the inspector for what is selected: the reel (arc, timing,
  voice, pace, take with **Voice the reel**, **Align a recording** and
  **Write the voice script**, look per format, sound, the background and
  the moving ground), a line (what it says, its anchors and their actions,
  screen, pause, chapter, text style, look, **Re-voice this line**), an
  action (kind, anchor, where it aims, and for a camera, lens, part or lift
  move every value and its timing as slider rows: drag anywhere, arrows
  step, double-click to type, a list is keyframes), a scene, a look band,
  the intro, the end card, the spoken words, a picture, the music and an
  effect. Colours are a picker with the app's own swatches; the
  background is a gradient of as many colours as you like.
- **Foot**, the timeline: **Video** (the look as bands, the scenes),
  **On top** (each line's words with the intro's pieces in orange, Media,
  Actions, and Motion, which opens into a row for the camera, the lens and
  each part that moves) and **Sound** (the take's waveform, the music's
  beats and bars, the effects). Drag a scene's right edge to hold its
  screen longer, a line's hatched end for the pause after it, an action
  onto another word in any line, a lift's ends, a motion's points (when it
  starts, arrives, lets go and is back), a picture in time or by its ends.
  Click the chip between scenes to pick how the next comes in; it plays at
  once. Right-click a scene, a line, an action or a look band for its
  menu. ⌘-scroll zooms; **Fit** puts the reel across the width.
- **Top**: the reel picker (with New and Rename), the language and hook
  switcher with **Translate…**, what the studio is doing, the Claude Code
  panel, **Renders**, and **Render** (formats, quality, 4K, loudness,
  chapters, poster image, loop). The panels size by dragging their gaps.

**AI → Draft the script** drafts a narrated script with your own Claude
Code from a brief: what it shows, the arc, the length, the tone. The draft
replaces the script as one undoable change, and any problems sit on the
lines they concern until fixed. **AI → Write the intro** writes up to
three hook lines before the voice.

| Key | In the editor |
| --- | --- |
| Space | play, pause |
| ← → | one frame |
| ⇧ ← → | one second |
| `[` `]` | previous, next scene |
| S | a full-size still at the playhead |
| C | copy the time |
| R | Render: the video, in the formats you choose |
| P | Parts: the screen's named parts, to give a move |
| L | loop the scene |
| ⌫ | delete the selected action or line |
| Esc | select nothing: the reel |
| ⌘Z, ⇧⌘Z | undo, redo |

**Renders** (top right, or the reel menu → **Every render**) lists every
video in `app_reels/out/`, newest first, to watch, **Open**, **Reveal in
Finder**, and **Clean up…** (drafts, previews and stills; finished videos
stay). Whenever the studio asks Claude Code for something, it runs a
headless session on your own Claude Code in the app's folder, and a
**Claude Code** panel shows each step live.

The studio edits reels written as a script (`lines`), promos included (a
script with `"timing": "read"` and no voice). A spec written as `beats`
(a style pack's promo) is rendered from the terminal (`dart run blaq_reel
render <reel>`).
