# Installing BlaqReel: instructions for an AI agent

You are an AI coding agent (Claude Code, Codex, Cursor or another) and the
person has asked you to install BlaqReel in a Flutter app, or to make a
promo video or a narrated walkthrough with it. Follow these steps in order.
Each ends with a check; don't go on until it passes. Tell the person
briefly what you did at each step, and ask before anything that needs their
decision. Steps 11 and 12 (narration, hero clips, device clips) are
optional: do them when the person wants that kind of reel.

BlaqReel lives at `https://github.com/Creative-Blaq-Studios/blaqreel`:
`blaq_reel/` is the Dart package, `skill/blaq-reel/` is the skill that
tells you how to make a reel. Nothing goes into the app's `lib/`;
everything BlaqReel adds is in `app_reels/` and `pubspec.yaml` (a dev
dependency). The Mac editor and 3D renderer are built from a package of
their own, `app_reels/editor/`, so the app's dependencies and platforms
stay as they are.

## 1. Check the machine

```bash
flutter --version          # Flutter 3.47 or newer (flutter_scene's floor)
ffmpeg -hide_banner -encoders 2>/dev/null | grep libx264   # FFmpeg with libx264
git --version
xcodebuild -version        # on a Mac: Xcode, for the editor and 3D renders
```

- No FFmpeg: on macOS `brew install ffmpeg`; on Linux the package manager;
  on Windows `winget install ffmpeg`. Ask the person before installing.
- 3D scenes (the editor and its renderer) need a Mac with a Metal GPU and
  Xcode. On Linux and Windows the rest works: `render`, `stills`, `check`,
  the browser `studio`, `lsp` and narration (the 2D phone). Step 5's
  `doctor` checks all of it.

## 2. Get BlaqReel's skill

The skill is two Markdown files you will follow to make reels. Keep one
copy per machine:

```bash
git clone https://github.com/Creative-Blaq-Studios/blaqreel.git ~/.blaqreel \
  || git -C ~/.blaqreel pull
```

If `~/.blaqreel` already exists but is not a clone (an earlier
`voice setup` made it for its tools), both commands fail. Turn it into a
clone in place; the tools' folders (`kokoro/`, `models/`, `bin/`) are
ignored by the repository and stay:

```bash
git -C ~/.blaqreel init -q
git -C ~/.blaqreel remote add origin https://github.com/Creative-Blaq-Studios/blaqreel.git
git -C ~/.blaqreel fetch -q origin
git -C ~/.blaqreel checkout -t origin/main
```

Then make the skill available to yourself, the way your agent loads
instructions:

| Agent | Do |
| --- | --- |
| Claude Code | `mkdir -p ~/.claude/skills && ln -sfn ~/.blaqreel/skill/blaq-reel ~/.claude/skills/blaq-reel` |
| Codex | add a line to `~/.codex/AGENTS.md` (create it if needed): `For promo videos of a Flutter app, follow ~/.blaqreel/skill/blaq-reel/SKILL.md and its reference.md.` |
| Cursor | add `.cursor/rules/blaq-reel.mdc` in the app saying the same, with `alwaysApply: false` and a description mentioning promo videos |
| Other | read `~/.blaqreel/skill/blaq-reel/SKILL.md` and `reference.md` now |

**Check:** you can read `~/.blaqreel/skill/blaq-reel/SKILL.md`.

## 3. Find the app

Work in the Flutter app's folder: the one with a `pubspec.yaml` that
depends on `flutter` and has a `lib/main.dart`. In a monorepo, ask which
app if there is more than one.

## 4. Add the dependency

In the app's `pubspec.yaml`, under `dev_dependencies`:

```yaml
  blaq_reel:
    git:
      url: https://github.com/Creative-Blaq-Studios/blaqreel.git
      path: blaq_reel
      ref: main
```

Then `flutter pub get` (from the workspace root if the app is in a pub
workspace).

**Check:** `dart run blaq_reel --help` lists the commands.

## 5. Create `app_reels/`

```bash
dart run blaq_reel init
dart run blaq_reel doctor          # --json for the same as JSON
```

`init` writes `app_reels/` (reel.yaml, the host, the kit with the app's
home staged when `lib/main.dart` names one, the guide). On a Mac it also
sets up the editor and 3D renderer (`--no-mac` leaves them out):

- `app_reels/editor/`: a small package that depends on the app (by path)
  and on blaq_reel, with its own macOS target (`flutter create
  --platforms=macos`, for this package alone), Flutter GPU on
  (`FLTEnableFlutterGPU`), no app sandbox, and BlaqReel's window. The
  app's assets, fonts and shaders are listed again there, through links to
  the app's folders, so they keep their names;
- `app_reels/editor_main.dart`, the launcher;
- `app_reels/shots/first.reel`, a five-second starter scene: the kit's
  first screen on the 3D phone, the camera easing round it.

Running `init` again changes nothing that is there; it adds what is
missing, such as a dev dependency the host has come to import (the app's
test fakes' `mocktail`, say) or an asset folder the app has added.

**Check:** `doctor` passes: every required line has a ✓. Each ✗ comes with
its fix (FFmpeg's path in `app_reels/reel.yaml`, Xcode, a screen the scene
shows that the kit does not stage). On a Mac, once the host draws a screen
(step 6), build the editor and render the starter once:

```bash
cd app_reels/editor && flutter build macos --debug -t ../editor_main.dart && cd ../..
dart run blaq_reel repeat app_reels/shots/first.reel --runs 2
```

Look at a frame of `app_reels/out/repeat/first/run1/first.mp4`. To open the
editor: `cd app_reels/editor && flutter run -d macos -t ../editor_main.dart`.

## 6. Write the host

`app_reels/host.dart` wraps a screen the way the app draws it. Base it on
the app's own widget tests, golden tests or store-screenshot set-up if it
has them: the same theme, the same fake data, no network. It must:

- load the app's **fonts** (or every letter draws as a box);
- give screens the providers, localisations and demo data they need;
- put screens on `Material(type: MaterialType.transparency)`.

Set `brand` in `app_reels/reel.yaml` from the app's theme: its ink
(text), paper (background) and accent colours, and its display and text
font families.

## 7. Write the kit

`app_reels/kit.dart` lists the screens a reel can use, the app's logos and
its web address (`ReelKit`; see `reference.md` → Setting up). Start with
the screens that show the app's main features, each in a good moment with
real-looking demo data. Pass it to `blaqReelMain(kit: kit, …)` in
`app_reels/render_test.dart`.

If the app has a logo widget, offer it as `mark` (and a wordmark as
`wordmark`), built from the clock so it animates. If it has none, leave
`logos` empty; reels then open and close without one.

Pass the app's theme as `palette:` so every ground takes its colours from
the app: `ReelPalette.fromTokens(page:, card:, ink:, inkSoft:, accent:,
onAccent:)` from the app's own colour tokens, or `ReelPalette.fromTheme(…)`
from its `ThemeData`. Without it, grounds are worked out from reel.yaml's
`ink`, `accent` and `paper`.

## 8. Say what the app does

Write `app_reels/copy.md`: what the app really does, in its own words,
from its store listing, README or screens. Words in reels come only from
here.

## 9. Prove it

`init` made a first reel, `first`, in `app_reels/cuts/first.dart`; point
it at one of the app's screens, then:

```bash
dart run blaq_reel stills first --at 1
```

Look at the still yourself. Fix what's wrong (boxes for letters: fonts; a
red error screen: a missing provider or demo data, see
`app_reels/out/last.log`).

**Check:** a still of a real screen that looks like the app.

## 10. Hand over

Tell the person BlaqReel is ready, and offer the ways to make a reel: with
you, by conversation (follow `SKILL.md`), or themselves in the studio
(`dart run blaq_reel studio`: the editor, with every screen, sheet,
dialog and component of the app in its Screens panel). Mention that `app_reels/out/` holds the videos and
`dart run blaq_reel clean` clears it out.

If they asked for a video, go straight on with `SKILL.md`, from step 1. If
it is a narrated reel with a generated voice or a recording, do step 11
first.

## 11. Narration (optional): the free voice and the listener

A narrated reel needs a listener to time its take, whichever voice reads
it, and Kokoro if the free local voice reads it. A silent click-through
(`"timing": "read"`) needs neither. Ask before installing.

```bash
dart run blaq_reel voice setup
```

It is safe to run again and does only what is missing:

- finds Python 3.10 to 3.13 (3.14 is not supported yet; on macOS
  `brew install python@3.13` if none is found);
- makes a Python environment for **Kokoro** in `~/.blaqreel/kokoro/` and
  downloads its model files (about 120 MB);
- downloads **whisper.cpp**'s English and multilingual base models (about
  300 MB) to `~/.blaqreel/models/`, checked against their published SHA-1;
- voices a test word.

It does not install whisper.cpp itself. Install it, then run `voice setup`
again:

```bash
brew install whisper-cpp
```

Without Homebrew, build whisper.cpp from its repository and put the
`whisper-cli` binary in `~/.blaqreel/bin/` (or anywhere on the `PATH`, or
point `WHISPER_CLI` at it).

**Check:** `dart run blaq_reel doctor` shows, under "Narration (optional)",
a tick for whisper.cpp, both whisper models, Python and the Kokoro voice.

**Hosted voices** (OpenAI, Azure, ElevenLabs) need an API key. Keys come
**only from the environment**: ask the person to export it in the shell
that runs BlaqReel (`OPENAI_API_KEY`; `AZURE_SPEECH_KEY` and
`AZURE_SPEECH_REGION`; `ELEVENLABS_API_KEY`). **Never write a key into a
file**: not the spec, not reel.yaml, not a `.env`, not a script, not a
commit. `doctor` says whether each is set, never its value.

## 12. Hero clips and device clips (optional)

- **3D hero clips** render in Chrome or Chromium. `doctor` says whether it
  is found under "Hero clips (optional)"; if it is somewhere unusual, set
  `BLAQ_REEL_CHROME` to its path.
- **Device clips** record the real app on a simulator or emulator, driven by
  Maestro. Install Maestro (`curl -fsSL "https://get.maestro.mobile.dev" |
  bash`, after asking), and have Xcode's iOS simulator or a running Android
  emulator. `doctor` lists Maestro, `xcrun simctl` and `adb` under "Device
  clips (optional)". To install the app on the simulator, build it
  (`flutter build ios --simulator --debug`) and name the build in
  `app_reels/reel.yaml` under `clips: ios: app:`.

**Check:** the lines for what the person wants are ticked in `doctor`.

## Updating

```bash
git -C ~/.blaqreel pull           # the skill
flutter pub upgrade blaq_reel     # the package, in the app
(cd app_reels/editor && flutter pub upgrade blaq_reel)   # and in the Mac editor
dart run blaq_reel voice setup    # if narration is set up: fetches anything new
```
