# Installing BlaqReel: instructions for an AI agent

You are an AI coding agent (Claude Code, Codex, Cursor or another). The
person has asked you to install BlaqReel in a Flutter app, or to make a
promo video of it. Follow these steps in order. Each ends with a check:
don't go on until it passes. Tell the person briefly what each step did,
and ask before anything that installs software system-wide or needs their
decision.

BlaqReel lives in the public repository
`Creative-Blaq-Studios/blaqreel` on GitHub: `blaq_reel/` is the Dart package,
`skill/blaq-reel/` is the skill that tells you how to make a film. It adds
nothing to the app's `lib/` or platforms: everything goes in `app_reels/`,
plus one dev dependency in the app's `pubspec.yaml`. The 3D renderer and
the Mac editor are built from a package of their own, `app_reels/editor/`,
so the app's own builds never carry the 3D engine.

## 1. Check the machine

Run the machine check first. It is plain shell (`sh`, `curl`, `df`,
`uname`), so it works on a Mac or Linux machine that has nothing else yet:
no Flutter, no Dart, no git. It never calls `git` (on a bare Mac that
opens Apple's installer) and installs nothing.

```bash
curl -fsSL https://raw.githubusercontent.com/Creative-Blaq-Studios/blaqreel/main/check-machine.sh -o /tmp/blaqreel-check.sh
sh /tmp/blaqreel-check.sh
```

Read the script before you run it, as you would any script fetched from
the web. It prints:

- the machine (system, chip, cores, free space in the home folder) and
  the connection's speed, measured by fetching the first 4 MB of the
  Flutter archive this machine would need from Flutter's own storage
  (`--offline` skips it and gives times at 100 to 10 Mbit/s; `--speed 50`
  takes the person's figure);
- what is here: Apple's command line tools (git, clang), Homebrew,
  Flutter 3.47 or newer, FFmpeg with libx264, Chrome (optional), and on
  Linux git, curl, unzip, xz and zip, and a font;
- for each thing missing: its download and disk size, the minutes to
  download at that speed and to install, and the command that installs
  it; then the total (`In all: 2.3 GB to download, 4.1 GB on disk: about
  11 minutes in all (7 downloading at 50 Mbit/s, 4 installing)`) and
  whether the disk has room.

It exits 0 when everything required is here, 2 when something is missing.

**When something is missing, ask before installing any of it.** Tell the
person what is missing, the total download and disk space, and how long
it will take at their speed, in one message, and ask whether to go
ahead. (Claude Code: with AskUserQuestion, "Install them now" and "I'll
install them myself". Other agents: in the chat.) Then, on a yes, run
the commands in the order printed:

- Apple's command line tools open Apple's installer window: the person
  clicks Install, and you wait until `xcode-select -p` prints a folder.
- Homebrew's installer asks for the person's password: ask them to run
  that line in their own terminal, and wait for them.
- Flutter goes into `~/development/flutter`, nothing system-wide, and its
  `bin` onto the PATH in the shell's profile. Open a new shell (or
  `export PATH="$HOME/development/flutter/bin:$PATH"`) and run `flutter
  --version` once: its first run unpacks Dart, a minute or two.
- On Linux the `apt-get` lines ask for the password too.

Run the check again after: it must print `Nothing to install`. On a
machine that already has everything (most people making a film of their
Flutter app), it says so at once and you go on.

What the machine means for the film:

- The 3D phone needs **a Mac with a Metal GPU** (any Apple silicon Mac).
  **Xcode is optional.** A film renders headless, in the runner Flutter
  itself carries, with no Xcode build; that needs only Apple's command
  line tools (`xcode-select --install`), for git and for clang when a
  package the app uses carries native code. Xcode builds the Mac app,
  which only the editor (`edit`) and `--lane app` use: do not install it
  for a film alone. (Rendering without Xcode has so far been run on Macs
  that also have Xcode. If the build fails on a Mac with the command line
  tools alone, say so to the person, and offer Xcode.)
- On Linux a film renders too, headless, with Flutter and FFmpeg alone
  (skip `xcode-select`). The frames are drawn on the CPU, graphics card or
  not (Flutter's runner carries its own software GPU): the
  same film, much slower (in a Debian container with no GPU, about 0.8 s a
  full-size frame: some 13 minutes of drawing for Khumio's 33-second film). Tell the person before the first render.
  Text the app does not bundle needs a font installed (`apt install
  fonts-roboto`). The editor needs a Mac. `render --lane auto` takes
  the fastest lane that works there: headless Chrome on the GPU when
  Chrome is installed, draws on a real GPU and the app compiles for the
  web, else the runner on the CPU, with the reason said. `setup` says
  which it will be (`draws.lane`); `dart run blaq_reel web-check` names
  the line to change when the app does not compile for the web.
- On Windows, tell the person now: a `.reel` film cannot be rendered
  there yet. What works there is the older JSON path (the `flutter test`
  renderer with a 2D phone, the browser studio, narration), and writing
  and checking `.reel` files. Carry on only if they want that.
- Anything the check does not cover (the voice tools, Flutter's own
  runner parts) is step 6's: `setup` lists it with its sizes and installs
  it after one yes.

**Check:** `sh /tmp/blaqreel-check.sh --offline` prints `Nothing to
install`.

## 2. Check the repository can be reached

Git (for the clone) and pub (for the dependency) both fetch
`Creative-Blaq-Studios/blaqreel` from GitHub. It is public, so no sign-in
is needed:

```bash
git ls-remote https://github.com/Creative-Blaq-Studios/blaqreel.git HEAD
```

If the person prefers SSH and their GitHub account has a key on this
machine, `git@github.com:Creative-Blaq-Studios/blaqreel.git` works too:
use it wherever this guide writes the `https:` URL (steps 3 and 5).

**Check:** `git ls-remote` prints a commit hash. If it can't reach
github.com, stop and tell the person: a proxy or firewall is in the way.

## 3. Get BlaqReel's skill

Keep one clone per machine, in `~/.blaqreel`. Take only the current
files (`--depth 1`, about 30 MB), not the whole history (about 500 MB:
twenty minutes on a slow line):

```bash
git clone --depth 1 https://github.com/Creative-Blaq-Studios/blaqreel.git ~/.blaqreel \
  || git -C ~/.blaqreel pull --ff-only
```

Step 5 points the app at this clone, so it is the only download.

If `~/.blaqreel` already exists but is not a clone (an earlier `voice
setup` made it for its tools), both commands fail. Turn it into a clone in
place; the tools' folders (`kokoro/`, `models/`, `bin/`) are ignored by the
repository and stay:

```bash
git -C ~/.blaqreel init -q
git -C ~/.blaqreel remote add origin https://github.com/Creative-Blaq-Studios/blaqreel.git
git -C ~/.blaqreel fetch -q --depth 1 origin main
git -C ~/.blaqreel checkout -t origin/main
```

Then make the skill available to yourself, the way your agent loads
instructions:

Most agents now load skills from a folder in your home: link the skill
into each one you use, so they all read the one clone and
`git -C ~/.blaqreel pull` updates every one of them.

| Agent | Skills folder |
| --- | --- |
| Claude Code | `~/.claude/skills` |
| Codex | `~/.codex/skills` |
| Gemini CLI | `~/.gemini/skills` |
| GitHub Copilot CLI | `~/.copilot/skills` |
| Cursor | `~/.cursor/skills` |
| OpenCode | `~/.config/opencode/skills` |
| Agents that read the shared folder | `~/.agents/skills` |

```bash
for d in ~/.claude/skills ~/.codex/skills ~/.gemini/skills ~/.copilot/skills ~/.cursor/skills ~/.config/opencode/skills ~/.agents/skills; do
  [ -d "$(dirname "$d")" ] && mkdir -p "$d" && ln -sfn ~/.blaqreel/skill/blaq-reel "$d/blaq-reel"
done
```

It links only for agents whose folder is there (installed). An agent with
no skills folder: read `~/.blaqreel/skill/blaq-reel/SKILL.md` and
`reference.md` now, or point its instructions file at them (Codex's
`~/.codex/AGENTS.md`, a Cursor rule).

**Check:** you can read `~/.blaqreel/skill/blaq-reel/SKILL.md`.

## 4. Find the app, then take round 1 of the brief

Work in the Flutter app's folder: the one with a `pubspec.yaml` that
depends on `flutter` and has a `lib/main.dart`. In a monorepo, ask which
app if there is more than one. In a pub workspace, note the workspace root
(the folder whose `pubspec.yaml` lists `workspace:`).

**If the person asked for a video, take round 1 of the brief now, before
anything heavy**: before `voice setup` or anything that downloads a
model. The dependency, `doctor` and `init && build` may start in the
background first and run while it is asked (`SKILL.md` step 2): they do
not depend on the answers. It is `SKILL.md` step 2 (Brief first): four questions (how much
they want to decide, where the video goes, how long, voice-over and
music), each with a "You decide" option, asked with Claude Code's
AskUserQuestion tool or, in another agent, in one chat message. Write the
answers to `app_reels/brief.md` (make the folder; `init` keeps the file).
If `app_reels/brief.md` is there already, read it and don't ask again.

"Decide everything for me" ends the questions there: every later choice
is yours, and the install and the film run to the end with no other stop
than a yes before something system-wide and the person's own GitHub
sign-in. With no voice-over in the brief, skip step 10 entirely.

If they only asked to install BlaqReel, leave the brief for when they ask
for a film.

**Check:** you know the app's folder (and the workspace root), and for a
video, `app_reels/brief.md` holds round 1's four answers.

## 5. Add the dependency

In the app's `pubspec.yaml`, under `dev_dependencies` (never
`dependencies`):

```yaml
  blaq_reel:
    git:
      url: https://github.com/Creative-Blaq-Studios/blaqreel.git   # SSH: git@github.com:Creative-Blaq-Studios/blaqreel.git
      path: blaq_reel
      ref: main
```

Then point pub at the clone from step 3. Left to itself, pub fetches a
git dependency's whole history into its own cache (some hundreds of MB:
the longest wait of a first film on a slow line), though the same files
are already on disk. An override reads them from there. It goes in
`pubspec_overrides.yaml` beside the pubspec that `flutter pub get`
resolves: the app's own, or the workspace root's when the app is a
member of a pub workspace. When that file is not there yet:

```bash
printf 'dependency_overrides:\n  blaq_reel:\n    path: %s\n' "$HOME/.blaqreel/blaq_reel" > pubspec_overrides.yaml
```

When it is there already, add the `blaq_reel:` entry under its
`dependency_overrides:` instead. The path is this machine's, so keep the
file out of git: add `pubspec_overrides.yaml` to the `.gitignore` in the
same folder (the workspace root's in a pub workspace: the app's own
`.gitignore` does not reach it), unless git already tracks one (`git
ls-files pubspec_overrides.yaml`, run there, prints it); then ask the
person before changing it. Anyone without the
file (another machine, CI) gets BlaqReel from the git line, as before.

Then `flutter pub get`, from the workspace root if the app is in a pub
workspace. With the override it downloads nothing of BlaqReel's.

**Check:** `dart run blaq_reel --help` lists the commands, `brief`,
`doctor`, `init`, `render`, `stills` and `export` among them, and for a
video `dart run blaq_reel brief` exits 0. (The first run compiles
the tool for a minute.) The app's `pubspec.lock` names `blaq_reel` with
the clone's `path`. If `pub get` asks for a password or says
"Repository not found", the override is not being read (it sits beside
the wrong pubspec): check its place, then the URL in the app's
`pubspec.yaml` against step 2.

## 6. Setup, then doctor

```bash
dart run blaq_reel setup --json    # the plan: how a film draws here, and what is missing
```

`setup` checks first and installs nothing. Tell the person, in a few lines:
how a film will draw on this machine (`draws.says`, and roughly how long
a 30-second film takes), and each missing item with its size, then the
totals and the wait (`totals`). Ask once whether to install them (Claude
Code: the AskUserQuestion picker; any other agent: in the chat). On a yes:

```bash
dart run blaq_reel setup --yes
```

A step that asks for a password (`sudo apt-get`, marked `password`) does
not run from an agent's shell: give the person the command to run
themselves. Apple's command line tools open Apple's installer window
(`window`): the person finishes there, then run `setup` again. With
nothing missing, `setup` exits 0 and there is nothing to ask. When
`draws.on` is `cpu`, say that a film takes minutes, not seconds, before
the first render.

```bash
dart run blaq_reel doctor          # --json for the same as JSON
```

Each line is ✓, ✗ (required and missing) or ○ (optional, or made later by
itself, such as the build); under each is its fix. It exits 1 only when
a required check fails. Before `init`, the lines for `app_reels/` and the
editor package show ○ with `init` as their fix and do not count (it
exits 0): `init` makes them. Fix the rest.
Xcode has a heading of its own, "The Mac app": its lines are ○ when it is
missing and never fail the doctor; leave them unless the person wants the
editor.
Ask before anything system-wide, and ask the person to run anything with
`sudo` themselves (Xcode's licence and first launch, when they have Xcode:
`sudo xcodebuild -license accept && sudo xcodebuild -runFirstLaunch`).

With a brief, "Narration" follows it: one ✓ line, not needed, when its
sound has no voice-over; Python and the Kokoro voice as required lines
when it has one. Then start step 10's `voice setup` now, in the
background if you can (it touches only `~/.blaqreel`), so it is done by
the first `stills`.

**Check:** every required line under "Rendering a film on this Mac" (on
Linux, "Rendering a film on Linux") and "This machine" has a ✓.

## 7. Init

```bash
dart run blaq_reel init
dart run blaq_reel build   # the build a film renders in, alone: start it in the background
```

It writes `app_reels/` (the host, the kit, a guide, `reel.yaml` and the
older renderer's files) and, on a Mac or Linux:

- `app_reels/editor/`: a small package that depends on the app (by path)
  and on `blaq_reel` (as the app's pubspec names it), with its own macOS
  target, Flutter GPU on, no app sandbox, and BlaqReel's window. The app's
  assets, fonts and shaders are listed there again through links, so they
  keep their names;
- `app_reels/editor_main.dart`, the launcher;
- `app_reels/shots/first.reel`, a five-second starter scene: the kit's
  first screen on the 3D phone, the camera easing round it;
- `app_reels/blaq_reel` and `app_reels/blaq_reel.cmd`, launchers for the
  command line: `app_reels/blaq_reel <command>` (on Windows
  `app_reels\blaq_reel <command>`) is `dart run blaq_reel <command>`
  started in about 0.2 s instead of 1.5 to 2.5 s. `dart run` compiles
  BlaqReel again on every call; the launcher runs what it compiled last
  time while nothing it is made from (BlaqReel's files, the pubspecs, the
  lock, the package config) has changed, and hands over to `dart run`
  otherwise. Commit them with `app_reels/`, or leave them out: `init`
  writes them again.

It also adds `app_reels/out/` and `app_reels/sound/` to the app's
`.gitignore` (both are made again by BlaqReel; keep a film's music in
`app_reels/music/`, which a clone has), and runs `flutter pub get` in
`app_reels/editor/`. Running it again keeps what is there and adds what is missing, such as a dev
dependency the host has come to import (the app's test fakes' `mocktail`)
or an asset folder the app has added.

Tell the person in one line: *"BlaqReel added `app_reels/` (a host, a kit,
the scripts, and a small Mac editor package of its own); your `lib/`, your
platforms and your pubspec are untouched, apart from the dev dependency."*

It prints what it read of the app (its state management, whether it draws
with `package:material_ui`, its theme, its colours, each marked `(guessed)`
when the source does not name it), what it made, and the next steps: the
host, the kit, `doctor`, `stills`, `render` and `edit`.

**Check:** `app_reels/editor/pubspec.yaml` and `app_reels/shots/first.reel`
exist. Read every line `init` printed with `!`: each is something to do.

For a video, take rounds 2 and 3 of the brief now (`SKILL.md` step 4),
unless it says `asks: none`: the features by name (`dart run blaq_reel
brief --features` lists them from the source; nothing is built), the
style, the pace and the look, then the words. All the questions come before the first
build, so the person is free while it runs.

## 8. Make one screen draw

Follow `SKILL.md` step 5 → The host and the kit (and `reference.md` →
The host and the kit):

- `app_reels/host.dart` draws a screen the way the app does, with no
  backend: its theme, its fonts, fakes for every provider that reaches a
  server, a database or a platform plugin. `init` writes it with the app's
  theme when it finds one, the screen on a transparent `Material`, and
  `package:material_ui` and its bridge when the app draws with it; fill in
  the fakes. Base them on the app's own widget tests or store-screenshot
  set-up. Whatever must happen before the first frame goes in `prepare`.
  For the app's plugins, `dart run blaq_reel fakes` writes stand-ins
  (permissions granted, online, biometrics passing, preferences in memory)
  into `app_reels/fakes.dart`: import it and call `reelFakes()` in
  `prepare`. `init` says when the app has plugins it covers.
- `app_reels/kit.dart` stages, for a video, every feature the brief
  names, under the ids `brief --features` gave, and nothing else. Without
  a video in view, stage the screen `first.reel` shows (`home`, unless you
  change its `phone` line). The starter on a screen the kit does not stage
  is only a note in `doctor`.
- If the host imports test fakes, run `dart run blaq_reel init` again.

For a video, start the build in the background and write the film while
it builds (`SKILL.md` step 5); its first sheet is the check of the
screens. Otherwise check the starter:

```bash
dart run blaq_reel doctor
dart run blaq_reel stills app_reels/shots/first.reel
```

When the film is drawn in the browser lane (`lane: browser` or `auto` in
`app_reels/reel.yaml`), `stills` takes it too, so the one build is the
web one: run `dart run blaq_reel web-check` first, and give any line it
names a web path (`SKILL.md` → When the app does not compile for the
web) before the first sheet.

A first build takes 2 to 4 minutes on a quiet Mac (more on a busy one);
after the starter build `init && build` started, one with the host and
kit takes 1 to 2. `stills` then draws four stills and a contact sheet, and
leaves the render app running out of sight for 10 minutes, so the next
`stills` starts at once; it quits by itself (`--warm off` stops it now).

**Check:** `doctor` exits 0 (its required lines), and the first sheet
shows the app's real screens on the 3D phone, in their own fonts and
theme. Look at it yourself. Boxes for letters: fonts. A red or blank
screen: a provider or demo data the host lacks (the sheet's `launch.txt`
has the error).

## 9. Go on, or hand over

If the person asked for a video, go straight on with `SKILL.md` step 5
(the brief's rounds are done and the starter build has started): the
host and the kit first, their build in the background, and the music and
the script while it builds, then a draft for their notes. Otherwise tell them BlaqReel is ready and how a film is made: ask you
for one ("a 30-second vertical promo of sharing a wallet and Say it"), or
open the editor themselves, on any film:

```bash
dart run blaq_reel edit app_reels/shots/first.reel
```

Mention that `app_reels/out/` holds the renders and `dart run blaq_reel
clean` clears it out.

## 10. Voice-over (optional)

Only when the brief wants one (`sound: voice and music` or `voice
only`), or the person asks. With `music only` or `none`, skip this step:
it saves 2 to 12 minutes and 170 MB.

A `voice` line in a film is voiced by **Kokoro** (free, local, fine to
publish). Kokoro also reports when it says each word, so the line gets its
captions and the music ducks under it with nothing else installed: no
Homebrew, nothing system-wide, only `~/.blaqreel`. Set it up once per
machine. Ask before installing, and say what it costs (the brief's "Voice
and music" answer named the cost, so it is that yes):

```bash
dart run blaq_reel voice setup
```

It prints what it still has to fetch, with sizes and a time, then:

- finds Python 3.10 to 3.13 (3.14 is not supported yet; if none is found,
  `brew install python@3.13` or the installer from python.org);
- makes a Python environment for Kokoro in `~/.blaqreel/kokoro/` and
  installs its packages into it (about 50 MB to download, 210 MB on disk);
- downloads Kokoro's model and voices (about 120 MB);
- voices and times a test line.

Expect **2 to 12 minutes**: on a busy Mac pip alone took 6 minutes from
cold, and the whole of it 95 s with pip's cache warm. It is safe to run
again and does only what is missing. It exits 0 when Kokoro is ready, and
prints a `!` warning for anything optional still missing (whisper.cpp).

whisper.cpp is **optional**. It listens to sound to find its words, which
Kokoro lines do not need. It is for a recording someone brings (a `take`
line, `--audio`, `align`) and for the OpenAI, Azure and `say` voices.
Without it those lines still play, with their word times estimated from
the sound, so their captions may be a little off. To add it:

- `brew install whisper.cpp` (ask first: it is a system-wide install), or
  the build below, then
- `dart run blaq_reel voice setup --whisper`, which fetches its English
  model (148 MB). Add `--multilingual` for its multilingual model (another
  148 MB, only to listen to recordings in other languages). With
  whisper.cpp installed, `voice setup` fetches the English model by itself;
  `--no-whisper` skips it.

### whisper.cpp without Homebrew

Built in a throwaway folder and copied into `~/.blaqreel/bin/`, where
BlaqReel looks first (or point `WHISPER_CLI` at it). It needs the Xcode
command line tools and takes about 15 minutes on a busy Mac, most of it
getting `cmake` from pip:

```bash
WB=$(mktemp -d)
git clone --depth 1 https://github.com/ggml-org/whisper.cpp "$WB/whisper.cpp"
python3 -m venv "$WB/venv" && "$WB/venv/bin/pip" install --quiet cmake
"$WB/venv/bin/cmake" -S "$WB/whisper.cpp" -B "$WB/build" \
  -DBUILD_SHARED_LIBS=OFF -DCMAKE_BUILD_TYPE=Release
"$WB/venv/bin/cmake" --build "$WB/build" --target whisper-cli -j 4
mkdir -p ~/.blaqreel/bin && cp "$WB/build/bin/whisper-cli" ~/.blaqreel/bin/
dart run blaq_reel voice setup --whisper
```

**Check:** `dart run blaq_reel doctor` shows, under "Narration",
a tick for Python and the Kokoro voice. That is all a film's
voice lines and captions need; the whisper.cpp lines are ticked only once
it is installed.

**Hosted voices** (OpenAI, Azure, ElevenLabs; the older narrated reels)
need an API key, **only from the environment**: ask the person to export
it in the shell that runs BlaqReel (`OPENAI_API_KEY`; `AZURE_SPEECH_KEY`
and `AZURE_SPEECH_REGION`; `ELEVENLABS_API_KEY`). Never write a key into a
file. `doctor` says whether each is set, never its value.

## 11. Hero clips and device clips (optional, older JSON reels only)

- **3D hero clips** render in Chrome or Chromium. `doctor` says whether it
  is found under "Hero clips (optional)"; if it is somewhere unusual, set
  `BLAQ_REEL_CHROME` to its path.
- **Device clips** record the real app on a simulator or emulator, driven by
  Maestro. Install Maestro (`curl -fsSL "https://get.maestro.mobile.dev" |
  bash`, after asking), and have Xcode's iOS simulator or a running Android
  emulator. `doctor` lists Maestro, `xcrun simctl` and `adb` under "Device
  clips (optional)". Build the app for the simulator (`flutter build ios
  --simulator --debug`) and name the build in `app_reels/reel.yaml` under
  `clips: ios: app:`.

**Check:** the lines for what the person wants are ticked in `doctor`.

## Updating

```bash
git -C ~/.blaqreel pull --ff-only                         # the skill, and the package the override points at
flutter pub get                                           # in the app (workspace root in a workspace)
dart run blaq_reel init                                   # adds anything new the editor package needs
dart run blaq_reel voice setup                            # if voice-over is set up: fetches anything new
```

Without the override (step 5), the package comes from git:
`flutter pub upgrade blaq_reel` in the app, and in the editor package
(`cd app_reels/editor && flutter pub upgrade blaq_reel`).

The next `stills` or `render` rebuilds the film's build when the update
changed a file it reads (a change to BlaqReel's command line alone does
not).

If you change how the app's pubspec fetches `blaq_reel` (HTTPS to SSH,
another `ref`, a local path), run `dart run blaq_reel init` again: the
editor package's `blaq_reel` follows the app's, and so do the overrides in
its `pubspec_overrides.yaml`. `doctor` says when they differ.
