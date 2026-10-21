# Step 3: the scene script, two ways with the canvas, and editor fixes

Date: 2026-10-21. Worktrees: BlaqReel `flutter-bridge` (`/Volumes/BlaqSSD/work/code/blaqreel-bridge`), Khumio `flutter-bridge` (`/Volumes/BlaqSSD/work/code/khumio-bridge`).

**Result: done.** These are the owner's Q9 choices, built:

- **The syntax:** plain words, indented, typed from one list of words.
- **The source of truth:** the `.reel` script is the project.

Every point on the "done when" list was met.

1. **`say_it.reel` exists and opens in the editor.**
   - It lives at `khumio/app_reels/shots/say_it.reel`, imported by the editor from `say_it.json`. A copy is in this folder.
   - It renders the same frames as the JSON. Five renders ran with one build. They fall into two groups, and each group is byte-identical on all 150 frames.
   - Each group holds both a `.json` render and a `.reel` render. So the file the scene is read from changes no byte. What flips between the groups is the renderer (see Problems).
2. **A scripted run with real input** (`script-tour.json`) showed each two-way link working:
   - Dragging the transcript on the canvas rewrote its line, `at 2.8s move -40 -110 170` → `at 2.8s move -122 -182 126 …`, and lit that line.
   - Typing `300` over `230` in the script moved the card. The stage changed, and its path's last key z became 300.
   - Typing `ease smoth` brought up a red underline under `smoth`, the message "Unknown ease “smoth”. Did you mean smooth?" and **Quick fix ⏎**. Clicking the fix made it `ease smooth`, and the scene took it.
   - Typing `leave ` opened autocomplete with the five looks: original, ghost, gap, well, skeleton. Clicking `ghost` wrote it, and the part took it.
3. **The LSP answers in a test**, in process and as `dart run blaq_reel lsp` over stdio. It handles `initialize`, the diagnostics published on open and on change, `completion` after `leave `, `hover` on `move`, the `codeAction` quick fix, and `shutdown`.
4. **The editor fixes work in the same run:**
   - **Viewport:** Fit, the wheel, a pinch and a pan, with the point under the pointer staying put to 2.5e-13 px.
   - **Tint row:** one swatch, its hex and a strength, written as `tint #FF6B00 40%`.
   - **Timeline:** zoom and scroll; snapping to a clip's end; shift-click and box select; several keys moved together.
5. **Pictures and checks:**
   - The pictures are in this folder, looked at over three review rounds.
   - 1,185 tests pass, 77 of them new.
   - `dart analyze` is clean on both packages.

Commits are at the end.

## The grammar

The same reference is kept for people and agents in `docs/scene-script.md`.

### An example

```
// The Say it shot: the transcript card lifts off the glass as the words arrive.
scene "say-it-lift" 5s
  size 1080×1920
  fps 30
  ground #E9ECF1 #CDD2DB

  camera
    at 0s turn -40° tilt 24° distance 30 fov 35° aim x 0 aim y 0.6 ease cinematic
    at 1.2s turn -22° tilt 8° distance 22.5 fov 35° aim x 0.15 aim y 0.9 ease cinematic

  text "Spend, say it, done."
    shows from 1s
    at 0s y -330
    rise in at 1s for 0.6s

  phone say-it-live
    focus blur
    part SayItTranscript
      kind card
      lift at 1.2s
      leave ghost
      at 1.2s move 0 0 0 out 0 -10 120
      at 2.8s move -40 -110 170 bend 70 -60 40 ease spring
      at 4.4s move 30 -200 230 in -40 30 -20
      lift off at 4.4s for 0.8s
      type "Fynbos Market R842 for groceries, …" at 1.8s for 1.8s
```

### How it is written

- **Indent:** two spaces for each step in. A tab, an odd indent, or a line indented under something that holds no lines is an error.
- **A line** starts with its words (`at`, `lift at`, `rise in`), then its own values, then any clauses (`ease smooth`, `turn x 45°`) in any order. The editor writes clauses in one fixed order.
- **Notes:** a line starting with `//` is a note. Nothing reads it. When the canvas rewrites the script, each note stays above the line it sat above (if that line goes, above the next one that stays).
- **Words in quotes:** `"…"`, with `\"`, `\\`, `\n` and `\t`.
- **Names** (a screen, a widget's type, an id, a seam) are written bare when they are letters, digits, `_`, `.` and `-`, else in quotes.
- **Defaults are left out.** A setting is written only when it is not its default: `shadow` (18%), `ghost` (28%, blur 1.5, saturation 15%), `lift at` (0s), `size` and `weight` of words (44, 800), `colour` (#111114), `shows` (all along), `focus` (unchanged), `ground` (#EDEFF3 #D5D9E1), a key's `ease` (smooth).

#### Values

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

Every number is kept to a millionth, as the JSON form keeps it, and written with no trailing zeros and no `-0`.

### The lines, block by block

#### The file

| Line | Means |
| --- | --- |
| `scene "<name>" <length>` | The scene: its name (its renders are named after it) and how long it runs. First, against the left edge, once. |

#### Under `scene`

| Line | Means |
| --- | --- |
| `size <w>×<h>` | The frame in pixels (1080×1920 when left out, but the editor always writes it). |
| `fps <n>` | Frames per second (30 when left out; always written). |
| `ground <colour> …` or `ground none` | The ground behind the phone, top to bottom; `none` for a see-through render. |
| `camera` | The camera. Its lines are its keys. |
| `text "<words>"` | Words over the frame, placed from its centre. Any number of them, back to front. |
| `phone <screen>` | The phone, showing the kit's screen. Required, once. Its parts are indented under it. |

#### Keys: `at <time> …`

A key line keys every property it names at that time, arriving along its `ease` (smooth when left out). The editor writes one line per time and ease, its properties in this order:

| Clause | Property | Value | Where |
| --- | --- | --- | --- |
| `x`, `y`, `z` | position (right, down, toward the viewer) | points | the phone, words, a preset's keys |
| `turn x`, `turn y`, `turn z` | rotation | angle | the phone, words, parts, presets |
| `scale` | size | percent | |
| `opacity` | how much shows | percent | |
| `tint` | a colour washed over it | tint | |
| `blur` | a blur's sigma | points | |
| `corners` | corner radius (0 keeps its own) | points | parts; on the phone or words a warning says it does nothing |
| `turn` | the camera's turn about the phone (yaw) | angle | the camera |
| `tilt` | its tilt above the phone (pitch) | angle | the camera |
| `distance` | to what it looks at | world units | the camera |
| `fov` | its vertical field of view | angle | the camera |
| `aim x`, `aim y` | what it looks at | world units | the camera |
| `ease` | `smooth`, `cinematic`, `spring` or `linear` | | every key |

#### Under `phone`

| Line | Means |
| --- | --- |
| `name "<name>"` | What the editor calls it (the screen's name when left out). |
| `hidden` | Not drawn, in the preview or the render. |
| `focus dim` / `focus blur` | What the rest of the screen does while parts are lifted. |
| `at …` | A key (above). |
| presets, actions | (below) |
| `part <Type> [#n]` | A widget of the screen detached as a part: the first of that type, or the nth. |

#### Under `part`

| Line | Means |
| --- | --- |
| `id <id>` | Its id, written only when it is not `part-<n>` (its place among the parts, from 0). |
| `name "<name>"` | What the editor calls it (its type when left out). |
| `kind row\|card\|button\|text\|field\|photo` | What kind of widget it is, which picks its default look. |
| `hidden` | Not drawn. |
| `lift at <time>` | When it leaves the glass. |
| `leave original\|ghost\|gap\|well\|skeleton` | What it leaves in its slot. Left out: its kind's default (rows and cards a ghost; buttons, text and fields the original; photos a gap). |
| `shadow <percent>` | How dark its shadow gets (18%). |
| `ghost <percent> [blur <n>] [saturation <percent>] [patch <colour>]` | How a ghost looks. |
| `at <time> move <x y z> [bend <x y z>] [in <x y z>] [out <x y z>] [ease …]` | A key of its path: x and y from its slot, z above the glass. `bend` is a smooth handle (it leaves along it and arrives along its opposite); `in` and `out` set the two sides apart. Without `ease`, the path keeps its own even timing. Path keys go in time order. |
| `at <time> turn … scale … …` | A key of its turns and look. Turns and look go on their own line, not with `move`. |
| presets, actions | (below) |

The editor writes a part's `at` lines in time order, a path key first when both fall at once.

#### Under `text`

| Line | Means |
| --- | --- |
| `id <id>`, `name "<name>"` | As for a part (`text-<n>`; the words in curly quotes). |
| `size <n>`, `weight <n>`, `colour <colour>` | The type: size in the frame's points (the frame is 540 wide), weight 100 to 900, colour. |
| `shows from <time> [to <time>]` | When the words are on screen. |
| `hidden`, `at …`, presets, actions | As for the phone. |

#### Presets

| Line | Means |
| --- | --- |
| `rise in`, `fade out`, `pop`, `slide`, `fly in`, `lift off` + `at <time> for <time>` | A saved preset dropped on the layer. |
| `preset "<name>" at <time> for <time>` | A preset of your own, by name. |
| indented `at <percent> …` | The preset's own keys on its own clock (0% is its start, 100% its end). They replace the saved ones. Moves, turns, blur and corners add to the layer's; scale and opacity multiply; a tint washes over. |
| indented `no keys` | All its keys were taken away. |

A preset that still has the saved keys is written by name alone.

#### Actions

| Line | Means |
| --- | --- |
| `type "<words>" [into <seam>] [on "<widget>"] at <time> for <time>` | Words typed, a character at a time, into one of the host's seams (`speech` when left out). |
| `tap ["<widget>"] at <time> for <time>` | A press on a widget (by its words or type; left out, the layer's own). |
| `scroll ["<list>"] by <points> at <time> for <time>` | A list moved by that many points (down is positive). |

### What the parser reports

The parser places every problem on the words it is about, says it plainly, and offers a quick fix where it can guess what was meant:

- `Unknown ease “smoth”. Did you mean smooth?` (fix: change to smooth)
- `Unknown “leav” in a part. Did you mean leave?`
- `Unknown look “nothing”: write one of original, ghost, gap, well or skeleton.`
- `Write the time with its unit: 2s.` (fix: add the s) · `Write it as a percent: 40%.` · `Put the words in quotes: "x".`
- `“turn” goes on: turn x, turn y or turn z.` · `“lift” goes on: lift at or lift off.`
- `“x” is set twice on this line.` · `There is a “fps” line here already (line 2).`
- `The path's keys go in time order: …` · `“bend” bends the path, so it goes on a line with move.`
- `A scene needs its phone: …` · `Two layers have the id “same” …`
- Warnings, which do not stop the scene being read: a key after the scene ends; corners on the phone or on words.


## The schema: one list of words

`ReelSchema` (`blaq_reel/lib/src/script/schema.dart`) is the whole grammar, as data:

| Piece | What it is |
| --- | --- |
| `BlockSchema` | A block (`root`, `scene`, `camera`, `phone`, `part`, `text`, `preset`) and the lines it may hold. |
| `LineForm` | A kind of line: its head words (`lift at`, `rise in`), its own values (`Slot`s), the clauses that may follow, its help, the block it opens, whether a block holds it once, and whether the writer puts a blank line before it. |
| `Clause` | A named part of a line (`ease smooth`, `turn x 45°`, `at 1.8s`): its words, its one value, whether it is required, and for a key line the `Prop` it keys. |
| `Slot` / `SlotKind` | A value: text, name, time, angle, percent, number, integer, colour, colours, size, match, a choice from a list, a vector, or a tint. |
| `Choice` | A word a choice allows, with its help (`ghost` · "a faded trace stays in the spot"). |

All of it is **built from the editor's registry**, not typed twice:

- the key clauses from `Prop` (each property gained `words`, `value` and `about`);
- the eases from `DocEase`;
- the looks from `LeaveBehind` (with `word`, so `softWell` is written `well`, as the approved mock-up shows);
- the kinds from `PartKind`;
- the focus from `ScreenFocus`;
- the actions from `ActionKind`;
- the preset lines from `Presets.all`.

Those enums and `DocKey` and the preset catalogue moved to pure Dart for this:

- `prop.dart`, `ease.dart`, `leave.dart`, `key.dart` and `preset_defs.dart` import no `dart:ui` or Flutter.
- Colours went to `color.dart`, the curves to `ease_curve.dart`, `GhostLook` to `ghost.dart`.
- `Prop.lerp` now mixes colours in integer maths, which gives the same values.

This is what lets the language server run under plain `dart`. The inspector reads the same `Prop`, so the Colour row became **Tint** there and in the script at once.

From the schema come:

- **the parser** (`parser.dart`): lines into a `ScriptDoc` of `ScriptLine`s by indent. Each line's form, values and value spans, the role of every word, what each line points at in the scene (`ScriptTarget`), and every problem with its place and, when it can guess, a `TextFix`.
- **the writer** (`writer.dart`): lines back to text in the schema's order.
- **autocomplete and hover** (`assist.dart`): the same line parser, run on the words before the cursor, reports what may come next.
- **the merge** (`merge.dart`): keeps notes when the canvas rewrites the script, and says which lines changed.
- **the VS Code grammar**: `tool/vscode_grammar.dart` writes it, and a test fails when it falls behind.

The scene side is `blaq_reel/lib/src/doc/scene_script.dart`:

- `sceneToLines` and `sceneFromLines`;
- `SceneDoc.toScript()` and `SceneDoc.fromScript()`;
- `SceneDoc.load` and `save` by file extension (a `.reel` save keeps the file's notes);
- `importSceneJson`, the JSON converter.

`package:blaq_reel/reel_script.dart` exports the pure part.

## The language server and VS Code

**The server.** `lib/src/script/lsp.dart` (`ReelLanguageServer`) and the CLI command `dart run blaq_reel lsp` (`lib/cli/lsp_command.dart`) are pure Dart. They speak JSON-RPC with Content-Length headers on stdin and stdout.

- **On open and on change** (full sync), it publishes diagnostics: severity 1 for an error and 2 for a warning, with ranges in UTF-16 units.
- **`textDocument/completion`** returns the suggestions with their help as `detail` and a `textEdit` over the word being typed. Space is a trigger character.
- **`textDocument/hover`** returns the word's help.
- **`textDocument/codeAction`** returns the quick fixes as `quickfix` edits.
- **`shutdown` and `exit`** end it cleanly.
- **`--check <files>`** prints the problems instead and exits 1 on an error.

`test/lsp_test.dart` runs one whole session twice: once in process, and once against the real `dart run blaq_reel lsp` process.

**VS Code** (`editors/vscode/`):

- `package.json` declares the `blaqreel` language for `.reel`, its grammar, and three settings: `blaqreel.server.command`, `.args` and `.cwd`.
- `language-configuration.json` sets `//` notes, quote pairs and the indent after a block line.
- `syntaxes/reel.tmLanguage.json` is the grammar, written from the schema. It colours keywords, list words, numbers and their units, quoted words, colours and notes.
- `extension.js` starts the server with `vscode-languageclient`. It runs `dart run blaq_reel lsp` in the nearest folder above the `.reel` file that has a `pubspec.yaml`, which is the app's folder where `blaq_reel` is a dependency.

To install: `cd editors/vscode && npm install`, then run **Developer: Install Extension from Location…** in VS Code and pick that folder.

## The Script pane

`lib/src/editor/studio/script_pane.dart`. The top bar has **Canvas | Split | Script**, and the editor opens in Split.

**How it reads and draws:**

- It is a code field over `EditableText`, with `TextSelectionGestureDetectorBuilder` for clicks and selections.
- Menlo 12.5 sits on a fixed line height, so the line-number gutter and the line highlights line up. The text scrolls sideways rather than wrap.
- Words are coloured by the role the parser gave them: keywords orange, list words butter, numbers blue, words in quotes mint, colours pink, names white, notes grey italic.

**Problems:**

- Errors get a red wavy underline, warnings an amber one, and the gutter gets a dot.
- On the caret's line, the message shows in a box under the line, with **Quick fix ⏎**. Enter on the word, ⌘. or a click takes the fix.
- The foot lists the problems; a click jumps to one.

**Autocomplete:**

- It opens after a space following a word, or while a word is typed; ⌃Space asks for it.
- ↑ and ↓ move through it, Enter or Tab takes one, and Esc closes it.
- Each suggestion shows its help. Taking a line's or a clause's words opens the next list.

**Typing into the scene:** after 220 ms without typing, the text is read. If it reads and says something new, the scene becomes what it says, as one undo step (`EditorController.editScript`). The text stays as typed. While it has an error, the scene stays as it was and the status names the problem.

**From the canvas:** every edit to the scene rewrites the script from the scene, keeping its notes (`syncScriptFromScene`). The caret keeps its line and column, and the changed lines light up butter and fade over 1.8 s.

**Lines and the selection:**

- Moving the caret to another line selects what that line is about: its layer, its key (the playhead goes there), its preset or its clip.
- Selecting on the canvas, in the layers or on the timeline lights the layer's line and the picked key's lines, and scrolls them into view.

**Undo:** ⌘Z and ⇧⌘Z in the pane go to the editor's one history, after flushing typing that is still waiting.

**Files:**

- Save writes the scene's script with its notes, in its one way.
- While the script has an error, Save keeps the text as typed and says so.
- Render refuses a script with an error.
- The file is checked once a second. A change on disk is read again when nothing is unsaved; otherwise the status says it changed.
- A `.reel` that does not exist yet is imported from the `.json` beside it.

## The editor fixes

1. **Viewport fit and zoom** (`viewport.dart`):
   - **Fit is the default.** The stage now fills the room between the tools and the zoom bar. It is drawn through a positioned, scaled box rather than `FittedBox`, so it can zoom.
   - **Zooming:** the mouse wheel and a trackpad pinch zoom about the pointer, and the point under it stays put. The bottom-left bar has −, the zoom (% of the frame's real size), + and Fit.
   - **Panning:** two fingers on a trackpad, the middle button, or a drag in the room outside the stage, while zoomed.
   - ⌥-wheel still moves the view camera nearer (step 2's wheel). The tools row gets two rows of room when the viewport is narrow (Split).
2. **The tint** (`inspector.dart`): the row reads **Tint**. It shows one swatch of the colour at its strength over a checkerboard (a red slash when none), the hex (or "none"), and a strength percent. The swatch opens a palette of eight colours and None. The label and diamond stay on the first line.
3. **The timeline** (`timeline.dart`):
   - **Zoom:** ⌘-scroll or a pinch about the pointer, or − ×n + Fit. At most, a frame is 28 points wide.
   - **Scroll:** sideways, by a sideways scroll, a shift-scroll or the bar under the ruler. The view follows the playhead while playing.
   - **The ruler's ticks** adapt down to single frames.
   - **Snapping:** dragging a key, a preset or a clip (either edge) snaps to:
     - other keys on any layer;
     - preset and clip edges;
     - the playhead and the scene's ends, within 8 points;
     - otherwise, the nearest whole frame.
   - **The snap shows** as a butter guide on the ruler and lanes, with "Snapped to the end of a Type clip · 3.60 s · hold ⌘ to drag freely". Holding ⌘ turns all snapping off.
   - **Several keys:** shift-click diamonds, or drag a box over empty lanes (shift adds to the pick). Dragging any picked diamond moves them all by the same time. They stop a frame short of keys that stay and of the scene's ends (`moveKeysBy`). Delete removes them all.
   - **Lanes clip to their box**, with room for a diamond only at the scene's ends.

## Results

### The scripted run

`BLAQ_REEL_SCRIPT_TOUR=<folder>` runs it from the built editor (`script_tour.dart`).

- **Input:** pointer presses, drags, middle-button drags, wheel events and trackpad pan-zoom events go through the gesture binding. Shift is held through `HardwareKeyboard`. Words are typed one character at a time as platform text-input edits, as step 2 typed.
- **Output:** a picture per step, and `script-tour.json`.

| # | Step | Found |
| --- | --- | --- |
| 01 | Open, Split | 17 lines, the script reads |
| 02 | Canvas, Fit | zoom 1 |
| 03 | 4 wheel steps up and a pinch at the card | ×3.32, then ×4.15; the card stayed under the pointer (2.5e-13 px) |
| 04 | Middle-button drag | pan (−10, 317) → (−170, 437) |
| — | Fit | zoom 1, pan 0 |
| 05 | Tint: swatch, orange, strength typed 40 | `at 2.8s tint #FF6B00 40%`, value 0x66FF6B00; undone twice |
| 06 | Drag the transcript at 2.8 s | `at 2.8s move -40 -110 170 …` → `-122 -182 126 …`, line 15 lit, the pane shows it |
| 07 | Click before `230`, three backspaces, type `300` | `at 4.4s move 30 -200 300 …`, the last key's z 300, 151,454 stage bytes changed |
| 08 | Type ` ease smoth` at the line's end | "Unknown ease “smoth”. Did you mean smooth?" at 16:51 on `smoth`, the box with Quick fix, the scene unchanged |
| 09 | Click Quick fix | `… ease smooth`, it reads, the key's ease smooth |
| 10 | New line, type `leave ` | the popup: original, ghost, gap, well, skeleton |
| 11 | Click `ghost` | `leave ghost`, the part leaves a ghost |
| 12 | Click the clip's line, then the camera key's | the clip picked; the camera key at 1.2 s picked, playhead 1.2 |
| — | Click the part in Layers | the script lights line 11, `part SayItTranscript` |
| 13 | Undo, Redo | `leave ghost` gone (the part back to its default), the pane matching; Redo brings it back |
| 14 | Timeline + twice, shift-scroll | ×2.3 |
| 15 | Drag the 2.8 s key to 3 points short of 3.6 s | snapped to "the end of a Type clip", 3.6 s |
| 16 | Shift-click two camera keys; a box over the transcript's first two keys | 2 picked (lines 7 and 8 lit in the script); then [1.2, 3.6] |
| 17 | Drag one of them 0.2 s | [1.2, 3.6, 4.4] → [1.4, 3.8, 4.4] |
| 18 | Save, Script mode | the file is the pane's text and reads as the scene |

`say_it-after-tour.reel` is the file the run saved.

### The render

`render/frame-diff.txt` lists five renders with one debug build, in order: json, reel, json, reel, json. Here is how many of the 150 frames match between each pair:

| | json | reel | json2 | reel2 | json3 |
| --- | --- | --- | --- | --- | --- |
| json | 150 | 0 | 0 | **150** | 150 |
| reel | 0 | 150 | **150** | 0 | 0 |

Every `.reel` render is byte-identical to a `.json` render.

### Tests

There are 77 new tests, all Given-When-Then:

- `test/script_test.dart` (41): canonical text for every kind of line; exact percents and alphas; each problem's message, place and fix; autocomplete in each context; hover; notes; what lines point at.
- `test/scene_script_test.dart` (9): Say it as words; the reel and the JSON identical at every frame to the last bit; 300 random scenes written and read back to the same scene and the same text; 100 more, from their JSON and from their script; `.reel` save and load; the import; notes kept; a mistake's error naming the file, the place and the fix.
- `test/editor_script_test.dart` (24): the two-way link, undo across both, lines and the selection, snapping, the group move, the zoom maths, saving and watching the file.
- `test/lsp_test.dart` (2): the server session, in process and over stdio.
- `test/vscode_grammar_test.dart` (1): the grammar file is the schema's.

The whole suite passes, 1,185 tests. `dart analyze` is clean on `blaq_reel` and on the Khumio workspace.

## Review rounds

I looked at the pictures over three rounds.

**Round 1** found five faults:

1. **The pane's text went stale after a canvas drag.** Picture 06 showed the line lit but the old numbers in it. The pane's caret maths called `lastIndexOf` with −1 when the caret was at 0, which throws. The pane then kept its old text, so typing later would have written the old values back. Fixed, and the run now checks `paneShowsIt`.
2. **The kind the editor found (`kind card`) never reached the script.** It showed up only with the next edit, lit as if changed. Now it is written quietly, as soon as it is found.
3. **In Split, the viewport's tools wrapped onto two rows and covered the frame's top.** The Fit also kept a 40-point foot. Now the tools get two rows of room when narrow, and the zoom bar sits beside the frame when there is space.
4. **Lanes let bars and clips spill into the names column and past the right edge** once the timeline was zoomed. The Tint label slid down beside the palette. The problem box showed behind the autocomplete list.
5. **The run's middle-button pan pressed at the zoomed stage's centre, which lay off the viewport.** It now presses in the viewport.

**Round 2** found one fault: zooming about the pointer drifted 57 px. With the tools and the foot reserved differently, the stage's middle was no longer the box's centre. Fixed, and the drift is back to 2.5e-13 px.

**Round 3** found nothing misplaced, checked against each item:

- the script lines under every change;
- the underline and box;
- the popup;
- the lit lines;
- the frame at Fit (full height);
- the zoomed card;
- the tint row;
- the snap note;
- the box;
- the moved keys.

## Problems

1. **Renders flip between two byte-exact results.** Five renders with one build fall into two groups with no frame in common. Within each group, all 150 frames are identical, and each group holds both file forms. This is step 2's "first render after a fresh build" problem, and it is not only the first: it came out A, B, B, A, A here. It points to something in the renderer that varies by launch (a shader or glyph cache), not the scene. It is worth chasing before renders are compared across launches.
2. **The canvas wins over unfinished typing.** If the script has an error and you then drag on the canvas, the script is rewritten from the scene, and the broken line is replaced (and lit). Saving with an error keeps the typed text, but the next canvas edit still replaces it.
3. **Save writes the canonical text.** Loose spacing, `18deg` or `1080x1920` come back as `18°` and `1080×1920`. Notes are kept, but only whole-line ones: a `//` after words on a line is an error.
4. **Typing a note is not an undo step.** Only changes to the scene are. ⌘Z in the pane goes to the scene's history, so it cannot take back a note just typed. The note itself survives scene undos.
5. **The run's typing uses platform text-input edits, not key presses.** This is how step 2 typed: the field gets exactly what macOS's text input sends. Taking a suggestion and the quick fix were clicked, so Enter, Tab and ⌘. are covered only by reading the code, not by the run.
6. **The VS Code extension was not run inside VS Code here.** The server is tested over the real protocol and process. `extension.js` passes `node --check`, and the manifests parse. The extension needs `npm install` for `vscode-languageclient`.
7. **The snap guide sits under the playhead when a key is dragged,** because the playhead follows the key. The note in the timeline's header says what it snapped to.
8. **Undo still keeps JSON snapshots inside the editor.** That is fine because the two forms hold the same scene. Saves and the file itself are the script.

## What's left

- A Dart builder (deliberately not now).
- A small side file git ignores, for the editor's own state: the pane mode, zoom and timeline zoom.
- Notes at the end of a line.
- Auto-indent on Enter in the pane.
- LSP formatting (the canonical writer is ready), rename of ids, go-to-definition from a part to the app's widget, and semantic tokens.
- Packaging the VS Code extension (`vsce`) and adding it to the README's setup.
- The render flip above.
- Snapping during viewport drags (step 2's list still holds).

## Files

| Path | What |
| --- | --- |
| `blaq_reel/lib/src/script/` | `lexer.dart`, `numbers.dart`, `schema.dart`, `tree.dart`, `parser.dart`, `writer.dart`, `assist.dart`, `merge.dart`, `lsp.dart` (pure Dart) |
| `blaq_reel/lib/reel_script.dart` | The pure library |
| `blaq_reel/lib/src/doc/scene_script.dart` | A scene to and from its script, `.reel` files, the JSON import |
| `blaq_reel/lib/src/doc/{prop,ease,leave,key,preset_defs}.dart` | The registry, now pure; `color.dart`, `ease_curve.dart`, `ghost.dart` hold the Flutter halves |
| `blaq_reel/lib/cli/lsp_command.dart` | `blaq_reel lsp` |
| `blaq_reel/lib/src/editor/studio/script_pane.dart` | The Script pane |
| `blaq_reel/lib/src/editor/studio/script_tour.dart` | The scripted run |
| `blaq_reel/lib/src/editor/studio/{controller,studio_app,viewport,timeline,inspector}.dart` | The two-way link, modes, zoom, the timeline and the tint |
| `blaq_reel/tool/vscode_grammar.dart` | Writes the VS Code grammar |
| `editors/vscode/` | The VS Code extension |
| `docs/scene-script.md` | The format, for people and agents |
| `khumio/app_reels/shots/say_it.reel` | The Say it scene, the project |
| `docs/step3/` | This report, the pictures, `script-tour.json`, `say_it.reel` (as imported), `say_it-after-tour.reel`, `render/` |

The launcher with a watchdog is `/private/tmp/claude-501/-Volumes-BlaqSSD-work-code-Khumio/d6c154db-383c-4c11-a133-df532ecdd4ea/scratchpad/step3/run.sh`. To run the tour:

```bash
cd /Volumes/BlaqSSD/work/code/khumio-bridge/khumio
flutter build macos --debug -t app_reels/editor_main.dart
BLAQ_REEL_ROOT=$PWD BLAQ_REEL_SCRIPT_TOUR=<folder> BLAQ_REEL_FLOAT=1 \
  build/macos/Build/Products/Debug/khumio.app/Contents/MacOS/khumio
```

To render a scene, add `BLAQ_REEL_RENDER=<folder> BLAQ_REEL_SHOT=<path to .reel or .json>` instead.

## Commits

- BlaqReel `flutter-bridge`: `bc8bf88`, "Write scenes as plain-words scripts, edit them beside the canvas, and fix the viewport, tint and timeline".
- Khumio `flutter-bridge`: `86c1560`, "Make the Say it scene a script, say_it.reel, and open it in the editor".

Nothing is pushed.
