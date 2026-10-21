# Steps 5, 6 and 7: who owns what

The shared pass (21–22 Oct 2026) put in the model, the `.reel` grammar and a read-only view for all three steps, so they can be built **in parallel on separate branches off `flutter-bridge`** without stepping on each other. Nothing behind the slots does anything yet: each is read, written, kept in the JSON, checked, offered by autocomplete and the language server, placed on the film's clock where that applies, and shown read-only in the editor.

Branch each step off `flutter-bridge` at the shared pass (BlaqReel `3686614`, plus the commit noting it here; Khumio `642e499`), in its own pair of worktrees. Merge back one at a time (5, then 6, then 7), each with the full test suite, `dart analyze` on both packages and `dart run blaq_reel repeat app_reels/shots/promo.reel --runs 2` after it.

The grammar of all three is in `docs/scene-script.md` (Sound, Export, Notes). `test/slots_test.dart` is the shared pass's test of all three: split your part out of it into your own test file rather than editing it in place, so the other two can still merge.

## The rules for everyone

- **Edit only what is yours below.** Where a file is shared, each step has its own section, fenced by a comment; stay inside it.
- **Every word comes from `ReelSchema`** (`blaq_reel/lib/src/script/schema.dart`). Add a word by adding it to your section there; the parser, writer, autocomplete, hover, quick fixes, the language server and the VS Code grammar follow. Rewrite the grammar after (`dart run tool/vscode_grammar.dart` in `blaq_reel/`); `test/vscode_grammar_test.dart` fails until you do. That generated file is the one expected conflict: on a merge, take either side and write it again.
- **Round trips stay exact.** Writing a film and reading it back gives the same film, and canonical text writes back unchanged (the 300 random scenes in `test/scene_script_test.dart` and 200 random films in `test/film_test.dart`). Each step has its own random helper there (`randomSound`, `randomExport`, `randomNotes`): grow yours, leave the others.
- **Defaults are left out** when written, as everywhere else in the script.
- **Renders take turns**, never two at once. Before a render or a `repeat`, check no other one is running: `pgrep -fl 'khumio.app/Contents/MacOS/khumio'`. Keep raw frames on `/Volumes/BlaqSSD` and delete them after.
- **Pixels must repeat.** Anything drawn under a perspective transform goes through `FlatTransform` (`docs/step3/determinism.md`). `repeat` catches it.
- Commits stay local; no Claude trailers; never push. Never touch the user's main checkouts (`/Volumes/BlaqSSD/work/code/BlaqReel`, `/Volumes/BlaqSSD/work/code/Khumio`).

## Shared files, and whose part is whose

| File | Step 5 (sound) | Step 6 (export) | Step 7 (notes) |
| --- | --- | --- | --- |
| `lib/src/script/schema.dart` | the `// ── Sound (step 5)` section; blocks `music`, `voice` | the `// ── Export (step 6)` section and `_codecSlot`; blocks `export`, `format` | the `// ── Notes (step 7)` section; block `note` |
| `lib/src/script/parser.dart` | `_sound` | `_export`, and the "export under a film's scene" check at the top of `_scene` | `_notes` |
| `lib/src/script/tree.dart` | `TargetKind.sound` | `TargetKind.export` | `TargetKind.note` |
| `lib/src/doc/scene_script.dart` | `soundLines`, `readSound` | `exportLine`, `readExport` | `noteLines`, `readNotes` |
| `lib/src/doc/film.dart` | `sound`, `music`, the `sounds` getter | `export` | `notes`, the `pinnedNotes` getter |
| `lib/src/doc/scene.dart` | `sound` | — | `notes` |
| `lib/src/editor/studio/controller.dart` | — | — | the undo section (`_record`, `_Snapshot`, `undo`, `redo`) |
| `lib/src/editor/studio/film_panels.dart` | `FilmTimelineState._sound` (the Sound lane) | — | the note pins loop over the ruler |
| `lib/src/editor/studio/layers_panel.dart` | the `'sound'` row in `_shown` | the `'export'` row | the `'notes'` row |
| `docs/scene-script.md` | the Sound section | the Export section | the Notes section |

Shared and already done, so nobody needs to change them: `SlotKind.decibels`, `SlotKind.aspect` and `SlotKind.choices` (parser and writer), `LineForm.group` (a run of lines with a blank line before the first), `:` inside bare words (`kokoro:af_heart`), the selection ids in `EditorController.isSetting`, `selectFromLine` and `linesForSelection`, and the `SettingsInspector` switch that hands `sound`, `export` and `notes` to their own panels.

## Step 5: sound and voice

**Model** (`lib/src/doc/sound.dart`, pure Dart, all yours):

- `MusicClip`: file, from, to, trimIn, trimOut, gain (−6 dB), fadeIn (0.6 s), fadeOut (2 s), duck (on).
- `CueClip`: file or built-in sound, at, gain (0 dB), origin (`<layer id>.action-<n>` or `join-<n>`; `auto` is `origin != null`).
- `VoiceClip`: text, at, voice (`VoiceClip.defaultVoice`, `kokoro:af_heart`), take, gain (0 dB), captions (on).
- `DocSound`, on `FilmDoc.sound` (the film's clock) and `SceneDoc.sound` (the scene's clock).
- `FilmDoc.sounds`: every clip placed on the film's clock as a `PlacedSound` (kind, scene, index, clip, start, end). This is what a mix starts from.

**Grammar:**

- Under `film` or `scene`: `music "<file>" [from] [to]`, `cue "<file>" at …`, `cue sound <name> at …`, `voice "<words>" at …`.
- Under `music`: `trim <in> [to <out>]`, `gain`, `fade in`, `fade out`, `duck on|off`.
- On a cue: `gain`, `auto <origin>`.
- Under `voice`: `by <provider:voice>`, `take "<file>"`, `gain`, `captions on|off`.
- Built-in sound names come from `Sfx.sources` (`lib/src/sfx.dart`): add a sound there and `cue sound` offers it.
- JSON: `music`, `cues` and `voice` on a film and on a scene.

**Editor hooks:** `lib/src/editor/studio/sound_panel.dart` (`SoundInspector`, read-only now) is yours to make editable. Also yours: the Sound lane on the film timeline (`_sound`: music bars, voice bars, cue ticks), selection id `'sound'`, and the Layers row. Script lines point at `TargetKind.sound` with `layer` `music`, `cue` or `voice` and `index` within that film's or scene's list.

**What to build:**

- Mix the film's sound into the render's MP4 on the film's clock. The encoder is opened in `ShotApp`'s render (`lib/src/shot/shot_app.dart`, `FrameEncoder.start`).
- Reuse `lib/src/audio.dart`: `Soundtrack`, `Music`, `Cue`, `VoiceLine`, ducking under speech, loudness.
- Suggested cues from actions and joins, written with `auto <origin>`.
- Kokoro voice-over with captions (the narration pipeline in `lib/src/narration/` already voices with Kokoro).

## Step 6: export

**Model** (`lib/src/doc/export.dart`, pure Dart, all yours):

- `ExportDoc` on `FilmDoc.export`. A lone scene's file keeps it too, under its `scene` line and in its JSON.
- Its parts: `quality` (`ExportQuality.draft|full`, written `draft|final`), `fps`, `formats` (`ExportFormat`: an `ExportAspect` of 9:16, 16:9, 1:1 or 4:5; an optional size; `FrameNudge`s per scene of x, y in that frame's points, and scale) and `outputs`.
- `outputs` are `ExportOutput`s: `film`; `clips` with handles (1 s); `alpha` with an `AlphaCodec` of prores or webm; `layers` with `ExportLayer`s (ground, phone, app, text) and a codec.
- Left out, an export means the film alone as an MP4, at the film's frame and rate, final quality.

**Grammar:**

- `export` under `film`, or under a lone scene's `scene`. Under a film's scene it is an error.
- Under `export`: `quality`, `fps`, `format <shape> [size w×h]`, `output film`, `output clips [handles …]`, `output alpha prores|webm`, `output layers <words> [as prores|webm]`.
- Under `format`: `scene <name> [x] [y] [scale]`.
- The parser checks each shape once, each scene once per shape, scene names that exist (a warning) and fps above 0.
- JSON: `export` on a film (or a lone scene).

**Editor hooks:** `lib/src/editor/studio/export_panel.dart` (`ExportInspector`), selection id `'export'`, the Layers row. Lines point at `TargetKind.export`.

**What to build:**

- The render reading `film.export`: `ShotConfig` and `_render` in `shot_app.dart`, and `FrameEncoder` and `ClipFormat` in `lib/src/encoder.dart`. ProRes 4444 alpha is already there behind `BLAQ_REEL_ALPHA`.
- The four shapes, each with its frame, through `FilmStage`. `Format` in `lib/src/format.dart` has their sizes and safe areas.
- Scene clips with handles, from `FilmDoc.startFrame` and `endFrame`.
- The layers apart, split in `FilmStage`'s layering: ground; per phone a `ShotStage`, where the 3D phone and the app's screen would need separating; titles.
- Each output must pass `repeat`.

## Step 7: Claude in the editor

**Model** (`lib/src/doc/notes.dart`, pure Dart, all yours):

- `NotePin`: id (`note-<n>` by place unless written), text, author, anchor, status (`NoteStatus.open|resolved`), change, replies.
- `NoteAnchor` (`AnchorKind.layer` with an optional at; `region` with a box `[x, y, w, h]` in frame pixels from the top left, at a time; `moment`) and `NoteReply` (text, author, change).
- Notes live on `FilmDoc.notes` (the film's clock; a layer anchor names a title) and `SceneDoc.notes` (the scene's clock; its layers).
- `FilmDoc.pinnedNotes` puts every note on the film's clock.

**Grammar:**

- `note "<words>" [by <name>]` under `film` or `scene`.
- Under it: `id`, `on <layer> [at …]`, `box x y w h at …`, `at …`, `status open|resolved`, `change <id>`, `reply "<words>" [by …] [change …]`.
- The parser checks ids once, one anchor per note, layer ids that exist (a warning) and boxes above 0.
- JSON: `notes` on a film and on a scene.

**Editor hooks:**

- `lib/src/editor/studio/notes_panel.dart` (`NotesInspector`).
- The pins over the film ruler in `film_panels.dart`; drawing them in the viewport (a region's box, a layer's pin) is a new overlay for you to add.
- Selection id `'notes'`, the Layers row. Lines point at `TargetKind.note` with `layer` the note's id.
- The change id for undo: the editor's undo history is `_record` / `_Snapshot` / `undo` / `redo` in `controller.dart`. Each step is a JSON snapshot of the film with a label, and notes are in that JSON, so undo already carries them. Give a step an id, and let a note's `change` name it.

**What to build:** notes pinned from the canvas, timeline and Script pane; Claude reading and answering them; live edits each recorded as one undo step with its change id; Undo from the note.

## Also done in the shared pass

- **Words over the frame speak in the app's type.**
  - `ReelKit.type` is a `ReelType` (`lib/src/reel_type.dart`): a headline `ReelFace` and a body one (family, height, tracking in ems, spacing in points, variable).
  - A text layer or title picks one with `font headline|body|"<family>"` (`TextLayer.font`, JSON `font`, carried into `TextState.font`).
  - A kit with no type keeps BlaqReel's bundled Anton, set exactly as before.
  - Khumio's kit sets Gabarito (variable, −0.03 em, 1.12) for headlines and Plus Jakarta Sans for body.
- **The promo's title** now sits above the phone, in two lines, instead of tight under it. Under the phone there are only about 140 points at the say-it framing; above it there are about 240. It is `khumio/app_reels/shots/promo.reel`, changed by hand: the step-4 film tour would still type the old words.

## The repeat check after the shared pass

`dart run blaq_reel repeat app_reels/shots/promo.reel --runs 2` was run twice, from a fresh debug build: four launches, all on the first display (LS27C31x).

- **Three launches matched byte for byte** on all 900 frames, frame 0 `99f88eb29c2b`.
- **They also match step 4's renders on every frame without words** (0–24 and 405–690). They differ only where the title (25–404) and the goals line (691–899) are drawn: the new type, as intended.
- **One launch differed from frame 0 on.** It gave `fb400bbf0bfa`, exactly the hash step 4 put down to the window opening on the second display. This time it opened on the first display, the same one as the others, with nothing reported in `displayChanged`.
- So the step-4 cause is not only the display. Frame 0 has no words on it, so this is not the font change.
- It ran in half the time of the launch before it (93 s against 212 s, on a heavily loaded machine). That points at something in the machine's state at launch: GPU or compositor state, the display asleep, or power. This is not proven.
- **Worth chasing before the merges**, since each merge relies on `repeat`. When it fails, a second run settles whether it is this or a real fault: a real fault differs from frame 25 or later, this from frame 0, with `fb400bbf0bfa`.
