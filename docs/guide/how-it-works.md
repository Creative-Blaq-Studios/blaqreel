# How BlaqReel works

## What's in this repository

| Path | What it is |
| --- | --- |
| [`blaq_reel/`](../../blaq_reel) | The Dart package: the Mac editor and 3D renderer (`package:blaq_reel/editor.dart`), the engine (`package:blaq_reel/blaq_reel.dart`), the narration core (`package:blaq_reel/narration.dart`), four style packs (`package:blaq_reel/packs.dart`), 24 narrated looks, and the command-line tool (`dart run blaq_reel …`) with the browser studio. |
| [`skill/blaq-reel/`](../../skill/blaq-reel) | An agent skill for Claude Code, Codex, Cursor or any AI agent: it sets BlaqReel up in an app and makes a film from the terminal (a `.reel` script, stills to give notes on, the render), and still covers the older JSON reels. |
| [`docs/scene-script.md`](../scene-script.md) | The `.reel` scene script: every line and value. |
| [`docs/narration.md`](../narration.md) | The complete reference for narrated reels: every key, action, look rule and file. |
| [`docs/looks.md`](../looks.md) | The 24 looks, with their moves. |
| [`docs/contributing-looks.md`](../contributing-looks.md) | How a look is built, and how to add one. |
| [`INSTALL.md`](../../INSTALL.md) | How an AI agent installs BlaqReel in any Flutter app, step by step. |
| [`AGENTS.md`](../../AGENTS.md) | The rules for AI agents working on BlaqReel itself. |

## How it works

A film, a `.reel` scene script, renders through a build of the app with
BlaqReel inside:

```
 your app's screens ──► host.dart ──► the 3D stage ──► the app's own build ──► FFmpeg ──► MP4
 (real widgets,         (theme,       (the phone,       (app_reels/editor/,     (encode, the
  staged in kit.dart)   fakes)        camera, parts,     a frame clock, one      mixed sound,
                                      words)             frame at a time)        every shape)
```

The older JSON reels render inside `flutter test`, with a 2D phone:

```
 your app's screens ──► host.dart ──► the stage ──► flutter test ──► FFmpeg ──► MP4
```

1. **The host** (`app_reels/host.dart`) wraps any screen the way the app
   draws it: theme, fonts, providers, demo data. It is usually the same
   set-up your widget tests or store screenshots already use.
2. **The kit** (`app_reels/kit.dart`) stages the screens a film can show,
   each in its demo state, with the app's type and colours.
3. **A film** is a run of scenes. Each scene puts a screen on the 3D phone,
   points a camera at it, lifts parts of the screen toward the viewer,
   types into real fields, taps real buttons, and sets words over it all.
4. **The renderer** is the app itself, built by `render` when its build
   is missing or stale. By default that build is headless: the app's Dart
   and assets, started in the runner every Flutter install carries, drawing
   on the Mac's GPU with no Xcode build and no window. `--lane app` uses
   the app's Mac build instead (made with Xcode, its window out of sight),
   which is also what the editor is. Either way it moves a frame clock one
   frame at a time, captures each frame and pipes it to FFmpeg, then mixes
   the music, voice and sound cues.

Because it is the real widget tree, a lifted card is the real card, an
amount typed into a money field is formatted by the app, and a reel never
goes stale when the design changes.

## A promo or a narrated reel?

| | A promo (style pack) | A narrated reel |
| --- | --- | --- |
| **For** | a short ad, a launch, a feed post: the feeling of the app | showing how something is done, or explaining one idea |
| **Length** | 10–60 s, set by you; the beats fit | set by the voice |
| **Words** | a word or a line per beat | a spoken script, shown as it is said, with captions |
| **Sound** | music and effects | a voice (generated, recorded or none), the music ducked under it |
| **Made as** | `beats` in a spec, or Dart | `lines` in a spec |
| **Look** | Glass Layers, Kinetic Launch, Dark Glow, Story Ad | any of 24 looks, mixed by chapter |

Both are specs in `app_reels/specs/`, rendered by the same command, in
every format.

## Who makes it: the studio, an agent or Dart

A film (`.reel`) is written by an AI agent from the terminal (the skill),
in the Mac editor (`dart run blaq_reel edit app_reels/shots/<film>.reel`),
or by hand in any text editor (`lsp` checks it; `editors/vscode/` sets up
VS Code). The older JSON reels are made these ways:

| Way | Best for | Start with |
| --- | --- | --- |
| **The studio** | Making it yourself: the editor for narrated reels and promos, the AI drafting as much or as little as you want | `dart run blaq_reel studio` |
| **An AI agent** (Claude Code, Codex, Cursor…) | Describing it and deciding at each step | "Make a narrated walkthrough of adding an expense" |
| **Dart** | Full control, custom scenes, new packs | a file in `app_reels/cuts/` |

All three render the same way. The studio and the skill save a reel as data
in `app_reels/specs/<name>.json`; Dart reels are registered in
`render_test.dart`.
