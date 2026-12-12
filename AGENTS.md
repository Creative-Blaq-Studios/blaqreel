# AGENTS.md

Instructions for any AI coding agent working in this repository: Claude
Code, Codex, Cursor, Copilot or another. Read all of it before changing
anything. `CLAUDE.md` points here.

## What this repository is

**BlaqReel** turns a Flutter app's real screens into promo videos and
narrated walkthroughs. It has these parts:

| Path | What it is |
| --- | --- |
| `blaq_reel/` | A Dart package: the Mac editor and 3D renderer for `.reel` scene scripts (`lib/editor.dart`; `lib/src/doc/`, `script/`, `shot/`, `stage3d/`, `editor/`, `sound/`, `export/`, `notes/`), the older engine (`lib/src/`), the narration core and looks (`lib/src/narration/`, `lib/src/looks/`), the style packs (`lib/src/packs/`), and the command-line tool with its browser studio (`lib/cli/`, `bin/`). |
| `skill/blaq-reel/` | An agent skill: `SKILL.md` (how an agent makes a film headless on a Mac: install, doctor, init, the host and kit, a `.reel`, stills and notes, render and export), `reference.md` (every command, the `.reel` lines in brief, the build, lock and watchdog, and the older JSON reels: their specs, Dart API and commands), `MOTION.md` (how a reel moves: eases, durations, the camera, bans) and `TECHNIQUES.md` (every technique a film can use, the styles as mixes, the variety rules and a worked example). Agents in *other* repositories read it to use BlaqReel. |
| `docs/` | `guide/` (the guides for people: quick start, how it works, making a film, setting up, the command line, troubleshooting, and the older JSON reels' narration, studio, specs and packs), `scene-script.md` (the `.reel` grammar: the contract the script code works to), `narration.md` (the narrated spec, the plan and the files: the contract the narration code works to), `looks.md` (the 24 looks), `contributing-looks.md` (how to add one), the examples `narration-spec.example.json` and `narration-plan.example.json`, and `media/` for the README and the guides. |
| `docs-site/` | The docs site (Astro Starlight): `scripts/sync.mjs` turns the guides, the skill's files, `INSTALL.md` and the changelog into its pages, so each is written once; its own pages are the home, the technique gallery (`src/data/techniques.json` with a clip of each in `public/clips/`) and the examples. `npm run dev` from there. |

Apps use BlaqReel as a dev dependency; their reels live in their own
`app_reels/` folder. `INSTALL.md` sets one up, and `reference.md` shows a
host, a kit, a spec and a Dart reel in full.

`README.md` is the way in for people, with examples; the guides in
`docs/guide/` hold the rest. `blaq_reel/CHANGELOG.md` records what
changed.

## The rule: documentation changes with the code

**Every change to what BlaqReel can do ships with its documentation, in the
same commit.** The skill is how other agents learn BlaqReel; if it falls
behind, they write reels that don't work or miss what the tool can do.

When you change any of the following, update the files listed against it:

| You changed | Update |
| --- | --- |
| A command or option in `lib/cli/cli.dart` | `reference.md` → The command line; `docs/guide/command-line.md`; `SKILL.md` if the workflow uses it |
| A spec key (anything `lib/src/spec.dart` reads) | `reference.md` → The spec; `docs/guide/specs.md` → Promos as data |
| A narrated spec key, action, reveal, transition or plan field (`lib/src/narration/`) | `docs/narration.md` first (it is the contract), then `reference.md` → Narrated reels and `docs/guide/narrated.md`; `narration-plan.example.json` if the plan's shape changed |
| A look (`lib/src/looks/`) | `docs/looks.md`, the look tables in `docs/guide/narrated.md` and `reference.md`; `docs/contributing-looks.md` if a look can now set something new |
| The engine's public API (`lib/src/`, `lib/src/packs/`) | `reference.md` → Reels in Dart; `docs/guide/packs.md` → The building blocks |
| The studio or its editor (`lib/cli/studio*.dart`, `editor_page.dart`, `editor/`) | `docs/guide/studio.md`; `docs/narration.md` → The studio's endpoints; `SKILL.md` if it changes how a person and an agent work together |
| A voice provider, a setup step or an environment variable (`lib/cli/voice/`) | `INSTALL.md` step 10; `docs/narration.md` → Voice and timing; `docs/guide/setup.md` → Requirements |
| Where files go (`app_reels/out/`, `app_reels/media/`) | `reference.md` → Output; `docs/guide/command-line.md` → Output |
| `check-machine.sh` (the plain-shell check before Flutter is there) | `INSTALL.md` step 1; `reference.md` → Setting up; `docs/guide/setup.md` and `quick-start.md`; its sizes stay those of `setupSizes` in `setup_check.dart` (`test/check_machine_test.dart` compares them) |
| Setting up in an app (`init`, `doctor`, the editor package, the host, the kit) | `INSTALL.md`; `SKILL.md` → steps 3–5; `reference.md` → Setting up, The host and the kit; `README.md` → Quick start; `docs/guide/quick-start.md` and `setup.md` |
| The brief (`lib/cli/brief.dart`, `features.dart`: its keys, values, paces, grounds, `brief --features`) | `reference.md` → The brief first (it is the format), then `SKILL.md` → steps 2 and 4 (the questions), `INSTALL.md` steps 4 and 7, `docs/guide/making-a-film.md` → The brief, `docs/guide/command-line.md` |
| The `.reel` grammar (`lib/src/script/schema.dart`, the parser, the writer) | `docs/scene-script.md` first (it is the contract), then `reference.md` → The scene script in brief, `TECHNIQUES.md` for a line a film can use as a technique, and `SKILL.md` if the sketch there uses it |
| A Mac-path command or option (`render`/`stills` of a `.reel`, `export`, `repeat`, `doctor`, `init`; `lib/cli/mac_*.dart`, `doctor.dart`, `export_command.dart`, `repeat.dart`) | `reference.md` → Commands for a scene script and The build, the lock and the watchdog; `SKILL.md` where the flow uses it; `INSTALL.md` if setting up changes |
| A technique a film can use (a new `.reel` line or move in `TECHNIQUES.md`) | `TECHNIQUES.md`, then the docs site's gallery: an entry in `docs-site/src/data/techniques.json` (its lines, which `test/docs_techniques_test.dart` parses) and a clip of it on Khumio in `docs-site/public/clips/` |
| A new page of documentation | write it in `docs/guide/` (or where it belongs), then add it to `pages` in `docs-site/scripts/sync.mjs` and the sidebar in `docs-site/astro.config.mjs`; run `npm run build` there and check the links |
| Anything a user would notice | `blaq_reel/CHANGELOG.md`, under the version being worked on |

Before you finish, check:

1. Every option in `cli.dart` and the subcommands (`hero.dart`,
   `clips.dart`, `translate.dart`, `beats_command.dart`, `doctor.dart`,
   `mac_render.dart`, `export_command.dart`, `repeat.dart`) appears in
   `reference.md`'s command tables, and in `docs/guide/command-line.md`'s.
2. Every key `spec.dart` reads (`json['…']`, `b['…']`, `end['…']`) appears
   in `reference.md`'s spec tables, and every key the narration code reads
   in `docs/narration.md`.
3. Examples in `SKILL.md` and `reference.md` still match the code: names,
   defaults, file paths.

## Writing the skill

`skill/blaq-reel/` is read by agents of every kind, in other people's
repositories. So:

- **No machine-specific paths.** Paths are relative to the app's folder or
  to the skill's own folder. Never `/Volumes/...` or `/Users/...`.
- **No tool-specific names.** Say "render a still and look at it", not the
  name of one agent's tool. Commands are shell commands any agent can run.
  The one exception is the brief's questions: Claude Code asks them with
  its AskUserQuestion picker, so the skill names it, with the chat form
  for every other agent beside it.
- **Plain, exact language.** Short sentences, concrete values, real
  defaults. Say what the person decides and what the agent does.
- **Generated media is optional.** Only an agent that can generate images or
  video offers it, and only after the person says yes.
- **Pure product.** Reels, examples and generated media show the app: no
  people, presenters, faces, hands or characters.
- **Keys from the environment only.** The skill never tells an agent to
  write an API key into a file.
- **Licences are part of the workflow.** Apple `say` voices are drafts
  only; OpenAI voices must be disclosed to viewers; ElevenLabs' free plan is
  not for commercial use.
- `SKILL.md` keeps its front matter (`name`, `description`); the
  description says when to use the skill. Keep `SKILL.md` about the
  workflow and `reference.md` about the facts.

## Commands

From `blaq_reel/`:

```bash
flutter pub get
dart analyze            # must report no issues
flutter test            # must pass
dart format lib test bin
```

From an app that uses BlaqReel: `dart run blaq_reel <command>`; see
`reference.md`.

## How the code is laid out

- `lib/src/`: the engine.
  - `time.dart`: Track, Ease, TimeWarp, the clock.
  - `camera.dart`, `motion.dart`.
  - `layer.dart`: Device, Layer, Lift, Pick, Tap, Scroll, TypeText, Glass.
  - `media.dart`: ReelImage, Media, TapHand.
  - `words.dart`, `backdrop.dart`, `ground.dart`.
  - `scene.dart`: Scene, Transition, Reel, SceneSpan, pace.
  - `audio.dart` + `sfx.dart`: the soundtrack and built-in sounds.
  - `stage.dart`: ReelStage draws a reel at a moment.
  - `render.dart`: ReelRenderer: stills, video, previews.
  - `deliver.dart`: posters, loops and chapters beside each final.
  - `loudness.dart`: the two-pass master level. `lens.dart`: depth of field.
  - `fonts.dart` + `fonts/`: faces the package bundles (Anton, SIL OFL).
  - `reel_locale.dart`: drawing a reel in another language.
  - `spec.dart`: ReelSpec reads a reel as data (sending specs with `lines`
    to `NarratedReel`); ReelKit.
  - `runner.dart`: `blaqReelMain`, the tasks the CLI drives, the render worker's `serve` loop.
- `lib/src/narration/`: narrated reels.
  - `model.dart`: the script, anchors, actions (`ActionKind`), reveals,
    transitions and `Timing`. **Pure Dart.**
  - `plan.dart`: `narrationPlan`, every moment the engine draws and the
    studio shows, with the beats, looks and end card resolved. **Pure Dart.**
  - `outputs.dart`: the voice script and TTS text. **Pure Dart.**
  - `deliver.dart`, `variants.dart`, `variant_files.dart`, `languages.dart`:
    chapters and poster and loop maths, languages and hooks. Pure Dart.
  - `journey.dart`: the one-take camera's path (Flutter).
  - `narrated.dart`: `NarratedReel`, which builds the `Reel` from the plan,
    the kit and the looks (Flutter).
- `lib/src/looks/`: the 24 looks, one file each, with `catalogue.dart`
  (**pure Dart**: ids, names, moves), `mix.dart` and `beats.dart` (pure
  Dart: which look is in force, the script's moments for props),
  `look.dart` (what a look can set), `registry.dart` (ids to builders).
- `lib/src/moves/`: what is drawn over a screen: the push, morph, cursor,
  brackets, counts, pills, tips, orbits, the end card's button; and product
  diagrams (`diagram*.dart`), whose model and plan maths
  (`diagram_spec.dart`) are pure Dart and exported by `narration.dart`.
- `lib/src/beats/`: finding a track's beats and snapping a reel to them.
- `lib/src/hero/` + `lib/hero/`: 3D hero clips: scenes and their cache in
  Dart, the three.js renderer page and the mood presets.
- `lib/src/clips/`: device clips: the manifest, the flow, fitting and
  `ScreenClip`.
- `lib/src/packs/`: GlassLayers, KineticLaunch, DarkGlow, StoryAd, Brand.
- `lib/narration.dart`, `beats.dart`, `hero.dart`, `clips.dart`: the pure
  Dart libraries the CLI and tools import.
- `lib/cli/`: the command line. **It must not import Flutter**: a plain
  `dart run` has no `dart:ui`. That is why `sfx.dart` is apart from
  `audio.dart`, why the narration core, `catalogue.dart` and the delivery
  maths are pure Dart, and why the CLI reaches the engine only by running
  `flutter test` on the app's `render_test.dart` (the older path) or by
  launching the app in render mode: its headless build in Flutter's own
  runner (`lib/cli/headless_app.dart`), or its Mac build
  (`lib/cli/mac_app.dart`); `mac_render.dart` picks the lane and
  `lib/src/export/launch.dart` watches the launch.
  - `studio.dart`: the studio's server, its render worker and endpoints
    (`/api/n/*` for narration).
  - `editor_page.dart`: the hand-written narration editor, served at
    `/old` while the React editor reaches parity.
  - `editor_app.dart`: finds the React editor's build (`lib/editor/`).
- `editor/`: the studio's editor, a React + Vite + TypeScript app
  (`npm run dev` against a running studio, `npm run build` into
  `lib/editor/`, which is committed; `npm test` runs Vitest). See
  `editor/README.md`.
  - `voice/`: voicing (Kokoro, OpenAI, Azure, ElevenLabs, say), listening
    with whisper.cpp, aligning, `voice setup`.
  - `narration_draft.dart`, `narration_check.dart`,
    `narration_inventory.dart`: drafting a script with Claude Code and
    checking it against the app.
  - `translate.dart`, `app_strings.dart`, `variants_*.dart`,
    `hook_draft.dart`: languages and hooks.
  - `hero.dart`, `clips.dart`, `beats_command.dart`: the hero, clip and
    beats commands.
  - `worker.dart`: the kept-running renderer.
  - `files.dart`: reveal, open, clean.
  - `ai.dart` + `claude_run.dart`: drafting with Claude Code.
  - `board_command.dart`: `storyboard <film>.reel`, the page from
    `lib/src/board/` (pure Dart: the script's tree read into shots and
    sketches, and the page; nothing built or launched).
  - `screens_command.dart` + `app_screens.dart`: `screens [words]`, what
    staging a screen takes, read from the app's code with patterns (pure
    Dart).

### Rules for the narration code

- **Pure Dart where the CLI reads it.** `narration/model.dart`,
  `narration/plan.dart`, `narration/outputs.dart` and `looks/catalogue.dart`
  (and `mix.dart`, `looks/beats.dart`, `moves/diagram_spec.dart`, the
  delivery maths) never import
  Flutter, directly or through another file. `package:blaq_reel/narration.dart`
  exports them; the command line, the studio and the engine all use the same
  functions, so a moment means the same thing everywhere.
- **Times are seconds on the video's clock.** The engine converts to
  `Duration` at its edge.
- **The command line makes files; the engine reads them.** Voicing,
  listening, Chrome and simulators happen in `dart run blaq_reel …`; the
  engine inside `flutter test` only reads `timing.json`, the take, hero
  frames and clip frames, and stops with the command to run when they are
  missing.
- **Never branch on a look's id.** No `if (look.id == …)`, no `switch` on
  an id, anywhere. A look is data: if one needs something new, add a field
  to a `Look` part or a value to a move enum in `catalogue.dart`, handle it
  in `narrated.dart` for every look, and document it in
  `docs/contributing-looks.md` and `docs/narration.md`.
- **Do not change Clean Studio's defaults.** `test/looks_golden_test.dart`
  compares its frames with saved ones; set values in your own look.
- **A spec without `lines` builds exactly as before.**

### Adding a look

Read [`docs/contributing-looks.md`](docs/contributing-looks.md). In short:
one file in `lib/src/looks/` exporting `Look fooLook(Brand, LookContext)`,
an entry in `catalogue.dart` (id, name, one line, suits, preview colours,
default moves), a line in `registry.dart`, an export in `lib/blaq_reel.dart`;
run `test/looks_test.dart` (it builds, paints and checks contrast for every
registered look) and look at stills in wide and vertical; then add it to
`docs/looks.md`, the look tables in `docs/guide/narrated.md` and `reference.md`, and the
changelog.

## Constraints that bite

- **Everything on the stage is a function of the reel's time.** Screens are
  built once and kept; the clock never rebuilds them.
- **Real I/O inside a widget test only finishes in `tester.runAsync`** or
  done synchronously. An awaited disk, network or process call outside it
  hangs with no error. Pictures are decoded this way
  (`ReelImage.decodePending`).
- **A test pump draws only scheduled frames.** Anything waiting on a
  post-frame callback must `scheduleFrame()`.
- **`debugDisableShadows`** must be true again before a test ends; the
  renderer turns it off only around each frame.
- **Throttled `debugPrint` waits on a timer the test clock never runs.**
  In the render worker, use `debugPrintSynchronously`.
- **The editor in the studio mirrors the renderer** (camera, timing, word
  layout, pace): change one, change the other, and check them side by side
  with a still and a screenshot.
- **Look at stills before calling a reel done.** `dart run blaq_reel check <reel>` draws one at every action and flags taps that miss; then `render --draft`; then the final once.

## Conventions

- `///` doc comments on everything public, saying what it is and why.
- Tests are Given-When-Then, in `blaq_reel/test/`.
- Words on screen in examples come from what the app really does; never
  invented claims.
- Commits: plain, imperative subject; a body that says why. **No AI
  attribution or co-author trailers.**
- The repository, `Creative-Blaq-Studios/blaqreel`, is public and MIT
  licensed: every file, commit message, branch and tag is read outside the
  studio, and so is the history. Ordinary pushes to `main` are fine; ask
  before anything that changes its visibility, creates releases, or
  publishes the package. Nothing private goes in: no keys or tokens, no
  `.env` files, no machine paths (`/Volumes/...`, `/Users/...`, an
  agent's scratch folder), no personal data, and no client app's code,
  screens or name (Khumio, the studio's own app, is the one example).
