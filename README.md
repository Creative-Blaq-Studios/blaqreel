# BlaqReel

**Promo videos and walkthroughs made from a Flutter app's real screens.**

<p align="center">
  <img src="docs/media/worked.webp" width="300" alt="A 17-second launch film of Khumio: words over a moving ground, the invite code card held in a sentence and flipping to who joined, the home screen with focus racking to the shared wallet, the goal card alone with a light ringing it, and the mark blooming in">
</p>

<p align="center">
  A 17-second launch film of <b>Khumio</b>, made by BlaqReel from the app's own widgets.
  <a href="skill/blaq-reel/TECHNIQUES.md#a-worked-example">The script that made it</a>.
</p>

BlaqReel puts your app's real widgets, running live, on a 3D phone. A
camera moves round it, parts of the screen lift off the glass, and words,
music and a voice-over play over it. The film is a plain-text script
that your AI agent writes for you, and your app itself renders it on a Mac
or on Linux, frame by frame. Change the app, render again, and the film follows.

It is a dev dependency: nothing ships in your app, and nothing in `lib/`,
your platforms or your pubspec changes beyond that one line. Everything
lives in the app's own `app_reels/` folder.

> Status: 0.6, early. In use on Khumio, Creative Blaq Studios' finance app.
> MIT licensed. Expect the formats to change before 1.0.

## What a film can do

<p align="center">
  <img src="docs/media/techniques.webp" width="100%" alt="Six techniques rendered on Khumio: the phone exploding into its layers, cards fanning out, one card becoming the next, focus racking to a card, a record travelling from one phone to another, and the camera flying across three screens">
</p>

<p align="center">
  An exploded view · a fan · one card becoming the next · rack focus ·
  a hand-off between phones · a flight across screens
</p>

<p align="center">
  <img src="docs/media/words.webp" width="600" alt="Four ways words arrive: word by word with an accent, typed behind a caret, a word swapping in place, and an underline drawing itself">
</p>

<p align="center">
  Word by word · typed · a word that swaps · an underline that draws itself
</p>

There are 140 techniques: words, 22 moving grounds, ways of pointing at what
just happened, pieces of the app on their own, the phone, the camera,
joins and endings. Each one is shown on the docs site with its clip and
the lines that make it. A film is not a template: each beat takes the
technique that shows what the app did.

## How a film gets made

| | You see | The command |
| --- | --- | --- |
| **1. The brief** | a few rounds of questions, each with "You decide" | `brief` |
| **2. The draft** | a quick render of the film on a page where you pin notes to moments | `render <film>.reel --draft` |
| **3. Stills** | the agent's contact sheet drawn from the real app | `stills <film>.reel` |
| **4. The render** | the MP4, with a live count of frames, speed and time left | `render <film>.reel` |
| **5. The rest** | every other shape, scene clips, see-through layers | `export <film>.reel` |

The final render waits for your yes to a draft, for every film and
every edit.
[Making a film](docs/guide/making-a-film.md) goes through each stage.

## Quick start

You need a Mac with a Metal GPU (any Apple silicon Mac) or Linux, Flutter
3.47 or newer, and FFmpeg with libx264. Xcode is optional: films render
without it, and only the Mac editor is built with it. Linux draws the same
film on the CPU, much more slowly. In your Flutter app's
folder, ask your AI agent (Claude Code, Codex, Cursor or another):

> Install BlaqReel in this Flutter app. Its install guide is
> https://github.com/Creative-Blaq-Studios/blaqreel/blob/main/INSTALL.md
> (or `curl -fsSL https://raw.githubusercontent.com/Creative-Blaq-Studios/blaqreel/main/INSTALL.md`).
> Then make a 30-second vertical promo of the app's main feature.

It asks you a few questions, shows you a draft to leave notes on, and
renders the film once you say yes. The same, by hand:

```bash
dart run blaq_reel setup                                  # how a film draws here, what is missing with its size; asks once
dart run blaq_reel doctor                                 # every check in detail, each with its fix
dart run blaq_reel init                                   # app_reels/, and app_reels/editor/ (a Mac or Linux)
dart run blaq_reel review app_reels/shots/first.reel      # checks the script, in a moment
dart run blaq_reel stills app_reels/shots/first.reel      # builds the film (a minute or so, once), then contact.png
dart run blaq_reel render app_reels/shots/first.reel --draft  # a quick draft on the review page, for your notes
dart run blaq_reel render app_reels/shots/first.reel      # app_reels/out/render/first/first.mp4
dart run blaq_reel export app_reels/shots/first.reel      # the other shapes, clips, layers
```

[Quick start](docs/guide/quick-start.md) has the rest: updating, the
editor, and taking BlaqReel back out (`remove`).

## A film is a script

```
scene "wallet" 3.6s
  camera
    at 0s turn -18° tilt 10° distance 15 fov 35° ease cinematic
    focus on part-0 at 1.4s for 0.7s blur 10
  phone home
    part WalletSummaryCard
      lift at 1.1s
      at 1.9s move 0 -10 170 ease spring

crossfade for 0.5s
```

A `.reel` file in `app_reels/shots/`: scenes, a phone showing a real
screen, the parts that lift, the camera, the words, the joins, the
ground, music, cues and voice. Your agent writes it, you can edit it in
any text editor or in the Mac editor (`dart run blaq_reel edit`), and
[the scene script](docs/scene-script.md) has every line.

## Requirements

| Needed | For |
| --- | --- |
| A Mac with a Metal GPU (any Apple silicon Mac) and Apple's command line tools (`xcode-select --install`) | rendering films |
| Xcode (optional) | the Mac editor, and rendering in the Mac app (`--lane app`) |
| Flutter 3.47 or newer (Dart 3.12+) | everything |
| FFmpeg with libx264 (`brew install ffmpeg`) | encoding and sound |
| Kokoro, optional (`dart run blaq_reel voice setup`) | a free local voice-over |
| An OpenAI, Azure or ElevenLabs key, optional | hosted voices, read from the environment only |

`dart run blaq_reel doctor` checks all of it. The full list, with the
optional tools for the older JSON reels, is in
[Set it up in an app](docs/guide/setup.md#requirements).

## Documentation

The docs site renders everything below, with the technique gallery:
`cd docs-site && npm install && npm run dev`.

| Start | |
| --- | --- |
| [Quick start](docs/guide/quick-start.md) | what you need, and the prompt to give your agent |
| [How it works](docs/guide/how-it-works.md) | the host, the kit, the 3D stage and the renderer |
| [Making a film](docs/guide/making-a-film.md) | the brief, the draft and its notes, stills, the render and the rest |
| [Set it up in an app](docs/guide/setup.md) | the dependency, `app_reels/`, the host and the kit, by hand |
| [INSTALL.md](INSTALL.md) | the step by step an agent follows |

| Films | |
| --- | --- |
| [Choosing techniques](skill/blaq-reel/TECHNIQUES.md) | every technique, the styles as mixes, the variety rules, two worked examples |
| [How a film moves](skill/blaq-reel/MOTION.md) | eases, durations, the camera, what never to do |
| [The scene script](docs/scene-script.md) | every `.reel` line and value |

| Reference | |
| --- | --- |
| [The command line](docs/guide/command-line.md) | every command, and where files go |
| [Commands and formats](skill/blaq-reel/reference.md) | the brief, the host and kit, sketches, music, the build, lock and watchdog |
| [The agent skill](skill/blaq-reel/SKILL.md) | how an agent makes a film, step by step |
| [Speed and troubleshooting](docs/guide/troubleshooting.md) | what is slow, what goes wrong, and the fix |

| Older JSON reels | |
| --- | --- |
| [Narrated walkthroughs](docs/guide/narrated.md) | a spoken script as the timeline, in 24 looks |
| [Narration reference](docs/narration.md) · [Looks](docs/looks.md) · [Adding a look](docs/contributing-looks.md) | every key, action and look |
| [The studio](docs/guide/studio.md) | the browser editor for JSON reels |
| [Promos as data and as code](docs/guide/specs.md) · [Style packs](docs/guide/packs.md) | specs, Dart reels and the building blocks |

## What's in this repository

| Path | What it is |
| --- | --- |
| [`blaq_reel/`](blaq_reel) | The Dart package: the Mac editor and 3D renderer, the older engine, the narration core, the style packs and the command-line tool. |
| [`skill/blaq-reel/`](skill/blaq-reel) | The agent skill other repositories read to make films. |
| [`docs/`](docs) | The guides, the scene script, narration and looks, and the media above. |
| [`docs-site/`](docs-site) | The docs site, built from the Markdown above and the technique gallery. |
| [`AGENTS.md`](AGENTS.md) | The rules for AI agents working on BlaqReel itself. |

## Developing and contributing

```bash
cd blaq_reel
flutter pub get
dart analyze      # must report no issues
flutter test      # must pass
```

Every change to what BlaqReel can do ships with its documentation in the
same commit; [`AGENTS.md`](AGENTS.md) says which files go with which
code, and [Developing BlaqReel](docs/guide/developing.md) has the rest.
[CONTRIBUTING.md](CONTRIBUTING.md) says how to report a bug or send a
change, and [SECURITY.md](SECURITY.md) how to report a security problem
privately.

## Licence

MIT, © 2026 Creative Blaq Studios (Pty) Ltd. See [LICENSE](LICENSE).
Anton, bundled for the Colour Blocks look, is SIL OFL 1.1. three.js,
vendored for hero clips, is MIT.
