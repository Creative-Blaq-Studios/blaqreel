# BlaqReel

**Promo videos and narrated walkthroughs made from a Flutter app's real screens.**

<p align="center">
  <img src="docs/media/demo.webp" width="100%" alt="The opening of a BlaqReel promo: the Khumio mark, then the app's Home screen tilting in while its shared-wallet card lifts off as a glass layer beside the word Share, then Say it and Scan">
</p>

<p align="center">
  The first 12 seconds of a promo for <b>Khumio</b>, rendered by BlaqReel from the app's own widgets.
  Full 30 seconds, with sound: <a href="docs/media/promo-wide.mp4">wide (16:9)</a> ·
  <a href="docs/media/promo-vertical.mp4">vertical (9:16)</a>
</p>

<p align="center">
  <img src="docs/media/narrated-loop.webp" width="100%" alt="A narrated Khumio walkthrough: the spoken line lights word by word on the left while a fingertip taps the mic, the Say it screen pushes in, and the sentence being said is typed into the app as it is spoken">
</p>

<p align="center">
  A narrated walkthrough of the same app: the script is the timeline. The tap lands on "mic",
  the next screen pushes in, and the sentence is typed as the voice says it.
  A silent loop cut by <code>render --loop</code>. The whole 33 seconds, voiced by the free local Kokoro:
  <a href="docs/media/narrated-wide.mp4">wide (16:9)</a>
</p>

BlaqReel turns the screens you already built into films for social media,
YouTube and websites. Your app's real widgets run live on a 3D phone; a
camera moves round it, parts of the screen lift off the glass, and titles,
music, sound cues and a voice-over with captions play over it. The film is
a plain-text scene script (`.reel`) that you, your AI agent or the Mac
editor write, and a Mac build of your app renders it frame by frame on a
fixed clock, encoded by FFmpeg. Change the app, render again, and the film
follows.

It is not a screen recorder and not a mock-up tool. It is a dev
dependency: nothing ships in your app, and `lib/`, your platforms and your
pubspec (beyond that one line) are never touched. Everything lives in the
app's own `app_reels/` folder.

The older path is still there: promos and narrated walkthroughs written as
JSON specs, drawn inside `flutter test` with a 2D phone, in any of 24
looks, with a browser studio. Most of this README describes it; the skill's
`reference.md` covers both.

> Status: 0.6, early. In use on Khumio, Creative Blaq Studios' finance app.
> MIT licensed. The repository is private: you need access to
> `Creative-Blaq-Studios/blaqreel` on GitHub. Expect the formats to change
> before 1.0.

---

## Quick start

You need a Mac with Xcode and a Metal GPU (any Apple silicon Mac),
Flutter 3.47 or newer, FFmpeg with libx264, and access to the repository.
Ask your AI agent (Claude Code, Codex, Cursor or another), in your Flutter
app's folder:

> Install BlaqReel in this Flutter app. Its install guide is INSTALL.md in
> the private GitHub repository Creative-Blaq-Studios/blaqreel (read it
> with `gh api -H "Accept: application/vnd.github.raw"
> repos/Creative-Blaq-Studios/blaqreel/contents/INSTALL.md`). Then make a
> 30-second vertical promo of sharing a wallet and Say it.

The agent signs `git` in through the GitHub CLI (`gh auth login`, `gh auth
setup-git`) and clones BlaqReel to `~/.blaqreel`. Then, before anything
heavy, it asks you a few rounds of questions, each with a "You decide"
option: how much you want to decide, where the video goes, how long, voice
and music; then the features by name, the pace, the look and where the
music comes from (a free track it finds for you, with its licence kept in
`app_reels/music/CREDITS.md`, a file of your own, or a placeholder); then
the words. Answer "Decide everything for me" to skip the rest. It keeps the
answers in `app_reels/brief.md`, so the next film starts from them, and
builds only what they need (no voice-over, no voice set-up). Straight
after the questions it shows you the film's storyboard, a page that plays
the film with its music, and waits for your yes. Then it adds the dev
dependency, runs `doctor` and `init`, makes the host draw your screens with
no backend, and shows you a contact sheet of stills to give notes on.
Then it renders the MP4. The same, by hand:

```bash
dart run blaq_reel doctor                                    # what is missing, each with its fix
dart run blaq_reel init                                      # app_reels/, and app_reels/editor/ on a Mac
dart run blaq_reel stills app_reels/shots/first.reel         # builds the Mac app (minutes, once), then contact.png
dart run blaq_reel render app_reels/shots/first.reel         # app_reels/out/render/first/first.mp4
dart run blaq_reel export app_reels/shots/first.reel --lock machine   # other shapes, clips, see-through layers
```

To adjust a film by hand, open the editor on it:

```bash
dart run blaq_reel edit app_reels/shots/first.reel
```

To update later:

> Update BlaqReel: pull ~/.blaqreel, run flutter pub upgrade blaq_reel in
> the app and in app_reels/editor, then dart run blaq_reel init.

[`INSTALL.md`](INSTALL.md) is the step by step the agent follows, and
[`skill/blaq-reel/`](skill/blaq-reel) is how it makes the film. The rest of
this README is for people.

## Contents

- [Quick start](#quick-start)
- [What's in this repository](#whats-in-this-repository)
- [How it works](#how-it-works)
- [A promo or a narrated reel?](#a-promo-or-a-narrated-reel)
- [Requirements](#requirements)
- [Set it up in an app](#set-it-up-in-an-app)
- [Who makes it: the studio, an agent or Dart](#who-makes-it-the-studio-an-agent-or-dart)
- [Narrated walkthroughs](#narrated-walkthroughs)
  - [The script is the timeline](#the-script-is-the-timeline)
  - [Three ways to work](#three-ways-to-work)
  - [Looks](#looks)
  - [Moves and actions](#moves-and-actions)
  - [Sound](#sound)
  - [Delivery](#delivery)
  - [Languages and hooks](#languages-and-hooks)
  - [Product diagrams](#product-diagrams)
  - [3D hero clips](#3d-hero-clips)
  - [Device clips](#device-clips)
- [The studio](#the-studio)
- [Promos as data: the spec](#promos-as-data-the-spec), including [media](#media)
- [Reels as code](#reels-as-code)
- [The command line](#the-command-line)
- [Output](#output)
- [Length, pace and sound](#length-pace-and-sound)
- [Style packs](#style-packs)
- [The building blocks](#the-building-blocks)
- [Speed](#speed)
- [Things to know](#things-to-know)
- [Troubleshooting](#troubleshooting)
- [Developing BlaqReel](#developing-blaqreel)
- [Contributing](#contributing)
- [Licence](#licence)

---

## What's in this repository

| Path | What it is |
| --- | --- |
| [`blaq_reel/`](blaq_reel) | The Dart package: the Mac editor and 3D renderer (`package:blaq_reel/editor.dart`), the engine (`package:blaq_reel/blaq_reel.dart`), the narration core (`package:blaq_reel/narration.dart`), four style packs (`package:blaq_reel/packs.dart`), 24 narrated looks, and the command-line tool (`dart run blaq_reel …`) with the browser studio. |
| [`skill/blaq-reel/`](skill/blaq-reel) | An agent skill for Claude Code, Codex, Cursor or any AI agent: it sets BlaqReel up in an app and makes a film from the terminal (a `.reel` script, stills to give notes on, the render), and still covers the older JSON reels. |
| [`docs/scene-script.md`](docs/scene-script.md) | The `.reel` scene script: every line and value. |
| [`docs/narration.md`](docs/narration.md) | The complete reference for narrated reels: every key, action, look rule and file. |
| [`docs/looks.md`](docs/looks.md) | The 24 looks, with their moves. |
| [`docs/contributing-looks.md`](docs/contributing-looks.md) | How a look is built, and how to add one. |
| [`INSTALL.md`](INSTALL.md) | How an AI agent installs BlaqReel in any Flutter app, step by step. |
| [`AGENTS.md`](AGENTS.md) | The rules for AI agents working on BlaqReel itself. |

## How it works

A film, a `.reel` scene script, renders through a Mac build of the app:

```
 your app's screens ──► host.dart ──► the 3D stage ──► the app's Mac build ──► FFmpeg ──► MP4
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
4. **The renderer** is the app's Mac build (made by `render` itself when it
   is missing or stale), run with its window out of sight. It moves a frame
   clock one frame at a time, captures each frame and pipes it to FFmpeg,
   then mixes the music, voice and sound cues.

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

## Requirements

| Needed | For | Install |
| --- | --- | --- |
| A Mac with Xcode and a Metal GPU (any Apple silicon Mac) | films (`.reel`) and the editor; the older JSON reels work anywhere | the App Store |
| Flutter 3.47 or newer (Dart 3.12+) | everything | flutter.dev |
| FFmpeg with libx264 | encoding, sound | `brew install ffmpeg` |
| Claude Code (`claude`), signed in (optional) | the AI features: drafting a script or a promo, translating, writing an intro, finding and staging screens | claude.com/claude-code |
| Kokoro (optional) | a free local voice that times its own words, for captions | `dart run blaq_reel voice setup` (into `~/.blaqreel`, nothing system-wide) |
| whisper.cpp (optional) | listening to a recording, or a voice that does not time its words | `brew install whisper.cpp`, or the user-space build in INSTALL.md §10 |
| An OpenAI, Azure or ElevenLabs key (optional) | hosted voices | from the environment only |
| `img2webp` (optional) | animated WebP loops when FFmpeg lacks libwebp | `brew install webp` |
| Chrome or Chromium (optional) | 3D hero clips | google.com/chrome |
| Maestro and a simulator or emulator (optional) | device clips | maestro.mobile.dev; Xcode or the Android SDK |
| macOS speech voices | placeholder voice-over and draft voices only | built in |

Everything works wherever Flutter and FFmpeg do; it is built and used on
macOS, so other platforms are less tried. Without Claude Code, reels are
made by hand in the studio, as specs or as Dart.

`dart run blaq_reel doctor` checks all of it, the optional parts in their
own sections. API keys are read from the environment and never written to
a file.

## Set it up in an app

These steps assume a Flutter app at `my_app/`.

### 1. Add the dependency

From the repository:

```yaml
# my_app/pubspec.yaml
dev_dependencies:
  blaq_reel:
    git:
      url: https://github.com/Creative-Blaq-Studios/blaqreel.git
      path: blaq_reel
      ref: main
```

Or from a checkout beside the app, which is handier while working on
BlaqReel itself:

```yaml
dev_dependencies:
  blaq_reel:
    path: ../BlaqReel/blaq_reel
```

Then `flutter pub get`.

### 2. Create `app_reels/`

```bash
cd my_app
dart run blaq_reel init      # app_reels/: reel.yaml, host.dart, kit.dart, REELS.md; on a Mac the editor package and shots/first.reel
dart run blaq_reel doctor    # the Mac, Flutter, FFmpeg, app_reels/, the editor package, and the optional tools
```

`init` reads the app first: its state management, whether it draws with
`package:material_ui`, its theme, its fonts and its colours (from the app
and the packages it takes by path). It writes a host and a kit from them,
and on a Mac the editor package `app_reels/editor/` (a package of its own
with a macOS target, so the app's pubspec and platforms stay as they are),
its launcher `app_reels/editor_main.dart`, and a five-second starter film,
`app_reels/shots/first.reel`. It ends with the next steps. It keeps files
that are already there (`--force` overwrites), and run again it adds what
is missing and keeps the editor's `blaq_reel` as the app's.

`app_reels/reel.yaml` holds the reel's settings and the brand:

```yaml
name: My App
fps: 30
format: vertical          # vertical, wide, square or portrait
out: app_reels/out
ffmpeg: /opt/homebrew/bin/ffmpeg
music: pad                # a synthesized placeholder; or a path to a track
sound: app_reels/sound    # built-in sound effects and the pad
loudness: -16             # or social (-14 LUFS)

brand:
  ink: "#17181A"
  accent: "#FFD97A"
  paper: "#F1F1F3"
  # Optional: the screens' own page and card colours, quiet text, and what
  # reads on the accent. Grounds are worked out from them (see Looks).
  # page: "#F1F1F3"
  # card: "#FFFFFF"
  # inkSoft: "#65686F"
  # onAccent: "#17181A"
  fonts:
    display: packages/my_shared/Gabarito
    text: packages/my_shared/PlusJakartaSans
```

The kit can pass the app's real theme instead, and every ground then takes
its colours from it (`ReelKit.palette`, below).

### 3. Write the host

`app_reels/host.dart` is the one adapter between the app and BlaqReel.
`init` writes it with the app's theme and the screen on a transparent
`Material`; you add the fakes:

```dart
final host = ReelHost(
  // Every screen, and every lifted widget, is drawn through this.
  wrap: (screen) => ProviderScope(
    overrides: demoOverrides,            // fake data, no network
    child: MaterialApp(
      theme: AppTheme.light,
      debugShowCheckedModeBanner: false,
      // A reel in another language sets the device's language; an app fixed
      // to one language reads it here.
      locale: reelLocale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Material(type: MaterialType.transparency, child: screen),
    ),
  ),
  // The Mac editor and renderer: runs once before the first frame (fakes
  // registered, a clock pinned, pictures cached). The app's fonts load by
  // themselves there.
  prepare: () async {},
  // The older flutter test renderer only: once mounted, and once lifted
  // widgets are in place.
  ready: (tester) async {},
  settle: (tester) async {},
);
```

An app that draws with `package:material_ui` imports it in place of
`package:flutter/material.dart`, and puts the screen inside
`MaterialUiCompatibilityBridge(child: Material(type:
MaterialType.transparency, child: screen))`; `init` writes it that way.
`ReelPalette.fromTheme` takes `package:flutter`'s `ThemeData` only: for a
material_ui theme, pass its colours to `ReelPalette.fromTokens`. The
skill's `reference.md` lists every constructor.

### 4. Stage the screens: the kit

A film, the studio, the drafter and every spec work from a **kit**: the
screens and components a reel can use, the logos, and touches every reel
of the app shares. `init` writes `app_reels/kit.dart` with the app's home
staged when `lib/main.dart` makes it from literals (else none), the app's
fonts as its type and its theme as its palette. For a film, stage the
screens it shows by hand; a `.reel`'s `phone <id>` names one. Filled in, it
looks like this:

```dart
final kit = ReelKit(
  screens: {
    'home': const ReelScreen(HomeScreen(), label: 'Home'),
    'add': const ReelScreen(AddExpenseScreen(), label: 'Add expense'),
    // A piece of the app shown large on its own, doing what it does.
    'save': ReelScreen.component(
      AppBtn.filled(title: 'Save', onTap: () => Future.delayed(1800.ms)),
      label: 'Save button',
      size: const Size(320, 64),
      taps: [Tap(where: Pick.type<AppBtn>(), at: 1.s, press: true)],
    ),
  },
  // Built from the clock, so they animate: `mark` opens a reel,
  // `wordmark` ends it.
  logos: {
    'mark': (t, color) => AppMark(color: color, progress: progress(t, 150.ms, 1500.ms)),
    'wordmark': (t, color) => AppWordmark(color: color, progress: progress(t, 600.ms, 1700.ms)),
  },
  logoSizes: const {'mark': Size(220, 220), 'wordmark': Size(340, 110)},
  statusBar: const MyStatusBar(),   // drawn over every screen
  liftRadius: 24,                   // the app's card corners
  url: 'myapp.com',                 // the end card's address
  // The app's theme, which every ground's colours come from: its real
  // tokens (or ReelPalette.fromTheme(AppTheme.light)). Without it, grounds
  // are worked out from reel.yaml's brand colours.
  palette: ReelPalette.fromTokens(
    page: AppColors.light.bg, card: AppColors.light.card,
    ink: AppColors.light.ink, inkSoft: AppColors.light.ink2,
    accent: AppColors.light.accent, onAccent: AppColors.light.onAccent,
  ),
);
```

```dart
// app_reels/render_test.dart
void main() {
  final config = ReelConfig.load('app_reels/reel.yaml');
  blaqReelMain(config: config, host: host, kit: kit, reels: {});
}
```

Fill in the logos and the web address by hand (or ask Claude Code to "set
BlaqReel up in this app"). For the older JSON reels, the browser studio's
**Screens → Add from the app** takes the inventory of the app's screens and
components, and staging the ones you choose adds them to the kit, each with
its own demo data.

### 5. Tell the AI what the app does

Write `app_reels/copy.md`: what the app really does, in its own words. The
AI drafts only from claims it finds there.

### 6. For narration: the free voice (once per machine)

```bash
dart run blaq_reel voice setup     # Kokoro in ~/.blaqreel: it voices and times every line
brew install whisper.cpp           # optional: only to listen to recordings (or build it: INSTALL.md §10)
```

`voice setup` needs Python 3.10 to 3.13, downloads about 170 MB (2 to 12
minutes), and is safe to run again. With whisper.cpp it also fetches its
English model (148 MB); `--multilingual` adds the multilingual one. Skip it if you only make promos, or only silent
click-throughs.

### 7. Give the skill to your AI agent (once per machine)

The skill (`skill/blaq-reel/`) is plain Markdown any agent can follow:
`SKILL.md` for the workflow, `reference.md` for the facts, `TECHNIQUES.md`
for what a film can do, `MOTION.md` for
how a reel moves (eases, durations, the camera, what is banned). Point your
agent at it:

| Agent | How |
| --- | --- |
| Claude Code | `ln -s /path/to/BlaqReel/skill/blaq-reel ~/.claude/skills/blaq-reel` |
| Codex CLI | add to the app's `AGENTS.md` (or `~/.codex/AGENTS.md`): *"For promo videos, follow `/path/to/BlaqReel/skill/blaq-reel/SKILL.md` and its `reference.md`."* |
| Cursor | a rule in `.cursor/rules/blaq-reel.mdc` saying the same, or add the three files to the chat |
| Any other | give it the three files and ask it to follow `SKILL.md` |

An agent that can generate images or video will offer to make media for
the reel: a background, stickers, a looping clip.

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

## Narrated walkthroughs

### The script is the timeline

A narrated reel is a spec with `lines`. Each line names the screen it plays
on and what is said. Words in `[brackets]` are **anchors**; `do` says what
happens on each.

```json
{
  "format": "wide",
  "look": "clean",
  "voice": { "provider": "kokoro", "voice": "af_heart", "pace": 150 },
  "lines": [
    { "screen": "home", "say": "Paid for the groceries again? Don't type it in.",
      "hold": 0.3, "chapter": "Say it" },
    { "screen": "home", "say": "Tap the [mic],",
      "do": { "mic": { "tap": [0.645, 0.954], "go": "say-it" } } },
    { "screen": "say-it",
      "say": "and just say it: [eight forty-two at Fynbos Market.]",
      "do": { "eight forty-two at Fynbos Market.": { "hear": "842 at Fynbos Market" } } },
    { "screen": "say-it", "say": "It becomes [its own record] as you speak.",
      "chapter": "Check it",
      "do": { "its own record": { "focus": { "type": "SayItRow", "text": "Fynbos Market" } } } },
    { "screen": "end", "say": "Khumio. [Spend, say it, done.]",
      "do": { "Spend, say it, done.": { "go": "end" } } }
  ],
  "end": { "logo": "wordmark", "line": "Spend, say it, done.", "cta": "Get Khumio" }
}
```

Whatever reads the script, BlaqReel **listens to the take** with
whisper.cpp, finds when every word is spoken, and fires each action 0.08 s
before its word. Change a word and voice it again: the taps follow. Targets
are parts named as elsewhere (`{"type": "SaveButton"}`) or, only where
nothing can be named, places in fractions of the screen (a point `[x, y]`,
a box `[l, t, w, h]`): a part fits the ring to itself and follows the app's
layout.

**The app does what the line says.** `hear` feeds the anchor's words into
one of the app's own seams as they are said (the host's `cues`), so the
app's own code makes the record while the voice describes it; the screen
starts as the app does, never staged in its end state. Above, the Say it
screen starts empty and the row the next line focuses is the one the app
just wrote.

The spoken line is on screen, lighting word by word as it is said, with a
step label from each `chapter`. Wide frames put the phone right of centre
and the line beside it; tall frames put the line on a plate under the
phone. The full reference is [`docs/narration.md`](docs/narration.md).

**Draft it.** `dart run blaq_reel draft add-expense "How to add an expense
in ten seconds, for new users" --length 30` asks your own Claude Code for
the lines, their screens and the actions on their words, from the app's
screens and `copy.md`, checks the draft against the app (every screen, part
and anchor; a box drawn on a part that could be named; a line that names a
part and looks at nothing; a `hear` on a cue the host does not offer),
sends it back once with its problems, and writes the spec with what is
still wrong listed. It asks for named parts, and for a `hear` or `type`
wherever the person speaks or types, so the app makes the result itself. `--arc explainer` writes one idea instead of a
task; `--from <reel>` revises a script; `--hooks 3` drafts openings to test.
Read the draft: it cannot see where a tap leads.

### Three ways to work

Choose one at the start. The script, the moves and the look are the same
in all three.

| | A generated voice | Script only | Silent |
| --- | --- | --- | --- |
| **You** | choose a voice | record it yourself, or use any voice tool | nothing |
| **Run** | `dart run blaq_reel voice <reel>` | `dart run blaq_reel script <reel>`, record, then `dart run blaq_reel align <reel> --audio take.wav` | set `"timing": "read"` |
| **BlaqReel** | voices each line, joins them into one take with the pauses, and times every word | writes a voice script with target times, the screen and the anchors in CAPITALS, and a block for a voice tool; then listens to your recording and times it | paces each line for reading; captions and moves follow it |

The voices:

| Provider | | Key (environment only) |
| --- | --- | --- |
| **Kokoro** (the default) | free, local, Apache-2.0: publish what it makes. 54 voices (`af_heart`, British `bf_emma`) | none |
| **OpenAI** | `gpt-4o-mini-tts` reads the spec's `tone` as instructions; `tts-1-hd`. Its policies require telling viewers the voice is AI | `OPENAI_API_KEY` |
| **Azure AI Speech** | any neural voice in your region (`en-GB-SoniaNeural`) | `AZURE_SPEECH_KEY`, `AZURE_SPEECH_REGION` |
| **ElevenLabs** | your own voice id; the free plan is not for commercial use | `ELEVENLABS_API_KEY` |
| **say** (macOS) | **drafts only**: Apple's licence is personal and non-commercial | none |

```bash
dart run blaq_reel voice say-it                          # Kokoro, af_heart
dart run blaq_reel voice say-it --provider openai --voice marin
dart run blaq_reel voice say-it --line 3                 # voice one line again
```

Lines are cached by their words, so changing an action never voices a line
again. Names the listener might mishear go in `voice.names`
(`["Khumio"]`). Keys are sent only to their provider, never written to a
file, log or error message.

### Looks

A look decides how a narrated reel looks: the ground, the type, the phone,
the camera, the moves and the end card. 24 of them; any look plays any
script. One for the reel (`"look": "violet"`), or mixed: by chapter
(`"chapters": {"payoff": {"look": "glass"}}`), by line, by format, and slot
by slot (`"borrow": {"camera": "macro"}`). A light look handing to a dark
one wipes in from the phone rather than fading through grey.

**Every look takes its colours from the app.** A look supplies structure
and motion; the app's theme supplies colour. BlaqReel works out a
`ReelPalette` from the app's own tokens (or reel.yaml's `ink`, `accent` and
`paper`): neutrals in the hue of the app's page, a ground a few tones off
the page so screens read on it, the accent's tint and glow, and two
companions about 20° either side of the accent. No look holds a hue of its
own, so a butter app gets butter and cool grey, a teal app teal.

<p align="center">
  <img src="docs/media/narrated-looks.jpg" width="100%" alt="The same moment of Khumio's narrated walkthrough in eight looks: Clean Studio, Violet Glow, Neon Tech, Drawn World, Colour Blocks, Type Wall, Step Cards and SaaS Motion">
</p>

| Look | | Look | |
| --- | --- | --- | --- |
| `clean` **Clean Studio** | the app's pale greys with a field of its accent, the camera closing in on each part (default) | `spot` **Spotlight Guide** | everything dims but the phone; a tooltip names each tap |
| `glass` **Glass Layers** | the line on frosted glass, lifted parts sharp over a soft screen | `tilt` **Brand Tilt** | the phone leaning on a flat brand field, steps numbered beside it |
| `kinetic` **Kinetic Launch** | slow colour, bold words, the key one in the accent | `pills` **Caption Pills** | a coloured pill under the phone carries each line |
| `glow` **Dark Glow** | near black, the phone glowing at its edges | `macro` **Macro Dark** | a close camera skims tilted panels, deep focus blur, no cuts |
| `story` **Story Ad** | big words a few at a time on cards: an ad that talks | `words` **Word Cards** | a full-frame card names each chapter |
| `steps` **Step Cards** | big numbered steps, the control named in bold | `shapes` **Shape System** | shapes move with the voice; the phone arrives at the payoff |
| `type` **Type-led** | huge words; a small phone comes forward as proof | `neon` **Neon Tech** | the app's greys at night, rings glowing in its accent, dashboards lit from within |
| `bleed` **Full-bleed UI** | the screen fills the frame and cuts hard | `data` **Data Panels** | dashboards stacking in 3D; parts fly out as callouts |
| `saas` **SaaS Motion** | an airy gradient of the accent's tint, frosted panels, a pointer doing the work | `tunnel` **UI Tunnel** | one camera flies down a corridor of screens |
| `violet` **Night Glow** | the app's palette taken deep, typed lines, screens through a star, a white end | `drawn` **Drawn World** | the app in a hand-drawn country; no characters |
| `blocks` **Colour Blocks** | the accent, then its companions, a field each chapter; heavy condensed capitals | `orbit` **Orbit Rings** | cards fanned, rings and coins orbiting a dark phone |
| `wall` **Type Wall** | walls of giant key words, a grid of phones at each chapter | `hero` **Hero 3D** | the world between 3D hero clips |

`dart run blaq_reel looks --narrated` lists them; `dart run blaq_reel looks
<reel> --narrated --at 4,9` renders those moments in each, side by side.
More in [`docs/looks.md`](docs/looks.md).

### Moves and actions

| Action | On its word |
| --- | --- |
| `tap` | a fingertip arrives, presses and ripples (`"press": true` presses the real button). `"hand": "cursor"` on the reel makes it a desktop pointer that glides and clicks |
| `type` | text typed into the real field key by key, through its formatters, or drawn into a box over the screen word by word as it is said |
| `focus` | the camera closes in on a part, the rest dimmed; marked by a `ring`, corner `brackets`, or lit alone (`spot`) |
| `lift` | the part rises toward the camera with its shadow |
| `go` | the next screen arrives: `push` (as a phone's navigation does), `morph` (the phone folds through a shape into the next), `zoomThrough`, `cut`, or `fly` (one camera flying between screens waiting in space) |
| `scroll` | the screen's list scrolls |
| `count` | a figure on the screen counts up to its value, in the figure's own type |
| `pill` | a pill pops beside a part ("Saved"), with a tick that draws itself |
| `tip` | a tooltip names a control |
| `orbit` | chips (Cash, Card, Bank) come out of the phone and orbit it, joined by flowing lines |
| `hero` | a rendered 3D hero clip plays, full frame or in a box |
| `clip` | a recording of the real app plays inside the phone's screen |
| `hear` | the app hears the words as they are said, through its own seam, and makes what follows itself |
| `diagram` | copies of the app's parts lift out beside the phone and explain what it does |

**How the words arrive** (`reveal`, on the reel or a line): `spoken` (faint
words lighting as said), `type` (typed behind a caret), `mask` (each word
rising from behind its line), `swap` (ink, the key words turning to the
accent as they are said).

**The end card.** `end.morph: true` folds the phone into the logo's own
shape and flies it to where the logo lands. `end.cta` adds a button under
the line that rises in and is pressed (`"cta": {"text": "Get Khumio",
"url": "khumio.app"}`).

### Sound

- **The voice** plays as one take; **the music ducks 14 dB under exactly
  the words**, falling 0.2 s before each stretch and back over 0.6 s.
  Cues play on taps, screen changes, pills and the end card.
- **Loudness**: -16 LUFS by default, -14 with `loudness: social` (reel.yaml)
  or `render --loudness social`; true peak about -1 dBTP.
- **Beats**: `dart run blaq_reel beats <track>` finds a track's tempo, beats
  and bars once and keeps them. `"beats": true` moves screen changes, look
  changes and the end card onto the nearest beat (never a word or a tap);
  `"music": {"file": "…", "offset": "auto"}` starts the music so a bar lands
  on the first change, `"endOnBeat": true` so one lands on the end card.
  Packs take `"beatSync"`.

### Delivery

Every render writes, beside each MP4:

| File | |
| --- | --- |
| `<video>.srt`, `<video>.vtt` | captions, on the video's clock |
| `<video>.chapters.txt` | YouTube chapters (`0:00 Say it`), when YouTube would show them (three or more, each at least 10 s); the chapters also go into the MP4 |
| `<video>.jpg` | a poster image drawn by the engine: 1280×720 for wide. `"thumbnail": {"line": 3, "title": "Say it, done"}` picks the moment and sets a title beside the phone |
| `<video>-loop.webp`, `.gif`, `.mp4` | a silent loop, seamless, when asked: `--loop 4.2-10.6` or `"loop": {"from", "to"}` |

`--4k` renders 2160p, the screens painted again at that size. `--quick` is
a fast look at preview quality; `--half` is quicker and soft.
`--no-chapters`, `--no-thumbnail` and `--loop off` turn the extras off.

### Iterate fast

A final takes minutes a format, and most faults (a tap that missed its
button, a focus on a part that is not on the screen) show in one frame. So:
**check, then draft, then the final once.**

```bash
dart run blaq_reel check <reel> -f wide        # stills at every action, in seconds
dart run blaq_reel render <reel> --draft       # the whole video, small and quick
dart run blaq_reel render <reel> -f all        # the final, once, formats at once
```

- **`check <reel>`** draws one still at every action's word time (a
  narrated reel's `tap`, `focus`, `lift`, `hear`, `go`…; a reel without a
  script, its taps and named focuses), and the first and last frames, in
  one test process, moving forward through the reel once. They land in
  `out/check/<reel>-<format>/NN-<action>-<t>s.png` with an `index.html`
  beside them that lists each still with its line, word and action. It
  also reports what the engine can see for itself, and exits non-zero on
  any of it:
  - a tap or press whose part was not found on its screen (or sits off it);
  - a real press (`"press": true`) after which the screen looks the same;
  - a focus on a part that is not on its screen, or is scrolled off it;
  - the app still on its splash after the reel's first scene.

  The app is moved on in strides rather than every frame, so a long
  animation can be caught earlier or later than the render shows it. A
  press that finds nothing is also reported by `render`, as it happens.
- **`render --draft`** is half size, 15 fps and no motion blur, encoded
  with the Mac's hardware encoder when FFmpeg has it (`h264_videotoolbox`;
  else libx264 `ultrafast`), into `out/drafts/`, with the soundtrack. It
  writes no chapters, poster or loops. Finals are unchanged: libx264, the
  same settings and the same bytes as before.
- **`render -f vertical,wide` (or `all`)** runs one process per format at
  once, up to `--jobs N` (default from the core count: 1 under four cores,
  2 up to eleven, then 3; more formats than jobs share a process). Each has
  its own `last-<format>.log` and its lines are tagged `[wide]`. A process
  starts once the one before it is past the app's build and drawing, since
  two builds of one app write over each other's native assets. With
  `--jobs 1` it is one process, as before.


### Languages and hooks

- `dart run blaq_reel translate say-it --to fr,pt` translates a narrated
  reel with your Claude Code: each line for speech, its anchors moved onto
  the words the action lands on, typed text and button labels as the app
  shows them in that language (from its ARB files). It writes
  `app_reels/specs/say-it.fr.json` beside the reel, holding only what
  changes.
- `voice`, `align`, `script`, `stills` and `render` take `--lang fr` (or
  `fr,pt`, or `all`). A render in French draws the app's screens in French
  and writes `say-it-wide.fr.mp4` with French captions, chapters and poster.
  Kokoro speaks English, Spanish, French, Hindi, Italian, Japanese,
  Brazilian Portuguese and Mandarin; other languages go to Azure.
- **Hooks** are alternative openings, in the spec's `"hooks"`. `render
  <reel> --hooks` makes one video each (`-hook1`, `-hook2`), voicing only
  the hook's own lines; `draft --hooks 3` drafts three to test.

### Product diagrams

A `diagram` action explains what the product does with the app's own
widgets, outside the phone: copies of real rows rise out of the screen and
take a form while the phone makes room.

| Form | |
| --- | --- |
| `collapse` | many rows gather into fewer: "8 payments → 3 transfers" |
| `flow` | steps light in turn as they are said: "Add it → Split it → Settle it" |
| `total` | rows stack and a total counts up from the figures they show |
| `compare` | before and after, side by side or wiped across |

```json
"do": { "squares it all up": { "diagram": { "collapse": {
  "from": "home/PaymentRow", "to": "settle/TransferRow",
  "label": "8 payments → 3 transfers", "merge": "three" } } } }
```

### 3D hero clips

A hero clip is a few seconds of the app's own screens and parts on simple
3D objects (a phone, thick cards, coins with the app's mark, frosted glass,
rings), lit and filmed with real depth of field, soft shadows and motion
blur. It renders offline in **headless Chrome** (no Node, no network):

```bash
dart run blaq_reel hero new orbit --mood orbit    # app_reels/hero/orbit.json
dart run blaq_reel hero render orbit --draft      # 16 samples a pixel, quick
dart run blaq_reel hero render orbit -f vertical  # 128 samples: 40–90 s for 4 s
```

Play one on a word (`{"hero": "orbit"}`), as the opening (`"open": {"hero":
"orbit"}`), or in a box in any spec's `media`. Moods: `studio`, `orbit`,
`desk`, `macro`. Needs Chrome or Chromium; `doctor` says whether it is
found.

### Device clips

For what widgets cannot draw in a test (a camera preview, a map, the share
sheet, a permission dialog), a **device clip** records the real app on an
**iOS simulator** or a running **Android emulator**, driven by a
**[Maestro](https://maestro.mobile.dev)** flow written from the script, and
plays it inside the phone's screen on its word.

```bash
dart run blaq_reel clip new share --from say-it --line 2   # app_reels/clips/share.yaml
dart run blaq_reel clip record share --device ios          # records, trims, caches
```

```json
"Share": { "tap": {"type": "ShareButton"}, "clip": {"flow": "share", "speed": "fit", "hold": true} }
```

`clip record --by-hand` records while you drive the app; `clip import
<video>` uses any recording. Needs Maestro and Xcode's simulator or the
Android SDK; `doctor` lists them.

## The studio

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

## Promos as data: the spec

A promo is `app_reels/specs/<name>.json`. Parts are found
by the names the map gives them, so a spec needs no Dart. Specs whose name
starts with `_` are the studio's scratch files and stay out of the lists.
(A narrated reel's spec is in [`docs/narration.md`](docs/narration.md).)

```json
{
  "pack": "glass",
  "format": "vertical",
  "look": "mesh",
  "length": 30,
  "sound": "effects",
  "open": { "logo": "mark", "lines": ["Who paid for {groceries}?"], "length": 3.4 },
  "beats": [
    {
      "screen": "add",
      "word": "Add it.",
      "move": "tap",
      "parts": [
        { "type": "TextField", "to": [-9, -174], "scale": 1.18,
          "typing": { "text": "5000", "at": 4150, "every": 220 } },
        { "type": "AppCard", "text": "FOR", "layer": 2 }
      ],
      "words": { "places": { "vertical": { "pos": "bl", "dy": 9.2 } } }
    }
  ],
  "end": { "logo": "wordmark", "line": "Shared money, no awkward chats.", "length": 4.7 }
}
```

### The reel

| Key | Values | |
| --- | --- | --- |
| `pack` | `glass`, `kinetic`, `glow`, `story` | the style pack |
| `format` | `vertical`, `wide`, `square`, `portrait` | |
| `look` | `ink`, `mesh`, `butter`, `echo`, `studio`, `grid` | the ground's look (a pack's grounds; narrated looks are another list) |
| `ground` | a [ground](#a-ground) | a moving ground for the whole reel |
| `words` | a [words style](#words) | how every beat's words look |
| `length` | seconds | the video's length: the beats speed up or slow down to fit; the intro and end card keep theirs |
| `pace` | number | how fast the beats play, if `length` is not set |
| `sound` | `all`, `effects`, `silent` | silent renders no audio track |
| `music` | `none`, a path, or `{"file", "offset"}` | `none` is the same as `"sound": "effects"` |
| `beatSync` | `true`, or `{"snap", "within", "at"}` | scene changes snap to the music's beats; the reel keeps its length |
| `open` | an [intro](#the-intro-and-the-end), a logo name, `{"hero": "<scene>"}`, or `false` | |
| `end` | an [end card](#the-intro-and-the-end) | |
| `thumbnail`, `loop` | as for a narrated reel | the poster image and a silent loop |
| `flip` | `true` | the beats swing the other way, first to the left |
| `motionBlur` | frames | blended per output frame |
| `hook`, `problem`, `meetLine`, `proof` | lines | Story Ad only |

### A beat

| Key | |
| --- | --- |
| `screen` | the kit's id for the screen or component |
| `word` | its words (Glass Layers, Story Ad); `line` for Kinetic Launch and Dark Glow |
| `parts` | what lifts, in order: [parts](#a-part) |
| `move` | `lift`, `scan`, `spread`, `fan`, `zoom`, `tap`, `pop`, `orbit` |
| `length` | seconds; 5.6 by default |
| `words` | its own [words style](#words), over the reel's |
| `look`, `ground` | its own ground |
| `zoom`, `framing` | the screen's size and place in frame |
| `media` | [pictures and clips](#media) in this beat |
| `type`, `typeInto` | text typed into a field that stays on the screen, and which field |
| `skip` | `true` leaves it out of the video |

### A part

| Key | |
| --- | --- |
| `type`, `text`, `nth` | which widget: its type, the text inside it, and which of several |
| `to` | `[x, y]` where it lands, from the screen's centre |
| `z`, `scale`, `tilt`, `turn`, `roll` | height, size, rotation in degrees |
| `delay`, `rise` | ms after the screen settles; ms to rise |
| `scan` | `true` for a scan line as it rises |
| `layer` | stacking among the beat's parts, whatever their heights |
| `typing` | `{ "text", "at" (ms into the beat), "every" (ms a key), "sound" }` |

### Words

`color`, `accent`, `size` (80 is a beat word in 9:16), `weight` (100–900),
`reveal` (`letters`, `words`, `type`, `fade`), `at`, `until` (seconds),
`plate` (`none`, `soft`, `solid`), `layer` (`behind` for behind the phone),
and `places`, one per format: `{ "vertical": { "pos": "bl", "dx": 0, "dy": 5, "width": 80 } }`.
`pos` is two letters, `t`/`m`/`b` then `l`/`c`/`r`; `dx`, `dy` and `width`
are percentages of the frame.

### The intro and the end

| Key | Intro (`open`) | End card (`end`) |
| --- | --- | --- |
| `logo` | `mark` by default; `null` for none | `wordmark` by default; `null` for none |
| `length` | seconds; about 1.4 a line, plus 2 for a logo | 4.7 |
| `lines`, `reveal` | hook lines before the logo, and how they arrive | |
| `line`, `url` | | a closing line; the address (`false` for none, the kit's by default) |
| `words` | the lines' style | |
| `lineWords`, `urlWords` | | the line's and address's style |
| `logoScale`, `logoPlaces` | the logo's size, and place per format | same |
| `entrance` | `zoom` for the studio's zoom on top of the logo's own animation | same |
| `fan`, `blur` | | the screens fanned behind it (`false` for none), and how soft (0–4) |
| `off` | `true` turns it off and keeps its settings | same |

### A ground

In the app's own colours, with no hexes:

```json
{ "preset": "silk", "mood": "match", "speed": 1, "seed": 7, "grain": true }
```

`preset` (or `pattern`) is one of `drift`, `aurora`, `breathe`, `orbit`,
`sweep`, `bokeh`, `grid`, `mesh`, `silk`, `ribbons`, `rays`. `mood` is
`match` (the screens' brightness, a few tones off their page; the
default), `lifted` (the same side, toward the accent's hue), `deep` (dark,
whatever the screens are) or `bold` (the accent as the field); `light`
picks a side. `beat` pulses the first colour at that tempo; `grain` (true,
or 0 to 1) adds film grain, drawn in the frame so stills match the video.
Light grounds take dark words. Every pattern is a pure function of time
and `seed`, and moves slower than the screens (cycles of 12 to 30 s at
speed 1); `silk` (slow folds of domain-warped noise) and `mesh` (four
colours melting, their centres wandering) are shaders, with a CPU
fallback.

Or in colours of its own:

```json
{ "pattern": "mesh",
  "palette": { "top": "#F5E6C8", "bottom": "#E8E2F4",
               "colours": ["#FFD97A", "#F2A65A", "#F7E3A8"], "light": true,
               "ink": "#17181A" } }
```

### Media

Pictures and clips, generated by an AI or your own, live in
`app_reels/media/`:

```json
"ground": {"image": "app_reels/media/bg.png", "dim": 0.2},
"hand": {"image": "app_reels/media/hand.png", "tip": [0.32, 0.04], "width": 200},
"media": [
  {"image": "app_reels/media/spark.png", "box": [70, 8, 22, 12],
   "at": 1.2, "until": 4, "move": "float"},
  {"frames": "app_reels/media/waves", "fps": 30, "box": [0, 0, 100, 100],
   "behind": true, "fit": "cover", "opacity": 0.6},
  {"hero": "orbit", "at": 1.5, "box": [50, 0, 50, 50], "behind": true}
]
```

- **A ground picture** fills the frame behind everything and breathes
  slowly; `dim` darkens it (or lightens a light one) so screens and words
  read on it.
- **A hand** does every tap in place of the round fingertip, reaching in
  over the screen and anything lifted; `tip` is where its fingertip is in
  the picture, as fractions. `dart run blaq_reel media cutout` makes one
  from a photo.
- **Media** go on the reel, a beat, the intro or the end card: a picture, a
  folder of frames (`dart run blaq_reel media frames clip.mp4 --name
  waves` turns a video into one), or a rendered 3D hero clip (`hero`). `box`
  is left, top, width and height in percent of the frame; `at` and `until`
  in seconds; `behind` puts it behind the screens; `move` is `none`,
  `float`, `rise`, `drift`, `zoom`, `spin` or `pop`; `fit` is `contain`,
  `cover` or `fill`; `loop: false` holds a clip's last frame.

## Reels as code

A Dart reel is a function from a format to a `Reel`, registered in
`render_test.dart`:

```dart
// app_reels/cuts/promo.dart
Reel promo(ReelConfig config, Format format) => GlassLayers(
  brand: Brand.from(config),
  format: format,
  open: (t) => AppMark(progress: progress(t, 150.ms, 1500.ms)),
  beats: [
    GlassBeat(
      'Share.',
      screen: homeScreen,
      lift: [Pick.type<WalletSummaryCard>()],
      move: GlassMove.spread,
    ),
    GlassBeat(
      'Add it.',
      screen: const AddExpenseScreen(),
      lift: [Pick.type<TextField>()],
      partMoves: [PartMove(typing: PartTyping('186'))],
    ),
  ],
  end: GlassEnd(logo: (t) => const AppWordmark(), logoSize: const Size(340, 110),
      line: 'Shared money, no awkward chats.'),
).build('promo');
```

```dart
reels: {'promo': (format) => promo(config, format)},
```

Below the packs, scenes can be written directly with layers, cameras and
tracks: see [The building blocks](#the-building-blocks) and the skill's
`reference.md`. Narrated reels are built from specs by `NarratedReel`; the
narration core (`package:blaq_reel/narration.dart`) is plain Dart.

## The command line

Run from the app's folder: `dart run blaq_reel <command>`. `<reel>` is a
spec's name (or a Dart reel's); a variant is named with dots (`say-it.fr`,
`say-it.hook2`). `<film.reel>` is a scene script's path; the app and its
Mac build are found from it. `--help` groups the commands: setting up,
films, sound and voice, the older JSON reels.

| Command | What it does |
| --- | --- |
| `init` | Write `app_reels/` and, on a Mac, the editor package and the starter film (`--no-mac` skips them, `--no-pub` skips their `pub get`). `--force` overwrites. |
| `brief` | Print and check `app_reels/brief.md`, the answers the agent asks for before a film (exit 1 when missing or wrong); `--features` lists the app's screens by area, named in plain words with a line each, from its source (nothing is built); `--json`. |
| `doctor` | Check the Mac (macOS, a Metal GPU, Xcode), Flutter, FFmpeg, `app_reels/` and the editor package, and the optional tools: narration (whisper.cpp, its models, Python, Kokoro, whether each API key is set; not needed when the brief has no voice-over, Python and Kokoro required when it has one), loops, Chrome, Maestro and the simulators. ✓ there, ✗ required and missing (exit 1), ○ optional or made later. `--json`. |
| `list` | The reels, their scenes and lengths. |
| `render <reel>` | Render to MP4 and print where each video and what sits beside it went. `-f vertical,wide` or `-f all`, `--fps`, `--no-audio`, `--open`, `--reveal` (show it in Finder), `--quick`, `--half`, `--draft`, `--jobs N`, `--4k`, `--loudness <LUFS\|social>`, `--[no-]chapters`, `--[no-]thumbnail`, `--loop <FROM-TO\|off>`, `--loop-width` (800), `--loop-fps` (20), `--lang <fr\|fr,pt\|all>`, `--hooks`. |
| `stills <reel> --at 1,3.5` | PNG stills at those seconds. `-f`, `--fps`, `--open`, `--lang`, `--hooks`. |
| `render <film.reel>` | A scene script (the Mac editor's `.reel`) rendered without opening the editor: the app's Mac build is found (in `app_reels/editor/`, the package `init` makes, else the app's own `build/`), or built there when missing or older than its sources (`--mode debug\|profile`, `--app`, `--no-build`; a build that does nothing for `--build-stall` seconds, 300, is stopped and made once more; on a Mac other programs keep busy it stops first and says what they are, unless `--busy go`), launched with its window out of sight (`--visible` shows it), under the machine's render lock (`--lock <dir>\|none`; default `$BLAQ_REEL_RENDER_LOCK`, else the folder named in `~/.blaqreel/render-lock`, else `~/.blaqreel/rendering`) and a watchdog (`--start-timeout`, default 120 s to the first frame, one more launch if missed; `--stall-timeout`, default 180 s without progress). Writes `app_reels/out/render/<film>/<film>.mp4` with the film's sound (`--out` elsewhere) and prints its path, frames, length, time taken and speed. While it runs, a progress line (the stage, frames done, the share, frames a second, the time left) stays up to date, also kept in `progress.json` beside the MP4. `--no-audio`, `--open`, `--reveal`. The JSON reels' other options do nothing for a `.reel` and it says so for each: other shapes come from `export`. |
| `storyboard <film.reel>` | The film's plan as one page that plays, from its script alone in a moment (nothing built or launched): a player for the whole film and a panel a shot that plays when clicked (the camera, the phones, the words, the app's actions on the screens, the joins, the voice as captions), each saying what the app does, the camera, the words, the voice, the sounds and the join; a switch for each shape of its `export`; a note on every panel and a button to copy them all. The screens are drawn from the agent's sketches in `app_reels/screens.json`. A check prints, for the agent (never on the page), what would not work as written (an action on a widget the screen does not have, typing with no field to land in, a scroll past the top, words over the phone or off the frame, in each shape) and exits 1 until it is fixed. Writes `app_reels/out/board/<film>.html`. `--open`, `--out`. |
| `stills <film.reel>` | Stills of a scene script: `--at 2s,4.5,45f`, `--every 1s`, or by default four a scene and the middle of each join. Only the frames it takes are drawn (each scene replayed from its first frame). Writes the PNGs, `contact.png` (every still in a labelled grid: one picture to judge the film by) and `stills.json` to `app_reels/out/stills/<film>/`. `--changed` keeps the stills of the last sheet whose scene, joins and film level are unchanged and draws only the rest; a still whose words (a `text` or `title`) run onto a phone's screen gets a warning under it (`wordsOverScreen` in `stills.json`); the render app stays up out of sight for `--warm` minutes (10; `off` for none) so the next call skips its start. The same build, lock, watchdog and window options as `render`; the build is a profile one unless `--mode` says otherwise. |
| `repeat <film.reel>` | Render it in several fresh launches (`--runs`, default 6) and exit 1 if any frame or the sound differs. Builds the Mac app first when it is stale. `--job <id>` for one export file, `--mode`, `--app`, `--no-build`, `--out`, `--preset`, `--lock <dir>\|machine`, `--start-timeout`, `--stall-timeout`, `--visible`. |
| `export <film.reel>` | Make every file the film's `export` block lists, one launch each, checked with ffprobe. Builds the Mac app first when it is stale. `--list`, `--only`, `--out`, `--mode`, `--app`, `--no-build`, `--lock`, `--start-timeout`, `--stall-timeout`, `--visible`. |
| `edit <film.reel>` | Open the Mac editor on that film, building the Mac app first when it is stale. A film not there yet starts as the starter. `--wait` stays attached; `--mode`, `--app`, `--no-build`. |
| `check <reel>` | Stills at every action's word, the first and last frames, and what the engine finds wrong in them (a tap that misses, a press that changes nothing, a focus off screen, the app on its splash), in `out/check/<reel>-<format>/` with an `index.html`. Exits 1 on a problem. `-f`, `--fps`, `--open`. See *Iterate fast*. |
| `studio [<reel>]` | The studio, above. `-f`, `--port`, `--[no-]watch`, `--[no-]open`, `--old-editor`. |
| `draft <reel> "<brief>"` | Draft a narrated reel with Claude Code. `--brief`, `--arc walkthrough\|explainer`, `--length` (30), `--pace` (150), `--tone`, `--format`, `--from <reel>` (revise), `--force`, `--hooks <N>`. |
| `script <reel>` | Write the voice script, the TTS text and an estimated timing. `--pace`, `--tags` (ElevenLabs v3 pauses), `--lang`. |
| `voice <reel>` | Voice a narrated reel and time every word. `--provider kokoro\|openai\|azure\|elevenlabs\|say\|file`, `--voice`, `--model` (OpenAI), `--speed`, `--line <N>`, `--audio` (with `file`), `--lang`, `--hooks`. |
| `voice setup` | Install the free local tools once per machine: Kokoro and the listening models in `~/.blaqreel`. |
| `voice --text "…" --out line.m4a` | The placeholder voice-over for promos, with the macOS voices: `--text` and `--out`, or `--script lines.yaml`; `--voice`, `--rate` (172). |
| `align <reel>` | Listen to a recording and time the script in it. `--audio <file>`, `--lang`. |
| `translate <reel> --to fr,de,pt` | Translate a narrated reel with Claude Code into `<reel>.<lang>.json` files. `--force` translates again. |
| `beats <track or reel>` | Find a track's tempo, beats and bars and keep them. `--force`, `--json`. |
| `map <reel>` | Every screen in a reel with each part that could be featured, numbered, on a page. `-f`, `--fps`, `--open`. |
| `looks <reel> --at 4.2` | That moment on every Glass Layers ground, side by side. `--looks` picks some; `--narrated` compares a narrated reel's looks instead, and with no reel lists them (`--json`). `-f`, `--fps`, `--open`. |
| `storyboard <reel>` | A rendered frame per scene of a JSON reel with its timing, words and sounds, and room for notes. `-f`, `--fps`, `--open`. (A `.reel` gets its plan from its script: above.) |
| `inventory` | The app's screens, sheets and dialogs worth showing, found with Claude Code, into `app_reels/inventory.json`. `--find "the settings sheet"` looks for one. |
| `hero new <name>` | Start a 3D hero scene from a mood. `--mood studio\|orbit\|desk\|macro`, `--force`. |
| `hero render <name>` | Render it in headless Chrome to frames and an MP4. `--draft`, `-f`, `--spp`, `--frames 0,60,119`, `--catalogue <dir>`, `--out <dir>`, `--open`. |
| `hero list` | The hero scenes and whether each is rendered. `-f`. |
| `clip new <name> --from <reel> --line <n>` | Start a device clip's Maestro flow from a line of the script. `--app-id`, `--force`. |
| `clip record <name>` | Record it on a simulator or emulator. `-d ios\|android`, `--app <build or id>`, `--on <simulator>`, `--by-hand`, `--force`, `--keep-raw`, `--open`. |
| `clip import <video>` | Make a clip of a video recorded by hand. `--no-trim`. |
| `clip list` | The device clips and whether each is recorded. |
| `sfx` | Write the built-in sounds; `--pad 30` also writes a 30-second placeholder pad. |
| `media frames <video>` | Turn a clip into frames a reel can play, in `app_reels/media/<name>/`: `--name`, `--fps`, `--width`. |
| `media cutout <photo>` | Cut a hand, person or object out of a photo into a transparent PNG in `app_reels/media/`: `--name`, `--subject person\|object`, `--region` (keep only this polygon), `--[no-]solid`, `--fade rb` (soften cut-off edges), `--drop-dark`, `--tip left` (find the fingertip for a hand), `--credit`. Uses Apple's Vision on macOS, `rembg` elsewhere. |
| `lsp` | The scene script's language server, on stdin and stdout: problems, autocomplete, hover help and quick fixes for the Mac editor's `.reel` scene files, in any editor that speaks the Language Server Protocol (`editors/vscode/` sets up VS Code). `--check <file.reel> …` prints the problems instead (with any `phone` whose screen `kit.dart` does not stage) and exits 1 on an error. The format is in [`docs/scene-script.md`](docs/scene-script.md). |
| `clean` | Clear out `app_reels/out/`: scratch previews, stills, pages, thumbnails, stray files. `--finals` also removes older finished videos with their captions, posters and loops, keeping the newest (`--keep 3` keeps three); `--dry-run` lists what would go. |
| `remove` | Take BlaqReel back out of the app: `app_reels/`, the `blaq_reel` dependency and its overrides, BlaqReel's `.gitignore` lines, the render app still running; then `flutter pub get`. Lists it all and asks first. `--dry-run`, `--yes`, `--keep-films` (keeps the brief, scripts, sketches, copy and music), `--no-pub`. `~/.blaqreel` stays. |

## Output

Everything goes to `app_reels/out/` (git-ignored):

| File | |
| --- | --- |
| `<reel>.mp4` | the final, in reel.yaml's format |
| `<reel>-<format>.mp4` | finals in the other formats; `-4k` for a 4K render, `.fr` for a language, `-hook1` for a hook |
| `<video>.srt`, `.vtt`, `.chapters.txt`, `.jpg` | captions, chapters, the poster image |
| `<video>-loop.webp`, `.gif`, `.mp4` | the silent loop |
| `stills/` | stills |
| `board/<film>.html` | a scene script's storyboard |
| `beats/`, `hero/`, `clips/` | a track's beats, hero clips' frames, device clips |
| `studio/` | previews, the catalogue of screens and logos, the render worker's jobs |
| `last.log` | the last render's full log |

A narrated reel's voice lives in `app_reels/voice/<reel>/` (`take.wav`,
`timing.json`, the voice script and the cached lines).

A new render of the same reel and format replaces the old file; `clean`
clears out the rest. Finals are 1080p H.264 with motion blur and a little
grain against banding; previews are full size at a quicker encode. Sound is
mixed to -16 LUFS (-14 for social).

## Length, pace and sound

For promos:

- **Length.** Say how long the video should be. Every beat stays; the beats
  play faster or slower to fit. The intro and the end card keep exactly the
  seconds they are given, so a 30-second reel with a 2-second intro and a
  4-second end card gives the beats the other 24. Music and voice-over keep
  their speed; sound effects move with their moments.
- **The intro and outro** are timed to the second, and the logos play their
  own animation from when they appear.
- **Sound.** Music & effects, Effects only, or Silent (no audio track).
  Effects are made by FFmpeg: taps, ticks, pops, whooshes, a chime, a rise.
  The music is a synthesized pad until `music:` in reel.yaml points at a
  track. `"beatSync": true` puts the scene changes on its beats.

A narrated reel's length is its voice; see [Sound](#sound) above.

## Style packs

`import 'package:blaq_reel/packs.dart';` Each pack is a cut with slots:
give it a brand, screens and words; it supplies the camera, timing,
transitions and layout for each format.

| Pack | Shape |
| --- | --- |
| `GlassLayers` | Intro → beats: one word each, the screen's cards lift off as glass layers, focus follows them → end card over the screens fanned out. The studio's main pack. |
| `KineticLaunch` | Lines arrive word by word with the key part in the accent; devices sweep in beside them. |
| `DarkGlow` | One unbroken camera past glowing screens on a dark ground, a title and line at each. |
| `StoryAd` | Hook → problem → meet the app → Glass beats → proof → call to action, with voice-over per part and the music ducked under it. |

<table>
  <tr>
    <td width="50%"><img src="docs/media/pack-glass-layers.jpg" alt="Glass Layers: the word Share beside a phone whose wallet card and bill card float off it"><br><b>GlassLayers</b></td>
    <td width="50%"><img src="docs/media/pack-kinetic-launch.jpg" alt="Kinetic Launch: the line Spend, say it, done with say it highlighted, beside a phone sweeping in"><br><b>KineticLaunch</b></td>
  </tr>
  <tr>
    <td><img src="docs/media/pack-dark-glow.jpg" alt="Dark Glow: a glowing phone on a dark ground with the title Shared money and a line beneath"><br><b>DarkGlow</b></td>
    <td><img src="docs/media/pack-story-ad.jpg" alt="Story Ad: the hook Who still owes for the fibre? typed on a dark ground"><br><b>StoryAd</b></td>
  </tr>
</table>

All four from the same Khumio screens, wide format. Each is also a look a
narrated reel can wear (`glass`, `kinetic`, `glow`, `story`).

## The building blocks

`import 'package:blaq_reel/blaq_reel.dart';`

| Block | |
| --- | --- |
| `Reel`, `Scene`, `Transition` | Scenes on their own clocks, overlapping through cut, fade, swing, zoom-through, wipe or rise. `Reel.pace` and `steady` scenes set how fast it plays. |
| `Layer.screen`, `Layer.component`, `Layer.timed`, `Motion`, `Glass` | A screen on a device, a piece of the app on its own, a widget rebuilt from the clock; each with its own motion tracks and a slab edge. |
| `Lift`, `Pick` | A part of a screen coming off toward the camera, live (it shows what the screen does after it lifts), found by type, text, position or nesting. It leaves an empty slot in the screen as it rises. |
| `Tap`, `Scroll`, `TypeText` | A finger with a ripple (and a real tap), the real scrollable scrolled, keys typed into the real field through its formatters. `Tap.onScreen` taps a place. |
| `Spotlight`, `TypeBox`, `ScreenMove`, `Pointer` | A focus on a part with the rest dimmed, words drawn into a box as said, counts, pills, tips and orbits over a screen, a desktop pointer. |
| `Camera`, `Shot`, `CameraPose`, `Lens` | Tilt, turn, roll, zoom, pan, focus and aperture, eased or tracked; depth of field over the whole frame, except the part in focus and what is above it, which stay live and sharp. |
| `Words`, `Reveal` | Letters or words rising, typed or faded, or spoken (each word lighting at its time); accent markup, wrapping, plates. |
| `Backdrop`, `GroundMotion`, `GroundPattern`, `GroundShaders` | Gradient grounds, the eleven moving patterns (`GroundMotion.of(palette)` in the app's colours), a picture (`image`), a ground handing over to another, and the shaders (silk, mesh, grain). |
| `ReelPalette`, `GroundMood` | The colour roles every ground is painted from (`base`, `baseDeep`, `surface`, `tint`, `glow`, `companions`, `accent`, `onAccent`, `ink`, `inkSoft`), from the app's tokens (`fromTokens`), a `ThemeData` (`fromTheme`) or an accent (`fromSeed`); `light`, `dark` and `inMood` for the same app on another ground. Mixed in OKLab. |
| `Media`, `MediaMove`, `TapHand`, `ReelImage`, `ScreenClip` | Pictures and clips in the frame, how they move, a hand for taps, a picture decoded for the test's clock, a recording in a phone's screen. |
| `Track`, `Ease`, `TimeWarp`, `ReelClock` | Values over time, eases, slow motion, frame `n` at `n / fps`. |
| `Soundtrack`, `Music`, `VoiceLine`, `Cue`, `Sfx` | Music, voice-over, ducking under exact speech stretches, loudness, cues, built-in sounds. |
| `Look`, `NarratedReel` | A narrated reel's look, and the reel built from a spec, its plan and its timing. |
| `ReelHost`, `ReelKit`, `ReelSpec`, `ReelRenderer`, `blaqReelMain` | The adapter, the kit, specs, rendering (video, stills, posters, loops), and the test entry the CLI drives. |

Plain Dart, with no Flutter, for tools: `package:blaq_reel/narration.dart`
(the script, timing, plan, looks catalogue, delivery, languages),
`package:blaq_reel/beats.dart`, `package:blaq_reel/hero.dart`,
`package:blaq_reel/clips.dart`.

## Speed

The studio keeps a **render worker** running: `render_test.dart` is
compiled once when the studio starts (and again when the app's code
changes), then renders job after job. Renders skip `pub get` while the
packages are up to date.

| Render | About |
| --- | --- |
| the intro or the outro | 3–6 s |
| `check`, a narrated reel | the app's build, then seconds to a minute |
| a draft (`--draft`) | a fraction of the final: half the pixels, half the frames, hardware encode |
| a 30-second narrated reel, `--quick`, wide | about a minute |
| a full 1080p final | longer: motion blur draws extra frames |
| a 4K final | about four times the 1080p one |
| a 4-second hero clip, 128 samples | 40–90 s (Apple M4) |

Some looks draw more: against Clean Studio, Macro Dark and UI Tunnel take
about 2.8 times as long a frame, Orbit Rings 2, Neon Tech 1.7.

## Things to know

- **A lifted widget is a copy drawn outside its screen**, through the host's
  wrap. Inherited widgets between the screen and it (a currency scope, say)
  are not there; a row with an InkWell needs the wrap to supply `Material`.
- **Lifts are found once**, after the scene's opening scroll and typing.
- **Native views don't draw in tests** (camera previews, maps, web views,
  video players). Stage a still in their place, or record a device clip.
- **Real I/O never finishes inside a widget test's fake clock.** Anything
  touching disk or a process in a scene goes through `tester.runAsync`.
- **The editor sketches; the renderer decides.** The editor works from flat
  shots of the screens. Use **Render** for the real thing whenever the
  app's own behaviour matters.
- **Write the script for the ear.** Numbers and money are words in `say`
  ("eight forty-two"); typed text is as the app writes it (`R842`).
- **A take is tied to its words.** Change a word and the reel falls back to
  the estimate until it is voiced again; change an action and nothing needs
  voicing.
- **Pure product.** Reels show the app: screens, type, shapes and light. No
  people, actors or characters.
- **A part from an older catalogue** may no longer exist on its screen; the
  editor flags it.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| `doctor` says FFmpeg is missing or lacks libx264 | `brew install ffmpeg`, and set `ffmpeg:` in reel.yaml to its path (the Mac app uses that path too) |
| `--format does nothing for a .reel` | A film's shapes are its `export` block's `format` lines: `dart run blaq_reel export <film.reel>` |
| A render hangs with no error | Something awaits real I/O inside the fake clock: wrap it in `tester.runAsync` |
| A screen draws blank or throws | The host's wrap is missing a provider, theme or demo data that screen needs; the full error is in `app_reels/out/last.log` |
| The studio's Screens are empty | Nothing is staged yet: **Screens → Add from the app**. With no `app_reels/kit.dart` at all, run `init` again (it keeps your files) or pass a kit to `blaqReelMain` |
| A part lands in the wrong place, or twice | Check the editor's ⚠ warnings; refresh the catalogue (Screens) after the app changes |
| AI buttons or `draft` fail | Install Claude Code and sign in; the studio runs `claude -p` in the app's folder |
| "Kokoro is not set up" | `dart run blaq_reel voice setup` |
| "Listening needs whisper.cpp" | `brew install whisper.cpp` (or build it into `~/.blaqreel/bin`: INSTALL.md §10), then `voice setup --whisper` |
| A tap lands on the wrong word | Open `app_reels/voice/<reel>/timing.json`: compare `heard` with the script; add misheard names to `voice.names`, then `voice` again |
| "OPENAI_API_KEY is not set" | Export it in the shell that runs BlaqReel (the studio inherits its environment) |
| A hero clip or device clip "cannot play" | Run the command the message names (`hero render …`, `clip record …`) |
| No `.chapters.txt` | YouTube needs three chapters, each at least 10 s; the render says which rule failed |
| No WebP loop | `brew install webp` (Homebrew's FFmpeg has no libwebp) |
| A preview looks out of date | The studio re-renders on save; press R, or restart it after changing BlaqReel itself |

## Developing BlaqReel

```bash
cd blaq_reel
flutter pub get
dart analyze
flutter test
dart format lib test bin
```

| Path | |
| --- | --- |
| `blaq_reel/lib/src/` | the engine: stage, renderer, scenes, camera, lens, words, grounds, sound, delivery, spec reader, runner |
| `blaq_reel/lib/src/narration/` | narrated reels: the script and timing model, the plan, voice script, delivery maths, languages and hooks (pure Dart), and `narrated.dart`, which draws them |
| `blaq_reel/lib/src/looks/` | the 24 looks, their catalogue and the mixing rules |
| `blaq_reel/lib/src/moves/` | the moves drawn over a screen: push, morph, cursor, brackets, counts, pills, tips, orbits, the CTA |
| `blaq_reel/lib/src/beats/`, `hero/`, `clips/` | beat sync, 3D hero clips, device clips |
| `blaq_reel/lib/src/packs/` | the style packs |
| `blaq_reel/lib/hero/` | the hero renderer's page (three.js, vendored) and its mood presets |
| `blaq_reel/lib/cli/` | the command line, the studio server and its pages, the drafter, translation, voices, hero and clip commands |
| `blaq_reel/test/` | engine, narration, look and command tests |
| `blaq_reel/CHANGELOG.md` | what changed, release by release |
| `skill/blaq-reel/` | the agent skill: `SKILL.md` (the workflow), `reference.md` (the facts), `TECHNIQUES.md` (the techniques, styles and variety rules) and `MOTION.md` (how a reel moves) |
| `AGENTS.md` | the rules for AI agents working on BlaqReel, above all: the skill and this README change with the code |

## Contributing

Issues and pull requests are welcome. Before opening a pull request, run
`dart analyze`, `flutter test` and `dart format` in `blaq_reel/`, and read
[`AGENTS.md`](AGENTS.md): the README and the skill change in the same
commit as the code they describe. New looks: [`docs/contributing-looks.md`](docs/contributing-looks.md).

## Licence

MIT, © 2026 Creative Blaq Studios (Pty) Ltd. See [LICENSE](LICENSE).
Anton, bundled for the Colour Blocks look, is SIL OFL 1.1. three.js,
vendored for hero clips, is MIT.
