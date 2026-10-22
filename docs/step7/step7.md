# Step 7: Claude and notes

Date: 2026-10-22. Worktrees: BlaqReel `step7-notes` (`/Volumes/BlaqSSD/work/code/blaqreel-s7-notes`), Khumio `step7-notes` (`/Volumes/BlaqSSD/work/code/khumio-s7-notes`). Both branches have `flutter-bridge` merged in, with the shared pass (BlaqReel `3686614`, `ba187c2`; Khumio `642e499`).

**Result: done.** This is the owner's Q10 choice (Where A · Changes A), built:

- Claude lives **inside the editor**. You pin a note on a layer, drag a box round a region, or mark a moment, and type what you want.
- Claude **edits the script behind it while you watch**. The change lands at once as one undo step, the changed lines light up in the Script pane and the changed layers glow on the canvas, and the note's thread says what Claude did, with Undo or Redo for that change.
- Notes are kept in the scene (`note` blocks in the `.reel`, the shared pass's slots). They can be resolved and reopened.

The "done when" list, from the scripted run (`tour/notes-tour.json`, pictures in `tour/`). It ran with real pointer input and the real Claude, on a copy of the promo:

| # | Note | What happened | Claude took |
| --- | --- | --- | --- |
| 1 | **Pinned on the Say it transcript** at 6 s: "Make this card Butter, not black" | Claude added `at 4s tint #FFD97A 70%` to the transcript part. The card's mean colour on the stage went from (48, 48, 50) to (190, 165, 103). Its reply: "Tinted the SayItTranscript card Butter at 70%, so it stays Butter and the transcript stays readable." **Undo** from the note: tint 0, the film equal to before (notes aside), the reply kept and marked Undone. **Redo** from the note: the tint is back. | 7.4 s |
| 2 | **A box round two rows** at 7.6 s: "Too busy here, drop the second row" | Claude added `part SayItRow #2`, `kind row`, `leave gap`, `at 0s opacity 0%`. The Kloof Street Café row is gone from the stage, leaving its spot empty (`stage-box-answered.png`). | 14.4 s |
| 3 | **A moment** at say-it 1.8 s (the hero card's hold): "Hold here half a second longer" | Claude made eight edits: the scene from 12 s to 12.5 s; every key, the lift, the Type clip and the hero card's fly-off after 1.8 s moved 0.5 s later; a key added to hold the card; the title's `shows … to` and `fade out` moved too. The film runs 30.5 s. | 20.5 s |
| 4 | **Nonsense**, a moment in Goals: "Make it taste like a Tuesday in Paris" | No change. Reply: "I couldn't make this change because "a Tuesday in Paris" doesn't point to a specific edit; could you say what to change, such as the ground colour, a tint, the camera move or the text?" | 6.2 s |
| 5 | Asked, then **Cancel** pressed after 2 s | "Cancelled: nothing changed." The scene is unchanged. | — |
| 6 | Resolve, reopen, **save and Read again** | The notes after reading back equal the notes before (`notesSame: true`). The file holds five `note` blocks with their replies and change ids. It reads back to the same film. | — |

- **Tests and analysis.** 1,259 tests pass, 17 of them new in `test/notes_test.dart`. `dart analyze` is clean on `blaq_reel` and on the Khumio workspace.
- **No render.** Nothing on the render path changed (`shot_app`, `film_stage` and `shot_stage` are untouched), so no render or `repeat` was run, and the render lock was never needed.

## How it works

1. **Pin.** Three tools sit in the viewport's tool row and at the top of the Notes panel: **Pin on layer**, **Box a region** and **Mark a moment**. A fourth chip, **Note on <layer>**, pins to the selected layer. That layer can be selected in Layers, on the timeline or by clicking its line in the Script pane.
   - Pin on layer lights the layer under the pointer; a click pins it at the playhead.
   - Box a region draws a dashed butter box as you drag. It is kept in the frame's pixels.
   - Mark a moment takes the playhead.
   - The anchor uses the scene's clock, or the film's for a title.
2. **Write.** The Notes panel opens with a composer: "Ask Claude", "Just note it" and "Cancel". Return sends the note. The note goes into the scene at once, written in the script as a `note` block.
3. **Claude works.** The note's thread shows "Claude is reading the scene and the note … 12 s" with a **Cancel** button, and its badge on the canvas is ringed in orange.
4. **The answer.** It comes back as JSON: `changed`, a one-line `summary`, and exact find-and-replace `edits`. The editor then:
   1. applies the edits to the script text (each `find` must be there exactly once, or the whole answer is refused);
   2. reads the result with the parser, and refuses it if it has an error, cannot make a film, changes nothing, or touches any note;
   3. takes it as **one undo step** labelled "Claude: <summary>", carrying a change id (`c-<time><n>`);
   4. in the same step, adds Claude's reply to the thread and sets the note's `change` to that id;
   5. writes the script in its one way, lights the changed lines, scrolls the Script pane to the first changed scene line, and makes the changed layers glow on the canvas for 2.6 s.
5. **If Claude can't.**
   - A polite "couldn't" answer goes into the thread, and nothing changes.
   - If the CLI is missing, fails, times out (3 min), is cancelled, or gives an answer that is refused, the note shows a red message ending "Nothing changed." That message is not saved.
6. **Undo.** Both Undo in the top bar and **Undo** on Claude's reply take the change back; Redo puts it back. Each reply with a change id says where that change stands: **In the scene**, **Undone**, or **Kept** (the history was cleared by reading the file again). The note's own Undo works only when its change is the latest edit; otherwise the status names the edit on top.
7. **Follow-ups.** Replying in a thread asks Claude again with the whole thread. "Ask Claude again" re-asks as is.
8. **Notes are a conversation, not part of the film.** Adding, replying, resolving and reopening are not undo steps, and Undo and Redo leave every note as it is now (`EditorController._restore`). A reply saying what Claude did stays after its change is undone; the note then shows it as Undone.

On the timeline, the shared pass's pins over the film ruler now open their note and move the playhead to it. The picked note's pin is ringed in orange.

## How Claude is reached, and what it may touch

`lib/src/notes/claude_runner.dart` runs the Claude Code CLI already on the Mac, once per request:

```
claude -p --safe-mode --strict-mcp-config --tools "" --no-session-persistence \
  --output-format json --json-schema '<the answer shape>' \
  --system-prompt '<the job>' --max-budget-usd 1 [--model <BLAQ_REEL_CLAUDE_MODEL>]
```

- **No tools at all** (`--tools ""`). Claude cannot read, write or run anything. It only sees the prompt and answers in JSON, and the editor makes the edit. Nothing on disk is Claude's to touch.
- **None of this Mac's own set-up**: `--safe-mode` turns off CLAUDE.md, hooks, plugins and skills, and `--strict-mcp-config` turns off MCP servers. It runs in an empty temporary folder, deleted after. Nothing is saved as a session.
- **What it can change:** the scene's script, through edits the editor checks. It cannot change the notes: they are left out of what it is shown, and an answer whose edits change any note is refused.
- **What it is sent:** the note, its anchor and what the editor sees there, the thread, the script without its notes, and the grammar. It is not sent file paths outside the scene, settings, keys or any other file. The note's author name is the macOS user name, or `BLAQ_REEL_AUTHOR`.
- **Finding the CLI:** `BLAQ_REEL_CLAUDE` (its path), else `claude` on the PATH, else `~/.local/bin`, `~/.claude/local`, `/opt/homebrew/bin` or `/usr/local/bin`. That covers an app opened from the Finder, which gets a short PATH. `BLAQ_REEL_CLAUDE_TIMEOUT` sets the wait, in seconds.
- **Model and cost:** the model is the CLI's default (here Opus 5.5). Each request was about 22,000 characters of prompt and reported about US$0.09 to 0.12 (the CLI's `total_cost_usd`), with `--max-budget-usd 1` as a cap. `BLAQ_REEL_CLAUDE_MODEL=sonnet` would be cheaper and probably faster; not tried.
- **The frame clock:** the process is started in the root zone, so its own timers run while the editor's frame clock is held for a replay. The answer is applied in the app's zone.

## How the prompt is built

`lib/src/notes/claude_prompt.dart`, `NotesController.brief` (`lib/src/notes/notes_controller.dart`):

1. **System prompt.** It says:
   - what BlaqReel and a `.reel` are;
   - to make the smallest change that does what the note asks, and nothing else, using only the grammar's words and keeping units;
   - how to answer: `changed`, a one-sentence `summary`, and exact `edits` (with context lines when a line alone is not unique);
   - that a note the script can't act on gets `changed: false` and a polite "couldn't" sentence, and never invented words.
2. **The note.** Who wrote what, in quotes.
3. **What it is pinned to**, in a sentence, with its scene and clock. For example: "the layer “SayItTranscript” (id part-0, a card part `part SayItTranscript` on phone say-it-live) of scene 2 “say-it” (12s on its own clock), at 6s on that scene's clock".
4. **What the editor sees there**, one fact a line:
   - **A layer:** its values at that moment, presets in (only those off their default); when it lifts; whether it is hidden; the box it covers in the frame's pixels.
   - **A region:** the box in pixels and as percents of the frame; each layer whose drawn box overlaps it; and the app's own widgets under it, top to bottom, as `part` would name them (`SayItRow #2 · row · on phone say-it-live · x 145 y 467 w 225 h 64`).
     - These widgets come from sampling the stage's detach candidates over the box. A widget is kept only if 60% of it lies inside the box.
     - Of the widgets that share one box, only the app's own name is kept: Flutter's wrappers (InkWell, Material and others) and private names are dropped.
   - **A moment:** the film time and the scene's span on it; the keys, presets and action clips within 1.5 s; the join after the scene.
5. **The script's lines about the anchor**, verbatim (the layer's block).
6. **The thread so far**, for a follow-up. Each change is shown with whether it is still in the scene.
7. **Colours by name**: the editor's tint swatches (Butter #FFD97A, Orange, Indigo, Mint, Red, White, Grey, Ink) and ground swatches.
8. **The script itself**, without its `note` blocks (`withoutNoteBlocks`).
9. **The grammar**, in two parts:
   - **A primer**, written by hand: indents and values; films and clocks; keys; how parts, paths and look keys work; that tint washes words too (60–75% keeps them readable); how to drop a widget (`leave gap` plus `opacity 0%`, not `hidden`); how to hold a moment.
   - **The reference**, generated from `ReelSchema`, so it is always the parser's own list: every block, every line with its values, clauses and choices, what each does, and the eases. The `note` lines are left out.

Edits are applied to the full script, notes included. Because a `find` must match exactly once, an edit cannot land in a note by accident.

## The editor, file by file

| Path | What |
| --- | --- |
| `blaq_reel/lib/src/notes/notes_controller.dart` | `NotesController`. It holds the tools, the draft, the picked note, the jobs, and the errors (not saved). It also runs the ask, applies the answer and keeps the glow, and builds the brief. `NoteSight` is what the canvas can tell it. One controller per editor, through `NotesController.of(ctrl)`. |
| `blaq_reel/lib/src/notes/claude_runner.dart` | `ClaudeSetup` (finding the CLI, its arguments), `ClaudeCall` (start, cancel, timeout, reading the JSON result), `ClaudeAnswer`, `ClaudeFailure` |
| `blaq_reel/lib/src/notes/claude_prompt.dart` | The system prompt, the answer's JSON shape, the primer, the reference from `ReelSchema`, and `buildPrompt` |
| `blaq_reel/lib/src/notes/script_edits.dart` | `applyEdits` (exact, once each), `changedLines`, `withoutNoteBlocks` |
| `blaq_reel/lib/src/notes/notes_overlay.dart` | The viewport overlay: badges on layers, region boxes (solid within 0.5 s of their moment), moment badges along the frame's top, the draft's anchor, the pin and box tools, the glow. `StageSight` implements `NoteSight` from the stage handle. |
| `blaq_reel/lib/src/notes/note_model.dart` | Now only re-exports the shared `doc/notes.dart`. It was a stand-in with the same API until the shared pass landed. |
| `blaq_reel/lib/src/editor/studio/notes_panel.dart` | `NotesInspector`: the tools, the composer, the film's and the scene's notes, the open note's thread, progress with Cancel, the red error, change state with Undo or Redo, the reply field, Ask Claude again, and Resolve or Reopen. Also `NoteBadge`, `NoteTools` and `anchorWords`. |
| `blaq_reel/lib/src/editor/studio/notes_tour.dart` | The scripted run |
| `controller.dart`, undo section (mine per the contracts) | Undo steps carry a change id (`_Snapshot.change`, `_record(…, change:)`), with `undoChange`, `redoChange` and `changeState`. `applyScriptChange` makes one step from a whole script, with a `prepare` hook for the reply. `notesChanged` is the not-an-undo-step path. `_restore` keeps the notes as they are now. |
| `film_panels.dart`, the note pins loop (mine) | A pin opens its note and is ringed while picked |
| `viewport.dart` | The note tools in the tool row, **Note on <layer>**, and no 3-axis handle while a settings row (such as the notes) is selected |
| `studio_app.dart` | The notes controller, wired to the root zone, the Script pane's flush and reveal; Esc drops a tool or draft; the overlay; `BLAQ_REEL_NOTES_TOUR` |
| `schema.dart` (Notes section), `doc/notes.dart` (header), `layers_panel.dart` (Notes row), `docs/scene-script.md` (Notes section) | Words updated: notes are acted on now |
| `test/notes_test.dart` | 17 new tests, Given-When-Then |
| `test/slots_test.dart` | The notes part of its read-only panel test was moved into `notes_test.dart`, as the contracts ask |

## The scripted run

`BLAQ_REEL_NOTES_TOUR=<folder>` copies the shot (the promo) into the folder and edits only the copy. It drives the editor with real pointer presses, hovers and drags through the gesture binding, and types words as the platform's text input sends them. It writes a picture per step, stage-only pictures, `notes-tour.json` (including every answer Claude gave, with its edits, time and cost) and the saved `promo-notes.reel`, then quits. It took about 9 minutes, most of it the editor's exact-frame replays.

| # | Picture | Step |
| --- | --- | --- |
| 01 | `01-open` | The promo, Split |
| 02–03 | `02-pin-tool-hover`, `03-pin-composer` | Film ruler to say-it 6 s; **Pin on layer**; hovering lights the transcript; a click pins it; the composer opens |
| 04–06 | `04-pin-asking`, `05-pin-answered`, `06-pin-answered-canvas` | Typed and sent; "Claude is reading … 0 s" with Cancel; then the reply, the lit tint line in the Script pane, and the Butter card |
| 07–08 | `07-pin-undone`, `08-pin-redone` | Undo, then Redo, on the reply |
| 09–13 | `09-box-drawn` … `13-box-answered-canvas` | say-it 7.6 s; **Box a region** dragged round the first two `SayItRow`s; sent; answered; the second row gone |
| 14–15 | `14-moment-composer`, `15-moment-answered` | say-it 1.8 s; **Mark a moment**; answered |
| 16 | `16-nonsense-answered` | Goals 3 s; the polite "couldn't" |
| 17–18 | `17-cancel-working`, `18-cancelled` | Asked, then Cancel after 2 s |
| 19 | `19-resolved` | The tint note resolved; the nonsense note resolved and reopened |
| 20 | `20-reloaded` | Save, Read again; back on the tint note: its thread, resolved, its change Kept |

To run it:

```bash
cd /Volumes/BlaqSSD/work/code/khumio-s7-notes/khumio
flutter build macos --debug -t app_reels/editor_main.dart
BLAQ_REEL_ROOT=$PWD BLAQ_REEL_NOTES_TOUR=<folder> BLAQ_REEL_WINDOW=1800x1030 \
  build/macos/Build/Products/Debug/khumio.app/Contents/MacOS/khumio
```

The launcher with a watchdog is `/private/tmp/claude-501/-Volumes-BlaqSSD-work-code-Khumio/d6c154db-383c-4c11-a133-df532ecdd4ea/scratchpad/s7/run.sh`.

### Review rounds

I ran the tour three times and looked at the pictures each time.

**Round 1** found three faults:

1. **The tour boxed a header, not two rows.** The widget list counted Flutter's wrappers (`_HitTestableAtOrigin`, `InkWell`, `Material`…) as rows. Claude, given that list, dropped `_Header`.
   - **Fix:** the list keeps only the app's own name per box.
   - The tour now boxes the two first widgets of the row type the screen repeats most (`SayItRow`).
2. **The Script pane stayed on the note's lines,** not on the tint line Claude added. **Fix:** after a change it scrolls to the first changed scene line.
3. **A drawn box vanished while its note was written.** Only saved notes were drawn. **Fix:** the draft's box, or its layer, is drawn in orange until sent.

**Round 2** found three more:

1. **The dropped row was still on the stage.** Claude had followed my primer: `hidden` plus `leave gap`. But a hidden part leaves nothing in its slot (`PartState.leaving` needs `visible`), so the original row still showed. **Fix:** the primer now says `leave gap` plus `at <time> opacity 0%`, and not `hidden`.
2. **Claude tinted at 100%**, a flat fill that hides the words (it said so in its reply). **Fix:** the primer says what 100% does and that 60–75% keeps words readable.
3. **The 3-axis handle sat on the phone while the Notes panel was selected,** because an unknown selection falls back to the phone. **Fix:** no handle while a settings row is selected.

I also added a Cancel step.

**Round 3** (the run reported above) found nothing misplaced:

- the Butter card at 70% with the words readable;
- the gap where Kloof Street Café was;
- the hold;
- the refusal;
- the cancel;
- the threads, pins and ruler pins after reading again.

## Problems

1. **A parser crash in shared code** (`script/parser.dart`, the `lift at` check, line 1369). The line `lift at 1` (no `s`) throws a null-check error in `ScriptLine.dbl` instead of reporting "Write the time with its unit".
   - It is not my file, so I did not change it.
   - `applyScriptChange` now catches a parser crash and refuses the answer.
   - **The Script pane's typing path (`editScript`) does not catch it.** Typing `lift at 1` on the way to `lift at 1.5s` may throw there. The fix is a null check on `lift.values['lift']` before `dbl`.
2. **Claude varies.** The same note got 75%, 100% and 70% tints across the three runs.
   - The primer now steers toward readable strengths.
   - The result is always a valid, undoable script change, and the reply says what was done.
   - A moment's hold took eight edits and 17–20 s.
3. **Titles can't be pinned from the canvas.** The stage handle has no outline for film-level titles, and "Note on <layer>" only offers scene layers. The model and grammar take a title (a film-level note `on title-0`); only the editor's way in is missing.
4. **A region's widgets are known only while its scene is shown.** A follow-up asked from another scene says so in the brief instead.
5. **Errors are not saved.** A failure's red message lives for the session. A note that failed simply has no reply after a reload.
6. **The note's own Undo works only for the latest edit.** Undoing an older Claude change while later edits sit on top would need a selective revert, which a snapshot history does not give.
7. **Cost.** Each request reports about US$0.10 on the default model (Opus). Set `BLAQ_REEL_CLAUDE_MODEL` to choose another model.
8. **Not tried live:** a reply in a thread asking Claude again. It is covered by unit tests with a stand-in CLI, not by the scripted run.

## Commits

- BlaqReel `step7-notes`:
  - `e31407c` "Start step 7: reach Claude from a note, apply its edits to the script as one undo step"
  - `3d20865` (merge of `flutter-bridge`, the shared pass)
  - `e5b274e` "Let Claude answer notes in the editor: pin on a layer, box a region or mark a moment, and the script changes as one undo step"
  - then "Note step 7's commits in its report", which adds these lines
- Khumio `step7-notes`: the merge of `flutter-bridge` (the shared pass), fast-forwarded to `642e499`. Nothing of step 7 lives in Khumio: the editor is BlaqReel's, and the tour works on a copy of the promo.

Nothing is pushed. Khumio's `pubspec_overrides.yaml` stays local.
