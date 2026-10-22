# Fresh install: the setup fixes

Date: 2026-10-22. Branch `fix-setup` (off `origin/main`). What a fresh-install
rehearsal of BlaqReel found in setting an app up, the CLI and the docs, and
what changed. The rehearsal's friction log numbers the findings F1 to F19;
this branch takes F4, F5, F9, F10, F11, F17, F18, F19 and opening the editor
on a named film, plus (a) to (j) found while the docs were rewritten. Voice
and captions (F1 to F3, F8, F12) and lifts, framing, stills, the status bar,
ghost corners and crossfades (F6, F7, F13 to F16) are other branches'.

## What changed

| Finding | Before | Now | Where |
| --- | --- | --- | --- |
| F4: the host template | `ready` with a `FontLoader` TODO, no `prepare`, `package:flutter/material.dart`, no transparent `Material` | The Mac path's host: `prepare`, the screen on `Material(type: MaterialType.transparency)`, the app's theme when one is found (a public `static ThemeData` in the app or a package it takes by path, or main.dart's `ThemeData(…)` made of Flutter's own names), no `ready`, no `services.dart` | `lib/cli/init.dart` (`hostTemplate`, `AppThemeRef`) |
| F4: material_ui | Not detected | An app that depends on `material_ui` and imports it gets material_ui's import, `MaterialApp`, and `Material` inside `MaterialUiCompatibilityBridge` | `AppSurvey.materialUi` |
| F4: `ReelPalette` | `fromTheme` offered as an equal option | `fromTheme` takes `package:flutter`'s `ThemeData` only, said plainly; the kit init writes for a material_ui app passes the theme's colours to `fromTokens` | `kitTemplate`, reference.md |
| F4: the constructors | Read from source | `ReelHost`, `ReelScreen`, `ReelKit`, `ReelType`, `ReelFace`, `ReelPalette` and `statusBar` in reference.md with their real signatures | reference.md → The constructors |
| F4: the colour guess | Khumio: accent `#E07A52`, ink `#2C2E31`, paper `#C3C5C9` | Colours named by role (`accent:`, `primary:`, `seedColor: Colors.x`, `ink:`, `bg:`, …) in the app and its path packages come first. Khumio: accent `#FFD97A`, ink `#17181A`, paper `#F1F1F3`. A guessed one says `(guessed)` | `AppSurvey.named` |
| F5, (b): next steps | "then `dart run blaq_reel studio`" | Next: the host, the kit, `doctor`, `stills first.reel`, a film and `render`, `edit`. REELS.md walks the `.reel` flow and names the studio only under Older JSON reels | `nextSteps`, `_guide` |
| F9 | `gh auth setup-git` listed as routine | INSTALL.md says it changes the global git config, to ask first, when to skip it, and how to undo it | INSTALL.md §2 |
| F10 | `Running build hooks...Running build hooks...BlaqReel for …` on one line | The tool ends Dart's stderr line first, so its own first line stands alone | `bin/blaq_reel.dart` |
| F11 | `lsp --check` passed `phone nope` | An error at the phone line when the app's `kit.dart` does not stage the screen | `lib/cli/lsp_command.dart` (`unstagedPhones`) |
| F17 | Docs said the kit is read as `'<id>': ReelScreen(` | `const ReelScreen(` reads too (it always did; now said, and tested) | reference.md |
| F18 | `✗ not built yet` with exit 0 | `○` for an optional thing not there or made later, explained on the last line | `lib/cli/doctor.dart` |
| F19 | `--help` mixed both paths | Grouped: Films (`.reel`), Set up, Sound and voice, The older JSON reels, Tidying up. MOTION.md §12 gives the `.reel` form of `stills` | `lib/cli/categories.dart` |
| Opening the editor on a film | Edit `editor_main.dart`'s `shot:`, then rebuild | `dart run blaq_reel edit <film.reel>` | below |
| (a) `init --ai` | Declared, never read | Hidden; given, it says it does nothing and names `inventory` | `cli.dart` |
| (c) JSON flags on a `.reel` | Silently ignored; `stills --at` showed 0.5 | `render` names each one given that does nothing and why; `--no-audio` and `--reveal` now work; `stills` the same for `--format`, `--fps`, `--lang`, `--hooks`; `--at` has no default shown | `mac_render.dart` (`ignoredForScript`) |
| (d) `export`, `repeat` | The build found from the current folder, never rebuilt | Found from the film's path, rebuilt when stale, `--no-build` and `--app` as `render` | `macAppOf`, `addBuildOptions` |
| (e) The editor | Only the script named in `editor_main.dart` | `BLAQ_REEL_SHOT` (define or environment) names the film, else `shot:`, else the newest `.reel` in `shots/`. `blaqReelStudio`'s `shot` is optional; the launcher names none; `init` updates an untouched pinned launcher | `studio_app.dart` (`editorShot`), `mac_setup.dart`, `edit_command.dart` |
| (f) A part that matches nothing | Every part of the scenes showing | Only the part, with what the screen draws: `part SayItRow #3 matches no widget on the screen “say-it” (it draws 2 SayItRow, so #3 is past the last)` or the types with a name like it | `shot_stage.dart` (`waitingFor`) |
| (g) The editor's `blaq_reel` | Copied once | Follows the app's on every `init`, and the local overrides follow the app's (the editor's own kept); `doctor` flags a difference | `updateEditorPubspec`, `updateEditorOverrides`, `doctor.dart` |
| (h) reel.yaml's `ffmpeg` | Ignored by the Mac app | `BLAQ_REEL_FFMPEG`, else reel.yaml's `ffmpeg`, else Homebrew's, else the PATH: in renders, the editor's sound and export probes; the commands pass it to every launch | `lib/src/ffmpeg_path.dart` |
| (i) README | Flutter 3.44, "a first reel", `--no-ai`, a `flutter test`-only diagram | Flutter 3.47 and the Mac in Requirements, what init writes, the Mac path's diagram beside the older one, the host's `prepare`, `edit`, the commands' new options | README.md |
| (j) The editor's Render button | No watchdog, no lock | `AppLaunch` with the watchdog, under the machine's render lock, its output in `launch.txt` | `studio_app.dart` (`render`) |

## Proof

### A new app (`flutter create --platforms=ios,android`, BlaqReel as a git dev dependency with a local `pubspec_overrides.yaml`)

| Step | Result |
| --- | --- |
| `init` | 12 `app_reels/` files, the editor package, its macOS target, the launcher, `first.reel`, `pub get`. It read `package:flutter/material.dart`, the theme `ThemeData(colorScheme: .fromSeed(seedColor: Colors.deepPurple))`, the accent `#673AB7` from `seedColor` (ink and paper marked guessed). The host: `prepare`, the theme, the transparent `Material`, no `ready`. Next: the `.reel` steps. |
| `init` again | "already set up" twice; all 54 files under `app_reels/` the same size and modified time as after the first run. |
| `dart analyze app_reels` | No issues. |
| `doctor` | Exit 0, every required line ✓; `○ not built yet (stills, render and edit build it when needed)`, the narration tools ○; "Everything required is there. ○ is optional, or made later by itself." |
| `stills app_reels/shots/first.reel` | Built the Mac app (119 s), waited its turn for the machine's lock, 4 stills (141 of 150 frames). The home page on the 3D phone in the app's purple theme: `setup-fix-contact-fresh.png`. |
| `edit app_reels/shots/launch.reel` (not there yet) | No rebuild; the editor opened detached and wrote `launch.reel` as the starter, named `launch`. Closed afterwards. |
| The built editor with `BLAQ_REEL_SHOT=…/promo.reel` and a tour | Opened `promo` although `launch.reel` was the newer file: the tour's copy is `promo-tour.reel`, and its first picture shows the film `promo` (`setup-fix-edit-promo.png`). |
| `stills` of a film with `part FloatingActionButon` | Rebuilt (BlaqReel had changed), then failed with only that part named: `badpart: part FloatingActionButon matches no widget on the screen “home” (it draws FloatingActionButton)`. |

### Khumio (the throwaway test bed the rehearsal set up)

| Step | Result |
| --- | --- |
| `init` again | Survey: riverpod, `package:material_ui`, theme `AppTheme.light` (in `khumio_shared`), colours ink `#17181A`, accent `#FFD97A`, paper `#F1F1F3`, none guessed. The rehearsal's launcher, pinned to `first.reel`, brought up to date; nothing else touched. |
| The host and kit init would write for Khumio (written beside the real ones, analyzed, removed) | material_ui imports, `ProviderScope` from `hooks_riverpod`, `MaterialUiCompatibilityBridge` round a transparent `Material`, `theme: AppTheme.light`; the kit's type `packages/khumio_shared/PlusJakartaSans` and `Gabarito`, the palette `fromTokens` of `AppTheme.light`'s colours. `dart analyze` under Khumio's strict lints: no issues. |
| `export khumio/app_reels/shots/promo.reel --list --lock machine`, run from the **workspace root** | Found the app from the film, saw the build stale (BlaqReel changed), rebuilt (110 s), listed 4 files (the film and 3 clips after `output clips` was added). |
| `export … --only clip-01-9x16 --lock machine` | `ok clip-01-9x16 86 s h264 1080×1920, 276 frames, 9.20 s`, checked by ffprobe. |
| A comment added to `host.dart`, then `repeat app_reels/shots/first.reel --runs 2 --lock machine` | "building the Mac app (app_reels/host.dart changed since the build …)", built in 101 s, then both runs 150 frames, frame 0 `cf8e853bbd62`: "All 2 renders match on every one of 150 frames, byte for byte." |

`--help` now reads: Films (edit, export, lsp, render, repeat, stills), Set
up (doctor, init, inventory), Sound and voice, The older JSON reels,
Tidying up. Every command's first line stands on a line of its own after
Dart's "Running build hooks...".

## Tests

- `test/setup_fix_test.dart` (14): the survey (a named accent in a path package beats a brighter commoner colour; fonts as `packages/…`; material_ui and `hooks_riverpod` found; `AppTheme.light` and its import; flutter create's theme and seed colour; a theme from the app's own names not copied); the host and kit for material_ui (imports, bridge, transparent `Material`, `prepare`, no `ready`, `FontLoader` or `services.dart`; `fromTokens`, not `fromTheme`); both templates parse; the next steps and REELS.md are the `.reel` flow; `editorShot` (newest, given, starter); `edit`'s environment; `ignoredForScript` for `render` and `stills`; `unstagedPhones`; `reelFfmpeg`'s order.
- `test/mac_setup_test.dart` (+3, 2 changed): an earlier pinned launcher brought up to date; the editor's `blaq_reel` following the app's, with the doctor's `blaq-reel-source` line failing until then; the local overrides brought up to date with the editor's own kept; the launcher names no film; the report's ○.
- `dart analyze` in `blaq_reel/`: no issues. `dart format`: nothing to change.
- Full `flutter test` in `blaq_reel/`: 1,380 passed, 1 skipped.

## Not done

- The editor's Render button under the watchdog and lock was not clicked in a running editor (the display was locked, so no screenshot or click could be checked); it is the same `AppLaunch` and `RenderLock` the commands use, and analyzes clean.
- `edit` launches the build directly, so on a Mac whose display is awake the window may open behind the terminal; it is not brought to the front.
- Off a Mac, `init`'s next steps and `edit`'s refusal were not run (unit-tested for the steps only).
- The kit's type takes the first font as the headline: for Khumio that is Plus Jakarta Sans, not Gabarito. It is marked "check which is the display face".
- F12 (`sfx --pad` writing into the ignored `sound/`), and the voice, lift, framing, stills, status bar, ghost and crossfade findings, are other branches'.
