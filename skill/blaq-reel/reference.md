# BlaqReel reference

The facts behind `SKILL.md`: the brief, every command, the scene script in brief, the
host and the kit, how the build, the render lock and the watchdog
behave, what is written where, and what to do when it goes wrong. Paths
are relative to the app's folder; commands run there as `dart run
blaq_reel <command>`.

- [Setting up](#setting-up)
- [The brief](#the-brief): `app_reels/brief.md`, its keys, the paces,
  the grounds, and `brief --features`
- [The host and the kit](#the-host-and-the-kit)
- [The scene script in brief](#the-scene-script-in-brief)
- [Commands for a scene script](#commands-for-a-scene-script)
- [The build, the lock and the watchdog](#the-build-the-lock-and-the-watchdog)
- [Output of a scene script](#output-of-a-scene-script)
- [The editor](#the-editor)
- [On Linux, and off both](#on-linux-and-off-both)
- [When it goes wrong](#when-it-goes-wrong)
- [Older JSON reels](#older-json-reels): specs, narrated reels, looks,
  media, their commands and output, reels in Dart, and how to work
  through one with a person

The full `.reel` grammar, every line and value, is `docs/scene-script.md`
in the BlaqReel repository (`~/.blaqreel/docs/scene-script.md` once it is
cloned there). How a film should move is [`MOTION.md`](MOTION.md), beside
this file.

## Setting up

`INSTALL.md` in the BlaqReel repository is the step by step. The
repository is public, so git and pub fetch it with no sign-in.

**Before anything: `check-machine.sh`** (the repository's root). Plain
shell (`sh`, `curl`, `df`, `uname`), so it runs on a Mac or Linux machine
with no Flutter, Dart or git; it never calls `git` (a bare Mac's `git`
opens Apple's installer) and installs nothing. Fetch it with `curl -fsSL
https://raw.githubusercontent.com/Creative-Blaq-Studios/blaqreel/main/check-machine.sh
-o /tmp/blaqreel-check.sh` and run `sh /tmp/blaqreel-check.sh`.

| Option | What it does |
| --- | --- |
| (none) | Measures the speed from the first 4 MB of the Flutter archive this machine would fetch (Flutter's own storage), then checks |
| `--offline` | No speed test: times at 100 to 10 Mbit/s |
| `--speed <Mbit/s>` | Times at the person's figure, no speed test |

It checks Apple's command line tools (`xcode-select -p`), Homebrew (only
when FFmpeg is missing), Flutter 3.47 or newer, FFmpeg with libx264,
Chrome (optional), and on Linux git, curl, unzip, xz and zip (Flutter's archive needs them) and a font file where Linux keeps them (as `setup` looks). For each one
missing it prints its download and disk size (the same figures `setup`
uses), the minutes to download at the speed and to install, and its
command (Flutter 3.47.2 into `~/development/flutter` and onto the PATH in
the shell's profile; the rest with `xcode-select --install`, Homebrew's
installer, `brew` or `apt-get`), then the totals and whether the disk has
room. Exit 0: everything required is here; 2: something is missing;
64: an unknown option. The agent asks the person before running any of
it; the command line tools and Homebrew need the person (a window, a
password).

```yaml
# the app's pubspec.yaml
dev_dependencies:
  blaq_reel:
    git:
      url: https://github.com/Creative-Blaq-Studios/blaqreel.git   # or git@github.com:Creative-Blaq-Studios/blaqreel.git
      path: blaq_reel
      ref: main
    # or, for a local checkout: path: ../blaqreel/blaq_reel
```

```yaml
# pubspec_overrides.yaml, beside the pubspec `flutter pub get` resolves
# (the workspace root's in a pub workspace); kept out of git
dependency_overrides:
  blaq_reel:
    path: <home>/.blaqreel/blaq_reel   # absolute: pub expands neither ~ nor $HOME
```

Then `flutter pub get` (from the workspace root in a pub workspace). The
override makes pub read BlaqReel from the shallow clone in `~/.blaqreel`
instead of fetching the repository's whole history into its cache (some
hundreds of MB); without the file, as on another machine or in CI, the
git line is used. `init` copies it into the editor package's own
`pubspec_overrides.yaml`, which git ignores too.

**The launcher.** `init` writes `app_reels/blaq_reel` (a shell script)
and `app_reels/blaq_reel.cmd` (Windows). Each takes exactly what `dart run
blaq_reel` takes, from the app's folder, and starts in about 0.2 s instead
of 1.5 to 2.5 s: with BlaqReel as a path dependency, `dart run` compiles
it again on every call. The launcher runs pub's own snapshot of it
(`.dart_tool/pub/bin/blaq_reel/blaq_reel.dart-<dart version>.snapshot`
at the workspace root) with the flag `--blaq-reel-launcher`; the program
then checks that the snapshot is newer than BlaqReel's `lib/`, `bin/` and
pubspec, the workspace's and the app's pubspecs and lock, and the package
config, and was compiled by the Dart running it. If not, it exits 75 having
done nothing, and the launcher runs `dart run blaq_reel` with the same
arguments, which compiles the snapshot again. Any other exit code is the
command's own. `init` keeps the launchers up to date.

`dart run blaq_reel setup` comes next, before anything is installed: how a
film will draw on this machine (the GPU on a Mac with Metal; the CPU on
Linux, where Flutter's runner uses its own software GPU), roughly how long
a frame and a 30-second film take (from the app's last render here when
there is one), and only what is missing, each with its download and disk
size and how it is installed, the totals, and the wait from a short speed
check (a 4 MB read of a file Flutter itself downloads; `--offline` skips
it). It asks once; `--yes` installs without asking, for an agent that
asked the person; `--json` gives the plan. It installs with the machine's
own package manager (`brew`, `apt-get`, `winget`), never by itself: a step
that needs a password (`sudo apt-get`) runs only from a terminal the person
is at, and Apple's command line tools open Apple's installer window. Off a
Mac, in an app that has its host and kit, it also says whether the app
compiles for the web, which the browser lane needs (`web-check`, below,
run for you; `draws.webCheck` in the JSON).

`dart run blaq_reel init` writes into `app_reels/`:

| File | What it is |
| --- | --- |
| `host.dart` | How a screen is drawn: theme, fonts, no backend ([below](#the-host-and-the-kit)). Written for the Mac path: a `prepare`, the screen on `Material(type: MaterialType.transparency)`, the app's theme when init finds one (a public `static ThemeData` such as `AppTheme.light`, in the app or a package it takes by path, else main.dart's `theme: ThemeData(…)` when that is made of Flutter's own names), `ProviderScope` (from `hooks_riverpod` when the app has it) or `MultiRepositoryProvider` for riverpod or bloc. An app that imports `package:material_ui` and depends on it gets material_ui's `MaterialApp` and `Material` inside its `MaterialUiCompatibilityBridge`, and no `package:flutter/material.dart`. |
| `kit.dart` | The screens a film can show, the app's type, palette, logos and address. When `lib/main.dart` has `home: [const] Widget(literals…)` and the widget is public, it is staged as `home`. `type` is set from the fonts the app's pubspec and its path packages' declare (the first as the headline: check it), `palette` from the theme init found (`fromTheme`, or `fromTokens` of its colours for a material_ui theme). |
| `editor/` | On a Mac or Linux: the package the renderer and the Mac editor are built from (below). |
| `editor_main.dart` | On a Mac or Linux: the launcher, `blaqReelStudio(host: host, kit: kit)`. It names no film: the editor opens the one it is launched on ([The editor](#the-editor)). |
| `shots/first.reel` | On a Mac or Linux: the starter. One scene, 5 s, 1080×1920 at 30 fps, the kit's first screen on the 3D phone, the camera from turn -22° tilt 10° distance 24 to turn 10° tilt 4° distance 21.5, `ease cinematic`. |
| `reel.yaml`, `render_test.dart`, `REELS.md`, `specs/`, `cuts/`, `scenes/`, `music/`, `voice/` | For the [older JSON reels](#older-json-reels) and their tools. `music/` is the home for a film's music too: git keeps it, so a clone renders with it. |

It also appends `app_reels/out/` and `app_reels/sound/` to the app's
`.gitignore`: both are made again by BlaqReel (`sound/` by `sfx`), so a
film's own music or sounds kept there are missing from a clone. Keep them
in `music/`, and play an own cue by path (`cue "app_reels/music/x.wav"`).
The app's `lib/`, platforms and pubspec are not changed.

| Option | |
| --- | --- |
| `--[no-]mac` | Set up the film package the renderer and the Mac editor are built from (on by default on a Mac and on Linux). |
| `--[no-]pub` | Run `flutter pub get` in the editor package afterwards (on). |
| `--force` | Overwrite `app_reels/`'s first files (`host.dart`, `kit.dart`, …) when they are there. |

(`--ai`/`--no-ai` is still accepted, does nothing and says so: `inventory`
lists the screens with Claude Code.)

`reel.yaml`'s brand colours come from the colours the source names by role
(`accent:`/`primary:`/`seedColor:`, `ink:`/`onSurface:`, `bg:`/`page:`/
`surface:`, in `lib/` and in the packages the app takes by path), and only
when none is named from the commonest colours; init prints `(guessed)` by
each it guessed.

Running `init` again keeps every file that is there and adds what is
missing: a dev dependency the host now imports, an asset folder or font the
app has added, the starter, a window or launcher written by an earlier
template. It also keeps the editor package's `blaq_reel` as the app's
pubspec names it, and its `pubspec_overrides.yaml` in line with the app's
(an override the editor has of its own is kept). It prints next steps for
the `.reel` flow: the host, the kit, `doctor`, `stills`, `render`, `edit`.

### The editor package, `app_reels/editor/`

Why it exists: flutter_scene's shaders are assets of flutter_scene, and
Flutter bundles a package's assets into a build only when the package is a
regular dependency. A dev dependency's assets reach `flutter test` and
nothing else. So both builds a film renders in (the headless one and the
Mac app) are made from a small package of its own:

- its `pubspec.yaml` depends on Flutter, on the app by path, on
  `blaq_reel` exactly as the app's pubspec names it, and on any of the
  app's dev dependencies that `app_reels/*.dart` imports (`flutter_test`,
  `mocktail`); from the first `init`, before a host exists, also on the
  test packages the app's fakes import (`flutter_test`, `mocktail`,
  `mockito`, `fake_async`; never a UI test driver), so a host written from
  them builds without a second `init`;
- it lists the app's `assets`, `fonts` and `shaders` again, as the app
  writes them, through links to the app's folders (`app_reels/editor/assets
  → ../../assets`), so `Image.asset('assets/…')` and `fontFamily: 'Anton'`
  find them under the same names;
- it gets the app's `pubspec.lock` (or the workspace root's) before its
  first `pub get`, so it resolves the same versions, and the app's
  `dependency_overrides` and `pubspec_overrides.yaml`, their paths moved;
- it is not a workspace member and resolves on its own;
- its macOS target is `flutter create --platforms=macos` for this package
  alone, with `FLTEnableFlutterGPU` on in `Info.plist`, no app sandbox
  (network out allowed) in both entitlements files, and BlaqReel's window
  (`MainFlutterWindow.swift`: on the first display, hidden while it
  renders, kept out of App Nap).

**If you change how the app's pubspec fetches `blaq_reel`** (HTTPS to SSH,
another `ref`, a local path), run `init` again: the editor's follows.
`doctor` flags the two when they differ.

## The brief

`app_reels/brief.md` keeps what the person asked for before a film is
made (`SKILL.md` → Brief first, and round 2 and 3 in step 4). It is
written by the agent as the answers come, read by every later session
instead of asking again, and checked by `dart run blaq_reel brief`.
`init` never writes or overwrites it, so it can be made before `init`.

**The format.** Markdown. An answer is a bullet, `- <key>: <value>
(person)` or `(agent)`: `person` when the person chose it or approved the
agent's draft, `agent` when they said "You decide" (or "Decide everything
for me"). Headings, remarks (`<!-- … -->`) and other lines are free:
round headings, a Notes section, anything. A bullet with an unknown key
and a chooser is a warning, read as a note. When a key is answered twice,
the last answer counts, so a changed answer can be written below the old
one or over it.

```markdown
# Brief: launch

## Round 1
- asks: key (person)
- film: launch (agent)
- shape: 9:16, 16:9 (person)
- length: 30s (agent)
- sound: voice and music (person)

## Round 2
- features: say-it, shared-wallet-setup, budgets (person)
- pace: steady (agent)
- style: words-led launch (person)
- look: app colours (person)
- joins: push left (agent)
- captions: on (agent)
- cues: taps (agent)

## Round 3
- title: "Share a wallet. Then just say it." (person)
- line say-it: "Say what you spent, and it's written down." (person)
- line budgets: "See what's left before you spend it." (agent)

## Notes
- The person wants Butter kept as the accent.
```

| Key | Round | Values | Sets |
| --- | --- | --- | --- |
| `asks` | 1 | `none` (decide everything), `key` (the key choices), `all` (everything) | Which later questions are asked: `none` none; `key` features, pace, look and music, with the words written straight into the film and read in the draft; `all` every round-2 question, and the words written out in full in a plain message (never a question picker) for the person to reply to. Under every setting the person sees a draft on the review page and says yes before the final renders. |
| `film` | 1 | a file name: lower-case letters, digits, `-` | `app_reels/shots/<film>.reel` |
| `shape` | 1 | `9:16`, `16:9`, `1:1`, `4:5` (also `vertical`, `wide`, `square`, `portrait`), several with commas, the main one first; or `all` | The first is the film's `size`; the rest are `format` lines under `export`. |
| `length` | 1 | seconds: `15s`, `30s`, `60s` (5 to 180) | The film's length, and with the pace how many beats and acts. |
| `sound` | 1 | `voice and music`, `music only`, `voice only`, `none` (also `neither`) | With no voice, `voice setup` is skipped and `doctor` counts the voice not needed; with one, Python and Kokoro are required lines in `doctor`. |
| `music` | 1 or 2 | `find` (a free track, found for the film: [Finding music](#finding-music)), a file (the person's own, kept in `app_reels/music/`), or `pad` | Left out with music: the placeholder pad (`sfx --pad <length + 1>`). Once a track is found, the brief keeps `find` and a note names the file. |
| `features` | 2 | kit ids from `brief --features`, with commas, in the film's order | What `kit.dart` stages: the film's material, grouped into acts, one to three beats each, never a scene each. `brief` warns at more than one feature per 6 s, until the film is written in its acts (`app_reels/shots/<film>.reel` with no more scenes than the acts and one more); after that only while the film gives the features more scenes than that. |
| `pace` | 2 | `calm`, `steady`, `punchy` | The numbers below. |
| `style` | 2 | `device showcase`, `words-led launch`, `component story`, `walkthrough`, `mixed` (also `showcase`, `launch`, `component`, `tour`, `you decide`) | The mix of beats and the techniques it leans on (`TECHNIQUES.md` → How to choose); `brief` says it. |
| `look` | 2 | `app colours`, or a ground by name (below), or colours `#F4F1EA #E4DED2`, or `image "<path>"` | The film's grounds: moving ones, in those colours, at least 15 L* apart (`review` checks it), a new one at each act where it helps. |
| `joins` | 2 (`all`) | `carry` (the default), `push [left\|right\|up\|down]`, `crossfade`, `morph`, `zoom-through`, `cut`, with commas for a mix, or `varied` | `carry`: every change of subject grows out of what is on screen, and a whole-frame join comes only between acts. A kind by name is that join between acts. `varied` (a different one each time) is kept when the person chose it; an agent's `varied` reads as `carry`, with a warning. |
| `captions` | 2 (`all`, with a voice) | `on`, `off` | `captions off` under each `voice` line. A warning with no voice. |
| `cues` | 1 or 2 | `taps` (left out), `some`, `full`, `none` | The sound effects the agent writes. `taps`: a `tick` on each tap and nothing else. `some`: also a `key` click while typing, and a `rise` or `whoosh` only where a scene earns one (two a film at most). `full`: a `tick` on each tap, `key` clicks, a `rise` on each lift and a `whoosh` on each join that is not a cut. `none`: no cues. People find a whoosh on every join and a rise on every lift too much: keep `taps` unless they ask for more. |
| `titles` | 2 (`all`) | `words lead` (the default), `one title`, `none`, `words each scene` | `words lead`: the title, then the lines as beats of their own (alone, or holding a part), a label over a phone 1.5 s at most. `one title`: a film `title` over the opening. `none`: no words but the captions. `words each scene` (a line over every scene: a caption over a phone all film) is kept when the person chose it; an agent's reads as `words lead`, with a warning. |
| `end card` | 2 (`all`) | `name and address`, `home screen`, `none` | A short last scene: the name and the kit's `url` as words, or the home screen with the name, or none. |
| `extras` | 2 (`all`) | `none`, or `clips`, `alpha`, `layers` with commas | `output clips handles 1s`, `output alpha prores`, `output layers ground phone app text`. |
| `reference` | 2 | a file (kept in `app_reels/reference/`) or a link, or `none` | A film whose movement this one matches. The whole film is read into one note under `## Notes`, `- reference motion: <n> beats of <s> s, <n> hard cuts, words <n> %, parts alone <n> %, phones <n> %, hand-offs: …, ground: …`, and those numbers win over `MOTION.md`'s defaults. `brief` warns while the note is missing. |
| `voice` | any | a voice, `kokoro:af_heart` | `by <voice>` on the voice lines; Kokoro's default when left out. |
| `title` | 3 | the words, in quotes | The film's `title`, word for word. |
| `line <n>` | 3 | the words, in quotes | The lines in the film's order, drafted from the plan (four to eight for 60 s): each a `voice` line, or words as a beat of their own with no voice. Never one per feature. An older `line <scene>` still reads. |

`asks`, `shape`, `length` and `sound` are needed (round 1); the rest
are written as they are answered or chosen. Under `asks: none` the agent
writes every later key itself, `(agent)`.

**The paces**, in seconds:

| | Calm | Steady | Punchy |
| --- | --- | --- | --- |
| A beat (one subject on screen) | 4 to 6 | 2.5 to 4 | 1.5 to 2.5 |
| A scene, when a film is cut into scenes | 8 to 12 | 6 to 8 | 3 to 5 |
| The result holds still before the next move | 2 to 3 | 1.2 to 1.8 | 0.6 to 0.9 |
| A lift, from the slot to its rest | 0.9 to 1.1 | 0.6 to 0.7 | 0.4 to 0.5 |
| A join | 0.8 to 1.0 | 0.6 | 0.35 to 0.45 |
| Camera keys a scene | 2: one slow move | 2 or 3 | 3 or 4 |
| Landings with `spring` | none | one, the hero | up to two |
| Typing, between keys | 100 to 120 ms | 70 to 100 ms | 60 to 70 ms |

A film holds about its length ÷ the middle of the beat range beats, in
one act a quarter of a minute (one to four), each act one take: 30 s
steady is about 9 beats in 2 acts, 60 s punchy about 30 in 4. Fit the
features into the acts, one to three beats each; an end card takes 2 s
of the length. `review` fails a film whose beats run longer on average
than the range's top. Every other move
keeps `MOTION.md`'s rules (one hero at a time, chain moves 0.3 s before
the last rests).

**The grounds** a `look` can name: `app colours` (a moving ground in the
kit palette's colours: the page colour as its base, the accent among its
moving colours, at least 15 L* apart), and the
editor's swatches: `butter` `#FFF6DC #FFE3A3`, `cool grey` `#E9ECF1
#CDD2DB`, `mint` `#E6F4EC #C5E4D3`, `sky` `#E8F0FB #C9D9F2`, `blush`
`#FBEDEA #F2CFC8`, `paper` `#F4F1EA #E4DED2`, `night` `#1B1C22 #0E0F13`,
`orange` `#FF8A3D #FF6B00`.

**The command.**

```bash
dart run blaq_reel brief              # each answer, who chose it, what it means; exit 1 on a ✗
dart run blaq_reel brief --json       # the same as JSON: ok, answers, problems, voice, music, shapes, size, seconds, pace, meaning
dart run blaq_reel brief --features   # the app's candidate features by area (--json too)
```

`brief` with no `app_reels/brief.md` says so and exits 1. Its "What it
means" lines give the film's path, the size and the other shapes, the
voice (with what `voice setup` costs, or that it is skipped), the music,
the pace's numbers with about how many scenes, and which questions are
left.

`brief --features` reads the app's `lib/` and nothing else: every public
widget named `…Screen` or `…Page`, with

- **a kit id and a name** from its class (`SayItScreen`: `say-it`, "Say
  it");
- **its area**, the first folder under `lib/` that says something
  (`lib/features/capture/…`: Capture; a file straight in `lib/`: App);
- **a line**, from `app_reels/inventory.json`'s description when there is
  one, else the first sentence of the class's doc comment;
- **its route**, from a `GoRoute(path: …)` that builds it, a
  `MaterialApp`'s `routes` map, or the screen's own `static const
  routeLocation`;
- the inventory's sheets and dialogs too (not its components).

Signing in, the splash, the shell and settings are listed last, under
"Usually left out of a promo". Nothing is built, run or sent anywhere:
it is safe before the first build. The names are raw material: offer each
in plain words, saying what a person does there.

## The host and the kit

```dart
// app_reels/host.dart: how any screen is drawn
final host = ReelHost(
  wrap: (screen) => ProviderScope(
    overrides: demoOverrides,               // the fakes the app's widget tests use
    child: MaterialApp(theme: AppTheme.light, debugShowCheckedModeBanner: false,
      home: Material(type: MaterialType.transparency, child: screen)),
  ),
  prepare: () async {},          // a render: once, before anything is drawn
  cues: {'speech': speech.hear}, // the app's seams a `type` action (or `hear`) feeds
);
```

An app that draws with `package:material_ui` imports
`package:material_ui/material_ui.dart` (never `package:flutter/material.dart`)
and wraps the screen in its bridge, as `init` writes it:

```dart
    child: MaterialApp(theme: AppTheme.light, debugShowCheckedModeBanner: false,
      // ignore: deprecated_member_use
      home: MaterialUiCompatibilityBridge(
        child: Material(type: MaterialType.transparency, child: screen),
      )),
```

- **`wrap`** draws a screen, or a widget lifted from one, the way the app
  does, with no backend: every provider that would reach a server, a
  database or a platform plugin replaced. Put screens on
  `Material(type: MaterialType.transparency)`, or a lifted row with an
  `InkWell` throws "No Material widget found".
- **The plugins' stand-ins** come from `dart run blaq_reel fakes`: it
  writes `app_reels/fakes.dart` with one function, `reelFakes()`, that
  puts an answer behind each common plugin the app has (every permission
  granted, online, biometrics passing, preferences and secure storage in
  memory, links and shares counted as done, nothing picked, the app's
  version). Call it in `prepare` (an older JSON reel's host: first thing
  in `wrap`; calling it again does nothing). It is the app's file: change
  an answer to stage another state. A plugin it lists with no stand-in
  needs what calls it replaced, as any backend does.
- **`prepare`** is what the Mac editor and renderer run, once, before the
  first frame: fakes registered, a clock pinned, pictures put in the image
  cache, a gate opened, fonts loaded at run time (Google Fonts fetched at
  run time, say). There is no `WidgetTester` there, so `ready` and
  `settle` do not run. If the app's screenshot harness only opens inside a
  test, write a test-free version of its set-up here.
- Fonts the app's pubspec declares (and its path packages', as
  `packages/<package>/<Family>`) load by themselves in a render.
- **`cues`** are the app's own seams, by name. A `.reel` `type "<words>"
  into <seam>` (`speech` when left out) feeds the words to that seam a
  character at a time, so the app's own code makes what follows.

### Seams: the app acting

A film shows each feature happening: speech heard and rows building, an
amount keyed in, a record arriving, meters filling, a request approved.
The film types into a seam and the app's own code makes the change; never
stage a screen already in its end state. `ReelSeams` (in
`package:blaq_reel/blaq_reel.dart`) has what seams need:

```dart
final feed = ValueNotifier(false);        // a record that arrives
final filled = ValueNotifier<double>(0);  // meters that fill, 0 to 1

final host = ReelHost(
  wrap: (screen) => ProviderScope(
    overrides: [
      ...demoOverrides,
      // Built again each time the seam sets the value: the app's own code
      // draws the change.
      latestRecordsProvider.overrideWith(
        (ref) => ReelSeams.follow(feed, (arrived) => arrived ? withNew : before),
      ),
      budgetsProvider.overrideWith(
        (ref) => ReelSeams.follow(filled, (f) => budgetsFilled(f)),
      ),
    ],
    child: /* the MaterialApp as above */ screen,
  ),
  cues: {
    'speech': ReelSeams.speech.hear,            // adapt ReelSeams.speech.heard to the app's SpeechSource
    'feed': (typed) => feed.value = typed.isNotEmpty,
    'budgets': (typed) => filled.value = (typed.length / 10).clamp(0, 1),
    'note': (typed) => ReelSeams.typeInto(typed),
    'approve': (typed) {
      if (typed.isEmpty) return;
      ReelSeams.press<AppBtn>((b) => b.onTap?.call(),
          where: (b) => b.title == 'Approve as member');
    },
  },
);
```

| Helper | What it does |
| --- | --- |
| `ReelSeams.follow(listenable, make)` | A `Stream` of `make(value)`: now, and each time the value changes. Override a stream provider with it. No Riverpod in BlaqReel: any state library that takes a stream works. |
| `ReelSeams.press<T>(call, where:)` | Calls `call` on the first `T` that passes `where` (its own callback decides what happens) and draws a touch mark on it. Use it for a press with no gesture to hit; a `.reel`'s `tap` presses through the app's own gestures. |
| `ReelSeams.touch<T>(where:)` | The touch mark alone, nothing pressed. |
| `ReelSeams.typeInto(typed, where:)` | Puts the words in the last `EditableText` that passes `where`, its cursor at the end. Give `where` whenever another screen with a field can be on stage at once (a join, two phones): without it, the seam's reset before a replay cleared the field of the screen joining in. |
| `ReelSeams.speech` | A `ReelSpeech`: `hear(typed)` is the seam; `heard` streams `ReelHeard(text, settled)`, the last two words still being decided. |
| `ReelSeams.find<T>(where:)` | Every element on stage whose widget is a `T`. |
| `ReelTouches.touch(elements)` | A touch mark on whichever element is on a phone's own screen. |

Four things bite:

- **Seams are idempotent.** BlaqReel plays a scene more than once (a
  warm-up pass, stills replayed from the scene's start) and tells each
  seam `''` before a replay. A seam sets its screen from the words so far
  and never applies a step on top of what is there: a keypad seam clears
  the amount and keys in every letter typed so far; a seam that moves a
  flow on a step a letter keeps a count and steps back when the words get
  shorter. A `FutureProvider` (or any cached async value) keeps its last
  value while it is worked out again, so a screen gated on it shows its
  end state from the first frame of a replay: key the screen's
  `ProviderScope` on the seam's value, or derive the state from the seam
  itself.
- **A seam's in-between state is real to the app.** Its own code runs on
  it: a question shown before its answer can make the app open its
  consent dialog, a field left empty its "required" error. Land each
  state the film shows whole (the question and its answer together), or
  set the fakes so the app has nothing to ask (the consent already given).
  `screens` lists the dialogs and sheets each screen's views can open.
- **A nested `ProviderScope`'s overrides reach only the providers the
  screen reads directly.** A provider declared at the root that derives
  from the overridden one still reads the root's. Override the leaf the
  screen watches, or override in the host's `wrap`.
- **BlaqReel keeps copies of a screen's widgets** (a lifted part, its
  ghost, a morph's flight), so "the first `AppBtn` titled Save" can be a
  copy. Find every match and let the screen pick its own: `ReelSeams.press`
  presses the first (the copies share its callbacks) and marks the one on
  the phone's screen.

```dart
// app_reels/kit.dart: what a film can use
final kit = ReelKit(
  screens: {
    'home': const ReelScreen(HomeScreen(), label: 'Home'),
    'invite': ReelScreen(ProviderScope(overrides: [inviteOverride], child: const InviteScreen()),
        label: 'Invite someone · code'),
  },
  type: const ReelType(
    headline: ReelFace('packages/my_shared/Gabarito', height: 1.12, tracking: -0.03),
    body: ReelFace('packages/my_shared/PlusJakartaSans', height: 1.35),
  ),
  palette: ReelPalette.fromTokens(page: AppColors.light.bg,
      card: AppColors.light.card, ink: AppColors.light.ink,
      inkSoft: AppColors.light.ink2, accent: AppColors.light.accent,
      onAccent: AppColors.light.onAccent),
  logos: {   // built from the clock, so they animate
    'mark': (t, color) => AppMark(color: color, progress: progress(t, 150.ms, 1500.ms)),
    'wordmark': (t, color) => AppWordmark(color: color),
  },
  logoSizes: const {'mark': Size(220, 220), 'wordmark': Size(340, 110)},
  icons: {   // the app's own icons, for `icon spark`
    'spark': (color) => AppIcon(AppIcons.spark, color: color),
    'mic': (color) => AppIcon(AppIcons.mic, color: color),
  },
  statusBar: const MyStatusBar(), liftRadius: 24, url: 'myapp.com',
);
```

- **`screens`**: a `.reel`'s `phone <id>` names one of these ids. Stage
  only what the brief names; each screen brings the demo data it alone
  needs. The doctor and `lsp --check` read the kit as text, an entry each
  as `'<id>': ReelScreen(` or `'<id>': const ReelScreen(` (either reads):
  a map built another way (spread from a variable) reads as staging
  nothing.
- **`icons`**: the app's own icons by name, each built in a colour to fill
  a square box: what a `.reel`'s `icon <name>` draws (one, a ring working
  round it, or a row lighting in turn). Use the icons the app itself draws
  (its own icon class), never a stock set the app does not use. An icon
  the kit lacks draws nothing.
- **`type`**: the faces for titles, words (`font headline`, the default, or
  `font body`) and captions. Without it they are set in BlaqReel's bundled
  Anton.
- **`palette`**: the app's colour roles. `fromTokens(…)` takes colours, so
  it works with any theme. `fromTheme` takes **`package:flutter`'s**
  `ThemeData`: a `package:material_ui` theme is another class and does not
  fit it, so pass a material_ui theme's colours to `fromTokens`
  (`page: t.scaffoldBackgroundColor, card:
  t.colorScheme.surfaceContainerLowest, ink: t.colorScheme.onSurface,
  inkSoft: t.colorScheme.onSurfaceVariant, accent: t.colorScheme.primary,
  onAccent: t.colorScheme.onPrimary`; `init` writes that). `fromSeed(accent)`
  is the last fallback; with no palette, reel.yaml's brand colours make one.
- **`device`** (default `Device.iphone`: a 393×852 screen, insets 59 and
  34, corners 55, a 12-unit bezel) is the one phone every renderer draws:
  screens are laid out at that size. Change it in the kit, never in one
  renderer.
- **`statusBar`** is drawn over each screen's top inset (59 points). Left
  out, a `.reel` draws BlaqReel's own `ReelStatusBar`: 9:41, the island,
  signal, Wi-Fi and a full battery, in near-black, so a screen that leaves
  its top inset free (a `SafeArea`) does not show an empty strip there.
  Over a dark app give `statusBar: const ReelStatusBar(color:
  Color(0xFFFFFFFF))`; `ReelStatusBar(time: '10:09', island: false)` for
  another time or no island; the app's own status-bar widget if it has
  one; `const SizedBox()` for none.
- **`liftRadius`** (24) is the corner a lifted part is given when neither
  it nor the card round it draws one: a row of a list lifts on its own
  background in its card's corners, or in these.

### The constructors

As `package:blaq_reel/blaq_reel.dart` declares them:

```dart
const ReelHost({
  required Widget Function(Widget screen) wrap,
  Future<void> Function(WidgetTester tester)? ready,  // flutter test only: once mounted
  Future<void> Function(WidgetTester tester)? settle, // flutter test only: once lifted parts are in place
  Future<void> Function()? prepare,                   // the Mac editor and renderer: once, before the first frame
  Map<String, void Function(String heard)> cues = const {},
});

const ReelScreen(Widget widget, {required String label, List<Scroll> scrolls = const []});
const ReelScreen.component(Widget widget,           // a piece of the app on its own (older reels)
    {required String label, required Size size, List<Tap> taps = const []});

const ReelKit({
  required Map<String, ReelScreen> screens,
  Map<String, Widget Function(Duration t, Color color)> logos = const {},
  Map<String, Size> logoSizes = const {},
  Widget? statusBar,                     // drawn over the top of each screen
  Widget Function(double radius)? hole,  // what a lifted widget leaves (older reels)
  double liftRadius = 24,                // the corner radius of the app's cards
  String? url,                           // for end cards
  ReelPalette? palette,
  Device device = Device.iphone,
  ReelType? type,
});

const ReelType({required ReelFace headline, ReelFace? body});
const ReelFace(String family,          // as a TextStyle names it: 'packages/<package>/<Family>' for a package's font
    {double height = 1.1,              // line height, a multiple of the size
     double tracking = 0,              // letter spacing in ems (-0.03 is tighter)
     double spacing = 0,               // letter spacing added in points
     bool variable = false});          // a variable font, its weight set on the wght axis

factory ReelPalette.fromTokens({
  required Color page, Color? card, required Color ink, Color? inkSoft,
  required Color accent, Color? onAccent, Brightness? brightness,
  GroundMood mood = GroundMood.match,
});
factory ReelPalette.fromTheme(ThemeData theme,      // package:flutter's ThemeData only
    {GroundMood mood = GroundMood.match});
factory ReelPalette.fromSeed(Color accent,
    {Brightness brightness = Brightness.light, GroundMood mood = GroundMood.match});
```

`statusBar` is any widget: it is drawn over the top strip of every screen
the phone shows (the strip `device` keeps clear, 59 points on the default
iPhone), so a screen that leaves it empty shows the time, signal and
battery. A kit without one leaves the strip as the screen draws it.

## Screen sketches

`app_reels/screens.json` is how the storyboard draws the app's screens
without building anything: a sketch of each screen, written by the agent
from the screen's code before the film is set up. A sketch looks like the
screen (its layout, its words, its demo values, its colours), not exactly
like it; the stills and the render show the real one.

```json
{
  "palette": {"page": "#F2F2F4", "card": "#FFFFFF", "ink": "#17181A",
              "muted": "#6E6E76", "accent": "#FFD45C", "onAccent": "#17181A",
              "line": "#E6E6EA", "dark": "#17181A"},
  "logos": {"mark": "<svg viewBox=\"0 0 64 64\">…</svg>"},
  "screens": {
    "budgets": {"blocks": [
      {"kind": "top", "title": "Budgets"},
      {"kind": "chips", "items": ["All wallets", "Add a budget"]},
      {"kind": "card", "id": "_BudgetsCard", "title": "Budget limits", "rows": [
        {"label": "Groceries", "value": "R4,311 / R6,000", "meter": 0.72},
        {"label": "Eating out", "value": "R1,985 / R1,500", "meter": 1, "colour": "#E5484D"}]},
      {"kind": "grow"},
      {"kind": "field", "seam": "speech", "placeholder": "Listening…", "dark": true}
    ]}
  }
}
```

- **`palette`**: the app's colours (from its theme; the kit's palette
  when there is one). Left out, neutral greys.
- **`logos`** (optional): a kit logo's name to an inline SVG, for `logo`
  lines. Left out, a plain mark in the words' colour.
- **`screens`**: a kit screen's id (as `phone <id>` names it) to its
  blocks, top to bottom, on the page colour (`"background"` or `"dark":
  true` to change it).

| Block `kind` | Draws | Keys |
| --- | --- | --- |
| `top` | the top bar: a back (or `close`) button and the title | `title`, `back` (false for none), `close` |
| `title` | a large heading | `text`, `sub` |
| `text` | a line of words | `text`, `size` (`small`, `title`), `muted`, `align` |
| `card`, `list` | a card: a heading, words, a big value, rows | `title`, `text`, `value`, `rows`, `dark` |
| `amount` | a card led by a large figure | `label`, `value`, `sub`, `rows` |
| `button` | a button | `text`, `style` (`filled`, `dark`, `outline`, `text`) |
| `field` | a text field | `placeholder`, `value`, `seam`, `dark` |
| `chips`, `tabs` | a row of chips or tabs, the first selected | `items`, `selected` |
| `image` | a picture's place | `label`, `height` (points), `dark` |
| `bar` | the bottom navigation bar | `items` |
| `space`, `grow` | a gap of `height` points; the rest of the height (pushes what follows to the bottom) | `height` |

A row is `{"label", "subtitle", "value", "avatar", "meter" (0 to 1),
"colour", "id"}`, every key optional. Sizes are the screen's points
(393 wide).

**How the storyboard finds a widget.** A block's (or a row's) `id` is the
widget's class name: `part _BalanceCard` lifts the block with that `id`
(the `#n`th one for `part … #n`). An action's widget (`tap "Approve as
member"`, `pill … on "Total"`) is found as the render finds it: a block
whose `id` is that name, then one whose words are exactly it, then one
whose words contain it. `type … into <seam>` writes into the block with
that `seam` (`speech` when left out), else into a strip at the top of the
screen. A widget the sketch does not have simply shows no mark.

## The scene script in brief

One thing a line, indented two spaces under what it belongs to. `//` starts
a remark. Defaults are left out. Every word comes from one list
(`ReelSchema`), which the parser, `lsp`, the editor and the VS Code grammar
all read, so `lsp --check` knows exactly what is valid.

**Keys hold at both ends.** A property's first key holds back to the
scene's start and its last on to its end: `at 3.5s opacity 0%` alone
hides the phone from 0 s; give it `at 0s opacity 100%` as well.

**Units.** A time has its `s` (`1.2s`); a level its `dB` (`-6dB`); an
angle `°` (or a bare number); a percent `%`; a size `1080×1920`; a colour
`#RRGGBB` or `#RRGGBBAA`. Positions are in the frame's **points, half its
pixels** (a 1080×1920 frame is 540×960 points), from the frame's centre,
y down. The camera is in world units (1 is 100 points). A phone's `x`
and `y` are on the stage, not in the frame: how far they move it in the
frame depends on the camera's `distance` (at 26 to 28, about half as far:
`x ±125` put two phones only some 70 frame points apart, overlapping;
`x ±235` set them side by side). A part's `move` is x and y from its
slot, z above the glass.

| Block | Lines under it |
| --- | --- |
| `film "<name>"` | `size`, `fps`, `ground …`, `title "<words>"`, `music`, `cue`, `voice`, `export`, `note`, then `scene`s with joins between them |
| `scene "<name>" <length>` | `ground` (or `ground image "<path>"`, `ground none`, or a moving `ground <pattern> <top> [<bottom>] [<moving colours>] [speed <n>] [grain <%>] [beat <n>] [seed <n>]`: `drift`, `aurora`, `breathe`, `orbit`, `sweep`, `bokeh`, `grid`, `mesh`, `silk`, `ribbons`, `rays`, `studio`, `horizon`, `edge`, `corners`, `tiles`, `split`, `sky`, `frost`, `set` (a small built set: a floor, an arch, a sphere and a plinth in the moving colours), `stage` (a bright edge of light the phone stands on), and `bloom … at <t> [for <t>]`: an orb on dark blooming into the light act), `camera`, `text "<words>"`, `logo`, `icon`, `clock`, `curve`, `ribbon`, `phone <screen>` (one or more, back to front), `music`, `cue`, `voice`, `note`. A lone scene's file also takes `size`, `fps`, `export`. |
| joins (between scenes) | `crossfade for <t>`, `push left\|right\|up\|down for <t>`, `zoom-through for <t>`, `blur for <t>` (out of focus into the next), `whip left\|right\|up\|down for <t>` (a smeared whip pan), `iris through <part> for <t>` (the next scene opens out of a part of this one), `wipe circle\|star\|diamond [from <part or words>] for <t>` (a shape grows and the next scene is inside it; from words, out of their `✦`), `pour left\|right\|up\|down [<colours>] for <t>` (a glossy band of colour flows across and leaves the next scene), `rings left\|right\|up\|down for <t>` (thin rings slide across and the next scene rides in on one, tilted), `cut` (also what no line means); each `[ease …]`. A join's length is how long its scenes overlap. With no preference, `push` (or a `morph` across a crossfade); a crossfade carries the camera from one scene's framing to the next, so the phone stays one phone while its screen dissolves. |
| `camera` | key lines: `at <t> turn <°> tilt <°> distance <n> fov <°> aim x <n> aim y <n> [ease …]`; `into screen\|<phone>\|<part> at <t> for <t> [to fill\|fit] [ease …]` (moves chain: into each phone in turn is one flight) (in until the first phone's screen fills the frame, or fits it whole, and its body is gone; the keys wait while in), `out of screen\|<part> at <t> for <t> [ease …]` (back out to the keys; into a part and out of one in the next scene is a match cut); `focus on <layer> at <t> [for <t>] [blur <n>] [ease …]` (depth of field: what is nearer or further than the layer goes soft, 10 points of blur half a phone away; a later `focus on` racks focus, `focus off` lets go); `dolly to <°> at <t> for <t>` (a dolly zoom); `follow <part> at <t> [until <t>]` (the aim stays on a moving part) |
| `phone <screen>` | `id`, `name`, `hidden`, `focus dim\|blur` (the rest of the screen while parts lift; left out it stays as it is, which is usually best), `frame none` (the screen alone on a soft shadow, no body), `fan at <t> [for <t>] [spread <°>]`, `deal in at <t> [each <t>]`, `explode at <t> [for <t>] [depth <n>]`, `carousel at <t> [for <t>] [radius <n>]` (its parts circle round it), `wipe in [from left\|right] at <t> [for <t>]` (before and after, over another phone), `wireframe at <t> [for <t>] [until <t>]` (its screen becomes a glowing blueprint of its own shapes, and comes back from `until`) (its parts together: a hand of cards, landing in turn, an exploded view), `touches press\|fingertip\|ripple\|cursor\|none [colour <colour>] [label "<words>"]` (the mark drawn where a tap, a touch or a seam presses; `press`, in ink, when left out; `cursor … label "You"`, a pointer carrying a label), keys (`at <t> x … y … z … turn y … scale … opacity …`; opacity fades the whole phone, body and screen), presets, actions, `part`s |
| `part <WidgetType> [#n]` | `id`, `name`, `kind row\|card\|button\|text\|field\|photo`, `hidden`, `lift at <t>`, `leave original\|ghost\|gap\|well\|skeleton`, `shadow <%>`, `ghost <%> [blur …] [saturation …] [patch …]`, `morph <name>`, `becomes <part> at <t> [for <t>] [as morph\|flip\|drag]` (it flies onto another part and the two change shape into one; several into one is a collapse into a total; `as flip` turns over to the other; `as drag` the pointer's hand grabs it and carries it; a part of another phone is a hand-off), `copies <n> at <t> [for <t>]` (a wall of copies), `alone at <t> [for <t>] [until <t>] [place slot\|centre]` (everything else of its phone fades, 0.6 s, and comes back from `until`; `centre` glides it to the middle of the screen), `step in [from top\|bottom\|left\|right] at <t> [for <t>] [until <t>]` (it arrives over its screen from off the frame's edge, 0.6 s; on a hidden phone laid over another, over that one: a card stepping in), `label "<words>" at <t> [place above\|below\|left\|right]` (a small label pops onto it and moves with it), `converge on <part> at <t> [for <t>]` (it flies in from off the frame to its place in a ring round a hub part, smaller), `flows into <layer> at <t> [for <t>]` / `flows out of <layer> at <t> [for <t>]` (into the mark or words over the frame, shrinking, along a dashed line; or out of it to its place), path keys `at <t> move <x y z> [bend <x y z>] [in …] [out …] [ease …]`, look keys `at <t> turn … scale … opacity … tint <colour> <%> blur … corners …`, presets, actions |
| `logo <name>` | one of the kit's logos (`ReelKit.logos`) placed as words are, with a text's lines (`size` its height), `appear bloom\|echo\|pieces\|from <layer> [at <t>]` (`from`: it grows out of an icon, words or a part) and `dock into <part> at <t> [for <t>]` (it flies and shrinks into the app's own mark on its screen) |
| `icon <name> [<name> …]` | the app's own icons (`ReelKit.icons`) placed as words are, `size` an icon's height, several in a row; `working at <t> for <t>` (an arc of the accent turning round it: at work), `light at <t> each <t>` (dim until each lights in the accent in turn) |
| `clock` | a clock face placed as words are, `size` across; `run at <t> for <t> [turns <n>]` (its hands race round 12 times while a ring of the accent fills) |
| `curve "<label>\|<label>…"` | a thick line in the accent rising across the frame through a point a label; `draw at <t> for <t>` (it draws itself, each point popping on as it is reached) |
| `ribbon` | a thick ribbon of the accent weaving across the frame under the words (`size` 0.6 its thickness); `into <part> at <t> [for <t>]` (it straightens onto a part, a progress bar, which takes over) |
| `text` / `title` | `id`, `name`, `size <n>` (44), `weight <n>` (800), `colour`, `font headline\|body\|"<family>"`, `shows from <t> [to <t>]`, `reveal word\|letter\|type\|mask\|spoken\|drop\|turn\|impact\|lead\|cloud\|loader\|light [at <t>] [each <t>]` (`impact`: the line lands big on a spring, a ring spreading once; `lead`: the accent words arrive first, large, then shrink into the line as the rest build; `cloud`: the lines hang in depth and the cloud flies by, each sharp as it passes; `loader`: squares bounce like a loader, then become the letters; `light`: a point of light falls and the words open from it, once a film), `accent <colour> [to <colour>]` (for words in `{braces}`), `emphasis box\|underline\|glow\|sheen\|frame [at <t>]` (`frame`: an outline draws itself round them), `swap each <t> [at <t>] [then stay]` (for a `{A\|B\|C}` slot; `then stay` goes through the words once and stays on the last), `stretch "<letter>" to <n> [at <t>] [for <t>]` (one letter repeats and its word grows longer), `count to <n> [from <n>] [as "<format>"] at <t> for <t>` (the figure in the accent words counts), `callout <layer> at <t> [for <t>]` (a dashed line from the words to a part, a phone or other words), `behind` (drawn behind the phone, over the ground), `push <n>` (the phones move down to make room while they show), `appear bloom\|echo\|pieces\|from <layer> [at <t>]` and `dock into <part> at <t>` (on a `logo`), `hidden`, keys, presets, actions. `[part-0]` in the words holds that part in the line (1.9 times the words' size tall), arriving with the reveal and gliding on to its own place 0.7 s after the words' `to`; the part must be on the phone drawn last. A `title` is on the film's clock and spans scenes. |
| presets | `rise in`, `fade out`, `pop`, `slide`, `fly in`, `lift off`, `blur in`, `blur out`, `turn in`, `drop in` (or `preset "<name>"`) `at <t> for <t>` |
| actions | `type "<words>" [into <seam>] [on "<widget>"] at <t> for <t>`, `tap ["<widget>"] at <t> for <t>` (presses the app and draws its touch mark), `touch ["<widget>"] at <t> for <t>` (the mark only, no press), `scroll ["<list>"] by <points> at <t> for <t>` |
| pointing | `point ["<widget>"] [as ring\|brackets\|spot]`, `count ["<widget>"] to <n> [from <n>] [as "R#,##0.00"] [on <colour>]`, `badge ["<widget>"] to <n> [from <n>]`, `pill "<words>" [on "<widget>"] [place above\|below\|left\|right]`, `tip "<words>" [on …] [place …]`, `mark "<words on screen>" [on …]`, `scan`, `check`, `pulse ["<widget>"]`, `orbit ["<widget>"]` (a light rings it once and leaves its edge lit; on a part, round the part in 3D), `burst ["<widget>"]` (the film's one celebration), `clip <name> [from <t>] [speed <n>] [as fill\|frame]` (a device clip in the screen), `select "<words on screen>" [on …]` (a selection grows across them; the text cursor drags), `redact "<words on screen>" [on …]` (bars over them while the app changes them), `wave ["<widget>"] [place …]` (a voice message plays beside it, its wave filling), `timer ["<widget>"] [place …]` (a running time on its corner), `hover ["<widget>"]` (the pointer rests on it and it rises), `glow ["<widget>"]` (a soft light fills it: a press answered), each `at <t> for <t>`; `drag ["<widget>"] [right <n>] [down <n>] at <t> for <t>` (a real drag); `touches cursor` on a phone for a pointer; `reveal roll` on words for a rolling list |
| sound | `music "<file>" [from <t>] [to <t>]` with `trim`, `gain`, `fade in`, `fade out`, `duck on\|off`; `cue "<file>"\|sound <name> at <t> [gain …] [auto …]`; `voice "<words>" at <t>` with `by <provider>:<voice>`, `take "<file>"`, `gain`, `captions on\|off` |
| `export` | `quality draft\|final`, `fps`, `motion blur [shutter <°>] [samples <n>]` (real motion blur in the final render: 180°, 8 drawings a frame where things move fast, one where nothing moves faster than about 2 pixels a frame), `format 9:16\|16:9\|1:1\|4:5 [size <w>×<h>]` (with `scene <name> [x …] [y …] [scale …]` nudges under it), `output film`, `output clips [handles <t>]`, `output alpha prores\|webm`, `output layers <ground phone app text> [as prores\|webm] [scene <name>]` |
| `note "<words>" [by <name>]` | `id`, `on <layer> [at <t>]` or `box <x> <y> <w> <h> at <t>` or `at <t>`, `status open\|resolved`, `change <id>`, `reply "<words>" [by …] [change …]` |

- **Eases**: `smooth` (slow in, slow out; the default), `cinematic` (no
  jolt at either end; the camera), `spring` (past the mark and back),
  `linear`.
- **Parts** are found by the widget's class name as the source writes it
  (private names too, `_LeadGoalCard`), `#2` for the second of that type,
  top to bottom. A part has to be on its screen only from its `lift at`:
  one the app builds later (a row as speech is heard, a chart once an
  answer comes) is looked for every frame until then, and a render fails
  naming the part only when it is still missing at its lift. A part leaves
  its kind's default in its slot (rows and cards a ghost; buttons, text
  and fields the original; photos a gap), but a part that moves off its
  slot never leaves its original (the screen would show it twice): it
  leaves a ghost, a photo a gap, and `lsp --check` warns on `leave
  original` there. To take a widget off the screen without a trace: `leave
  gap` and `at 0s opacity 0%`, not `hidden` (a hidden part leaves nothing
  in its slot, so the original still shows).
- **Ids**: phones `phone`, `phone-1`, …; parts `part-0`, `part-1`, … in
  their scene; words `text-0`; titles `title-0`; notes `note-0`.
- **Morphs**: a part with `morph <name>` in scene j flies into the part
  with the same name in scene j + 1 across their join (not a cut). Hide the
  second scene's phone (`hidden`) when only the part should show there.
- **Sound**: music (a path from the app's folder) ducks 12 dB under the
  voice by itself. Built-in cues: `tap`, `tick`, `key`, `pop`, `rise`,
  `whoosh`, `chime`; an app's own `app_reels/sound/<name>.wav` plays in a
  built-in's place. `auto <origin>` marks a cue the editor suggested
  (`<layer>.action-<n>`, `<part>.lift`, `join-<n>`); a typing cue's clicks
  are one a letter, at most every 45 ms. The mix is set to -16 LUFS.
- **Voice**: `by kokoro:<voice>` (the default, `kokoro:af_heart`) is
  free and publishable; `say:<voice>` is macOS's, drafts only; `take
  "<file>"` plays a recording instead. Kokoro (and ElevenLabs) report when
  each word is said as they speak, which times the captions and the
  ducking. A recording, and the openai, azure and say voices, are listened
  to by whisper.cpp; without it they still play, their word times estimated
  from the sound (captions close, not exact), with a note in the report.
  Lines are cached in `app_reels/voice/film/<film>/lines/` (`<key>.wav`,
  and `<key>.words.json` with `timedBy`: `voice`, `listened` or
  `estimate`), so a line is voiced again only when its words, provider or
  voice change; an estimate is made again until something can time it. Captions: up to 5 words and 30
  letters a phrase, the spoken word lit, in the kit's body face.
- **Grounds can be swapped at render time** without editing the script:
  `BLAQ_REEL_GROUNDS='film=#FFD97A #FFF3D1;goals=image "media/wash.png"'`.

The parser places every problem on its words, says it plainly, and offers a
quick fix where it can guess (`Unknown ease “smoth”. Did you mean
smooth?`, `Write the time with its unit: 2s.`). Warnings (a key after the
scene ends, a morph with no partner) do not stop a render.

## Finding music

With `music: find` in the brief, the agent finds a track for the film,
**only if it can search and download from the web**; otherwise it asks
the person for a file, or uses the pad and says so. The person hears the
track in the draft before the final renders, and a note can ask for
another.

**The rule:** a track the film may use in an advert, on any site, with no
fee. Read the licence on the track's own page when you download it
(licences change), and keep a record. Never: a licence that forbids
commercial use (Creative Commons `NC`) or changes (`ND`), "free for
personal use", YouTube's Audio Library outside YouTube, a track taken from
a video or a streaming service, anything with no licence page. When in
doubt, leave it and take the next one.

| Where | Licence (check the track's page) | Credit | Not for |
| --- | --- | --- | --- |
| Mixkit (`mixkit.co/free-stock-music/`) | Mixkit's free music licence | not required | TV or radio broadcast, CDs and DVDs, games; the file sold or shared on its own |
| Pixabay Music (`pixabay.com/music/`) | Pixabay Content License | not required | the file sold or shared on its own. Some tracks are registered with YouTube's Content ID by their makers: a track page that says so, or a film for YouTube, take another |
| FreePD (`freepd.com`) | CC0 (public domain) | not required | nothing |
| Incompetech (`incompetech.com`) | CC BY 4.0 | **required**: `Music: <title> by Kevin MacLeod (incompetech.com), CC BY 4.0` | a film whose post or end card cannot carry the credit; use it only when the person agrees to the credit |

Prefer a site that serves the file directly (Mixkit, FreePD). One that
needs an account to download: give the person the track's link and ask
them to save it into `app_reels/music/`.

**Choosing.** Instrumental (always, under a voice). A tempo for the pace:
calm about 70 to 95 BPM, steady 95 to 115, punchy 115 to 135
(`dart run blaq_reel beats <file>` prints a track's tempo and keeps its
beats for cutting on them). A mood that fits the app's own: light and warm
for a friendly app, clean and steady for a tool. At least the film's
length plus a second (`ffprobe` the duration), or one that ends cleanly
where the film does; `fade out` covers the rest. Keep the file as
downloaded in `app_reels/music/`, named for the track and its source
(`happy-home-mixkit-1072.mp3`).

**The record.** Every track in `app_reels/music/` has an entry in
`app_reels/music/CREDITS.md`, kept in git with it:

```
## happy-home-mixkit-1072.mp3
- Track: Happy Home
- From: https://mixkit.co/free-stock-music/… (the track's page)
- Licence: Mixkit free music licence, read on 25 Oct 2026
- Credit: not required
- Not for: TV or radio broadcast, CDs and DVDs, games
```

A credit that is required goes on the film's end card or in the post's
caption, and the hand-over says which. The person's own file: copy it
into `app_reels/music/` and write `- From: the person's own; they hold
the rights to use it` in its entry.

## Framing: the camera, the phone and the captions

**The camera, in plain words.** It orbits what it looks at.

| Line | Bigger means | In numbers |
| --- | --- | --- |
| `turn` | the camera swings round to the phone's right (you see more of that edge); negative, to its left | degrees; 0 is straight on. ±10 to 25° reads as a phone held at an angle |
| `tilt` | the camera rises and looks down on the phone | degrees; 4 to 12° is natural |
| `distance` | the phone is smaller in the frame | world units (1 is 100 points). At `fov 35°` the frame shows 0.63 × `distance` units top to bottom, and the phone's body is 8.8 units tall: 62% of the frame's height at 22.5, 68% at 20.5, 87% at 16 |
| `fov` | the phone is smaller, and its near edges grow against its far ones (more perspective) | degrees, the vertical field of view. Keep 30 to 40° and frame with `distance` |
| `aim y` | the camera looks higher, so **the phone moves down** in the frame | world units. One unit moves it by 1 / (0.63 × `distance`) of the frame's height: about 7% at 22.5. Negative lifts the phone |
| `aim x` | the camera looks further right, so **the phone moves left** | world units, as `aim y` |

A scene with no `camera` block is seen from the default: straight on, at
`distance 16`, the phone filling 87% of the frame's height. Write a camera.

**Captions.** A voice line's caption is drawn on a dark pill whose middle
sits **150 points above the frame's foot** (300 px on a 1080×1920 frame,
y 1,620), in the kit's body face at 21 points, two lines at most. The pill
is up to 80 points tall, so it covers **110 to 190 points above the foot**
(y 1,540 to 1,700 px in 9:16), 28 points in from each side. Keep the
phone's foot, and anything the viewer must read, above **200 points from
the foot: the top 79% of the frame** (y 1,520 px), with a little to spare
for the tilt. The starter scene (`distance 23.5`, `aim y -0.45`) does: its
phone's foot sits near 76% (y 1,455 px). As a rule, for a film with voice:
`distance 23` or more with `aim y` about `-0.4`, or closer with `aim y`
lower still. Look at a still with a caption up before rendering.

**Words** lead beats of their own: in the frame's middle (leave `y`
out), large (`size` 56 to 80 on 9:16), over the ground, while the phone
is `hidden`, off the frame or not yet in. Or they hold a part between
them (`text "Share [part-0] one code."`). Over a phone that is the
subject, words are a label: 1.5 s at most (`shows from 0.2s to 1.6s`,
`y -380` puts it 100 points from the frame's top, clear of a phone framed
as above), never a caption that lasts the scene. `review` measures both.

## Commands for a scene script

All take the script's path; the app is found from it (the nearest folder
above it with a `pubspec.yaml` and `app_reels/`), and so is its build,
made first when it is missing or stale, so they run from anywhere. A film
is drawn in one of two lanes, [headless or the Mac
app](#the-build-the-lock-and-the-watchdog); headless unless something
names the other.
`dart run blaq_reel --help` lists them under "Films"; the older JSON reels'
commands have a heading of their own.

| Command | |
| --- | --- |
| `brief [--features] [--json]` | [The brief](#the-brief): prints and checks `app_reels/brief.md` (exit 1 when it is missing or has an error), or lists the app's candidate features by area from its source. Pure Dart: nothing is built. |
| `setup [--yes] [--json] [--offline]` | [Setting up](#setting-up): before anything installs, the machine (system, cores, free disk), how a film draws here (GPU or CPU, why, and ms a full-size frame, seconds for a 30-second film and its draft: from the app's newest `app_reels/out/render/*/*.report.json`, else from measured machines, the CPU's scaled by the cores), the lane a draft takes (the one `lane:` in `app_reels/reel.yaml` or `BLAQ_REEL_LANE` names, as `render` takes it, with what `--lane auto` would take when that differs; else auto's pick, and why), and only what is missing for a film: the command line tools, Flutter or its headless runner, FFmpeg with libx264, a font on Linux, the Kokoro voice when the brief wants a voice-over; each with its download and disk size (up to, for a package manager's), its install command and whether it asks for a password or opens a window; the totals and the minutes the downloads take at the measured speed (else at 10 to 100 Mbit/s); and, when the film package is not set up, that `init` comes next. Then it asks once (only at a terminal); `--yes` installs what it can without asking; `--json` prints the plan (`machine`, `draws`, `missing`, `totals`, `appSteps`) and installs only with `--yes`; `--offline` skips the speed check. Exits 1 while something is missing or films cannot draw here. |
| `doctor [--json]` | What a film needs, each line ✓, ✗ (required, missing) or ○ (optional, or made later by itself, such as the build), with its fix, grouped: rendering a film on this Mac (macOS 12+, a Metal GPU, the command line tools) or on Linux (one line on how it renders there, and whether a font is installed; both optional), this machine (Flutter ≥ 3.47.0, its headless runner `flutter_tester` and, on a Mac, the shader compiler `impellerc`: `flutter precache --universal` fetches them; FFmpeg, libx264, the filters `tmix`, `noise`, `loudnorm`, `sidechaincompress`), the Mac app (group `mac-app`, every line optional: Xcode, its first launch and licence, CocoaPods; only the editor and `--lane app` need them, so a Mac without Xcode passes), the app (`app_reels/`), the film package `app_reels/editor/` (its dependencies, its `blaq_reel` taken as the app's is, links, macOS target, Flutter GPU, entitlements, launcher, every `shots/*.reel` read with no errors and each phone's screen staged, packages resolved, built: ✓ when the headless build or the Mac app's profile build is there, else ○ with `dart run blaq_reel build`), then the narration tools (as the brief wants them: one ✓ line, not needed, when its sound has no voice; Python and the Kokoro voice required when it has one; all optional with no brief), loop, hero and device-clip tools. Exits 1 when a required line is missing. `--json`: `ok`, `platform`, `app`, and each check's `group`, `id`, `name`, `ok`, `required`, `fix`. |
| `web-check [--json]` | Whether the app compiles for the web, which [the browser lane](#the-build-the-lock-and-the-watchdog) needs, read from the film's imports in a second or so (a few on a busy machine): nothing is built. It follows what a web compile follows, from `app_reels/web_main.dart` (before that is written, from `host.dart` and `kit.dart`), taking the web side of every conditional import, so only what the film reaches counts, not the whole app. When something a browser lacks is reached (`dart:ffi`), it names each place the app's own code leaves for it, the file and line and what that line imports, with every step from the launcher to the library: that line is where a web path goes. It also lists the app's own lines that read `dart:io`'s `Platform` (`Platform.isIOS`), which compile and then throw in a browser when run. `--json`: `ready`, `blockers` (`library`, `file`, `line`, `imports`, `uses`: the names the file takes from that import, each with its `lines`, found by reading so it can miss one; `hint`: what is known about a web side; `chain`), `platformReads` (`file`, `line`, `text`), `files`, `filesRead`, `ms`. Exits 1 when the app does not compile for the web. The first run opens every file the film's imports lead through (thousands, most of them packages); what it reads of the packages, which do not change, is kept in the film package's `.dart_tool/blaq_reel/web_scan.json` until the app's packages change, so later runs open only the app's own files (`filesRead`). |
| `fakes [--force] [--json]` | Stand-ins for the app's plugins, written into `app_reels/fakes.dart`: a film has no phone behind it, so a plugin's native side is not there (headless, or in a browser) or would open a real dialog (the Mac app). It lists the plugins the app has, each with what a film gets from it (✓) or that BlaqReel has no ready-made stand-in (○), and writes one function, `reelFakes()`, for the ones it knows: `permission_handler` (every permission granted), `connectivity_plus` (online, on Wi-Fi), `local_auth` (biometrics there, and they pass), `shared_preferences` and `flutter_secure_storage` (kept in memory, empty), `url_launcher` (a link counts as opened), `share_plus` (no sheet; the share counts as done), `image_picker` (nothing picked), `package_info_plus` (the app's name and version from its pubspec). Each replaces the plugin's own platform instance, so it holds in every lane. The host calls it in `prepare` (`import 'fakes.dart';` … `prepare: () async => reelFakes(),`). The file is the app's to edit: change an answer to draw another state of a screen (a permission denied, offline). A file that is there is left as it is (`--force` writes it again), and the command says which of the app's plugins it has nothing for. A stand-in is written only for a version it fits (the line says which it needs otherwise). `--json`: `plugins` (`plugin`, `version`, `fake`, `direct`, `says`, `note`), `file`, `wrote`, `notInFile`. See [The host and the kit](#the-host-and-the-kit). |
| `init [--no-mac] [--no-pub] [--force] [--lane headless\|browser\|app\|auto]` | [Setting up](#setting-up). `--lane` writes `lane:` in `app_reels/reel.yaml`, so every film command takes that lane, the `build` after `init` too: give it before the starter build when the film is not drawn headless (off a Mac, `auto`). It also prints the files where the app's tests already draw its screens with fakes and demo data (a test harness, a fakes file many tests import, a store-screenshot set-up), best first: what the host is written from. |
| `screens [--kit] [<word> …]` | The app's screens, read from its code (its `lib/` and the packages it depends on by path), from the app's folder. With no words, every screen class (`…Screen`, `…Page`) on a line with its constructor. With words (part of a screen's name or folder, any case), each matching screen in full: its constructor without the key; the providers it and its own view files read (`ref.watch`, `read`, `listen`), with each one's kind and type and the first place the app's tests override it (its shared harness and fixtures first), or that they never do; up to 14 words written on it; its **parts**, the app's widgets a film can name in `part`, `alone`, `becomes` and `[part-n]` (the classes the screen and its views construct whose names end like a component: `…Card`, `…Tile`, `…Row`, `…Chart`, `…Gauge`, `…Meter`, `…Bar`, `…Panel`, `…Summary`, `…Banner`, `…Badge`, `…Chip`, `…Button`, `…Btn`; Flutter's own left out, and neither a call to a widget's static method, `SayItSummary.word(…)`, nor a name in a comment counts, nor a widget of another screen the screen imports to open it), in order, counted (`AppCard ×3`), 14 at most; the dialogs and sheets its views can open (`showDialog`, `showModalBottomSheet`, an `…Alert.show` or `…Sheet.show`), each by its first words and where it is, with the function it is opened in and the conditions that return before it (`in askToSendFigures, not when prefs.sharesFigures`: the fake that keeps it shut); and then, once each, the constructors of the app's types those providers give, two levels deep. It finds the override lists the app's tests share (a top-level `List<Override>` function or variable that fakes two providers or more, with the lists it spreads; private ones left out), says which reads they fake (`faked by appOverrides(…)`), and gives the others' first override in the tests. `--kit`: each word names one screen (the kit id: an exact name, else the shortest that holds it), and a kit to start from follows: the Riverpod and screen imports and the `screens:` map, each screen labelled from its name (`JoinRequestScreen` → `Join request`), its required arguments marked `/* Type */`, inside a `ProviderScope` whose overrides list (as comments) a `// KEEP SHUT:` line for each dialog the screen opens on its own unless a condition holds (named by its `title:`, with the provider the condition comes from: `fake intelligencePrefsProvider so it holds`), and one comment naming the providers at the root of what the shared lists leave (most need nothing; fake one only if a still shows it failing): one that works out its value from faked ones, or holds a screen's own state and reads nothing, needs nothing, and one short only through another gives that one. Read with patterns, not an analyzer: a reading aid for the host and the kit. |
| `build [--lane headless\|app\|browser\|auto] [--mode debug] [--app …] [--no-build] [--build-stall …]` | Makes the build a film renders in (when it is missing or stale) and nothing else, and prints where it is: the headless build, or with `--lane app` (or `--mode`) the Mac app, or with `--lane browser` the web build and its sound host. Start it in the background straight after `init`, so the build after the host and kit is an incremental one (headless: about half a minute where a first takes about a minute and a half; the Mac app: about a minute where a first takes two to four). |
| `lsp --check <file.reel> …` | Prints each file's problems (or `no problems`), exits 1 on an error: the grammar, and, for a script in an app with a `kit.dart`, a `phone` whose screen the kit does not stage. It also warns, without changing the exit, of a `part` its screen's code never builds: the widget the kit stages for the screen and every file of the app's own packages it imports (other screens, controllers, repositories, services and models left out), read for a call to the part's constructor. It names the file of the app that does build the type, or says nothing in the app's code does (a widget built only inside a package's own widget is not seen). Such a part would match no widget and be left out of the film. Pure Dart: it runs anywhere and needs no build. Without `--check`: the language server on stdin and stdout (VS Code: `editors/vscode/` in the BlaqReel repository). |
| `review <film.reel> [--open] [--serve [--port <n>]] [--out <file>] [--notes <file>]` | The page the person watches the film on and leaves notes on, and the script's check, in a moment (nothing is built or launched). Writes `app_reels/out/review/<film>.html`: the film's newest render newer than its script (its draft, `render --draft`, or the film itself once a render of it has finished and none is running, whichever is newer; none yet: the page names the command that draws a draft) played on a stage over one timeline. The stage's shape is picked over it: 16:9 (where a wide page opens, since a film of any shape plays on it whole), 9:16, 4:5, 1:1 (a narrow page opens on the film's own); the film is always whole inside it, a blur of its picture round it standing in for the ground an export grows, and a shape with an export of the film newer than its script (`app_reels/out/export/<film>/<film>-1x1.mp4`, …) plays that export. The timeline: a strip of the film's frames (one a second, 12 to 120, cut with FFmpeg into `<film>.strip.jpg` beside the page) in a clip for each scene, the sound's waveform (read with FFmpeg) under it, the playhead, the acts as chips, and a pin for each note. Play, pause, scrub, step a frame (←/→) or a second (Shift), play at 1×, ½× or ¼×, mute (M) or set the volume (kept in the browser; an iPhone or iPad sets it with its own buttons), watch full screen (F); over the timeline a hover shows the time, the scene and the nearest still of the film's sheet. A note is written in the box under the timeline and pinned to the moment the film is at (the film pauses while it is written); **comment on the frame** (C) pins it to a spot (a click) or a box (a drag) on the frame at that moment, its numbered pin shown on the film round that moment; **clip a stretch** (R) pins it to the stretch between a green and a red handle dragged on the strip (it plays on a loop); the notes list beside the film plays from each, lets each be edited or deleted, and a box under it takes notes about the whole film, each added with Enter (Shift+Enter starts a new line) and listed with the others. Notes are kept in the browser, one list for each render: on a new render the last one's notes are listed under the new ones and shown as grey pins, to check each was answered. **Copy notes** copies them all for the agent, numbered, one line each: `1. 0:09.4 (request, 2.4 s in): …`, `2. 0:23.6 (scan, 1.4 s in), on the frame at x 50% y 12%: …` (or `a box on the frame from x 12% y 40% to x 88% y 52%`; shares of the frame from its top left), `3. 0:31.0–0:36.5 (goals, 0.5 s in to goals, 6.0 s in): …`, then `- The whole film: …` for each note about the whole film and the line that draws them; words still typed in either box when it is pressed are added first. Over plain http (a page opened from another device) it copies the older way, and only when that is blocked too do the notes open in a box to copy by hand. **`--notes <file>`** (`-` reads them in) draws each numbered note's moment from the render the page plays, at most 960 pixels tall, its spot or box marked in orange round white, a stretch as its first, middle and last frames side by side, into `app_reels/out/review/<film>-notes/<n>.png` (emptied first), prints each path and writes no page; exit 1 when there are no numbered notes, no render or a frame fails. `render` writes the page again by itself whenever a render or a draft finishes. **`--serve`** shows the page on another device: after the check it serves the app's `app_reels/` folder (only that, read-only, no folder listings, no hidden files, no links leading out) to every network the Mac is on, answering the byte ranges Safari on an iPhone or iPad needs to play a video, and prints the page's link for each way in: the Mac's Tailscale name first when Tailscale is installed and connected, then its Tailscale and Wi-Fi addresses (not the bridges virtual machines make), then `localhost`. It runs until stopped (Ctrl-C), so start it in the background and leave it for the whole review: `render` writes the page again, and a reload there plays the new draft. `--port` is the port tried first (4457; the next 20 after it when taken); the page must be in `app_reels/` (no `--out` elsewhere). macOS may ask once to let the command take incoming connections. **The check** runs each time and prints its findings for the agent (never on the page); the command exits 1 while one is left to fix. To fix: an action on a widget a screen sketch does not have (when there are sketches), typing into a seam no field has, a part that lifts with no block of its id (sketches only), a scroll up past the top of the screen, words covering the phone's screen (judged at the last moment the words show in the shot, so words that go before a phone rises into their place are not flagged; a phone whose part has gone `alone` counts as faded) or running off the frame, a phone out of the frame (named by its screen), each in every shape; a `part` its screen's code never builds while another file of the app does (as `lsp --check` reads it). To look at: a `part` type nothing in the app's code builds, a shot (a stretch between camera keys; one under 1.2 s joins the next) a phone leads where nothing happens in the app (a beat of words alone or a part alone is not flagged, nor the film's first or last shot when it holds words), a phone under 30 % of the frame's height. **The film's shape**, sampled every 0.1 s, each moment's subject the first that fits: the mark, a part (alone, becoming another, or held in words), a flat screen (`frame none`), one phone or several (seen: not `hidden`, 50 % or more opaque, in the frame), words, the ground; a beat is a stretch of one subject with the same words on screen: another part (two cards of one type are two), another phone or a new line of words starts a new one, and a stretch under 0.5 s joins the next. It prints one line of numbers (`Shape: 28 beats of 2.1 s · words or parts alone 41 % · a phone 30 % · words over a phone 8 % · 19 of 27 changes carry · 2 whole-frame joins · grounds 29/73 L* apart`) and checks them against the brief's `pace` and `style`. To fix: no plan (no `// Idea:` remark, or no `// Act` remark); beats longer on average than 2.5 s (punchy), 4 s (steady) or 6 s (calm); a phone the subject 75 % of the film or more (not for a device showcase or a walkthrough); words over a phone 55 % or more; fewer than 60 % of the changes carrying (a change carries when the same phone or part is on both sides, words follow words, a line hands over within about half a second: `becomes`, `alone`, `flows`, `dock`, `into`/`out of`, `focus`, `morph`, `appear from`, `[part-n]` words, a `blur in`/`out`, `turn in`, `step in`; or a join that carries: `iris`, `blur`, `morph`, `wipe … from`, or a `crossfade` or cut with the same screen on both sides); a phone that holds still more than 1.5 s with the camera still (its keys alike, no preset moving it; the film's last 2.5 s left out); a moving ground whose colours are under 15 L* apart (`studio`, `set` and `stage` are lit, not coloured, and left out). To look at: a phone the subject over 35 % (60 % for a device showcase or walkthrough), words over a phone over 10 % or a stretch of it over 1.5 s, words and parts alone under 35 %, more whole-frame joins than one per 8 s or of more than three kinds, under 70 % of the film on a moving ground, beats all about the same length (their lengths varying by under 40 % of the mean, from six beats; the house reference about 60 %), the same move more than twice (a part going `alone` and growing within 1.5 s, glided to the centre or not; a part another `becomes` is not counted), one technique more than four times (a part alone, the camera into a part, a part becoming another, a focus pull, an orbit, an explode, a fan, a dock). The page shows the plan: the idea, the first moment and what travels through it above the film, and the acts (`// Act 1 "name" 0–15s:`) as bands on the timeline. |
| `storyboard <film.reel> [--open] [--out <file>]` | Optional, when a person asks for a plan on paper before anything is built (the skill's flow shows a draft on `review` instead). The film's plan as one page that plays, from its script (and the screen sketches in `app_reels/screens.json` when there are any: [Screen sketches](#screen-sketches); they are optional, a screen without one is a placeholder): nothing is built or launched, so it takes a moment. **Real frames:** when the film has a stills sheet and a video newer than its script, the page shows each panel's nearest still and plays the video in its player, and a click on a panel plays that shot; the command prints `Real frames: …`. The video is the film itself once a render of it has finished and none is running (`render --stills` makes both), else a draft (`render --draft`). A video or sheet older than the script is left out, so write them again after an edit. A player at the top runs the whole film (play, pause, scrub) and a panel a shot (each scene cut at its camera's keys; a stretch under 1.2 s joins the next) plays its shot when clicked: the camera's keys and eases, moves into the screen and dolly zooms, the phones' keys and presets, lifted parts and their paths, the words and their reveals, the app's actions drawn on the sketched screen, the joins, the voice as captions. A sketch of the motion worked out in the browser, not the render. Each panel shows its frame with the camera's move drawn on it as arrows, what the app does, the camera in words, the words on screen, the voice lines and cues that start in it, and how the scene ends. A shot where the app does nothing has no app line; a screen with no sketch is a placeholder. A switch shows each shape of the film's `export`, made as BlaqReel makes it (the film's frame kept whole, the ground grown round it, each scene's nudge applied). A note box on every panel, kept in the browser, and a button that copies them all, one line a shot. Writes `app_reels/out/board/<film>.html`. **The check** runs each time and prints its findings for the agent (the page never shows them: the person sees only the film); the command exits 1 while one is left to fix. To fix: an action on a widget the screen's sketch does not have (found as the render finds widgets), typing into a seam no field of the sketch has, a part that lifts with no block of its id, a scroll up past the top of the screen, words covering the phone's screen or running off the frame (with no face to measure, a line is reckoned two ways: wide, 0.56 of its size a letter, for what it covers; by its letters' shapes for whether it leaves the frame), the phone out of the frame, each in every shape. To look at: words that would leave the frame only if they wrap onto a second line (look at a still), a shot where nothing happens in the app (not the film's first or last shot when it holds words: a title, the end card), a phone under 30 % of the frame's height, a screen with no sketch. |
| `stills <film.reel> [--at 2s,4.5s,45f \| --every 1s] [--changed] [--warm 10\|off]` | (`--lane browser` draws them in headless Chrome: [the browser lane](#the-build-the-lock-and-the-watchdog).) PNG stills and a contact sheet. By default four a scene (6 %, 35 %, 65 %, 94 % of the way through) and the middle of each join. Only the frames needed are drawn: each still is replayed from the start of the earliest scene showing on it. Writes `app_reels/out/stills/<film>/`; `--also 4.3s,17.4s` adds those moments to the default sheet in the same run (with `actions` too: `--also actions,12.9s`) (the action moments with one warm-up; not with `--at` or `--every`), and `--also actions` adds every one of the app's actions at the moment it shows best, worked out from the script (0.1 s into a tap or touch, the end of typing, a scroll, a drag or a count, well into a ring or a highlighter); `--at` replaces the last `at/` folder's stills; `--at` writes its few moments to `<film>/at/`, so the film's sheet is kept whole (for `--changed` and the review page's previews). `--changed` keeps each still of the last sheet whose key is unchanged and draws only the rest (below). Under a still it warns when words over the frame (a `text` or `title`, line by line as drawn) run onto a phone's screen, and `stills.json` lists them as `wordsOverScreen`. The render app stays up out of sight for `--warm` minutes (10) after, so the next call skips its start; `--warm off` launches it for this call alone and tells a warm one to quit. The last line says where the time went. `--format`, `--fps`, `--lang` and `--hooks` are the JSON reels': given for a `.reel`, each is named as doing nothing. |
| `render <film.reel>` | (`--lane browser` draws it in headless Chrome, on the GPU where Chrome reaches one: [the browser lane](#the-build-the-lock-and-the-watchdog).) The film's MP4 with its sound mixed under it, at the film's own size and rate: `app_reels/out/render/<film>/<film>.mp4`. While it runs, its progress (the stage: starting, warming up, drawing, finishing; frames done of all, the share, frames a second, the time left and so far) is one line kept up to date on a terminal, or a line every 15 s and at each new stage when run out of sight, and is kept in `progress.json` beside the MP4; a build says it is still going every 30 s. Prints the path, frames, length, size, time taken, its speed (frames a second, ms a frame, × real time), the sound (music, cues, voice lines, LUFS) and the report's path, and a `warning:` line for each part never found on its screen on any frame its scene drew (such a part is never drawn: its type, its `#n` or its phone is wrong). `--no-audio` renders it silent; `--open` and `--reveal` show the MP4. **The film keeps its frames between renders:** its own MP4 is drawn in segments, cut where a scene starts or ends, each kept in `app_reels/out/render/<film>/segments/` under the key a still there would have (the film level, the scenes showing with their joins, the build, swapped grounds) with the render's settings (motion blur, preset); the next render draws only the segments whose key changed, starting each again from its scenes' first frame as a still's run does, with the clock held again from zero and the whole film warmed first as a whole render warms it (about 8 s for 60 s), so its frames match a whole render's, byte for byte (two scenes apart changed on a 60 s Khumio film: 0 of 1,800 frames differed, 13 Nov 2026), and joins them all without encoding again. A 60 s film with two scenes changed rendered in 21 s where every frame took about 2.5 minutes. Segments the film no longer uses are deleted. `BLAQ_REEL_SEGMENTS=0` draws every frame; exports, drafts, see-through films and the Mac's own encoder always do. `--stills` draws the film's stills sheet first, in the same launch, before the film: the moments `stills --also actions` draws (four a scene, and each of the app's actions where it shows best), into `app_reels/out/stills/<film>/` with `contact.png` and `stills.json`, stills that did not change since the last sheet kept; it prints `contact sheet …` when the sheet is written (about 20 s in), the film renders on, and the summary ends with the sheet's path. The stills' warnings (words over a phone's screen) are printed under the sheet's path, as `stills` prints them, and, when the film has a storyboard page (`storyboard` was run for it), the command writes it again when the sheet is drawn and when the film is done. `--stills` goes with `--draft` too: the sheet first, then the draft, which is how the skill draws each round (the sheet is checked while the draft draws). **Every render that finishes (the film or its draft, without `--out`) writes the film's review page again** (`review: … (it plays the draft: show it to the person)`): [`review`](#commands-for-a-scene-script) below. `--cancel` stops the render of this film that is running now (the film's, else its draft's), whatever the busy check would say: its app is stopped and the render lock let go in a second or two, so a fix's stills start at once; exit 1 when none is running. `--draft` makes the quick look instead: the whole film at half its size, 15 frames a second, no motion blur, the encoder's quick settings, with its sound, into `app_reels/out/drafts/<film>/<film>.mp4`, never in place of the film (the review page plays it; never send it as the film). A 60-second film's draft drew in 29 s; a draft draws every frame each time (it keeps no segments). The other JSON-reel options (`--format`, `--4k`, `--quick`, `--fps`, `--loudness`, `--jobs`, …) do nothing for a `.reel`, and the command says so for each one given: a film's size and rate are its own, and other shapes come from `export`. |
| `export <film.reel> [--list] [--only id,id] [--out <dir>]` | Everything the film's `export` block lists, each file in its own launch, one at a time, each checked with ffprobe (size, frames, length, alpha); writes `export.json`. `--list` prints the files and their ids and makes none. Makes the build first when it is stale, as `render` does. |
| `repeat <film.reel> [--runs 6] [--job <id>] [--out <dir>] [--preset ultrafast]` | Renders it in several fresh launches and exits 1 if any frame or the decoded sound differs; `--job` checks one export file instead. Writes `app_reels/out/repeat/<film>/`. Makes the build first when it is stale. Each lane repeats itself exactly; the two lanes' frames are alike, not the same bytes. |
| `edit <film.reel> [--wait]` | Opens the Mac editor on that film, building the Mac app first when it is missing or stale (the editor has a window, so it is always the Mac app, made with Xcode; the film itself never needs a build). A film not there yet starts as the starter. It returns once the editor is open; `--wait` stays attached and prints what the editor prints. |

Options `render` and `stills` share (`a .reel` in their help); `build`,
`export` and `repeat` take the first five, and `edit` those but `--lane`:

| Option | |
| --- | --- |
| `--lane headless\|app\|browser\|auto` | What draws the film: the headless build (no Xcode build, no window), the app's Mac build, its web build in headless Chrome (`render` and `render --draft` only), or `auto`: the fastest of them that works on this machine, found by looking ([Lanes](#the-build-the-lock-and-the-watchdog)). Default: `$BLAQ_REEL_LANE`, else `lane:` in `app_reels/reel.yaml`, else `headless`. |
| `--app <.app, executable or launcher>` | Launch that build as it is: a built Mac app, or a headless build's launcher (`…/build/headless/render`). |
| `--mode debug\|profile\|release` | Which Mac build to find or make (profile). Given alone it means `--lane app`; with `--lane headless` it is refused (that lane has one build). |
| `--no-build` | Use the build that is there, even when stale (it says so). A build that finds a source changed while it ran builds once more, so an edit made during it is never left out. |
| `--build-stall <s>\|off` | Stop a build that does nothing (no CPU in any of its processes, no output) for this long, and build once more; stuck twice, give up with where it stood (300). |
| `--out <dir>` | Write there instead. |
| `--lock <dir>\|none` | The render lock (default: the machine's, below). |
| `--start-timeout <s>\|off` | Kill a launch that draws no first frame in this long, and launch once more (120). |
| `--stall-timeout <s>\|off` | Kill a launch that prints nothing for this long (180). |
| `--visible` | Show the render's window (the Mac app's; the headless lane has none, and says so). |
| `--busy stop\|go` | When other programs keep the Mac busy (half its cores, or three), say what they are and stop before anything is built or drawn, exit 3 (`stop`, the default); or go on anyway (`go`). `stills` and `render --draft` only print a note and go on. |
| `--open` | Open the MP4, or the contact sheet. |

`export` and `repeat` also take `--out`, `--start-timeout`,
`--stall-timeout`, `--visible`, and `--lock <dir>|machine`: they take **no
lock unless asked**, so pass `--lock machine`.

Also useful with a `.reel`:

| Command | |
| --- | --- |
| `sfx [--pad 31] [--out <file>]` | The built-in sounds into `app_reels/sound/` (ignored by git, made again on demand), and a placeholder music pad that long into `app_reels/music/pad-31s.m4a` (kept in git). |
| `voice setup [--whisper\|--no-whisper] [--multilingual]` | Kokoro in `~/.blaqreel`, which voices and times `voice` lines (Python 3.10 to 3.13; about 170 MB, 2 to 12 minutes; nothing system-wide). whisper.cpp's English model only with `--whisper` or when whisper.cpp is installed; its multilingual one only with `--multilingual`. Exits 0 when Kokoro is ready; a missing whisper.cpp is a `!` warning. |
| `inventory [--find "the settings sheet"]` | The app's screens worth showing, listed with Claude Code into `app_reels/inventory.json`. |
| `clean [--finals] [--keep 1] [--dry-run]` | Clear out `app_reels/out/`. |
| `remove [--dry-run] [--yes] [--keep-films] [--no-pub]` | Take BlaqReel back out of the app: `app_reels/` (films, sketches, music, renders, the editor package; `--keep-films` keeps the brief, the scripts, `screens.json`, `copy.md` and `music/`), the `blaq_reel` dependency in its `pubspec.yaml` and in any `pubspec_overrides.yaml` (the app's or its workspace's; a file that held only that is deleted), BlaqReel's lines in `.gitignore`, and the render app still running for it; then `flutter pub get`. It lists everything and asks first (`--yes` does not ask; without a terminal it needs `--yes`). `~/.blaqreel` is never touched. |

## The build, the lock and the watchdog

**Three lanes.** A film is drawn by the app itself, built with BlaqReel
inside, in one of three ways:

| Lane | What it is | Needs | Build |
| --- | --- | --- | --- |
| `headless` (the default) | The app's Dart and assets as a bundle, started in the runner every Flutter SDK carries (`flutter_tester`) with Impeller, Metal and Flutter GPU on. No window. | Flutter. No Xcode project is built and nothing is signed. | About half a minute; a first one about a minute and a half. |
| `app` | The app's Mac build, its window kept out of sight. The editor is this build. | Xcode. | About a minute; a first one two to four. |
| `browser` | The app's web build, opened in headless Chrome: the film drawn on the machine's GPU wherever Chrome reaches one. A film, its draft and its stills (`render`, `render --draft`, `stills`, `render --stills`). | Flutter, Chrome or Chromium, and an app that compiles for the web. | A first one about 1.5 to 5 minutes; after a change to the app's code 10 s to 2.5 minutes; none for a change to the script alone. |

The lane is, in order: `--lane`; the Mac app when `--mode` is given (a
mode names one of its builds); `$BLAQ_REEL_LANE`; `lane:` in
`app_reels/reel.yaml`; `headless`. `edit` always takes the Mac app.

**`auto` picks the lane by looking at the machine** (`--lane auto`, or
`lane: auto` in `app_reels/reel.yaml` to keep it), and the render says
what it took and why (`lane: browser (auto). Chrome draws on the GPU
here (…) and the app compiles for the web.`). Flutter's own runner is
the lane that always draws, so it is what `auto` falls back to:

| Where | `auto` takes | Because |
| --- | --- | --- |
| A Mac | `headless` | The runner is on the Mac's GPU: nothing is faster there. |
| Linux or Windows, a film, its draft or its stills, when Chrome is here, Chrome draws on a real GPU, and the app compiles for the web | `browser` | The runner draws on the CPU off a Mac; a browser reaches the GPU. |
| Linux, when one of those three fails | `headless`, on the CPU | The reason is said, with what would change it: Chrome to install, Chrome drawing on the CPU itself (a container, a remote desktop), or the line of the app that does not compile for the web. |
| Linux, a final whose script has a `motion blur` line | `headless` | A browser draws no motion blur, and a final is drawn once: its draft still takes the browser. |
| `export`, `repeat` | `headless` | A browser draws a film, its draft and its stills only. |
| Windows, when a browser cannot draw the film | none | The runner does not draw films on Windows yet: the render says what stands in the way. |

What Chrome draws with is asked, not assumed: headless Chrome is started
for a moment on a page that asks WebGL (about a second and a half), and
the answer is kept for a day in `~/.blaqreel/chrome-gpu.json`. `setup`
asks the same and says which lane fits (`draws.lane`: `lane`, `why`,
`instead`). `auto` is not the default yet: it has picked the runner on a
Mac and, as it should, in a Linux container without a graphics card; it
has not yet picked the browser on a Linux or Windows machine with one. The
headless and Mac app lanes draw the same film with the same code, take the
same environment and write the same files; a warm app, the render lock and
the watchdog work the same in both (the browser lane is below). Where they
differ:

- **A headless build is a debug build.** The runner has no ahead-of-time
  mode. A film's frames took the same time in both lanes (996 frames:
  24 s), but assertions are on: an `assert` the app fails draws that
  screen as an error, and the render's log says which (`error: …`).
- **A plugin's native side is not there headless**, as in a widget test:
  a screen that calls one while it is drawn gets a
  `MissingPluginException`, and the render says which plugin (`note: a
  screen called the plugin …`) and goes on: an error nothing caught is
  logged (`error: … (not caught by the app)`), not the end of the render. `dart run blaq_reel fakes` writes
  stand-ins for the common ones (permissions, connectivity, biometrics,
  preferences, secure storage, links, sharing, the picker, the app's
  version), which the host calls in `prepare`; for any other, the host
  stages the screen without it (it draws with no backend anyway). Else
  render with `--lane app`, or set `lane: app` in `app_reels/reel.yaml`
  for every render of that app.
- **The frames are alike, not the same bytes.** Each lane repeats itself
  exactly (`repeat`: every frame byte for byte); between the lanes a
  996-frame film measured 0.995 SSIM on average, 0.990 at worst. Make one
  film's stills, draft and final in one lane.
- **Native code in a package still needs a compiler.** When a package the
  app uses carries native code (`objective_c`, which `path_provider`
  brings on a Mac), Flutter compiles it during the bundle build with
  clang: Apple's Command Line Tools have it (`xcode-select --install`),
  Xcode itself is not needed. This has been run on Macs with Xcode
  installed; a Mac with the Command Line Tools alone is not yet tried.

**Where the headless build is.** The editor package's
`app_reels/editor/build/headless/`: `flutter_assets/` (the compiled Dart,
`kernel_blob.bin`, and the assets), `render` (the launcher: a shell script
that becomes the runner, so the process a command starts, watches and
stops is the runner itself) and `build.json` (the Flutter it was made
with). It is made with `flutter build bundle --debug --target-platform
darwin --asset-dir … -t ../editor_main.dart` in `app_reels/editor/` (an
app without the editor package: its own `build/headless/`, `-t
app_reels/editor_main.dart`). A bundle build packs its assets as
Android's whatever platform is named, so on a Mac the build then puts two
things right and says so: flutter_scene's Metal shaders are copied in
from the package, and every fragment shader in the bundle is compiled
again for Metal with Flutter's own `impellerc` (`7 shaders compiled for
Metal`; one whose source is not found is named and kept as built, and
draws nothing on Metal if the film uses it). It is made again when a
file it read changes (see When … rebuild), and when the Flutter SDK
changes (its launcher names that SDK's runner).

**The browser lane.** Off a Mac, Flutter's own runner draws on the CPU
(its software GPU is built in), so a film there takes minutes. A browser
reaches the real GPU: `render <film.reel> --lane browser` (and `--draft`)
builds the film package for the web and opens it in headless Chrome, where
the same film stage steps the same frames. Measured on an Apple M4, where
Chrome drew on its Metal GPU: Khumio's 996-frame film 55 ms a frame (68 s
for the whole command; the headless lane on the same GPU 24 s of drawing,
the CPU on Linux 765 s), its draft 25 s for the whole command; 0.984 SSIM
against the headless lane's film on average, 0.977 at worst. On a Mac the
headless lane is faster, so the browser lane is for Linux and Windows:
`--lane auto` takes it there when it can and the runner when it cannot.
It works on a Mac all the same (`--lane browser`, or `lane: browser`),
for a person who asks for it.
It has been run on a Mac's GPU, and on Linux in a container with no
graphics card, where Chromium drew Khumio's draft on its software
renderer (2 min 56 s for the whole command, the pace of the runner on
the same CPU; 0.988 SSIM against the runner's draft there). **Not yet on
Windows, or on a Linux machine with a graphics card.**

- **Stills too.** `stills <film.reel> --lane browser` and `render
  --stills` draw them in the page the way the render app does: each run
  of frames on a stage mounted afresh from the frame its scene mounts
  on, the stills sent as they are captured, and the contact sheet drawn
  in the page. The same PNGs, `contact.png` and `stills.json` land where
  they always do, and the board refreshes from them. So a film kept in
  the browser lane needs only the web build: put `lane: browser` (or
  `auto`) in `app_reels/reel.yaml`. Khumio's 29-still sheet on the M4:
  29 s of drawing (992 frames), 79 s for the whole command with a 38 s
  rebuild; the headless lane 7 s of drawing. Same frames as the headless
  lane's to the eye (0.96 SSIM at worst, on a plain gradient ground).
  `--changed` keeps the unchanged stills there too: the command reads the
  last sheet, checks each PNG against its hash, and hands the page the
  keys it may keep; the page draws only the rest and fetches the kept
  pixels back for the contact sheet (a key there also holds the web
  build, so a new build draws every still again). One difference:
  stills drawn alone (`stills`) carry no voice-over captions
  (`render --stills` has them; so does `--lane headless`). A join's
  label reads `a > b`: the browser's font has no arrow.

- **The app must compile for the web**, and only the part of it the film
  reaches: the host and the kit's screens, with what they import. A
  browser has no `dart:ffi`, so a native database on the way (SQLite, say)
  stops the compile wherever the import sits. Before a web build is made,
  the command reads the film's imports (a second or so, a few on a busy
  machine; the same reading as `web-check`) and stops there when one leads to such a library, with
  the line of the app's own code where the chain leaves for a package:

  ```text
  This app does not compile for the web yet: the film reaches dart:ffi, which a browser does not have, in one place.

    lib/core/sync/app_database.dart:4 imports package:drift/native.dart
      the way there: app_reels/web_main.dart → app_reels/host.dart → … → package:drift/native.dart → … → dart:ffi
  ```

  The message also says which names the file takes from that import
  (`it uses: NativeDatabase (line 516)`) and, when the package has a web
  side, what it is. Give the import a web path (below), or render with
  `--lane headless`. `BLAQ_REEL_WEB_SCAN=off` skips the reading and lets
  the compiler say. A plugin's native side is not there, as headless: a
  plugin compiles for the web whether or not it has a web side, and the
  host stages its screens without it (`fakes`).
- **Giving an import a web path.** It edits the app's own code, so the
  person is asked first. Three small steps, and the app's own builds are
  left as they were:

  1. Move what uses the blocked import into a file of its own, behind one
     function or class, unchanged. This is the native side:

     ```dart
     // lib/data/memory_db_native.dart
     import 'package:drift/drift.dart';
     import 'package:drift/native.dart';

     QueryExecutor memoryDatabase() => NativeDatabase.memory();
     ```

  2. Write a second file that gives the same names with the same types,
     from code a browser can compile. Use the package's own web side when
     it has one (`web-check` says so for drift and sqlite3):

     ```dart
     // lib/data/memory_db_web.dart
     import 'package:drift/drift.dart';
     import 'package:drift/wasm.dart';
     // drift brings sqlite3 in; the app's pubspec need not name it.
     // ignore: depend_on_referenced_packages
     import 'package:sqlite3/wasm.dart';

     QueryExecutor memoryDatabase() => DatabaseConnection.delayed(
       Future(() async {
         final sqlite = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
         return DatabaseConnection(WasmDatabase.inMemory(sqlite));
       }),
     );
     ```

     When the package has none, the same names that throw are enough as
     long as nothing in the film calls them: the web side has to compile,
     and a host with no backend usually replaces this part. If the draft's
     log then shows your `UnsupportedError`, the film does call it:
     replace that part in the host with a fake, or make the web side lazy
     (as the one above is: it loads nothing until a query runs).

     ```dart
     // lib/data/memory_db_web.dart
     import 'package:drift/drift.dart';

     QueryExecutor memoryDatabase() =>
         throw UnsupportedError('The native database is not there in a browser.');
     ```

  3. In the file `web-check` named, import the pair in place of the
     blocked import, and call the function:

     ```dart
     // lib/data/store.dart
     import 'memory_db_native.dart'
         if (dart.library.js_interop) 'memory_db_web.dart';

     AppDatabase.inMemory() : super(memoryDatabase());
     ```

  `dart.library.js_interop` is true only in a browser, so iOS, Android
  and desktop builds, and the app's tests, take the native file: the code
  they had. The names the two files share must not use a type from the
  blocked library (`QueryExecutor` comes from `package:drift/drift.dart`,
  which compiles everywhere; `NativeDatabase` does not). Then check:
  `web-check` again (a second blocker can sit behind the first), `dart
  analyze` on the three files, one test file that calls what the line
  gives (the smallest; not a whole folder, which can take minutes), and
  a draft in the lane. Run `dart analyze` before the change too, and
  expect no new error or warning after it. Run the test once, after the
  change; only if it fails, run it on the files as they were to see
  whether it failed before too (a passing run needs no baseline, and the
  first run compiles the app's tests from cold: four minutes in a
  trial).

  A web side that loads a file finds it beside the page. The one above
  loads `sqlite3.wasm` only when a query runs, so a film whose screens
  read fixtures needs no file at all. Render the draft first: if
  `<out>/launch.txt` shows the load failing, the film does read the
  database. Then take `sqlite3.wasm` from the `sqlite3` Dart package's
  release for the version the app resolves (its `pubspec.lock` has it)
  and put it in `app_reels/editor/web/`, which the web build copies
  beside the page.
- **`dart:io`'s `Platform` throws in a browser.** A line such as
  `Platform.isIOS` compiles for the web and throws when it runs.
  `web-check` lists the app's own lines that read it; where a screen in
  the film runs one, use Flutter's `defaultTargetPlatform`, which works
  everywhere.
- **What it writes into the app.** `app_reels/web_main.dart` (the web
  launcher: `blaqReelWeb(host: host, kit: kit)` from
  `package:blaq_reel/web.dart`, beside the host and the kit every lane
  draws with) and `app_reels/editor/web/index.html`, both once, when they
  are not there. The build is `app_reels/editor/build/web_reel/`, made
  with `flutter build web --profile --no-wasm-dry-run -O1 -t ../web_main.dart`
  (a profile build: a release one shortens class names, and a script names
  a part by its widget's class; `-O1`, dart2js's lightest optimising,
  builds Khumio in 113 s against 152 s at Flutter's default and draws the
  film as fast, every still the same to the byte), and made again when a file it read or
  the Flutter SDK changes (see When … rebuild, below).
- **How it runs.** The command starts a host (itself again, as the hidden
  `browser-host` command) under the same render lock and watchdog as the
  other lanes. The host serves the build on 127.0.0.1, starts Chrome
  headless on a profile of its own, kept between renders in
  `app_reels/editor/build/chrome_profile/` with the port it served on, so
  Chrome reuses what it compiled last time (the page's code, CanvasKit,
  the 3D shaders); a second render of the same app at the same time, or
  `BLAQ_REEL_CHROME_PROFILE=fresh`, gets a new one (`BLAQ_REEL_CHROME` names the Chrome,
  `BLAQ_REEL_CHROME_ARGS` adds arguments; as root on Linux, in a
  container, `--no-sandbox` is added, since Chrome does not start there
  with its sandbox on). The log says what Chrome
  draws with (`drawing on the GPU: …`), and warns when that is the CPU
  (`SwiftShader`, `llvmpipe`): the lane is only worth it on a GPU.
- **How a frame leaves the page.** Each frame is taken from the page's own
  canvas, where it is already on the GPU, and encoded by Chrome's
  hardware H.264 encoder (WebCodecs); reading a frame back off the GPU
  was over a third of its time. Chrome's window is then the film's stage,
  pixel for pixel (its points from the script's `size`, at 2 pixels a
  point for the film and 1 for a draft). The stream goes into the MP4
  as Chrome encodes it, at 0.32 bits a pixel (20 Mbps for 1080 x 1920 at
  30 fps): nothing encodes beside the drawing, and it is closer to the
  frames drawn than x264 at CRF 18 (52.5 dB against 49.6 on a 30 s film),
  at about four times the size (64 MB against 16 MB). Each frame
  reaches FFmpeg in an MPEG transport stream stamped with its time, so
  the sound is written beside the frames as they arrive and little is
  left to write after the last one (0.2 s, against 1.5 to 2.5 s from
  bare H.264, which carries no times). The
  log says `taking each frame from the page's canvas`. A frame with a
  layer the canvas may not show whole (one seen so steeply its horizon
  crosses it) is read back instead, and every five seconds of film the
  canvas is checked against the frame read back; a frame that differs is
  read back and the render ends with a warning naming them. Where Chrome
  has no hardware H.264 encoder, or its window does not match, every
  frame is read back and sent to FFmpeg, as before, with a `note:` that
  says why. `BLAQ_REEL_CAPTURE=readback` asks for that way; the report's
  `capture` says which way was taken, and how many frames were read
  back. The clip is written once, with the sound beside the frames (see
  below) and room for its index kept at its head, so nothing is moved or
  laid in after the last frame: a film is large, and each pass over it
  takes as long as the disk needs to write it. Measured on an Apple M4,
  Khumio's 900-frame film: the frames 23 s against 48 s read back, its
  draft 10 s against 14 s, and every check alike.
- **The sound** is made beside the frames by a small program of its own
  (`app_reels/editor/build/sound_host/`, compiled once from BlaqReel with
  `flutter build bundle`, which builds nothing native, and started in
  Flutter's runner): voice lines are voiced and timed first, so their
  captions are on the frames; then the mix is made while the frames are
  drawn (`<film>.mix.json` names it), and written into the clip with
  them. Read back, the frames are encoded by FFmpeg and the mix is laid
  under them once they are. On a machine Flutter ships no runner for, the
  film is silent and the log says so.
- **Not in this lane yet:** `export`
  and `repeat` (each says so and names `--lane headless`), motion blur (a
  film that asks for it is drawn without, with a note), the warm-up pass,
  kept segments, frame hashes (`frameSha256` is empty in the report),
  swapped grounds (`BLAQ_REEL_GROUNDS`), and pictures or device clips a
  film reads from files. The report is the other lanes' with `lane:
  browser`, `gpu`, `compiledTo`, `capture`, and `frameMs` (each frame's
  milliseconds, drawn to sent: where a film is slow).

**Where the Mac build is.** The editor package's
`app_reels/editor/build/macos/Build/Products/<Mode>/*.app`, made with
`flutter build macos --<mode> --no-tree-shake-icons -t
../editor_main.dart` in `app_reels/editor/` (the icon fonts are left
whole: the render app needs no smaller one, and the step that shrinks
them once hung a build). An app without the editor package (one that keeps
`blaq_reel` in its own `dependencies`) uses its own `build/macos/…`, made
with `-t app_reels/editor_main.dart`. Each build's log goes to
`app_reels/out/build/` (`headless.log`, `macos-<mode>.log`).

**The render app's BlaqReel follows the app's.** The editor package has a
`pubspec.lock` of its own, which `flutter pub upgrade blaq_reel` in the
app never touches. So before it judges the build, every command that uses
it (`render`, `stills`, `export`, `repeat`, `edit`) compares the git
revision of `blaq_reel` in the two locks (the workspace's, when the app is
a member of one). When they differ it runs `flutter pub upgrade
blaq_reel` in `app_reels/editor/` and says so (`the render app takes
BlaqReel 9a55566 and the app 7a9bbe0: …`); the changed lock makes the
build stale, so it is built again with the app's BlaqReel. A path
dependency (a local BlaqReel) is left as it is.

**One build of an app at a time.** A build takes a lock
(`app_reels/out/build/.building-<mode>`, holding its process id;
`<mode>` is `headless` for that lane), and
whatever uses the build (`render`, `stills`, another `build`) waits while
one runs, even when the bundle looks current: a render once launched a
half-built app, and its launch broke the build's code signing. A build
marks itself unfinished (`.unfinished-<mode>`) until it succeeds, so a
build that failed or was stopped is never taken as current. A
second build of the same app (the skill's `build` after the host and kit,
while the starter build still runs) waits for it, saying so every 30 s,
then builds only if the first left something out: a first build builds
again by itself when a source changed while it ran. A lock whose process
is gone is taken over, and a build stopped by Ctrl-C or a kill stops its
`flutter` and `xcodebuild` with it. Never stop a running build to start
another: two builds of one package fight, and each takes minutes longer.

**When `render`, `stills`, `export`, `repeat` and `edit` rebuild.** When the build is missing, or
anything it is made from is newer than it: the app's `lib/`,
`app_reels/**/*.dart` and `assets/`; the building package's `macos/` (not
`Pods`, `ephemeral`, `xcuserdata`; both lanes, though only the Mac app is
made from it); the pubspecs, locks and overrides of
the app, the editor package and the workspace; and every package taken from
a folder of its own (a path dependency). The check takes under a second.
The headless and web builds, and the browser lane's sound host, are
judged more narrowly once they have been built: each keeps the files its
build read (from Flutter's depfiles: the compiled code, the assets, the
page), by package, with a hash of each (`inputs.json` in
`app_reels/editor/build/headless/` and `build/sound_host/`,
`build/web_reel.inputs.json`), and is made again only when one of those
files holds something new or is gone, a package is added or taken away,
or the Flutter SDK changes. A file newer but the same (a branch switched
and back) is not a change, and neither is a file the build never read:
BlaqReel's command line (the web page reads none of `lib/cli/`), the Mac
editor's code. A package that moved (BlaqReel from git at a new
revision lands in a new folder) is checked by its files' contents, so an
update rebuilds only when it changed what the build reads. The first
build after updating BlaqReel to this version is judged the old way.
What a render reads at run time never rebuilds: `.reel` files, sounds,
media, `app_reels/out/`. The Mac build is a profile build unless `--mode`
names another: its Dart is compiled ahead of time, so frames draw about
three times faster than in a debug Mac build, with the same pixels (a test
film's 600 frames were byte for byte the same in both). A Mac build takes minutes (2 to 15 on a busy
machine), and the first launch of a fresh build is slower than the next.
`--no-build` uses the build as it is (saying it is stale), and `--app`
names another build to use as it is.

**The busy check.** Before `render`, `stills`, `export` and `repeat`
build or draw anything, they look at what else is using the CPU (`ps`),
leaving out themselves and the agent that ran them. When the rest of the
Mac uses half its cores or three, whichever is more, a final `render`,
`export` and `repeat` stop (exit 3; `stills` and `render --draft`, which
take seconds, print a one-line note and go on) and prints what each program is in plain words (an editor's
Dart language server, its Flutter daemon, another build, another
BlaqReel render, Spotlight indexing, a browser tab), how much it uses and
for how long, the rest added up, and what frees it. It stops nothing itself. When macOS
says memory is short (its memory pressure at warning or critical), every
command that checks, and `build`, says so first, with what frees it: the
Mac is swapping, and in two timed runs a one-minute build took 4 to 15
minutes; it never stops a command for it. Memory can also run short part
way through, after that check: a `render` keeps reading the pressure every
five seconds while it draws, says the same note the first time it is
short, and adds a `memory:` line under the speed with when it ran short,
how many frames were drawn by then and how much slower the rest drew (in
a timed trial, the last 398 of 924 frames took 77 s, 6.6× slower), so a
slow render is not taken for the film's own speed. `--busy go`
goes on anyway. A render once crawled for half an hour while an editor's
Dart tools held seven of ten cores.

**The build's watchdog.** A build is slow, but it is never idle: one of
its processes (Flutter's, Xcode's and the compilers it starts) is always
spending CPU, or it prints. A build that does neither for
`--build-stall` (300 s) is stuck: the command stops it and everything it
started, says what it last printed, and builds once more; stuck again, it
gives up and says so. Its log keeps a line where it was stopped.

**The render lock.** One render at a time on a machine. The lock is a
folder made with `mkdir` and removed after, so commands, the editor's
Export dialog and scripts all take turns. The machine's lock is, in order:
`$BLAQ_REEL_RENDER_LOCK`; the folder named on the one line of
`~/.blaqreel/render-lock`; `~/.blaqreel/rendering`. `render` and `stills`
take it by default; **never wrap them in a lock of your own** (they would
wait for you). `repeat` and `export` take it only with `--lock machine` (or
`--lock <dir>`), so a script that already holds the lock by hand can run
them. A command that waits says so, then every 10 minutes: `waiting for the
render lock … (held since 15:47; if you took it yourself, pass --lock
none)`. The lock is let go after the launch, after a failure, and on Ctrl-C
or SIGTERM; a run killed with SIGKILL leaves it, and then `rmdir` the
folder (when nothing is rendering).

**The watchdog.** Every launch prints `blaq_reel shot: started: the first
frame is up` once its first frame is drawn, then progress at least every
2 s (`warming up: n/N`, `frame n of N`). No first line within
`--start-timeout` (120 s): killed and launched once more; a second miss
fails. No line for `--stall-timeout` (180 s) once started: killed, not
retried. Before a kill the app's stacks are written with macOS `sample`
beside the log (`launch.txt.hang-1.txt`). The failure says why: `The render
failed: the app drew no first frame in 120 s (2 launches); killed.`

**`stills --changed`.** Every still in `stills.json` carries a key: a
SHA-256 of what its pixels are made from. That is the film level as a
frame draws it (size, rate, length, grounds, titles), the frame's number,
each scene showing on it (its JSON without notes, music or cue sounds, its
first frame, and the joins on either side of it), and the launch (the
build, by its files' sizes and times; grounds swapped with
`BLAQ_REEL_GROUNDS`; the captions). Nothing else reaches a frame: a scene
draws on its own clock from its mount, and only a join reaches across two
scenes. With `--changed`, a still whose key is in the last `stills.json`
is read back from its PNG, checked against its recorded SHA-256, and kept;
the rest are drawn as usual, each from its scene's start. Notes, music,
cues, remarks, the export block and other scenes change no key; a scene's
length moves every later frame, so it changes them all.

**The warm app.** `stills` hands its job to a render app left up from the
last call (`app_reels/out/warm/stills-<mode>.json` says where it listens,
on 127.0.0.1, with a token), or starts one, detached and out of sight.
Each job brings its own settings and reads the film afresh; the app takes
the render lock while it draws and lets it go after, and stays up
`--warm` minutes idle. It quits when its state file goes (`--warm off`
removes it), when a job fails, or when the command that sent the job goes
away mid-job; a command whose build is newer ends the old app and starts
one of its own. The job is watched as a launch is: waiting for the lock
is not a stall, but once the app holds it, no line for
`--stall-timeout` gets the app's stacks sampled and the app killed (and
the lock let go if it held it). An app that does not come up within
`--start-timeout` is killed, and the call launches cold. Its own log is
`app_reels/out/warm/stills-<mode>.json.log`. Only `stills` uses it;
`render`, `export` and `repeat` launch fresh.

**The window.** A render launch never takes the focus, has no Dock icon and
is drawn out of sight (`NSApp.setActivationPolicy(.prohibited)`, alpha 0),
on the first display; its frames are identical to a visible window's.
`--visible` (or `BLAQ_REEL_VISIBLE=1`) shows it.

**Repeats.** A render is the same, byte for byte, on the same machine and
display. Material's sparkle ink (`InkSparkle`, which an app may set as its
theme's `splashFactory`) seeds each tap from a random number outside a
debug build, which made the pressed widget differ by a level or two for a
quarter second after every tap: BlaqReel now draws Flutter's sparkle from
a fixed seed by itself. An app that draws with `package:material_ui` has
its own copy, which BlaqReel cannot reach: its host sets
`theme: steadyInk(<the app's theme>)`, the function `init` writes into
it (a host written before 13 Nov 2026: add the function and the line as
`init` writes them now). A difference at frame 0 alone means run once
more; any other is a fault to report.

**Environment a render passes on** to the app: `BLAQ_REEL_FFMPEG` (the
FFmpeg to use; else reel.yaml's `ffmpeg` when that file is there, else
`/opt/homebrew/bin/ffmpeg`, else `ffmpeg` on the PATH; the app looks the
same way when it is launched from the editor), `BLAQ_REEL_GROUNDS` (swap grounds), `BLAQ_REEL_SOUND=0` (no sound),
`BLAQ_REEL_PRESET` (libx264's preset, `medium`; FFmpeg's path only),
`BLAQ_REEL_CAPTURE=readback` (the browser lane reads each frame back
instead of taking it from the page's canvas), `BLAQ_REEL_CHROME_PROFILE=fresh`
(the browser lane starts Chrome on a new profile instead of the one kept
in `app_reels/editor/build/chrome_profile/`), `BLAQ_REEL_CANVAS_CHECK`
(the browser lane: frames between checks of the canvas against the frame
read back, five seconds of film by default; `0` for none),
`BLAQ_REEL_ENCODER=ffmpeg|native` (what encodes an H.264 film: `ffmpeg`,
the default, pipes raw frames to libx264; `native` is the Mac's own encoder
inside the app, compiled once with `swiftc` into
`~/Library/Caches/blaq_reel/`, as fast but with files about 2.5 times the
size for the same picture; see-through formats always use FFmpeg, and so
does a Mac whose encoder will not build), `BLAQ_REEL_BITRATE=7.5` (the Mac
encoder's rate in Mb/s; else about 0.12 bits a pixel a frame), `BLAQ_REEL_BLUR_BLEND=gpu|cpu`
(how motion blur's drawings are averaged: on the GPU and read back once, the
default, or each read back and averaged in Dart),
`BLAQ_REEL_BLUR_CHECK=60` (every 60th blurred frame, average it both ways
and report how far apart they are, under `motionBlur.check` in the report),
`BLAQ_REEL_HASH=0` (skip
each frame's SHA-256), `BLAQ_REEL_FRAMES=75,149` (keep those frames as PNGs
in `<film>.frames/`), `BLAQ_REEL_WARMUP=0` (skip the warm-up pass) or `=full` (the slower
first way: the phones rendered and a pause on every frame of it; the pass
otherwise plays the app's screens through without rendering the phones),
`BLAQ_REEL_VISIBLE`. The commands set `BLAQ_REEL_STILLS_KEEP=1` for
`--changed` and `BLAQ_REEL_SERVE` (with `BLAQ_REEL_SERVE_IDLE`) for a warm
app themselves.

## Output of a scene script

| Where | What |
| --- | --- |
| `app_reels/out/render/<film>/` | `<film>.mp4` (H.264, AAC 48 kHz stereo when there is sound), `<film>.report.json` (every frame's SHA-256, the scenes, joins, morphs, each part's corners per frame, the sound: loudness, duck stretches, captions, who voiced each line, `timings`: each stage's milliseconds), `<film>.sound.wav`, `launch.txt` (all the app printed), `error.txt` on a failure |
| `app_reels/out/stills/<film>/` | `f0287-9.57s.png` and the like, `contact.png` (every still in a grid, labelled `scene → scene · time · frame`), `stills.json` (frames, times, scenes, files, hashes, each still's key and whether it was kept, the runs drawn, and `timings`: each stage's milliseconds); last time's PNGs go first (with `--changed`, those not kept) |
| `progress.json` (in `out/render/<film>/`, `out/stills/<film>/`, an export's folder) | how far the run has got, kept up to date: `what`, `stage` (`starting`, `warming up`, `drawing`, `finishing`, `done`), `done`, `total`, `percent`, `framesPerSecond`, `secondsLeft`, `secondsSoFar`, `updated`, and for an export `detail` (`file 2 of 6: 9x16`) |
| `app_reels/out/review/<film>.html` | the review page: one page, its data inside it, playing the newest draft or film from `../drafts/` or `../render/`; written again by `review` and by each finished `render` (notes stay in the browser) |
| `app_reels/out/board/<film>.html` | the storyboard, when asked for: one page, its data inside it; written again by each `storyboard` |
| `app_reels/out/warm/` | the warm app's state file and log, one per lane and Mac build mode (`stills-headless.json`, `stills-profile.json`) |
| `app_reels/out/export/<film>/` | `<film>-9x16.mp4`, `-16x9`, `-1x1`, `-4x5` (`<film>.mp4` with no `format`), `clips/<film>-01-<scene>-9x16.mp4`, `<film>-9x16-alpha.mov\|webm`, `layers/<film>[-<scene>]-9x16-<layer>.mov\|webm`, each with `.report.json`, `.job.json`, `.log.txt`; `export.json` |
| `app_reels/out/repeat/<film>/` | each run's MP4 and report, and `repeat.json` |
| `app_reels/out/build/` | the builds' logs (`headless.log`, `macos-<mode>.log`) |
| `app_reels/voice/film/<film>/lines/` | voiced lines (`<key>.wav`) and their word times (`<key>.words.json`); commit them so a render needs no voice tools |

A shape keeps the film's whole frame: the stage grows around it (16:9 of a
9:16 film is 1,706.7×960 points), so nothing is cut and nothing shrinks; a
nudge moves and sizes one scene's picture through the camera. Clips are a
scene alone on its own clock (no join, no morph), under the film's titles;
the head handle holds the scene's first frame, and clips have no sound.
Clips, alpha and layers are made in the first shape listed. VP9 alpha is
slow (about 20 minutes for 30 s at 1080×1920).

## The editor

```bash
dart run blaq_reel edit app_reels/shots/<film>.reel
```

It opens that film: the command finds the app's Mac build (building it
first when it is stale, as `render` does) and launches it with the film's
path in `BLAQ_REEL_SHOT`. No edit to `editor_main.dart` and no rebuild is
needed to open another film. With hot reload of the screens, from the
editor package:

```bash
cd app_reels/editor && flutter run -d macos -t ../editor_main.dart \
  --dart-define=BLAQ_REEL_SHOT=app_reels/shots/<film>.reel
```

With no film named, it opens the `.reel` in `app_reels/shots/` changed
last (`first.reel` in a new project). It walks up to the folder that holds
`app_reels/reel.yaml`, so it finds the app from `app_reels/editor/`. A
`.reel` that is not there yet is written as the starter on the kit's first
screen. A launcher an earlier `init` pinned to `first.reel` (`shot: …`) is
brought up to date by `init` when untouched; a `shot:` of the person's own
still works, as the film opened when none is named.

- **The script is the project.** The editor saves into the `.reel`; a
  change made to the file while it is open is read again by itself (with
  nothing unsaved), else the status line says `Read again`.
- Top bar: Canvas | Split | Script. The Script pane colours the script,
  underlines problems with Quick fix (⌘.), and autocompletes (⌃Space).
- The scene strip, the film timeline (titles, ground, music, cues, voice
  lanes), layers, the inspector, the viewport with handles on parts and
  keys, Play (with sound), Render, and Export (the dialog makes what the
  `export` block lists, through the same queue as the command). Render
  renders in a launch of its own under the machine's render lock and the
  watchdog, as `render` does: the status line says when it waits for the
  lock, and a launch that draws nothing is killed, its output kept in
  `app_reels/out/render/<film>/launch.txt`.
- **Notes**: pin one on a layer, a box or a moment, and **Ask Claude**. It
  runs the `claude` CLI already on the Mac, with no tools and none of the
  machine's settings, and applies its answer to the script as one undo
  step. `BLAQ_REEL_CLAUDE` (the CLI's path), `BLAQ_REEL_CLAUDE_MODEL`,
  `BLAQ_REEL_CLAUDE_TIMEOUT` (seconds), `BLAQ_REEL_AUTHOR` (the note's
  author) set it up. About US$0.10 a request on the default model.
- A screen the kit lacks shows on the phone as "No screen “x” in the kit.
  Stage it in app_reels/kit.dart: …".

## On Linux, and off both

On Linux, `init` writes the film package as on a Mac, and `render`,
`stills`, `export` and `repeat` run in the headless lane: Flutter's runner
on the CPU. The runner carries its own software GPU (SwiftShader, built
into `flutter_tester`, on Windows too) and does not load the system's
Vulkan, so a graphics card makes no difference there. The CPU draws the
same film much more slowly: in a Debian container with no GPU, Khumio's
33-second film drew at about 0.8 s a full-size frame (its warm-up pass, which
does not render the phones, takes seconds). `setup` says so with an estimate for the machine's cores, and `doctor` says how it renders there and whether a font is
installed: text the app does not bundle draws blank with none (`apt
install fonts-roboto`). `edit` and `--lane app` need a Mac. No compiler is
needed unless a package the app uses carries native code.

On Windows, `doctor` prints one line, not a failure: 3D rendering needs a
Mac. `init` skips the film package (as `--no-mac`). A `.reel` can be
written and checked with `lsp --check`; `render`, `stills`, `export` and
`repeat` of it cannot run. The [older JSON reels](#older-json-reels) work:
the `flutter test` renderer with the 2D phone, the browser studio,
`check`, narration.

## When it goes wrong

| It says, or does | Do |
| --- | --- |
| `pub get` fails: "Repository not found", "Authentication failed", a password prompt | The URL in the app's `pubspec.yaml`: it must be `https://github.com/Creative-Blaq-Studios/blaqreel.git` (no sign-in needed), or the SSH URL with a key on the GitHub account; check with `git ls-remote <url> HEAD`. `INSTALL.md` step 2. |
| `doctor`: Flutter older than 3.47.0, or a 3.47.0 pre-release | `flutter upgrade` (ask first). |
| `doctor`: no GPU with Metal | A virtual machine or a Mac without one cannot draw the 3D phone. |
| `doctor`: Flutter's headless runner missing | `flutter precache --universal` fetches `flutter_tester` and `impellerc` into the SDK. |
| `doctor`: Xcode ○ under "The Mac app" | Nothing to do for a film: it renders headless. Xcode is for `edit` and `--lane app` (ask before installing it). |
| The headless build fails with `Building native assets failed`, or clang is not found | A package the app uses carries native code, and there is no compiler: `xcode-select --install` (ask first). If it still fails on a Mac with the command line tools alone, tell the person; `--lane app` with Xcode is the way round. |
| `The headless build left no AssetManifest.bin …` | Flutter cleared the bundle's folder: delete `app_reels/editor/build/headless` and run the command again. |
| Headless, a screen draws as an error box, and `launch.txt` has `blaq_reel shot: error: MissingPluginException…` (the render adds `note: a screen called the plugin …`) | The screen called a plugin's native side, which is not there headless. `dart run blaq_reel fakes` writes a stand-in for the common plugins into `app_reels/fakes.dart`; call `reelFakes()` in the host's `prepare`. For a plugin it has none for, replace what calls it in the host (the provider or service the screen reads), or render with `--lane app` (`lane: app` in `app_reels/reel.yaml` keeps it). |
| `render --lane browser` stops with `This app does not compile for the web yet: the film reaches dart:ffi…` | Something the film imports needs a library a browser does not have. The message names the line of the app's own code where the chain leaves for it: give that import a web side with a conditional import (`import 'x_native.dart' if (dart.library.js_interop) 'x_web.dart';`, both files giving the same names: The browser lane → Giving an import a web path), then `dart run blaq_reel web-check` until it says the app compiles. Or render with `--lane headless`. If the reading is wrong for an app, `BLAQ_REEL_WEB_SCAN=off` skips it and the compiler decides. |
| Headless, `launch.txt` has `blaq_reel shot: error: … Failed assertion …` | The headless build is a debug build, so an `assert` the Mac app's profile build skips now fails and draws that screen as an error. Give the screen what the assert asks for in the host; `--lane app` renders as before. |
| `doctor`: blaq_reel is a dev dependency of the editor package | It must be under `dependencies` there, or its shaders are left out ("The engine shader bundle is missing" at run time). |
| `doctor` or `lsp --check`: a screen a scene shows is not staged | Stage it in `kit.dart` under that id, or change the scene's `phone` line. |
| `doctor`: blaq_reel taken otherwise than the app's pubspec takes it | The app's `blaq_reel` changed (HTTPS to SSH, another `ref`, a path): `dart run blaq_reel init` brings the editor's in line. |
| `--format does nothing for a .reel` (or `--4k`, `--fps`, …) | Those are the JSON reels' options. A film's shapes are its `export` block's `format` lines (`dart run blaq_reel export <film.reel>`); its size and rate are its `size` and `fps` lines. |
| The build fails | Read the log in `app_reels/out/build/`. A host or kit that does not compile is the usual cause: `dart analyze app_reels`. |
| `warning: scene "<scene>": part <Type> matches no widget on the screen “<id>” (…), so it is left out of the film` | That `part` matches nothing on its screen, so the render leaves it out and goes on (every such part is named in one render, once each). The brackets say what the screen does draw: `it draws 2 <Type>, so #3 is past the last` (an `#n` too high), `it draws <Like>, <Alike>` (types with a name like it: a misspelling, or a private `_Type`), or `no widget of that type is drawn there` (the demo data does not draw it, or it is on another screen). A browser build numbers one of two classes that share a name (`BudgetRow0`); a part names it as the code does, `BudgetRow`, and is found. |
| `… part <Type>: found, but the colour under it was never read` | The part was found, but the colour of the screen under it (the patch it leaves when it lifts) is read off a picture of the screen, and none was taken in time: its phone faded out, turned edge-on, or hidden through the part's moment. Give the colour yourself and nothing is read: `ghost 30% patch #FFFFFF` under the part (the screen's colour there), or show the screen face-on for a moment before the part is due. |
| `the app drew no first frame in 120 s (2 launches); killed` | Read `launch.txt` and the `hang-1.txt` beside it. A host's `prepare` that waits on something that never comes (a network call, a gate) is the usual cause. On a very loaded machine, `--start-timeout 300`. |
| `made no progress for 180 s` | A stall after the start. Same files; voicing a long line or mixing is the longest quiet stretch, so raise `--stall-timeout` if the stacks show that. |
| `waiting for the render lock …` and nothing renders | A killed run left it: `rmdir` the folder named (ask first). If you took it yourself, pass `--lock none`. |
| Every letter a box, or the wrong face | The kit's `type` names a family the editor package does not bundle, or the host loads fonts only in `ready` (test-only): load them in `prepare`. |
| A screen draws blank or red | A provider, theme or demo data the host's `wrap` does not give it; the error is in `launch.txt`. |
| `the frame at … did not settle: … platform messages unanswered (on <channel>)` | The app asked the platform something that never answered while the clock held it: the channel names it. A plugin's channel: fake that plugin in the host. The text input, the mouse cursor and the platform's own calls (the clipboard a focused field asks about, haptics) are answered by the clock already. |
| A part lifts the wrong widget | Another widget of that type comes first: add `#n`, or pick the widget's own class rather than a wrapper's. |
| Words cut off, or over the part | Positions are points from the frame's centre (±270 wide, ±480 tall in 9:16); move them or set them smaller. |
| A voice line is silent | Kokoro is not set up: `doctor` → Narration; `dart run blaq_reel voice setup`. The report's `sound.notes` says why. |
| A voice line's captions are a little off | Its words were estimated: a `take` or an openai, azure or say voice with no whisper.cpp (`sound.notes` says so). Install whisper.cpp ([INSTALL.md](../../INSTALL.md), "whisper.cpp without Homebrew" needs no Homebrew) and render again, or use Kokoro, which times its own words. |
| An export file is from an old build | It was made with `--no-build` or `--app`: run `export` without them, and it rebuilds when the build is stale. |
| A lifted part draws wrong: a square or grey box behind it, words floating with no background, its ghost doubled under it, its patch a different colour from what was round it | Make sure it is the widget you mean (the `kind` does not change how it draws). A part that draws its own background (a card) lifts as it is and leaves a ghost in its own corners. A part that draws none (a row of a list, words on a card) lifts on a background of the colour it sat on, in the corners of the card that holds it (else the kit's `liftRadius`); its ghost and patch keep that card's corners. If it still looks wrong, lift the card that holds it, or a widget that draws its own background, and look at a still again. `ghost … patch <colour>` sets the patch's colour by hand. |
| Captions cover the bottom of the phone | Frame the phone higher and smaller: see [Framing](#framing-the-camera-the-phone-and-the-captions) (`aim y` lower, `distance` larger). |
| The screen turns grey while a card is lifted | That is `focus dim`, which darkens the whole screen by 38%. Leave `focus` out (the screen stays as it is, the default), or use `focus blur`. |

## Older JSON reels

The first BlaqReel, still working on any platform: JSON specs and Dart
reels drawn inside `flutter test`, a 2D phone, a browser studio, four style
packs, 24 narrated looks, voiced narration aligned word by word, hero
clips and device clips. `render <name>` and `stills <name>` (a name, not a
`.reel` path) take this path. Use it when the person asks for it, already
has such a reel, or is not on a Mac. The full reference for narrated reels,
with every key and the plan they make, is `docs/narration.md` in the
BlaqReel repository; the looks are in `docs/looks.md`.

### Setting up a JSON reel

The dependency and `init` are the same as for a `.reel` ([Setting up](#setting-up)).
`init` also writes this path's files: `reel.yaml`, `render_test.dart`,
`REELS.md`, and the empty `specs/`, `cuts/`, `scenes/`, `music/` and
`voice/`. Then:

```yaml
# app_reels/reel.yaml
name: My App
fps: 30
format: vertical          # vertical 1080×1920, wide 1920×1080, square, portrait 4:5
out: app_reels/out
ffmpeg: /opt/homebrew/bin/ffmpeg
music: pad                # a synthesized placeholder, or a path to a track
sound: app_reels/sound
brand: {ink: "#17181A", accent: "#FFD97A", paper: "#F1F1F3",
        # optional: the screens' page, card, quiet text and on-accent colours
        # page: "#F1F1F3", card: "#FFFFFF", inkSoft: "#65686F", onAccent: "#17181A",
        fonts: {display: packages/my_shared/Gabarito, text: packages/my_shared/PlusJakartaSans}}
```

The host and the kit are the ones the Mac path uses ([The host and the
kit](#the-host-and-the-kit)); this path also runs their `ready` and
`settle` steps, inside the test. `render_test.dart` hands them to the
renderer:

```dart
// app_reels/render_test.dart
void main() {
  final config = ReelConfig.load('app_reels/reel.yaml');
  blaqReelMain(config: config, host: host, kit: kit, reels: {});
}
```

Every spec in `app_reels/specs/` is then a reel, by its file name. Names
starting with `_` are the studio's scratch files.

For narrated reels, once per machine: `dart run blaq_reel voice setup`
(Kokoro in `~/.blaqreel`, which times its own words; Python 3.10 to 3.13).
whisper.cpp is optional, for recordings and the voices that do not time
their words: `brew install whisper.cpp` or a built `whisper-cli` in
`~/.blaqreel/bin` ([INSTALL.md](../../INSTALL.md) §10), then `voice setup
--whisper` (`--multilingual` for reels in other languages).
`doctor` shows them under "Narration". Hosted voices read
`OPENAI_API_KEY`, `AZURE_SPEECH_KEY` + `AZURE_SPEECH_REGION`, or
`ELEVENLABS_API_KEY` from the environment only. Hero clips need Chrome;
device clips need Maestro and an iOS simulator or a running Android
emulator. An app that should render in other languages gives its host
`locale: reelLocale` (or follows the device) and its own
`localizationsDelegates` and `supportedLocales`.

### The spec

```json
{
  "pack": "glass",
  "format": "vertical",
  "look": "mesh",
  "length": 30,
  "sound": "effects",
  "open": {"logo": "mark", "lines": ["Who paid for {groceries}?"]},
  "beats": [
    {"screen": "home", "word": "Share.", "move": "spread",
     "parts": [{"type": "WalletSummaryCard"}, {"type": "AppCard", "text": "Activity"}]},
    {"screen": "add", "word": "Add it.", "move": "tap",
     "parts": [{"type": "TextField", "typing": {"text": "186"}}]}
  ],
  "end": {"logo": "wordmark", "line": "Shared money, no awkward chats."}
}
```

#### The reel

| Key | Values |
| --- | --- |
| `pack` | `glass` (Glass Layers), `kinetic` (Kinetic Launch), `glow` (Dark Glow), `story` (Story Ad) |
| `format` | `vertical`, `wide`, `square`, `portrait` |
| `look` | `ink`, `mesh`, `butter`, `echo`, `studio`, `grid` |
| `ground` | a [ground](#a-ground) for the whole reel |
| `words` | a [words style](#words) for every beat |
| `length` | seconds the video runs; the beats speed up or slow down to fit, the intro and end card keep their own |
| `pace` | how fast the beats play, when no `length` |
| `sound` | `all` (music and effects), `effects`, `silent` (no audio track) |
| `music` | `none`, a path, or `{"file", "offset"}` (`offset` in seconds or `"auto"`) |
| `beatSync` | `true`, or `{"snap": "beat"\|"bar", "within": 0.15, "at": "start"\|"middle"\|"end"}`: scene changes move onto the music's beats; the reel keeps its length |
| `thumbnail` | the poster image's moment: seconds, `{"at", "title"}`, or `false` |
| `loop` | `{"from", "to"}`: a silent loop made with every render |
| `open` | the [intro](#the-intro-and-the-end-card), a logo's name, `{"hero": "<scene>"}`, or `false` |
| `end` | the [end card](#the-intro-and-the-end-card) |
| `media` | [pictures and clips](#media) over the whole reel, on its clock as made |
| `hand` | a [hand](#media) for every tap |
| `flip` | `true`: the beats swing the other way, the first to the left |
| `motionBlur` | frames blended per output frame |
| `hook`, `problem`, `meetLine`, `proof` | Story Ad's lines |

#### A beat

| Key | |
| --- | --- |
| `screen` | the kit's id |
| `word` | Glass Layers and Story Ad: one or two words ending in a full stop; `line` for Kinetic Launch and Dark Glow, with `{braces}` for the accent |
| `parts` | what lifts, in order: [parts](#a-part) (up to six) |
| `move` | `lift`, `scan`, `spread`, `fan`, `zoom`, `tap`, `pop`, `orbit` |
| `length` | seconds, 5.6 by default |
| `words` | this beat's [words style](#words) over the reel's |
| `look`, `ground` | its own ground |
| `media` | pictures and clips in this beat |
| `zoom`, `framing` | the screen's size, and `[x, y]` its place, in frame |
| `type`, `typeInto` | text typed into a field that stays on the screen (not lifted), and which field: `{"type": "TextField", "text": null}`; the screen's first field if no `typeInto` |
| `skip` | `true`: left out of the video, kept in the spec |

#### A part

| Key | |
| --- | --- |
| `type`, `text`, `nth` | which widget: its type name, text inside it, which of several |
| `to` | `[x, y]` where it lands, from the screen's centre in screen units |
| `z` | height it rises to (100–250 typical) |
| `scale`, `tilt`, `turn`, `roll` | size, and degrees |
| `delay` | ms after the screen settles before it rises |
| `rise` | ms it takes to rise |
| `scan` | `true`: a scan line reads it as it rises |
| `layer` | stacking among the beat's parts, lowest drawn first |
| `typing` | `{"text": "186", "at": ms into the beat, "every": ms per key, "sound": false}` |

#### Words

| Key | |
| --- | --- |
| `color`, `accent` | `#RRGGBB` |
| `size` | 80 is a beat word in 9:16 |
| `weight` | 100–900 |
| `reveal` | `letters`, `words`, `type`, `fade` |
| `at`, `until` | seconds into the beat |
| `plate` | `none`, `soft`, `solid` |
| `layer` | `behind` puts them behind the phone |
| `places` | per format: `{"vertical": {"pos": "bl", "dx": 0, "dy": 5, "width": 80}}`; `pos` is `t`/`m`/`b` then `l`/`c`/`r`; `dx`, `dy`, `width` are percent of the frame |

#### The intro and the end card

| Key | Intro (`open`) | End card (`end`) |
| --- | --- | --- |
| `logo` | `mark` by default; `null` for none | `wordmark` by default; `null` for none |
| `length` | seconds; about 1.4 a line, plus 2 for a logo | 4.7 |
| `lines`, `reveal` | up to three hook lines before the logo, and how they arrive | |
| `line`, `url` | | the closing line; the address (`false` for none, the kit's by default) |
| `words` | the lines' style | |
| `lineWords`, `urlWords` | | the line's and address's style |
| `logoScale`, `logoPlaces` | size; place per format `{"vertical": {"dx": 0, "dy": -5}}` | same |
| `entrance` | `zoom` adds the studio's zoom to the logo's own animation | same |
| `fan`, `blur` | | the reel's screens fanned behind it (`false` for none); how soft, 0–4 |
| `media` | pictures in the intro | pictures in the end card |
| `off` | `true`: off, settings kept | same |

#### A ground

A moving pattern in the app's own colours (no hexes; prefer this):

```json
{"preset": "silk", "mood": "match", "speed": 1, "seed": 7, "beat": 120, "grain": true}
```

| Key | Values | Default |
| --- | --- | --- |
| `preset` (or `pattern`) | `drift`, `aurora`, `breathe`, `orbit`, `sweep`, `bokeh`, `grid`, `mesh`, `silk`, `ribbons`, `rays` | `drift` |
| `mood` | `match` (the screens' brightness, a few tones off their page), `lifted` (that side, toward the accent's hue), `deep` (dark), `bold` (the accent as the field) | `match` |
| `light` | `true`/`false`: which side, for `match` and `lifted` | the screens' |
| `speed`, `seed` | pace (1: cycles of 12 to 30 s); which bokeh, folds or points | 1, 7 |
| `grain` | `true` (0.6) or 0 to 1, drawn in the frame | none |
| `beat` | a pulse of the first colour at this tempo | none |

`silk` (slow domain-warped folds) and `mesh` (four colours melting) are
shaders with a CPU fallback. Light grounds take dark words.

Colours of its own instead (only when the person asks for specific ones):

```json
{"pattern": "mesh", "palette": {"top": "#F5E6C8", "bottom": "#E8E2F4",
 "colours": ["#FFD97A", "#F2A65A", "#F7E3A8"], "light": true, "ink": "#17181A"}}
```

A picture: `{"image": "app_reels/media/bg.png", "dim": 0.2, "light": false}`.

### Narrated reels

A spec with `lines` is narrated. The script is the timeline: each line
names its screen, words in `[brackets]` are anchors, and `do` says what
happens on each. Every action fires 0.08 s before its anchor's first word.

```json
{
  "format": "wide",
  "look": "clean",
  "voice": {"provider": "kokoro", "voice": "af_heart", "pace": 150,
            "tone": "warm, unhurried", "names": ["Khumio"]},
  "lines": [
    {"screen": "home", "say": "Paid for the groceries again? Don't type it in.",
     "hold": 0.3, "chapter": "Say it"},
    {"screen": "home", "say": "Tap the [mic],",
     "do": {"mic": {"tap": [0.645, 0.954], "go": "say-it"}}},
    {"screen": "say-it", "say": "and just say it: [eight forty-two at Fynbos Market.]",
     "do": {"eight forty-two at Fynbos Market.": {"hear": "842 at Fynbos Market"}}},
    {"screen": "say-it", "say": "It becomes [its own record].", "chapter": "Check it",
     "do": {"its own record": {"focus": {"type": "SayItRow", "text": "Fynbos Market"},
                               "style": "brackets"}}},
    {"screen": "end", "say": "Khumio. [Spend, say it, done.]",
     "do": {"Spend, say it, done.": {"go": "end"}}}
  ],
  "end": {"logo": "wordmark", "line": "Spend, say it, done.", "cta": "Get Khumio", "morph": true}
}
```

The Say it screen starts empty, as the app does: `hear` feeds the words to
the app as they are said and the app writes the record itself, so the
focus on the next line lands on a row the viewer saw being made. Targets
are named parts; the mic is a point only because the map has no part of
its own for it.

#### The reel

| Key | |
| --- | --- |
| `lines` | the script (below) |
| `timing` | `voice` (default), `audio` (a recording, `voice.audio`), `read` (silent, paced for reading) |
| `voice` | `provider` (`kokoro` default, `openai`, `azure`, `elevenlabs`, `say` drafts only, `file`), `voice`, `model` (OpenAI: `gpt-4o-mini-tts`, `tts-1-hd`, `tts-1`), `speed`, `pace` (words a minute, 150), `tone`, `names` (names and brands the listener must spell right), `audio` |
| `arc` | `walkthrough`, `tutorial`, `explainer`, `feature`, `launch` |
| `look`, `borrow`, `formats`, `chapters` | the [look](#looks) and how it mixes |
| `words` | the spoken line moved and sized from where the look puts it: `{"scale": 1.2, "weight": 800, "color": "#17181A", "places": {"vertical": {"dx": 0, "dy": -6, "width": 85}}}` |
| `reveal` | how every line's words arrive: `spoken`, `type`, `mask`, `swap` |
| `hand` | `"cursor"` for a desktop pointer instead of the fingertip |
| `focusStyle` | `ring`, `brackets`, `spot` |
| `tips` | `true`/`false`: a tooltip on every tap |
| `open` | an intro before the voice (as a promo's), or `{"hero": "<scene>"}` |
| `end` | `logo`, `line`, `url`, `look`, `borrow`, `morph` (fold the phone into the logo), `cta` (text, or `{"text", "url"}`: a button that rises and is pressed) |
| `thumbnail` | the poster: seconds, `{"line": 3}` (from 1), `{"at", "title"}`, `{"title"}`, `false` |
| `loop` | `{"from", "to"}` |
| `beats` | `true`, or `{"snap": "beat"\|"bar", "within": 0.12}`: screen and look changes and the end card snap to the music's beats (never a word or a tap) |
| `music` | a path, `"none"`, or `{"file", "offset": seconds or "auto", "endOnBeat": true}` |
| `language`, `hooks` | the reel's own language; [alternative openings](#languages-and-hooks) |
| `format`, `ground`, `sound`, `media`, `fps`, `motionBlur` | as for a promo |

The voice sets the length. With no voice (`"timing": "read"`), `length` fits the reel, intro and end card included, to that many seconds: the reading pace follows (the plan's `fit` says at what pace); without one, `voice.pace` sets the reading speed.

#### A line

| Key | |
| --- | --- |
| `screen` | a kit screen id, or `end`; a line starts on the screen the one before left on |
| `say` | what is said. No digits or symbols: numbers and money are words ("eight forty-two") |
| `do` | `{anchor: {action: target, …}}`; each key a bracketed phrase of `say`, letter for letter |
| `hold` | seconds of silence after it (0–3) |
| `chapter` | a step starts here: the step label, a YouTube chapter |
| `look`, `borrow`, `reveal` | this line's look (held to the next chapter), borrowed slots, how its words arrive |

#### Actions

Targets: a part (`{"type", "text", "nth"}`, or `{"label"}` for an accessibility label (an icon button), as the map or catalogue lists
it), or in fractions of the screen a point `[x, y]` or a box `[l, t, w, h]`.
**Name a part wherever one is listed**; a point or box only where nothing
can be named. A box drawn on a listed part is flagged by the drafter's
check (`part`) and turned into the part by the studio.

| Action | Target | |
| --- | --- | --- |
| `tap` | part or point; `"press": true` presses the real button | fingertip (or cursor) presses and ripples |
| `type` | `"text"`, `{"text", "into": part}` (the real field, key by key), `{"text", "into": box}` (drawn over the screen as said). Typed as the app writes it (`R842`) | |
| `focus` | part or box; `"style": "ring"\|"brackets"\|"spot"` beside it or inside | camera closes in ×1.55, the rest dimmed; held to the next focus or the line's end + 0.7 s, let go before the next screen arrives |
| `lift` | part or box; its own motion and timing beside the part: `z`, `scale`, `tilt`, `turn`, `roll`, `delay`, `rise`, `hold` (seconds) | rises toward the camera; held to the line's end + 1 s, or for its `hold`, and down before the next screen arrives |
| `go` | screen id or `end`; `"via": "push"\|"morph"\|"zoomThrough"\|"cut"\|"fly"` | the next screen (0.34 s after a tap on the same anchor) |
| `scroll` | offset, or `{"to"}` | the screen's first list scrolls |
| `count` | `{"to", "from", "box" or "part", "prefix", "suffix", "decimals", "group", "point", "bg", "color", "hold"}` | the figure counts up over the anchor; no currency assumed |
| `pill` | `"Saved"`, or `{"text", "at", "tick", "glow", "place": "above"\|"below"\|"left"\|"right"\|"center", "hold"}` | a pill pops beside its target |
| `tip` | `true` (the anchor's words), `"text"`, `{"text", "at", "place": "above"\|"below"\|"auto", "hold"}`, `false` | a tooltip names a control |
| `orbit` | `["Cash", "Card"]`, or `{"items": [text or {"text", "icon"}], "lines": true\|"solid"\|false, "around": "phone"\|part\|[x, y], "hold"}`; icons `dot`, `card`, `coin`, `bank`, `cloud`, `shield`, `wallet`, `chart`, `lock`, `bell` | chips orbit a hub, joined by lines |
| `hero` | `"scene"`, or `{"scene", "box": "full"\|[l, t, w, h], "behind"}` | a rendered 3D hero clip plays |
| `clip` | `"flow"`, or `{"flow" or "file", "fit": "screen"\|"frame", "speed": "fit"\|rate, "from", "to", "hold"}` | a device recording plays in the phone's screen until the next screen change |
| `hear` | `"text"`, or `{"text", "cue"}`; the text as the phone's recogniser writes it (`842 at Fynbos Market`), in the order the app reads it; the cue one the host offers | the app hears the anchor's words through the host's `cues` seam (`speech`), a word at a time as said; its own code makes what follows. Use it wherever a line says the person speaks |
| `camera` | `{"zoom", "turn", "tilt", "roll", "x", "y"}` over the look's camera: zoom multiplies, angles in degrees, `x`/`y` percent of the frame's shorter side; a value or a list of keyframes; timing `for` (1), `ease` (`cinematic`), `delay`, `hold`, `back`, `stay` | the camera moves from the word, holds to the line's end + 1 s (or its `hold`), and is home before the next screen arrives (`stay` carries it on) |
| `lens` | `{"focus", "aperture", "blur"}`: the sharp depth (the screen's points toward the camera), blur per 100 points from it, blur over everything; same timing | depth of field changes from the word: focus on a part moved to `z`, soften the rest, pull focus |
| `move` | part or `{"box"}` with `{"x", "y", "z", "turn", "tilt", "roll", "scale", "opacity"}` (the screen's points, degrees); same timing | the part leaves its screen in 3D, its place left open, and comes back before the screen goes |
| `diagram` | `{"collapse": {"from", "to", "label", "merge"}}`, `{"flow": [pieces]}` (or `{"nodes", "direction"}`), `{"total": {"rows", "label", "to", …}}`, `{"compare": {"before", "after", "labels", "style": "side"\|"wipe"}}`; every form takes `hold` | copies of the app's parts explain what it does, beside the phone |

**Several of one kind on one word**: `lift`, `move`, `pill` and `count`
may be a list (`"move": [{…}, {…}]`), every item firing on the word with
its own target, motion and `delay`, so several parts of a screen move at
once; every other action is one per word.

A diagram **piece** is `"screen/Type"` (every match), `{"part":
"screen/Type", "nth": 2}` or `{"screen", "type", "text"}` (one),
`{"screen": "id"}` (the whole screen), or words, a number, or `{"text",
"amount"}` (a chip); any may add `"label"` and `"amount"`.

**Words arrive** (`reveal`): `spoken` (faint, lighting as said), `type`
(typed behind a caret), `mask` (rising from behind a line), `swap` (ink, the
anchors turning to the accent). First match: the line's, the spec's, the
look's.

**Screens arrive** (`via`): `push` (the phone's own push), `morph` (through
a shape), `zoomThrough`, `cut`, `fly` (one camera between screens in space).
First match: the `go`'s, the look's.

#### Looks

| Look | | Look | |
| --- | --- | --- | --- |
| `clean` | Clean Studio: the app's pale greys, the default | `spot` | Spotlight Guide: all dims but the phone; tooltips |
| `glass` | Glass Layers: line on frosted glass | `tilt` | Brand Tilt: phone leaning on a brand field, steps |
| `kinetic` | Kinetic Launch: bold words, slow colour | `pills` | Caption Pills: each line on a pill |
| `glow` | Dark Glow: near black, glowing phone | `macro` | Macro Dark: close camera, deep blur, no cuts |
| `story` | Story Ad: big words on cards | `words` | Word Cards: a card names each chapter |
| `steps` | Step Cards: numbered steps, control in bold | `shapes` | Shape System: shapes move with the voice |
| `type` | Type-led: huge words, small phone | `neon` | Neon Tech: the app's greys at night, neon dashboards |
| `bleed` | Full-bleed UI: the screen fills the frame | `data` | Data Panels: stacked dashboards, callouts |
| `saas` | SaaS Motion: airy panels, a pointer | `tunnel` | UI Tunnel: a corridor of screens |
| `violet` | Night Glow: the app's palette deep, typed lines, a white end | `drawn` | Drawn World: a hand-drawn country |
| `blocks` | Colour Blocks: flat colour per chapter | `orbit` | Orbit Rings: cards, rings and coins |
| `wall` | Type Wall: walls of giant words | `hero` | Hero 3D: between 3D hero clips |

Every look takes its colours from the app's palette (`ReelKit.palette`, else
reel.yaml's brand): its greys, its accent's tint and glow, two companions
about 20° either side of the accent. No look adds a hue of its own, so pick
a look for its structure and motion; the colours will be the app's.

```json
"look": "clean",
"borrow": {"camera": "glass"},
"formats": {"vertical": {"look": "story"}},
"chapters": {"hook": {"look": "kinetic"}, "payoff": {"look": "glass"}},
"end": {"look": "glow"}
```

Which look a line wears, first match: the line's `look` (held to the next
chapter), `chapters.<chapter name>`, `chapters.<part>` (`intro`, `hook`,
`steps`, `payoff`, `end`), `formats.<format>`, `look`, `clean`. `borrow`
replaces one slot with another look's: `camera`, `ground`, `type`, `device`,
`hand`, `focus`, `reveal`, `transition`, `captions`. An unknown id fails the
render, naming it. Steps, Word Cards, Type Wall, Colour Blocks and Shape
System draw from chapters: give lines a `chapter`.

#### Voices and timing

| Provider | Key | Note |
| --- | --- | --- |
| `kokoro` | none | free, local, publishable; `af_heart` default, British `bf_emma`; Spanish, French, Hindi, Italian, Japanese, Brazilian Portuguese, Mandarin voices too |
| `openai` | `OPENAI_API_KEY` | `alloy` default (`marin`, `cedar`, `nova`…); disclose the AI voice to viewers |
| `azure` | `AZURE_SPEECH_KEY`, `AZURE_SPEECH_REGION` | `en-US-AvaMultilingualNeural` default; any neural voice in the region |
| `elevenlabs` | `ELEVENLABS_API_KEY` | a voice id; the free plan is not for commercial use |
| `say` | none | macOS: drafts only |
| `file` | none | a recording: `align` |

Keys are read from the environment only and never written anywhere. The
take's words are timed by the voice itself (Kokoro, ElevenLabs) or
listened to with whisper.cpp (estimated from the sound without it);
`app_reels/voice/<reel>/timing.json`
records every word (`source`, `matched` of `total`, `heard`). Lines are
cached by their words, provider, voice and speed, so changing an action
never voices a line again; changing a word does, and until then the reel
runs on an estimate.

#### Languages and hooks

`translate <reel> --to fr,pt` writes `app_reels/specs/<reel>.fr.json`
beside the reel (only what the language changes: lines, voice, intro and
end lines, poster title, hooks). `voice`, `align`, `script`, `stills`,
`render` take `--lang fr|fr,pt|all`; a French render draws the screens in
French and writes `<reel>-wide.fr.mp4`.

```json
"hooks": [
  {"say": "Lost track of your spending again?"},
  {"lines": [{"say": "Receipts pile up.", "screen": "add"}, {"say": "Not any more."}], "replaces": 1}
]
```

A hook replaces the first line (or the first `replaces` lines). `render
--hooks` makes one video per hook (`-hook1`, `-hook2`); `voice --hooks`
voices only their own lines. Variants are named with dots: `say-it.fr`,
`say-it.hook2`.

#### Hero scenes and device clips

`app_reels/hero/<name>.json`: `{"mood": "studio"|"orbit"|"desk"|"macro",
"objects": [{"id": "phone", "face": "home"}, {"id": "card", "face":
"home/BalanceCard"}]}`, plus `length`, `fps`, `size`, `transparent`,
`camera`, `focus`, `quality`, `world`, `tall`. Render with `hero render`
before a reel plays it. A part that rises out of the phone: the card's
`"from": "phone"` starts it exactly on its place on that phone's screen
(keys then move it from there: `"pos": [0, 0, 0.4]` lifts it), and the
phone's `"holes": ["home/BalanceCard"]` leaves the slot it came from.

`app_reels/clips/<name>.yaml` is a Maestro flow (`clip new` writes it from
a line); `clip record` records it. reel.yaml: `clips: {device: ios, id:
<bundle id>, ios: {app: <.app build>, simulator: "iPhone 17 Pro"}, android:
{app: <.apk>, emulator: <serial>}}`.

### Media

Pictures (PNG, JPEG, WebP) and clips live in `app_reels/media/`.

```json
"media": [
  {"image": "app_reels/media/spark.png", "box": [70, 8, 22, 12],
   "at": 1.2, "until": 4, "move": "float", "fit": "contain"},
  {"frames": "app_reels/media/waves", "fps": 30, "box": [0, 0, 100, 100],
   "behind": true, "fit": "cover", "opacity": 0.6}
],
"hand": {"image": "app_reels/media/hand.png", "tip": [0.32, 0.04], "width": 200}
```

| Key | |
| --- | --- |
| `image` or `frames` | a picture, or a folder of frames played in name order, looping |
| `fps` | the frames' rate |
| `box` | `[left, top, width, height]` in percent of the frame |
| `at`, `until` | seconds on the scene's clock (on a reel, its clock as made) |
| `behind` | behind the screens and lifted parts |
| `fit` | `contain`, `cover`, `fill` |
| `move` | `none`, `float`, `rise`, `drift`, `zoom`, `spin`, `pop` |
| `opacity` | 0–1 |
| `hero` | instead of `image`: a rendered 3D hero scene's name |
| `loop` | `false`: a clip holds its last frame instead of looping |

A hand's `tip` is where the fingertip is in its picture, as fractions:
`[0.32, 0.04]` is a third of the way across, at the top. (Generated media
never shows people: offer a hand only as the person's own picture, if they
ask.)

### Commands for JSON reels

| Command | |
| --- | --- |
| `list` | reels, scenes, lengths |
| `map <reel>` | every screen with its parts numbered, on a page |
| `looks <reel> --at 4.2 [--looks ink,mesh]` | that moment on every Glass Layers ground |
| `looks --narrated [--json]` | the 24 narrated looks |
| `looks <reel> --narrated --at 4,9 [--looks clean,violet]` | a narrated reel's moments in each look |
| `storyboard <reel>` | a rendered frame per scene, with notes (a `.reel` gets the plan from its script: above) |
| `stills <reel> --at 1,3.5 [-f wide] [--lang fr] [--hooks]` | PNGs in `out/stills/` |
| `check <reel> [-f wide] [--open]` | stills at every action's word time, plus the first and last frames, in `out/check/<reel>-<format>/` with an `index.html`; reports taps that miss, presses that change nothing, focuses off screen, the app on its splash; exits 1 on any |
| `render <reel> [-f vertical,wide \| all] [--fps 60] [--no-audio] [--open] [--reveal]` | MP4s; prints each path and link, and what it wrote beside them |
| `render … --draft` | half size, 15 fps, hardware encoder, into `out/drafts/`: for finding faults, never a final |
| `render … [-f vertical,wide] [--jobs N]` | one process per format at once, `N` at a time (default from the core count, at most 3) |
| `render … [--quick \| --half \| --4k] [--loudness -16\|social]` | a quick look, a quicker soft one, or 2160p; the master level |
| `render … [--no-chapters] [--no-thumbnail] [--loop 4.2-10.6\|off] [--loop-width 800] [--loop-fps 20]` | chapters, the poster image, a silent loop |
| `render … [--lang fr,pt\|all] [--hooks]` | languages; one video per hook |
| `studio [<reel>] [-f wide] [--port 4455] [--no-watch] [--no-open] [--old-editor]` | the studio in the browser (the editor at `/`, the hand-written one at `/old`, or at `/` with `--old-editor`: the app's screens, sheets, dialogs and components, the reel, its renders); it re-renders when files change unless `--no-watch` |
| `draft <reel> "<brief>" [--arc walkthrough\|explainer] [--length 30] [--pace 150] [--tone "…"] [--format wide] [--from <reel>] [--force] [--hooks 3]` | a narrated script drafted with Claude Code and checked against the app; prints the voice script and the problems left. `--brief` instead of the positional brief |
| `script <reel> [--pace 150] [--tags] [--lang fr]` | `voice-script.txt`, `tts.txt` and an estimated `timing.json` in `app_reels/voice/<reel>/` |
| `voice <reel> [--provider kokoro\|openai\|azure\|elevenlabs\|say\|file] [--voice v] [--model m] [--speed 1] [--line N] [--audio f] [--lang fr] [--hooks]` | voice the script and time every word |
| `voice setup [--whisper] [--multilingual]` | install Kokoro, which voices and times lines (once per machine); whisper.cpp's models only when asked or installed |
| `align <reel> [--audio take.wav] [--lang fr]` | time a recording you bring |
| `translate <reel> --to fr,de,pt [--force]` | translate a narrated reel with Claude Code |
| `beats <track or reel> [--force] [--json]` | a track's tempo, beats and bars, cached |
| `hero new <name> [--mood studio\|orbit\|desk\|macro] [--force]` | start a 3D hero scene |
| `hero render <name> [--draft] [-f wide] [--spp 128] [--frames 0,60] [--catalogue dir] [--out dir] [--open]` | render it in headless Chrome |
| `hero list [-f wide]` | the hero scenes and whether each is rendered |
| `clip new <name> --from <reel> --line <n> [--app-id id] [--force]` | a device clip's Maestro flow from a line |
| `clip record <name> [-d ios\|android] [--app build] [--on simulator] [--by-hand] [--force] [--keep-raw] [--open]` | record it on a simulator or emulator |
| `clip import <video> [--no-trim]` | a recording made by hand |
| `clip list` | the device clips and whether each is recorded |
| `media frames <video> [--name x] [--fps 30] [--width 720]` | a clip as frames in `app_reels/media/<name>/` |
| `media cutout <photo> [--name hand] [--subject person\|object] [--region "x,y x,y …"] [--no-solid] [--fade rb] [--drop-dark] [--tip left] [--credit "…"]` | a subject cut out of a photo into `app_reels/media/<name>.png`; prints its size and, with `--tip`, the fingertip for `"hand"`. macOS uses Vision; elsewhere `rembg` |
| `clean [--finals] [--keep 1] [--dry-run]` | clear out `app_reels/out/` |
| `inventory [--find "the settings sheet"]` | the app's screens worth showing, found with Claude Code |
| `sfx [--pad 30]` | the built-in sounds and a placeholder pad |
| `voice --script app_reels/voice/script.yaml [--voice Tessa] [--rate 172]`, `voice --text "…" --out line.m4a` | placeholder voice-over for promos (macOS) |

### Output of JSON reels

`app_reels/out/`: `<reel>.mp4` in reel.yaml's format, `<reel>-<format>.mp4`
in others (`-4k` for 4K, `.fr` for a language, `-hook1` for a hook), each
with `.srt` and `.vtt` captions (narrated), `.chapters.txt` (when YouTube
would show them), a `.jpg` poster and, when asked, `-loop.webp`, `.gif`
and `.mp4`. Also `stills/`, pages in `map/`, `looks/`, `storyboard/`,
`beats/`, `hero/`, `clips/`, the studio's previews in `studio/`, and the
last run's full log in `last.log`. A narrated reel's voice is in
`app_reels/voice/<reel>/` (`take.wav`, `timing.json`, `voice-script.txt`,
`tts.txt`, `lines/`). A new render of the same reel and format replaces
the old file.

### Reels in Dart

For what specs can't do. Register in `render_test.dart`:
`reels: {'promo': (format) => promo(config, format)}`.

```dart
Reel promo(ReelConfig config, Format format) => GlassLayers(
  brand: Brand.from(config), format: format,
  open: (t) => AppMark(progress: progress(t, 150.ms, 1500.ms)),
  beats: [
    GlassBeat('Share.', screen: const HomeScreen(),
        lift: [Pick.type<WalletCard>()], move: GlassMove.spread),
    GlassBeat('Add it.', screen: const AddExpenseScreen(),
        lift: [Pick.type<TextField>()],
        partMoves: [PartMove(typing: PartTyping('186'))],
        media: [Media(image: 'app_reels/media/spark.png',
            box: const Rect.fromLTWH(.7, .08, .22, .12), move: MediaMove.float)]),
  ],
  end: GlassEnd(logo: (t) => const AppWordmark(), logoSize: const Size(340, 110),
      line: 'Shared money, no awkward chats.'),
).build('promo');
```

Below the packs:

```dart
Scene(name: 'Share.', length: 5.s,
  camera: Camera.tracks(tilt: Track.from(15).to(1.5.s, 6, Ease.arrive), zoom: Track.constant(.5)),
  layers: [
    Layer.screen(const HomeScreen(),
      lifts: [Lift(where: Pick.type<WalletCard>(), motion: Motion(z: Track.from(0).hold(1.5.s).to(3.s, 200)))],
      taps: [Tap(where: Pick.text('Done'), at: 3.s, press: true)],
      scrolls: [Scroll(offset: Track.from(0).to(2.s, 600))],
      typing: [TypeText(text: '186', at: 1.s)]),
    Layer.timed((t) => AppMark(progress: progress(t, 0.s, 1.s)), size: const Size(200, 200)),
  ],
  words: [Words('Share{.}', at: 2.s, until: 4.5.s, reveal: Reveal.letters)],
  media: [Media(image: 'app_reels/media/spark.png', box: const Rect.fromLTWH(.7, .1, .2, .1))],
  cues: [Cue(1.5.s, 'rise')],   // tap tick pop rise whoosh chime, or a path
)
```

| Block | |
| --- | --- |
| `Pick` | `Pick.type<T>()`, `.nth(1)`, `Pick.typeName('_Private')`, `Pick.text('Total', contains: true)`, `.containing(...)`, `Pick.key(...)`, `Pick.label('Say it')` (an accessibility label) |
| `Track`, `Ease` | `Track.from(0).to(1.s, 100, Ease.out).hold(2.s)`; `Ease.out`, `arrive`, `inOut`, `leave`, `linear`, `pop` |
| `Camera` | `tilt`, `turn`, `roll`, `zoom`, `panX`, `panY`, `focus`, `aperture`, `blur` |
| `Transition` | `cut`, `fade`, `swing`, `zoomThrough`, `wipe`, `rise` |
| `Backdrop` | `top`, `bottom`, `glows`, `vignette`, `motion` (a `GroundMotion`; `GroundMotion.of(palette, pattern:)` in the app's colours), `image`, `imageDim` |
| `ReelPalette` | the colour roles grounds are painted from: `base`, `baseDeep`, `surface`, `tint`, `glow`, `companions`, `accent`, `onAccent`, `ink`, `inkSoft`. `fromTokens(page:, card:, ink:, inkSoft:, accent:, onAccent:)`, `fromTheme(ThemeData)`, `fromSeed(accent)`; `.light`, `.dark`, `.inMood(GroundMood.deep)`; `ReelPalette.mix` mixes in OKLab. `brand.palette` is the app's |
| `Reel` | `pace`, `steady`, `media`, `hand`, `captions`, `copyWith(...)` |
| Narrated | `NarratedReel` builds a reel from a narrated spec; `Tap.onScreen`, `Spotlight`, `TypeBox` and `Words` with `Reveal.spoken` are what it uses; `package:blaq_reel/narration.dart` (no Flutter) has `narrationPlan`, `voiceScript`, `ttsText` and the timing model |

Inside `flutter test`, real I/O only finishes in `tester.runAsync` or done
synchronously; anything awaited on disk or a process outside it hangs
without an error.

### Working through a JSON reel with a person

How the older path is run with a person: in the browser studio by
default, or from the terminal when they ask. The rules in `SKILL.md`
(pure product, keys from the environment, voices and licences) hold here
too.

#### How it is run

- **You set up; the studio is where the reel is made.** Do what the studio
  cannot (set up), stage what the brief asked for and start the reel from
  it (Step 1), then open the studio on that reel and hand over (Step 2).
  Refining the parts, the ground, the words, previews and the render all
  happen in the studio, where the person sees them.
- **Start from what they asked for.** When the brief names features or
  screens ("sharing a wallet, adding by voice, scanning a receipt"), the
  studio opens with a screen staged for each and a starter reel with a line
  per feature, in their order. Never hand over an empty kit to someone who
  has already said what to show.
- **Don't open pages for the person to choose from.** No `map`, `looks`,
  `storyboard` or `stills` pages unless they ask: the studio has all of it.
- **Don't add screens they didn't ask for.** Stage only what the brief
  names. When it names nothing, hand over an empty kit: the studio's **Add
  from the app** takes the inventory of the app's screens and components,
  and the person picks.
- **Demo data belongs to its screen.** The host carries only what every
  screen needs (theme, fonts, no backend). What one screen needs to look
  its best (an override, a fixture id) is staged with that screen.
- **Never touch `lib/`.** Everything goes in `app_reels/`.
- **Only true claims.** Words on screen and in the voice come from what the
  app really does: `app_reels/copy.md`, its store listing, its screens. No
  invented numbers, testimonials or awards.
- **Build it from the terminal only when asked** ("you make it", "do it all
  for me"): then follow **Making a promo** or **Making a narrated reel**
  below, one decision at a time.

Commands run from the app's folder as `dart run blaq_reel <command>`.

#### Setting a JSON reel up

Check, in order, and fix what's missing (see [Setting up a JSON reel](#setting-up-a-json-reel)).
Ask nothing here that the app can answer.

1. `pubspec.yaml` has `blaq_reel` under `dev_dependencies` (from git or a
   local path), and `flutter pub get` has run.
2. `dart run blaq_reel init` has written `app_reels/` (it keeps existing
   files), and `dart run blaq_reel doctor` passes (FFmpeg with libx264,
   Flutter).
3. `app_reels/host.dart` draws any screen the way the app does: its theme,
   its **fonts** (or every letter draws as a box), and **no backend**: the
   providers that would reach a server, a database or a platform plugin
   replaced, as the app's widget tests do (reuse their overrides and fakes).
   Nothing screen-specific: that comes with staging.
4. `app_reels/kit.dart` (`init` writes it with no screens): fill in the
   app's `logos` (its real mark and wordmark widgets, animated from the
   clock), `url` (the app's website), and `palette:` from the app's real
   theme tokens (`ReelPalette.fromTokens(page:, card:, ink:, inkSoft:,
   accent:, onAccent:)`, or `ReelPalette.fromTheme(theme)`). Leave `screens`
   empty.
5. `app_reels/reel.yaml`'s `brand` has the app's real colours and font
   families (`init` only guesses them), and `app_reels/copy.md` says what
   the app does, in its own words.
6. **Prove it draws.** Stage the app's main screen for a moment (in
   `screens` and a one-beat `specs/_setup.json`), run `dart run blaq_reel
   stills _setup --at 2`, and look: real fonts, the app's theme, data on
   the screen, no error in `app_reels/out/last.log`. Then delete the
   `_setup` spec, and the screen too unless the brief asks for it.

For a voiced narrated reel, `doctor`'s "Narration" section must
show the Kokoro voice (for Kokoro, which times its own words), or
whisper.cpp and its model (for a recording, or a hosted voice other than
ElevenLabs, whose times are otherwise estimated): if not, run `dart run
blaq_reel voice setup`, and ask before `brew install whisper.cpp`.

#### Step 1 (JSON): stage what the brief names, and start the reel

Skip this step only when the brief names no feature or screen.

1. **A screen for each feature.** Find it with `dart run blaq_reel
   inventory --find "<the feature>"`, or take it from the app's own
   store-screenshot or golden-test set-up when it has one: those already
   stage each screen at its best, and reusing them keeps the reel and the
   store listing showing the same thing. Choose the screen where the
   feature's result shows (the invite code, a sentence already heard, a slip
   already read, a question already answered), not an empty form. Where
   that set-up's data suits the whole reel (a demo household), the host may
   use it; anything one screen alone needs stays with that screen.
2. **Stage them** in `kit.dart`, each with the demo state it needs (a
   nested `ProviderScope` with its overrides, a fixture id), under a label
   the person recognises ("Invite someone · code").
3. **Write the starter reel for the studio's editor,**
   `app_reels/specs/<name>.json`, as a script (`lines`): the editor at `/`
   opens only reels with lines, and it is the studio people use. Never write
   a starter as `beats`: the studio does not open them.
   - **One line per feature, in their order,** each on its screen, with a
     `chapter`, and a `lift` or `focus` on the part that shows the feature,
     anchored on the words that name it. The last line is on `end` with
     `"go": "end"`; the end card has the logo, a closing line and the
     website.
   - **A promo** (an ad, a launch, a feed post): `"timing": "read"` (no
     voice: the words carry it), music (`"sound": "all"`, `"beats": true`),
     an intro (`"open": {"logo": "mark", "lines": [...]}`), and a look that
     fits the format: `glass` in every format, `kinetic` in wide and square.
     Lines short and punchy, from `copy.md`. Adjust the lines' `hold` until
     `dart run blaq_reel list` shows the length the brief asked for.
   - **A walkthrough or explainer:** the voice they choose (Step N1), and
     the script drafted on these screens (Step N2).
   - Targets come from the map: run `dart run blaq_reel map <reel>` without
     `--open` and read `app_reels/out/map/<reel>/map.json`, where each part
     has the `name` and `text` a part target copies.
4. **Look at it yourself.** `dart run blaq_reel check <reel> -f <format>`
   renders a still at every action and names the faults it finds; look at
   its stills and fix what reads badly: a part that matched nothing, words
   over a busy screen, a card cut off.

#### Step 2 (JSON): open the studio and hand over

Start `dart run blaq_reel studio <reel>` in the background: it opens the
editor at `/` on that reel. Give the person its address. Then tell them, in
a few lines:

- What is staged, and the starter reel line by line (the words, the
  screen and the part that lifts), with the format, length, look and sound
  you took from the brief.
- Where to change it, all in the editor: the script panel and the
  inspector for each line's words, on the timeline (drag a line's hatched
  end for its pacing or a scene's edge to hold it, drag a move to another
  word, right-click for looks, cameras, transitions, text styles and
  moves), **Parts** (P) to pick parts of the screen (Shift for several) and
  drag, size, order and arrange them, each a `move` on one word, the preview in **Rendered** (the renderer's frame at the
  playhead; **Render line** plays the line moving), the intro and end
  card, the music; the
  **Screens** panel for anything else in the app (tick it, **Stage with
  Claude**, or **Ask Claude to find it**).
- With no brief to start from (Step 1 skipped): `/` → **New reel**, the
  **Screens** panel to stage what to show, and **Draft the script** with
  the brief.
- What is a placeholder (the synthesized music pad, a `say` draft voice)
  and any licence duty (below).

Then stop. Stay available: when they ask, fix a screen that draws badly,
change the host or the kit, or take over any step from the terminal.

#### When the person asks you to build it

Then you make the choices with them, from the terminal:

- **One decision at a time.** End each step with a clear question and stop.
  Don't stack decisions, and don't choose for them unless they say "you
  pick". Say which step you are on ("Step N3 of 7: the look").
- **Look before you show.** Render stills and look at them yourself before
  asking the person to look. Fix what reads badly first.
- **Iterate fast: check, draft, final once.** `dart run blaq_reel check
  <reel> -f wide` first (stills at every action, and the faults the engine
  finds itself, in seconds), then `render <reel> --draft` to see it move,
  and the final render only once both are clean.
- **Write the reel as a spec,** `app_reels/specs/<name>.json`, so the
  person can open it in the studio later. Write Dart (`app_reels/cuts/`)
  only for what specs can't do yet, and say so.
- Screens come from the brief (Step 1), or from the inventory (`dart run
  blaq_reel inventory`) when it named none: agree which to show, then
  stage them in `kit.dart`, each with its own demo data.

##### What kind of video

Ask what the video is for, then recommend one kind:

| Choose | When |
| --- | --- |
| **A promo** (a style pack) | a short ad, a launch, a feed post: the feeling of the app, a word or a line per beat, music. 10–60 s |
| **A narrated reel** | showing how something is done (a walkthrough, a tutorial), or explaining one idea (an explainer): a spoken script, each tap and screen landing on its word, captions. Length set by the script |

Then follow **Making a promo** or **Making a narrated reel** below.

#### Making a promo

##### Step P1: the brief

Ask, in one short message, only what you can't find out yourself:

- **Where it will be posted.** This decides the frame and a sensible length:
  Shorts, Reels, TikTok → `vertical`, 15–30 s; YouTube or a website →
  `wide`, 20–60 s; a feed → `portrait` or `square`.
- **What it should say:** the features to show, in their words.
- **How long:** a length in seconds. Every beat stays and the reel plays
  faster or slower to fit; the intro and end card keep their own seconds.
- **The style:** Glass Layers (the default: screens whose cards lift off as
  glass layers, one word per beat), Kinetic Launch, Dark Glow or Story Ad;
  or "you pick".
- **Sound:** music and effects, effects only, or silent (no audio at all).
- **Generated media,** only if you can generate images or video (see
  below). Ask whether they'd like any; otherwise ask whether they have
  pictures or clips of their own to use.

##### Step P2: the screens and what each beat features

Draft the spec: one beat per feature, each on a screen from the kit (its id
in `kit.dart`). Then run `dart run blaq_reel map <reel>`: it draws every
screen in the reel flat with each card, row, field and photo numbered and
named, and opens a page. Ask the person which parts each beat should lift,
in order ("Home: 2 and 5"). Write them into the beat's `parts` using the
type and text the map shows.

For each beat choose a move: `lift`, `scan` (reading a receipt or document),
`spread` (several things at once), `fan` (a set of similar things), `zoom`
(one figure or answer), `tap` (something pressed), `pop` (quick wins),
`orbit` (a big moment). Vary them. Push back on picks that won't read: a
beat should show the thing it is about, and a tall part lifted low on the
screen runs into the words.

A part holding a text field can type into it like a keyboard (`typing`):
the app formats it, so "5000" in a money field shows R5,000.00. A beat can
also be one piece of the app on its own (a button and its loading state) if
the kit offers it as a component.

##### Step P3: the ground and the media

Run `dart run blaq_reel looks <reel> --at <a telling second>`: the same
moment on every ground, side by side. Recommend one with a reason; let them
pick. A ground can be a look (`ink`, `mesh`, `butter`, `echo`, `studio`,
`grid`), a moving pattern in the app's own colours (`{"preset": "silk",
"mood": "match"}`: no hexes), or a picture (generated or theirs). Any beat
can have its own. Do not invent colours for a ground: the app's palette
already has them; give hexes only when the person asks for specific ones.

If they want generated media, make it now (below), put it in
`app_reels/media/`, wire it into the spec, and show stills with it in.

##### Step P4: the words, the intro and the end card

Write each beat's words (Glass Layers: one or two words ending in a full
stop, a verb the person does: "Share.", "Add it."). Offer an intro: up to
three short hook lines before the logo, a question or a feeling the viewer
recognises ("Who paid for {groceries}?"; braces take the accent colour), or
just the logo. Write the end card's closing line. The app's logos play their
own animation. If they have a music track, offer `"beatSync": true` so the
scene changes land on its beats.

##### Step P5: check it

Run `dart run blaq_reel storyboard <reel>`: a frame per scene with its
timing, words and sounds, and a notes box under each. Before showing it,
look at stills yourself (`dart run blaq_reel stills <reel> --at 2,5.5,9`)
and fix: words over busy screens, lifted cards out of place or covered,
something cut off, a part showing twice, text that doesn't fit. Then ask
the person for changes and repeat until they say it reads right.

##### Step P6: render and hand over

Go to **Rendering and handing over** below.

#### Making a narrated reel

Before you write a line, read `MOTION.md`. Three rules run through every
step below:

- **The camera looks at what the voice talks about.** A line that names a
  part of the screen carries a focus, lift or tap on those words.
- **Targets are named parts.** Copy them from the map (`{"type", "text",
  "nth"}`); a point or box only where nothing can be named. A box drawn
  over a listed part misses or overlaps its neighbours.
- **The app does what the line says.** Screens start as the app does. When
  a line says the person speaks, `hear` the words (when the app's host
  offers a cue: `ReelHost(cues: …)` in `app_reels/host.dart`); when they
  type, `type`; when they press, `tap` (with `"press": true` where the
  button really works). Never stage a screen already showing what the line
  is about to make.

##### Step N1: how it will be voiced (ask this first)

Ask which of three ways they want, in one message:

1. **A generated voice.** BlaqReel voices the script and times every word.
   Recommend **Kokoro**: free, runs on their machine, fine to publish
   (Apache-2.0). Hosted options: **OpenAI** (needs `OPENAI_API_KEY`; must
   be disclosed to viewers as AI), **Azure AI Speech** (`AZURE_SPEECH_KEY`
   and `AZURE_SPEECH_REGION`), **ElevenLabs** (`ELEVENLABS_API_KEY`; the
   free plan is not for commercial use). Apple's `say` voices only for a
   quick draft.
2. **Script only.** They record it themselves, or use their own voice tool.
   You write the voice script with target times; BlaqReel listens to their
   recording later and aligns the script to it.
3. **A silent click-through,** paced for reading, captions on screen.

Also ask where it will be posted (the format: `wide` for YouTube and
websites, `vertical` for Shorts and Reels), how long (30–60 s is typical),
and, for a walkthrough, the one task it shows; for an explainer, the one
idea. Write their choice into the spec: `voice.provider` (`kokoro`,
`openai`, `azure`, `elevenlabs`), `voice.audio` for a recording, or
`"timing": "read"` for silent.

##### Step N2: the script

Draft it with BlaqReel's drafter, which uses the person's own Claude Code
and checks the draft against the app:

```bash
dart run blaq_reel draft add-expense "How to add an expense in ten seconds, for new users" \
  --length 40 --arc walkthrough --format wide
```

It prints the voice script and any problems left (`Line 3: …`). If the
drafter is not available (no Claude Code), write the lines by hand
([Narrated reels](#narrated-reels)). Either way, read it and fix it:

- **One idea a line**, at most about 22 words; a hook first, a short end
  line on the screen `end` whose last words carry `"go": "end"`.
- **Write `say` for the ear:** no digits or symbols ("eight forty-two");
  typed text is as the app shows it (`"R842"`).
- **Brackets mark anchors**; every `do` key is a bracketed phrase of that
  line, letter for letter. A `chapter` on each line that starts a step.
- **Say only what the screens show**, in the order it happens; "saved" only
  after the line where it is saved.
- **Make the app do it.** Where the person speaks to the app, a `hear` on
  their words: the text as the phone writes it (`"842 at Fynbos Market"`)
  while the voice says it naturally ("eight forty-two at Fynbos Market").
  Write spoken input in the order the app reads it, so what it hears turns
  into what the line promises; if the app would read the words as
  something else, change the words. Where they type, a `type`.
- **Look at what is named.** A line that mentions a button, a row or a
  total by name points at it on those words.

Show the person the script as it will be heard (`dart run blaq_reel script
<reel>` writes `app_reels/voice/<reel>/voice-script.txt`) and ask for
changes.

##### Step N3: check every anchor's target

For each action, the target must exist on the screen showing at that word:

- Run `dart run blaq_reel map <reel>` (or open the studio) to see each
  screen's parts with their type and text. A part target copies them
  (`{"type": "SaveButton"}`, `{"type": "AppBtn", "text": "Save"}`). Use a
  part wherever one is listed: it fits the ring to the part and follows the
  app's layout.
- Only where there is nothing to name, use a point `[x, y]` or a box `[l,
  t, w, h]` in fractions of the screen, on what it points at. The drafter's
  check flags a box that sits on a listed part (`part`) and names the part
  to use; the studio turns a box drawn on a part into the part.
- Every `hear` uses a cue the host offers (the check says when it does not,
  `cue`). Lines that name a part and look at nothing are flagged
  (`unseen`).
- Every `screen` and `go` is a kit screen id or `end`. A line starts on the
  screen the one before left on.
- Render a still at each action's moment and look: is the fingertip on the
  button, the focus round the part and only that part, the typed text in
  its box, and has the app made what the line says by the time it is said?

##### Step N4: the look

Recommend a look for the brief and the frame, with a reason, and show it:

```bash
dart run blaq_reel looks --narrated                    # the 24, one line each
dart run blaq_reel stills <reel> -f wide --at 4,9      # with "look" set in the spec
```

Good first picks: `clean` (calm, the default), `spot` (a how-to: tooltips
name each tap), `steps` (numbered steps), `saas` (a desktop-feeling
product), `glass` or `violet` (polished), `type` or `wall` (an explainer
carried by its words), `drawn` (friendly). Offer **mixing** when it helps:
a look per chapter (`"chapters": {"payoff": {"look": "glass"}}`), a look per
format, or one slot borrowed (`"borrow": {"camera": "macro"}`). The full
list and rules are in [Looks](#looks).

##### Step N5: voice it and align it, then look

- **A generated voice:** `dart run blaq_reel voice <reel>` (with
  `--provider` and `--voice` if not the spec's). Read the log's "N of M
  words matched"; if low, add misheard names to `voice.names` and voice
  again. `--line N` voices one line again.
- **Script only:** give the person `app_reels/voice/<reel>/voice-script.txt`
  (or `tts.txt` for a voice tool). When they bring the recording:
  `dart run blaq_reel align <reel> --audio <their file>`.
- **Silent:** nothing to voice; the reel paces itself.

Then render stills and **look at them yourself** before showing anyone:

```bash
dart run blaq_reel stills <reel> -f wide --at 2,6,11,17
```

Better, for a narrated reel, start with `check`, which draws a still at
every action's word and tells you what is wrong without anyone looking:

```bash
dart run blaq_reel check <reel> -f wide     # out/check/<reel>-wide/index.html
```

It exits non-zero and says which line and word when a tap's part is not on
its screen, a real press changes nothing, a focus is off screen, or the app
is still on its splash. Fix those, then look at the page: each tap, focus
and screen change lands on its word (the times are in
`app_reels/voice/<reel>/timing.json`), the spoken line reads, nothing covers
what is being named, and the end card is whole. Fix and repeat. For motion,
render a draft (`dart run blaq_reel render <reel> --draft`: half size, 15 fps,
hardware encoder, in `out/drafts/`) and only then the final, all formats at
once (`render <reel> -f all`; `--jobs N` caps how many run together).

##### Step N6: extras, only if wanted

Offer, one at a time and only where they fit: an end card button
(`"end": {"cta": "Get the app"}`) and the fold into the logo
(`"morph": true`); a figure counting up (`count`), a pill (`pill`), a
tooltip (`tip`), chips orbiting (`orbit`), a product diagram (`diagram`);
music synced to its beats (`"beats": true`); other languages (`dart run
blaq_reel translate <reel> --to fr,pt`) and alternative openings (`hooks`);
a 3D hero clip (needs Chrome) or a device clip of the real app (needs
Maestro and a simulator). [Narrated reels](#narrated-reels) has each.

##### Step N7: render and hand over

Go to **Rendering and handing over**. For a narrated reel, also offer:

- a **poster image** moment and title (`"thumbnail": {"line": 3, "title":
  "…"}`);
- a **loop** for a website or a README (`--loop 4.2-10.6`);
- **chapters** for YouTube (each line with a `chapter`; YouTube needs three,
  each at least 10 s, and the render says when it won't show them).

#### Rendering and handing over

```bash
dart run blaq_reel render <reel> --format all          # or the formats they need
dart run blaq_reel render <reel> -f wide --loop 4.2-10.6 --loudness social
```

`render` prints each video and what it wrote beside it: captions (`.srt`,
`.vtt`), chapters, the poster image (`.jpg`) and any loop. Add `--4k` for
2160p, `--reveal` to show it in Finder. Check each file (`ffprobe`: size,
duration, an audio stream unless silent) and look at one frame a second as
a grid (`ffmpeg -i <video> -vf fps=1,scale=240:-1,tile=10x3 grid.png`).

Tell the person exactly where the videos are, what is a placeholder (the
synthesized music pad, a `say` draft voice), any licence duty (OpenAI:
disclose the AI voice), and that they can open the reel in the studio
(`dart run blaq_reel studio`) to adjust anything by hand.

When renders pile up: `dart run blaq_reel clean` (add `--finals` to remove
older videos too; `--dry-run` first to see what would go).

#### Generated media

Do this only if your environment can generate images or video (an image
tool, a video tool, an API you have been given). Ask first; never generate
without a yes. If you can't generate, offer to use pictures or clips the
person provides instead.

| Media | Make it | Use it |
| --- | --- | --- |
| A background | The frame's shape (1080×1920 vertical, 1920×1080 wide), calm, no text, soft detail, the brand's colours, a quiet middle where the phone sits | `"ground": {"image": "app_reels/media/bg.png", "dim": 0.2}` |
| Stickers, shapes, textures | Transparent PNGs, simple, in the brand's colours | `"media"`, with a box, timing and a move |
| A short clip (waves, light, particles) | A few seconds, loopable, no text | `dart run blaq_reel media frames clip.mp4 --name waves`, then `"media": [{"frames": "app_reels/media/waves", "fps": 30, "behind": true}]` |

Pictures in `"media"` take a `box` (left, top, width, height in percent of
the frame), `at` and `until` (seconds), `behind`, and a `move`: `float`,
`rise`, `drift`, `zoom`, `spin` or `pop`. One moving thing at a time reads
better.

**Free media instead.** Search Openverse
(`https://api.openverse.org/v1/images/?q=...&license=cc0,pdm`, no key) for
CC0 or public-domain pictures. Open each one and look for watermarks or
signatures before using it. Note each source in
`app_reels/media/CREDITS.md`.

**Rules:** use a real image or video model, never pictures drawn with code
passed off as generated; no text inside generated pictures; no people,
faces, hands or characters, and no other companies' logos; keep the app's
screens the hero. Save everything in `app_reels/media/`. Look at stills
with the media in before showing the person.

#### When a JSON reel goes wrong

- **A part matched nothing.** Use the type and text the map shows; check the
  screen's demo data draws it.
- **"No Material widget found"** from a lifted row: the host's wrap must put
  screens on `Material(type: MaterialType.transparency)`.
- **Every letter is a box.** The host isn't loading the app's fonts.
- **A part shows twice.** It sits inside another lifted part; lift one.
- **Words over a busy screen.** Move the words, give them a plate, or (in a
  narrated reel) choose a look whose line sits on a plate.
- **A render hangs with no error.** Something in a scene waits on real I/O
  inside the test's clock: wrap it in `tester.runAsync`.
- **A screen throws or draws blank.** It needs a provider, theme or demo
  data the host's wrap doesn't give it. The full error is in
  `app_reels/out/last.log`.
- **Taps that navigate.** A real press (`"press": true`) runs the app's
  code; a router the host doesn't have will throw. Show navigation with
  `go` instead.
- **The focus ring overlaps a neighbour, or misses.** Its target is a
  hand-measured box: name the part instead.
- **The screen shows the result before the line says it.** It is staged in
  its end state. Start it as the app does and `hear` or `type` the words
  that make the result.
- **A `hear` changes nothing.** The host has no seam with that cue, or the
  app reads the words in another order: check `ReelHost(cues: …)` in
  `app_reels/host.dart`, and write the text the way the app parses it.
- **A tap lands early or late.** The take was misheard: compare `heard`
  with the script in `timing.json`, add names to `voice.names`, voice again.
  If the words changed since voicing, the reel runs on an estimate until
  voiced again.
- **"Kokoro is not set up" / "Listening needs whisper.cpp".** `voice setup`;
  for a recording (`align`, `--audio`), `brew install whisper.cpp` or the
  user-space build in INSTALL.md §10, then `voice setup --whisper`.
- **"… is not set".** A hosted voice's key is missing from the environment:
  ask the person to export it; never write it anywhere.
- **"The hero clip … cannot play" / "The device clip … cannot play".** Run
  the command the message names.
