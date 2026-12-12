# Set it up in an app

## Requirements

| Needed | For | Install |
| --- | --- | --- |
| A Mac with a Metal GPU (any Apple silicon Mac), or Linux | films (`.reel`); on Linux the CPU draws them (Flutter's runner has its own software GPU), much more slowly; the older JSON reels work anywhere | |
| Apple's command line tools | git, and clang for an app whose packages carry native code | `xcode-select --install` |
| Xcode (optional) | the Mac editor (`edit`) and rendering in the Mac app (`--lane app`); films render without it | the App Store |
| Flutter 3.47 or newer (Dart 3.12+) | everything | flutter.dev |
| FFmpeg with libx264 | encoding, sound | `brew install ffmpeg`; `apt install ffmpeg` |
| A font (Linux only) | text the app does not bundle | `apt install fonts-roboto` |
| Chrome or Chromium (optional) | the browser lane: a film drawn on the GPU off a Mac, for an app that compiles for the web (`render --lane auto` takes it when it can, and Flutter's runner when it cannot) | google.com/chrome |
| Claude Code (`claude`), signed in (optional) | the AI features: drafting a script or a promo, translating, writing an intro, finding and staging screens | claude.com/claude-code |
| Kokoro (optional) | a free local voice that times its own words, for captions | `dart run blaq_reel voice setup` (into `~/.blaqreel`, nothing system-wide) |
| whisper.cpp (optional) | listening to a recording, or a voice that does not time its words | `brew install whisper.cpp`, or the user-space build in INSTALL.md §10 |
| An OpenAI, Azure or ElevenLabs key (optional) | hosted voices | from the environment only |
| `img2webp` (optional) | animated WebP loops when FFmpeg lacks libwebp | `brew install webp` |
| Chrome or Chromium (optional) | 3D hero clips | google.com/chrome |
| Maestro and a simulator or emulator (optional) | device clips | maestro.mobile.dev; Xcode or the Android SDK |
| macOS speech voices | placeholder voice-over and draft voices only | built in |

Films render on a Mac and on Linux (tried in a Debian container with no
GPU); the editor is the Mac's. The rest works wherever Flutter and FFmpeg
do. It is built and used on macOS, so other platforms are less tried. Without Claude Code, reels are
made by hand in the studio, as specs or as Dart.

Before Flutter is even there, `check-machine.sh` (plain shell, at the
repository's root) says what the machine lacks, its sizes, and how long
getting it takes at the connection's measured speed; an agent asks before
installing any of it. `INSTALL.md` step 1 runs it.

Once Flutter is there, `dart run blaq_reel setup` checks this machine: how a film will draw
here (GPU or CPU) and how long it takes, and only what is missing, each
with its download and disk size, the totals and the wait. It asks once,
then installs with the machine's package manager (`brew`, `apt-get`,
`winget`). `dart run blaq_reel doctor` checks all of it in detail, the
optional parts in their own sections. `dart run blaq_reel web-check` says
in a second or so whether the app compiles for the web, which the browser
lane needs, and which line to change when it does not. API keys are read from the environment and never written to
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

Pub fetches a git dependency's whole history (some hundreds of MB). If
you already have a clone (`git clone --depth 1 … ~/.blaqreel`, as
`INSTALL.md` makes), keep the git line and point pub at the clone in
`pubspec_overrides.yaml`, beside the pubspec `flutter pub get` resolves
(the workspace root's in a pub workspace), and keep that file out of git:

```yaml
# my_app/pubspec_overrides.yaml
dependency_overrides:
  blaq_reel:
    path: <home>/.blaqreel/blaq_reel   # absolute: pub expands neither ~ nor $HOME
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
dart run blaq_reel init      # app_reels/: reel.yaml, host.dart, kit.dart, REELS.md; on a Mac or Linux the film package and shots/first.reel
dart run blaq_reel doctor    # the Mac or Linux, Flutter, FFmpeg, app_reels/, the film package, and the optional tools
```

`init` reads the app first: its state management, whether it draws with
`package:material_ui`, its theme, its fonts and its colours (from the app
and the packages it takes by path). It writes a host and a kit from them,
and on a Mac or Linux the film package `app_reels/editor/` (a package of its own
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
  // The app's own icons, for a film's `icon spark`: never a stock set.
  icons: {'spark': (color) => AppIcon(AppIcons.spark, color: color)},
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
