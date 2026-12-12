---
name: blaq-reel
description: Use when someone wants a promo video, reel, Short, ad, launch film, product walkthrough or explainer of their Flutter app, made from the app's real screens (for social, YouTube or a website; not App Store previews). Works headless from the terminal. It installs BlaqReel, first asks the person a few rounds of questions (how much they want to decide, shape, length, sound, the features by name, pace, look, the words) and keeps the answers in app_reels/brief.md so it builds only what the brief needs, sets the app up (doctor, init, a host that draws the screens with no backend, a kit of the screens the brief names), writes the film as a .reel scene script (scenes, the 3D phone, lifted parts, camera, joins, titles, ground, music, cues, voice-over with captions, export), checks it on a contact sheet of stills, shows the person a quick draft render on a review page where they pin notes to moments of the film, changes the script from the notes until they approve it, and renders the final MP4 and the other shapes. The person opens the editor only if they want to. The 3D path runs on a Mac with a Metal GPU (Xcode only for the editor) or on Linux (slower with no GPU). Also for editing an existing .reel, exporting clips, shapes or see-through layers, older JSON reels, questions about how BlaqReel works, or taking everything BlaqReel added back out of an app (a clean start).
---

# BlaqReel: films from a Flutter app's real screens

BlaqReel puts an app's real widgets, running live, on a 3D phone. A camera
moves round it, parts of the screen lift off the glass, and titles, music,
sound cues and a voice-over play over it. The film is a plain-text
**scene script**, a `.reel` file in the app's `app_reels/shots/`. It is
rendered by the app itself, built with BlaqReel inside, frame by frame on
a fixed clock, and encoded with FFmpeg.

You do all of it from the terminal. The person answers a few questions
first (or says "decide everything for me"), watches a quick draft on a
review page, pins notes to the moments that should change, and gets the
MP4. They open the editor
only if they want to adjust by hand.

This file is the flow and the decisions. **For a first film, read only
what the flow needs:** this file's steps 1 to 8; `reference.md` → The
brief, The host and the kit, Seams, Framing, and The scene script in
brief; `docs/scene-script.md` → Actions (how a tap or a mark names its
widget: its exact words, then words that contain them, then its type);
`MOTION.md` (short); and in `TECHNIQUES.md` the variety rules and the
techniques your beat plan names. Look up the rest when a step sends you
there.

**A new film on an app that is set up already** (`app_reels/` has its
host, kit and brief): skip install, setup and the starter build. Read
`app_reels/brief.md` and the last film's script, ask only this film's
questions and add its answers below the last film's in `brief.md` (the
last answer to a key counts: `reference.md` → The brief), add to the
kit only the screens it does not have yet, then write the script (step
5 from item 3). No Dart changed means no build: `render` uses the build
as it is.

The files:

- `reference.md` (beside this file): the brief's format and what each
  answer sets, every command and option, the
  `.reel` lines in brief, the host and the kit, the build, the lock, the
  watchdog, the output, troubleshooting, and the older JSON reels.
- `MOTION.md` (beside this file): how a film should move. Read it before
  you write a camera key or a part's path.
- `TECHNIQUES.md` (beside this file): everything a film can do, as a
  repertoire: each technique, the moment it suits, its lines, and what
  spoils it; the styles as mixes; the variety rules; two worked examples. Read
  it before you choose how each beat looks.
- `docs/scene-script.md` in the BlaqReel clone (`~/.blaqreel` after
  install): the full `.reel` grammar, every line and value.

Run every command from the app's folder as `dart run blaq_reel <command>`.

## Rules that are never bent

- **Never touch `lib/`, the app's platforms or its pubspec** beyond the one
  dev dependency. Everything BlaqReel adds lives in `app_reels/`.
- **Ask before installing anything system-wide** (the command line tools,
  Xcode, FFmpeg, Homebrew packages, Python, whisper.cpp). Say what it is for and how big it is.
- **The draft comes first.** The person sees the film first as a draft
  (`render --draft`, half size, 15 fps) on its review page and says yes
  before the final is rendered, for a new film and for an edit, under
  every `asks`. Only the person can skip it, in their own words.
- **Pure product.** The film shows the app: its screens, type, shapes and
  light. No people, presenters, faces, hands or characters, in generated
  media or anywhere else.
- **Only true claims.** Words on screen and in the voice come from what the
  app really does: its screens, its store listing, `app_reels/copy.md`. No
  invented numbers, testimonials or awards.
- **API keys come from the environment only.** Never write a key into a
  script, a spec, `reel.yaml`, a `.env` or a commit, and never print one.
- **Voices and licences.** Kokoro (`kokoro:<voice>`, the default) is free
  and fine to publish. Apple's `say:` voices are for drafts only: never
  deliver a final voiced with one, and say so when you use it. OpenAI
  voices must be disclosed to viewers. ElevenLabs' free plan is not for
  commercial use.

## Where it runs

The 3D phone is drawn with Flutter GPU. On a Mac, `render`, `stills`,
`export` and `repeat` of a `.reel` need **macOS 12 or newer with a Metal
GPU** (any Apple silicon Mac; a virtual machine without a GPU cannot draw
the phone), Apple's command line tools (`xcode-select --install`),
Flutter 3.47 or newer, and FFmpeg with libx264.

**Xcode is optional.** A film renders headless, in the runner Flutter
itself carries, with no Xcode build. Xcode builds the Mac app, which only
the editor (`edit`) and `--lane app` use. Never install Xcode for a film
alone; offer it only when the person wants the editor, or when a screen
cannot be drawn headless (`reference.md` → The build, the lock and the
watchdog).

**On Linux** a film renders the same way, headless, with Flutter 3.47 or
newer and FFmpeg with libx264 (`apt install ffmpeg`). The frames are drawn
on the CPU, graphics card or not (Flutter's runner carries its own software
GPU): the same film, much slower (in a Debian container
with no GPU, about 0.8 s a full-size frame: some 13 minutes of drawing for a
33-second film), so say so
before the first render and lean on stills and drafts. A machine with no
fonts draws text the app does not bundle blank: `apt install
fonts-roboto`. The editor (`edit`) and `--lane app` need a Mac.

**The browser lane works on a Mac too**, but there the headless lane on
the Mac's GPU is faster (Khumio's film: 32 against 55 ms a frame), so a
Mac takes it only when the person asks. **Off a Mac, render with `--lane
auto`.** It looks at the machine and
takes the fastest lane that works: headless Chrome on the GPU (the
browser lane, about ten times the CPU's speed) when Chrome is here,
really draws on a GPU and the app compiles for the web; Flutter's runner
on the CPU when not, saying which of the three is missing and what would
change it. `setup` says the same before anything is rendered
(`draws.lane`), and `lane: auto` in `app_reels/reel.yaml` keeps it. Tell
the person which lane their film takes and why, in a line. `--lane
browser` asks for the browser outright and stops when it cannot draw.
It needs the app to compile for the web, and only the part the film
reaches. A plugin with no web side (permissions, the camera, biometrics)
is not a blocker: it compiles, and the host stages its screens without it
(`dart run blaq_reel fakes`). What blocks is code a browser cannot
compile, such as a native database's `dart:ffi`. Stills are drawn there
too (`stills`, `render --draft --stills`), so once the person picks the
browser, write `lane: browser` (or `auto`) in `app_reels/reel.yaml`
(`init --lane browser` does it) and
every command of the film takes it: one build, the web one, and the
stills, draft and final drawn alike. Only `export` and `repeat` stay in
the headless lane. Make the app compile for the web (below) before the
first stills, since they need the web build too. The log's `drawing on the GPU: …` line says what
Chrome drew with; a `warning: Chrome is drawing on the CPU` means the lane
gains nothing there. It has been run on a Mac's GPU and, on the CPU, in a
Linux container: not yet on a Linux or Windows machine with a graphics
card, so say so before relying on its speed there.

**When the app does not compile for the web**, do this, in order:

1. **Read what blocks.** `dart run blaq_reel web-check --json` (a second
   or so, a few on a busy machine; `setup` runs it off a Mac as
   `draws.webCheck`, and `render --lane browser` runs it before a web
   build). Each blocker has the
   `file` and `line` of the app's own code where the film leaves for a
   package a browser cannot compile, what that line `imports`, the names
   the file `uses` from it with their lines, a `hint` when the package
   has a web side, and the whole `chain`.
2. **Ask the person, once, before touching the app.** The fix edits their
   code, so say it plainly: which file and line, that the change keeps
   their phone builds as they are (the code there moves into a file of
   its own, unchanged), and that it adds two small files. Say what uses
   the line when that is plain from the `chain` (only a constructor the
   tests and the film's host call, say): it tells the person how little
   is touched. For example:
   "Rendering in a browser needs one change to your app: `lib/data/
   store.dart` line 4 imports a native database a browser cannot compile.
   I would move that one use into its own file and add a web stand-in
   beside it. Your iOS and Android builds keep the code they have. Go
   ahead, or render without the browser?" Then say what the other way
   costs on this machine: on a Mac, the headless lane on the GPU, with no
   change to the app (and faster than the browser there); off a Mac, the
   CPU (`setup`'s `draws` says how long a film takes). On a no, render
   with `--lane headless`.
3. **Make the web path** as `reference.md` → Giving an import a web path
   shows: the native file (the lines that were there, behind one function
   or class), the web file (the same names; the package's own web side
   when the `hint` names one, else the names throwing `UnsupportedError`),
   and one conditional import in place of the blocked one. Change nothing
   else in the file. If the draft's log later shows that
   `UnsupportedError`, the film does call that part: replace it in the
   host with a fake.
4. **Check it, lightly.** The native side is the lines that were there,
   moved, so the app's own builds run the same code; the check is that it
   still compiles and still runs. Before the change, run `dart analyze`
   on the file and note its result. Find **one** test file that calls
   what the line gives (search `test/` for the names in `uses`, or for
   what calls them, and take the smallest file that does). A file, not a
   folder: a folder of database tests took over seven minutes in a trial.
   After the change: `dart run blaq_reel web-check` until it says the app
   compiles (a second blocker can sit behind the first); `dart analyze` on
   the three files, with no error or warning that was not there before;
   then that test file, **once**. If it passes, the native side works and
   there is nothing to compare. Only if it fails, run it on the file as it
   was (`git stash` the three files, run it, `git stash pop`) to see
   whether it failed before the change too. In one trial the run before
   the change compiled the app's tests from cold and cost four minutes
   that a passing run after it made pointless. Start it in the background
   and go on with the host and kit, then **wait for it to finish before
   the first `stills` or `render`**, never beside a build: a test and a
   build both take Flutter's startup lock, so whichever starts second
   waits for the other, and the two fight for memory. In one trial an
   8-second test run beside the web build took 13 minutes, and the build
   waited 8 of them. When no test calls it, say so to the person: the
   phone builds then rest on the analyzer alone.
   Then `render <film>.reel --lane browser --draft`. The render prints the
   app's `error:` lines as it goes and keeps them in `<out>/launch.txt`
   (the draft's folder: `app_reels/out/drafts/<film>/`, or `--out`).
5. **`Platform` lines.** `web-check` also lists the app's lines that read
   `dart:io`'s `Platform` (`Platform.isIOS`). They compile, and throw in
   a browser only if a screen in the film runs one: leave them unless
   the draft's `launch.txt` shows `Unsupported operation:
   Platform._operatingSystem`, then ask the same way and use
   `defaultTargetPlatform`.
6. **Tell the person what changed**: the three files, by name, and that
   their own builds take the native side as before.

On Windows, say so plainly at the start: a film cannot be rendered there
yet. What works is `init --no-mac`, writing a `.reel` and checking it with
`lsp --check`, and the older JSON reels (the `flutter test` renderer with a
2D phone, the browser studio, narration; see `reference.md` → Older JSON
reels). Offer those, or to finish the film on a Mac or Linux.

## The flow

Nine steps. Each ends in a check: do not go on until it passes. Tell the
person in a line what each step did, never more.

The flow is ordered so the person waits as little as possible, **except
for the plan**: step 5's plan of the film takes the time it needs, about
two to four minutes for a 30 s film and five to ten for a 60 s film of
many features, and is never hurried. It decides the film; every wait is
cut everywhere else.


- **The questions come first** (steps 2 and 4). The dependency, the
  doctor, `init` and the starter build (`build`) run in the background
  while round 1 is on screen; they do not depend on the answers.
- **Straight after the last answer** (step 5): the host and kit, their
  build started in the background, the script written while it builds,
  and checked (`review`). The starter build has been running since round
  1, so this build is a quick one.
- **Then a draft**: `render --draft --stills` draws the stills sheet first
  (about 20 s; you check it while the draft draws on) and then the whole
  film at half size, 15 fps, with its sound (about 30 s for a 60-second
  film). It writes the **review page**: the draft over a timeline of its
  scenes and sound, where the person pins a note to any moment and copies
  them all to you in one go. Fix your own faults before they see it.
- **Notes, then a new draft**: each note names its time and scene. Make
  the smallest edits, draw the draft again, and the page plays the new
  one with the last round's notes beside it to check against.
- **The final is rendered only after their yes** to a draft, whatever
  the brief's `asks` says, for a new film and for an edit. The only way
  past it is the person saying so in their own words ("skip the draft,
  just render").

**Work in parallel and in batches.** Start a long command (a build, a
render, `voice setup`) in the background and get on with the next thing.
Chain short ones in one shell call (`brief`, `review`, `stills
--changed`), and read the files you need together, not one at a time.

### 1. Install BlaqReel's skill

Follow `INSTALL.md` in the BlaqReel repository (in `~/.blaqreel` once
cloned), steps 1 to 4: check the machine (`check-machine.sh`, plain
shell, so it runs before Flutter or Dart are there: what is missing, its
size and how long it takes at the measured speed; ask before installing
any of it), check GitHub can be reached (the repository is public), clone
it to `~/.blaqreel`,
link this skill, and find the app's folder. **Stop there**: the brief
comes before the dependency.

**Check:** you can read this file from `~/.blaqreel/skill/blaq-reel/`,
and you know the app's folder.

### 2. Brief first: round 1

Before anything heavy (`voice setup`, any build), ask what the film is
for. Start step 3's dependency and doctor and step 4's `init && build`
in the background first, where your environment allows it, and ask round
1 while they run: they do not depend on the answers. Once `blaq_reel` is
in the app's `dev_dependencies` (step 3), the rest is one line, from the
app's folder (`flutter pub get` there resolves a whole pub workspace):

```bash
(flutter pub get && dart run blaq_reel setup --json > app_reels/setup.json; dart run blaq_reel init && dart run blaq_reel build) > app_reels/setup.log 2>&1 &
```

**The lane comes before that build**, since the starter build is the one
the film renders in. On a Mac leave it out: the headless lane is the
fastest there, so do not ask. Off a Mac write `init --lane auto` in that
line: `auto` draws in the browser on the GPU when it can and the runner
when not (the browser waits for the app to compile for the web: below).
If the person names a lane themselves, `init --lane <it>` (`headless`,
`browser`, `app`); later, `lane:` in `app_reels/reel.yaml`. A lane changed
after the starter build costs one build in the new lane, nothing more.

`setup --json` checks the machine and installs nothing (step 3 asks). Read the
log when the build ends (`The headless build is ready`). The answers go in **`app_reels/brief.md`**, each
with who chose it (make `app_reels/` for it; `init` keeps the file), and
they decide what gets built: only the features the brief names are
staged, and a film with no voice-over never runs `voice setup`.

**A brief is there already** (a later session, or a second film): read it
(`dart run blaq_reel brief` once the dependency is in, else the file) and
**do not ask again**. Say in one line what it holds ("30 s, vertical, Say
it and budgets, music only, steady") and go on. Ask again only what the
person says they want to change, and write the new answer over the old.

**How to ask.** In Claude Code, with its AskUserQuestion tool: up to 4
questions a call, 2 to 4 options each, a `header` of 12 characters or
fewer, `multiSelect` where several answers fit. The person can always type
their own answer instead ("Other"). In Codex, Cursor or another agent, ask
the same questions in one chat message: numbered, the options lettered,
and say they can reply like `1b 2a 3d 4a` or in their own words.

Every question follows these rules:

- **Its last option is "You decide"**, with a description that says what
  you would pick. So a question has three real choices at most.
- Mark the option you recommend with `(Recommended)` at the end of its
  label, and put it first (question 1 keeps the order below: the way out
  comes first).
- **Don't ask what the request already says.** "A 30-second vertical
  promo of sharing a wallet and Say it" answers the shape, the length and
  the features: write those as the person's and leave the questions out.
- **Nothing is built or rendered to ask a question.** Features are offered
  by name, never as previews.
- **Never ask about something the person cannot see.** A question picker
  shows a title and short options, nothing else, on every app. Drafted
  words, a list of beats, a script: those are seen in the draft, or
  written out in full in a plain message the person replies to. Never "Use
  the words above?" in a picker.

Round 1 is one call of four questions:

```
1  header "Decide"   How much do you want to decide?
   a  Decide everything for me               I choose from the app and its store listing. No more questions until the film is made.
   b  Ask me the key choices (Recommended)   Features, pace, look and the words; I decide the rest.
   c  Ask me everything                      Also the scene changes, titles, the end card, captions and the extras.
   d  You decide                             I'll ask just the key choices.
2  header "Shape"    Where will the video go?
   a  Vertical 9:16 (Recommended)            Reels, Shorts, TikTok, Stories.
   b  Wide 16:9                              YouTube, a website, a talk.
   c  Every shape                            9:16, then 16:9, square 1:1 and 4:5 from the same film.
   d  You decide                             9:16: most promos are watched on a phone.
3  header "Length"   How long should it be?
   a  About 30 s (Recommended)               Three or four features: the usual promo.
   b  About 15 s                             One or two features: a teaser.
   c  About 60 s                             A walkthrough of five or more.
   d  You decide                             30 s, or what the features need.
4  header "Sound"    Voice-over and music?
   a  Music only (Recommended)               Music, and a tick on each tap. Nothing to install.
   b  Voice and music                        A free voice (Kokoro) with captions, over music. Sets up about 170 MB in ~/.blaqreel once: 2 to 12 minutes.
   c  Neither                                A tick on each tap, nothing else.
   d  You decide                             Music only, unless the features need explaining.
```

A square film alone is a typed answer ("Other: square"); so is the
person's own music ("music only, app_reels/music/bed.m4a").

Write the answers to `app_reels/brief.md` straight away (the format is
`reference.md` → The brief): what the person picked as `(person)`, what
"You decide" left to you as the value you chose and `(agent)`. Name the
film too (`film`, a file name: `launch`), and write the sound effects as
`cues: taps (agent)`: a tick on each tap and nothing else. A whoosh on
every join and a rise on every lift read as noise; write `some` or `full`
only when the person asks for more (in "Other", or later), `none` when
they want none.

```markdown
# Brief: launch

## Round 1
- asks: key (person)
- film: launch (agent)
- shape: 9:16 (person)
- length: 30s (agent)
- sound: music only (person)
```

**"Decide everything for me"** (`asks: none`) means no round 2 and no
round 3. Choose every later answer yourself, write each `(agent)`, and
ask no more questions. One stop stays: **the draft**. The person
watches it on the review page and says yes before the final is rendered
(step 5); before that, at the stills you look and fix on your own (up to
three rounds), and after it you render and export, and show the film at
the hand-over, where the person can still give notes. The other stops are the ones the
rules require: a yes
before installing anything system-wide (the command line tools, Xcode,
FFmpeg, Homebrew packages, Python, whisper.cpp) or changing the global git
configuration, and,
only if something goes wrong, removing a render lock a killed run left.
Answers the person gave on round 1's other three questions still stand.

**No voice** (`sound: music only` or `none`): never run `voice setup`. It
saves 2 to 12 minutes and 170 MB, and `doctor` says the voice is not
needed.

**Check:** `app_reels/brief.md` holds `asks`, `shape`, `length` and
`sound`, each marked `(person)` or `(agent)`.

### 3. The dependency, the setup check and the doctor

Add `blaq_reel` as a git `dev_dependency` of the app, point pub at the
`~/.blaqreel` clone with an override in `pubspec_overrides.yaml` (kept
out of git), and run `flutter pub get` (from the workspace root in a pub
workspace): `INSTALL.md` step 5. Without the override pub downloads the
repository's whole history again, the longest wait of a first film on a
slow line.

**Check first, then ask, once.** Read `app_reels/setup.json` (from step
2's background line; else run `dart run blaq_reel setup --json`). Tell the
person in a few lines, before anything installs:

- how a film will draw here (`draws.says`), and roughly how long a
  30-second film and its draft take (`draws.film30sSeconds`,
  `draft30sSeconds`). On the CPU that is minutes: say so now;
- each missing item (`missing`): its name, what it is for, its download
  and disk size (`upTo`: at most);
- the totals and the wait (`totals`: MB, minutes, the measured Mbit/s).

Then ask one question: install them now? (Claude Code: the
AskUserQuestion picker, "Install (Recommended)" and "Not now"; any other
agent: in the chat.) On a yes, run `dart run blaq_reel setup --yes`. It
installs with the machine's own package manager. An item marked
`password` (`sudo apt-get`) does not run from your shell: give the person
its command to run themselves. One marked `window` (Apple's command line
tools) opens Apple's installer: the person finishes it, then run `setup`
again. With nothing missing, there is nothing to ask: say in one line how
a film draws here and go on. When `draws.on` is `none` (Windows, or a Mac
with no Metal GPU), say plainly that a film cannot render on this machine
(below).

```bash
dart run blaq_reel brief           # the brief, checked, and what it means for the film
dart run blaq_reel doctor          # --json gives ok, platform, and each check's id, ok, required, fix
```

`brief` prints each answer with who chose it, then what it means: the
frame size, the other shapes to export, whether a voice is needed, the
music, the pace in seconds. It exits 1 on a ✗ line: put it right.

In the doctor's report, each ✗ line (required, missing) has its fix under
it. Fix what it says. A ○ line is optional or made later by itself (the
build): leave it. Xcode's lines are under "The Mac app" and are ○ when it
is missing: leave those too, unless the person wants the editor. Before
`init`, the lines about `app_reels/` and the editor package are expected
to fail.
Anything system-wide is installed by `setup --yes` after the person's
yes, never before. A fix that needs
`sudo` (Xcode's licence and first launch, on a Mac that has Xcode:
`sudo xcodebuild -license accept && sudo xcodebuild -runFirstLaunch`):
ask the person to run it themselves.

With the brief's sound `music only` or `none`, "Narration" is one ✓ line:
not needed. With a voice, Python and the Kokoro voice are required lines:
**start `dart run blaq_reel voice setup` now**, in the background where
your environment allows it (it touches only `~/.blaqreel`, so it runs
safely beside `init` and the host), and check it has ended before the
first `stills`. The person's "Voice and music" was their yes to it; a
missing Python is a system-wide install, so that one still needs a yes.

**Check:** `dart run blaq_reel --help` lists `brief`, `doctor`, `init`,
`render`, `stills`, `export` and `edit` (a film's commands are grouped
under "Films"; the older JSON reels' under their own heading), `brief`
exits 0, and every required line in "Rendering a film on this Mac" (on
Linux, "Rendering a film on Linux") and "This machine" has a ✓.

### 4. Init, then rounds 2 and 3

```bash
dart run blaq_reel init && dart run blaq_reel build   # in the background, during round 1
```

`build` makes the build the film renders in, of the starter (the headless
build: about a minute and a half the first time, nothing else), so the
build after the host and kit is a quick incremental one.
`init` writes `app_reels/`: the host (`host.dart`), the kit (`kit.dart`),
`reel.yaml`, a guide, the older renderer's files, and on a Mac or Linux:

- `app_reels/editor/`, a small package of its own with its own macOS
  target and Flutter GPU on. It depends on the app by path and on
  `blaq_reel`. The app's assets and fonts are listed there again through
  links, so they keep their names.
- `app_reels/editor_main.dart`, the launcher. It names no film: `dart run
  blaq_reel edit <film.reel>` opens any one.
- `app_reels/shots/first.reel`, a five-second starter: the kit's first
  screen on the 3D phone, the camera easing round it.
- `app_reels/blaq_reel` (and `blaq_reel.cmd` for Windows), a launcher for
  the command line: `app_reels/blaq_reel <command> …` takes the same
  commands and arguments as `dart run blaq_reel` and starts in about
  0.2 s instead of 1.5 to 2.5 s (`dart run` compiles BlaqReel again on
  every call). It runs what `dart run` compiled last time while nothing
  it is made from has changed, and hands over to `dart run` otherwise.
  **Use it for every command after `init`**: a film takes dozens.

It adds `app_reels/out/` and `app_reels/sound/` to the app's `.gitignore`,
and runs `flutter pub get` in the editor package. Running it again changes
nothing that is there and adds what is missing; it never touches
`brief.md`.

Tell the person, in one line: *"BlaqReel added `app_reels/` (the host, the
kit, the scripts, and a small Mac editor package of its own); your
`lib/`, your platforms and your pubspec are untouched, apart from the dev
dependency."*

What init read is printed: the state management, whether the app draws
with `package:material_ui`, the theme it found, the colours (a colour
marked `(guessed)` was not named in the source: check it in `reel.yaml`),
and the files where the app's tests already draw its screens with fakes
and demo data (a test harness, a fakes file, a store-screenshot set-up):
the host is written from those in step 5.
Its "Next:" lines are this skill's steps 5 to 9.

#### Round 2: what the film shows and how it looks

Skip it under `asks: none`: choose the answers yourself and write them
`(agent)`.

1. **Find the features.** `dart run blaq_reel brief --features` lists the
   app's screens by area (its folder under `lib/features/` or the like),
   each with a kit id, a name in plain words, the first line of its doc
   comment, its widget and its route, plus the sheets and dialogs
   `app_reels/inventory.json` names if there is one; signing in, the
   splash and settings come last. It reads the source only: nothing is
   built. Read the router and the screens it names where a line is thin,
   and the app's store listing or copy (its README, `fastlane/metadata/`,
   `app_shots/`) to know what the app is for.
2. **Ask one multi-select question an area**, up to four areas a call:
   the three features of that area that best show what the app is for,
   each a plain-words name and one line saying what a person does there,
   and "You decide". Mark the ones you would choose `(Recommended)`.
   Leave out signing in, the splash and settings unless the person asks.
   More than three in an area, or more than four areas: offer the best,
   and the person can name any other in "Other". Areas of one or two
   features go together, three features a question (header "Features").

   ```
   header "Capture"   Which of these should the film show?   (multiSelect)
     a  Say it (Recommended)   Speak an expense and it's written down.
     b  Scan                   Photograph a receipt and its lines are read.
     c  Keypad                 Type an amount on a big keypad.
     d  You decide             The ones that best show what the app is for.
   ```

   "You decide" picked beside features means those, and any you would
   add. Keep the total to what the length holds at the pace (`brief` says
   about how many scenes). Write `features` as the kit ids, in the film's
   order.

   **More features than scenes** (a person picks everything): do not cut
   their picks and do not cram a scene each. Make a beat of each area, its
   features together, with the techniques made for several things at once
   (`TECHNIQUES.md`: phones side by side or rising in turn under a swap,
   cards converging on a hub, cards fanning up, screens bursting out of one,
   a hand-off between two phones), and write that under `## Notes` in the
   brief. Twelve features in 30 s at a steady pace is four beats of three.
3. **Ask how it looks**, one call:

   ```
   header "Style"     What should carry the film?
     a  Words-led launch (Recommended)   Words lead about half the beats; the app between them.
     b  Device showcase        Mostly the phone: lifts, marks, the camera into the screen.
     c  Component story        Pieces of the app on their own most of the film.
     d  You decide             A mix, chosen beat by beat.
   header "Pace"      How should it move?
     a  Steady (Recommended)   Even and clear: a scene every 6 to 8 s.
     b  Calm                   Long holds, slow lifts: a scene every 8 to 12 s.
     c  Punchy                 Quick holds, fast changes: a scene every 3 to 5 s.
     d  You decide             Steady; punchy for a 15 s film.
   header "Look"      What should the film stand on?   (Other: Butter, Cool grey, Mint, Sky, Blush, Orange, or a picture)
     a  The app's colours (Recommended)   A soft gradient of the app's own page colour.
     b  Paper                  Warm off-white: quiet, the screens lead.
     c  Night                  Near-black: the phone glows. Best for a dark app.
     d  You decide             The app's colours.
   header "Reference" Is there a film whose movement you want this one to have?
     a  No (Recommended)       The camera, the scene changes and the timing are mine to choose.
     b  Yes                    Give its file or link in Other: it sets how the film moves.
     c  You decide             No reference.
   ```

   **Then where the music comes from**, when the brief's sound has music
   and the person has not said already ("use royalty-free music", a
   file's path), one call:

   ```
   header "Music"     Where should the music come from?
     a  Find a free track (Recommended)   One that is free to use in an ad, no credit needed, at the film's pace. You hear it in the draft.
     b  I have a file          Type its path in Other: a track you have the right to use.
     c  A placeholder for now  A soft pad to swap later.
     d  You decide             A free track, found for it.
   ```

   Write `music: find`, the path, or `pad`. Leave out "Find a free track"
   when you cannot search and download from the web, and say why. Under
   `asks: none`: `find` when you can, else `pad`.

   Write the style as `style: words-led launch`, `device showcase`,
   `component story`, `walkthrough` (a person may ask for a plain tour of
   the app in "Other") or `mixed` for "You decide". It sets the mix of
   beats only (`TECHNIQUES.md` → How to choose); the pace sets the timing.

   A reference goes in the brief as `reference: <file or link>`. Keep a
   file in `app_reels/reference/`. Look at the **whole** film before
   writing, even when the person names one scene of it: frames three a
   second (`ffmpeg -i <film> -vf fps=3,scale=270:-1,tile=10x10
   app_reels/out/reference.png`), or the person's words for it if it is a
   link you cannot open. Write one note under `## Notes` in the brief:

   ```
   - reference motion: 17 beats of about 2 s, 0 hard cuts, words alone 17 %, parts alone 27 %, phones 19 %, hand-offs: one object becomes the next, blur between; ground: alive throughout
   ```

   Plan to those numbers and match how it moves, not what it shows. A scene
   the person names is a set-piece inside that film, not the film.
   (`brief` warns while a reference has no `reference motion:` note.)

   Under `asks: all`, add to that call:

   ```
   header "Changes"   How should one moment lead to the next?
     a  Carry (Recommended)    Each moment grows out of the last: a card becomes the next, words hold a piece of the app. Slides only between acts.
     b  Push                   The next screen slides in, one way all film.
     c  Crossfade              One phone; its screen dissolves into the next.
     d  You decide             Carry.
   header "Captions"  Show the voice's words?   (only with a voice)
     a  On (Recommended)       The words, each lit as it is said.
     b  Off                    The voice alone; a cleaner frame.
     c  You decide             On: most people watch with the sound off.
   ```

   and one more call:

   ```
   header "Words"     How should words appear on screen?
     a  Words lead (Recommended)   Short lines as beats of their own, alone or holding a piece of the app.
     b  One big title          A headline over the opening, then the app.
     c  No words               Just the app (and the voice, if any).
     d  You decide             Words lead: a few lines, never one over every scene.
   header "End card"  How should it end?
     a  Name and address (Recommended)   The app's name and website, held 2 s.
     b  Home screen            Pull back to the phone on the app's home.
     c  No end card            End on the last feature.
     d  You decide             The name and address when the kit has a url, else the name.
   header "Extras"    Anything to export besides the film?   (multiSelect)
     a  Clips per scene        One file a scene, for a video editor.
     b  See-through film       The film with no background (ProRes 4444).
     c  Separate layers        Ground, phone, app and words, each apart.
     d  You decide             None: the film in its shapes.
   ```

   Under `asks: key`, write `titles: words lead (agent)` and `joins:
   carry (agent)`, choose the end card and extras yourself, `(agent)`, and
   captions `on` only when there is a voice (with none, leave `captions`
   out).

#### Round 3: the words

First write `app_reels/copy.md`: what the app does, in its own words,
from its store listing, README and screens. Draft the words **after the
plan** (step 5, item 4), from its rows: the title and the lines the beats
need, in the film's order, as `line 1`, `line 2`, …: four to eight for
60 s (with a voice, the voice lines). Each is a few words in the viewer's
terms ("Is the line up?"), not a feature's name. **Never one line per
feature**: a line over every scene puts a caption over a phone the whole
film. Only what the app really does.

**The words are never asked about in a question picker.** A picker shows
a question's title and options, not the words, so the person is asked to
approve words they cannot see. Instead:

- `asks: none` and `asks: key`: no question. Write the words into the
  brief `(agent)` and the film; the person reads every one in the draft
  (step 5: on screen and as captions, in place) and changes them with a
  note.
- `asks: all`: once the plan is written (step 5, item 4), one plain
  message, not a picker: the idea in a sentence, then the title and each
  line, numbered in the film's order, written out in full, ending "Reply
  OK, or tell me what to change." Wait for the reply. Make the changes,
  show the new words once, and go on.

Write `title` and each `line <n>` to the brief, `(person)` for what they
approved, `(agent)` for what you chose. (An older brief's `line <scene>`
still reads.)

**Check:** `dart run blaq_reel brief` exits 0 and lists the features;
`app_reels/editor/pubspec.yaml` and `app_reels/shots/first.reel` exist.
Read any line init printed with `!`: they are things to do (most often
the app's own test fakes and demo data, to write the host from).

### 5. The screens, then the script while they build, then the draft

**The person watches a draft of the film a few minutes after their last
answer.** Two pieces of
writing stand between them and the film: the host and kit (the app's
screens with fakes and seams) and the script. Write the host and kit
first and start their build, then write the script while it builds. The
starter build (`init && build`, step 4) is already done by then, so this
build is an incremental one (one to two minutes). Write both yourself: a
second agent starts with none of what you have read, and in a timed run
it took three times as long over the host and kit.

1. **Name the seams first**, in one line for yourself: one per thing the
   film makes the app do with data (`speech` for words heard, `amount` for
   a keypad, `ask` for a question), so the script and the host agree.
2. **The host and the kit** (below). First, in one call, ask for what
   staging the brief's screens takes:

   ```bash
   dart run blaq_reel screens --kit <id> <id> …   # the brief's feature ids: invite-partner join-request budgets
   ```

   Each id names one screen (its best match). For each it prints its
   constructor, the providers it and its widgets read (with their types),
   the override lists the app's tests share (`appOverrides(…)`) and which
   reads they fake, where the tests fake the others (copy those lines,
   and the fixtures they use), the words on it (what a `tap` or a mark can
   name), the dialogs it can open, the constructors of the types, and
   **its parts**: the widgets a `part`, `alone`, `becomes` or `[part-n]`
   can name, in source order (`#n` counts them on the screen as drawn:
   check it on the first sheet).
   Then **a kit to start from**: the imports and the `screens:` map, each
   screen under its id, with a `ProviderScope` that names (in one
   comment) what the shared lists leave: the providers at the root of it
   (a clock, a store, a platform), not the ones worked out from them. Most
   need nothing: fake one only if a still shows it failing. A `// KEEP SHUT:` line names a dialog the
   screen opens over the film on its own unless a condition holds, and
   the provider to fake so it does (the same consent dialog cost three
   timed runs a fix round): fake it before anything else. Put the shared lists in the host's
   `ProviderScope`, paste the map into init's kit, and fill what it marks.
   Read the files `init` printed (`! the app's tests already draw screens
   with fakes …`) in the same turn, open a screen's own file only for what
   that left unclear, and write the host, the kit and the seams in one go. Don't run `dart analyze` on them
   (cold, on a busy Mac, it ran past two minutes with no answer): the
   build compiles them and prints any error with its file and line. Then
   **start the build in the
   background**:

   ```bash
   dart run blaq_reel build   # incremental after the starter build: about half a minute
   ```

   and leave the Dart in `app_reels/` alone until it is done (BlaqReel
   builds again when a source changed while a build ran). If the starter
   build is still running, this one waits for it and builds only what it
   left out: never stop a running build. Write the music and the script
   (items 3 and 4) meanwhile.
3. **Get the music** the brief names: `find`, a free track (`reference.md`
   → Finding music: commercial use, its own licence page, a tempo for the
   pace, an entry in `app_reels/music/CREDITS.md`); a path, the person's
   file copied into `app_reels/music/`; `pad`, `dart run blaq_reel sfx
   --pad <length + 1>`.
4. **Plan the film, then write it.** Give this the time it needs (two to
   four minutes for a 30 s film, five to ten for 60 s of many features):
   it decides the film, and nothing else in the flow is worth more time.
   Read `TECHNIQUES.md` → Variety and the two worked examples first, and
   the parts `screens` listed (item 2): component beats are planned from
   that list, never guessed. Write the plan as remarks at the top of the
   script:

   ```
   // Idea: <what the film says, in one sentence>
   // Hook: <what the first 1.5 s shows, moving by 0.5 s>
   // Thread: <the one thing that travels through: an object, a word, a colour>
   // Act 1 "<name>" 0–15s: <features> · ground <pattern>
   //   0.0  words  "Is the line up?"         → the words hold the speed card
   //   1.8  part   the speed card, alone     → becomes the result
   ```

   **Features are the film's material, not its scenes.** Group them into
   the acts `brief` names (one or two for 30 s, three or four for 60 s);
   each act is one take (one `scene`), and a feature gets one to three
   beats inside it. A set-piece (a recipe, a scene the person names) may
   be a take of its own inside an act, joined to the next by a join that
   carries (a `blur`, an `iris`). Write one row a beat: its time, its subject (words,
   part, phone, phones, screen, mark), what the app does, and **what it
   hands to the next beat**. A hand-on is one of these:
   - a part that `becomes` the next, or a `morph`;
   - words that hold a part (`[part-0]`), or words replaced by words in
     place;
   - a part `alone … until` its phone comes back;
   - the camera `into` a part or the screen, or `out of` it;
   - `flows into`, `dock into`, `appear from`, or a ribbon `into` a bar;
   - `iris through` or `wipe … from` a part;
   - a blur hand-over (`blur out` into `blur in`, or a `blur` join);
   - the same phone staying while its screen changes, or turning over
     into another.

   Use at least three kinds of hand-on, none for more than a third of
   the changes. A row that hands on nothing is a join: keep joins for the
   change of act and the drop of the music.

   **Give each act its own shape**, so the film is not one move repeated:
   - a **words-led chain**: words alone carry the idea, a part held in a
     sentence goes on alone and becomes the next (`TECHNIQUES.md`'s first
     example);
   - a **device-led act**: phones turned apart as scenery, a screen laid
     back with no phone, the camera flying between them, a pull-back and
     a push into a part (its second example);
   - a **held moment**: one result holds 3 to 5 s while the camera moves
     round it or the app keeps acting on it (a count running, a list
     filling), the music given room.

   **Order the acts by the story**, what the viewer needs first, not by
   the brief's list of features. Choose each join between acts from what
   ends the act (a card that can open the next, words that can wipe it
   away); the examples' joins are theirs, not a set to reuse. End on the
   idea's payoff, and let the mark come out of that. Notes the person gave
   on earlier films (the brief's `## Notes`) are rules for this one.

   No two acts running take the same shape. Inside each act, one beat is
   held (3 to 5 s) and one run of two or three beats is quick (under
   1.2 s each): even beats read as a metronome. **No move more than twice
   a film**: a move is how a subject enters, what it does and how it hands
   on (a part lifting, going alone to the centre and growing is one move;
   a third time it is a formula). The examples show a method; take their
   hand-ons, not their order. Open on what the film is about: a question
   is one hook among several (the app at work, a number, the result
   first), not the default. Then draft the words (round 3)
   from the rows, then write the script under the plan (step 6 says how,
   and its list of the first sheet's usual faults: write them out before
   they happen). Name the screens by the brief's feature ids and the seams
   by the names from item 1. `review` reads the plan: it fails a script
   with no `// Idea:` or `// Act` remark.
5. **Check the script:**

   ```bash
   dart run blaq_reel review app_reels/shots/<film>.reel
   ```

   It reads the script in a moment (nothing is built or launched), writes
   the film's review page (`app_reels/out/review/<film>.html`; it has no
   video until the first draft), prints the film's shape in one line
   (`Shape: 28 beats of 2.1 s · words or parts alone 41 % · a phone 30 % ·
   words over a phone 8 % · 19 of 27 changes carry · …`) and checks it.
   It exits 1 while anything is left to fix:
   - **fix, the plan**: no `// Idea:` or `// Act` remark at the top.
   - **fix, the shape**: beats longer on average than the pace allows
     (2.5 s punchy, 4 s steady, 6 s calm); a phone the subject 75 % of the
     film or more (not for a device showcase or a walkthrough); words over
     a phone 55 % or more; fewer than 60 % of the changes carrying; a
     phone holding still more than 1.5 s with the camera still; a moving
     ground whose colours are under 15 L* apart.
   - **fix, the frame**: typing with no field (seam) to land in, a scroll
     up past the top, words over the phone's screen or off the frame, the
     phone out of the frame (a phone faded out is not checked), in any
     shape.
   - **look**: the house reference's shares (a phone the subject over
     35 %, words over a phone over 10 %, words and parts alone under
     35 %), more whole-frame joins than one per 8 s, under 70 % of the
     film on a moving ground, beats all about the same length, the same
     move more than twice (a part going alone and growing), one technique
     more than four times (a part alone, the camera into a part, …), a phone
     left small, and a stretch a phone
     leads where nothing happens in the app (give it the feature
     happening). A shot is a stretch between the camera's keys (one under
     1.2 s joins the next), so a camera key before a scene's first action
     makes a shot of its own: key the camera at or after the action, or
     let the move run on into it.

   A fix in the shape is answered in the plan first, then in the script:
   split a long beat, give words a beat of their own, carry a change,
   key a parked phone to keep moving. Never answer one by trimming the
   check's numbers (a 0.1 s flicker of words is not a beat).

   The check is yours: it is printed for you and never shown on the page.
6. **Draw the draft, its stills first** (the build is done by then):

   ```bash
   dart run blaq_reel render app_reels/shots/<film>.reel --draft --stills   # the sheet in about 20 s, then the draft: about 30 s for a 60-second film
   ```

   `--stills` draws the sheet `stills --also actions` would: four moments
   a scene, and each of the app's actions at the moment it shows best
   (just into a tap, the end of typing), worked out from the script. Look
   at the sheet while the draft draws on, and fix what fails without
   asking (step 7's checks, **every word on every still read for a real
   company's name**): a part that matches no widget, a screen that never
   settles, words over the app, a press that lands wrong. A frame that
   never settles says which platform channel it waits on (`… unanswered
   (on <channel>)`): a plugin the host should fake (`dart run blaq_reel
   fakes` has stand-ins for the common ones). On a fault, stop the
   draft first if it is still running, fix, and draw it again:

   ```bash
   dart run blaq_reel render app_reels/shots/<film>.reel --draft --cancel   # stops it, its app and its lock, in a second or two
   ```

   At most three rounds of your own. When the draft is done the command
   writes the review page again (`review: … (it plays the draft: show it
   to the person)`).
7. **Show the person the review page at once** (its path, or `review
   <film>.reel --open`), in at most three lines: what the film is in one
   sentence, the link, and "Play it and pin a note wherever something
   should change, then press Copy notes and paste them here. Or say yes."
   Never list the beats in the message: the film shows them. When the
   person watches on an iPad or a phone (or says they are away from the
   Mac), serve the page instead of giving its path, and leave it running
   in the background for the whole review:

   ```bash
   dart run blaq_reel review app_reels/shots/<film>.reel --serve   # prints a link for each network; the Tailscale one first
   ```

   Give them the first link it prints. It serves only `app_reels/`, with
   the byte ranges Safari needs to play the draft; a plain file server
   loads the page but never plays the film. After each new draft, say
   "reload the page"; the link stays the same.

   The page plays the draft on a stage (16:9 on a wide screen, so a film
   of any shape plays whole; 9:16, 4:5 and 1:1 beside it) over one
   timeline: a strip of the film's frames cut into its scenes, the
   sound's waveform under it, and a pin for each note. The person pauses
   anywhere (or steps a frame at a time) and writes a line, pinned to
   that moment; or comments on the frame (a spot or a box over what they
   mean, at that moment); or clips a stretch (between a green and a red
   handle on the strip) for a note on all of it. A box takes notes about the whole film,
   each added with Enter. **Copy notes** gives you every note in one numbered
   block, each with its time (or stretch), its scene, how far into it,
   and where on the frame:

   ```
   Notes on the draft of together.reel (rendered 12 Nov, 14:03); places are shares of the 1080×1920 frame from its top left:
   1. 0:09.4 (request, 2.4 s in): hold the request screen half a second longer
   2. 0:23.6 (scan, 1.4 s in), a box on the frame from x 12% y 40% to x 88% y 52%: the pill covers the amount
   3. 0:31.0–0:36.5 (goals, 0.5 s in to goals, 6.0 s in): this stretch drags
   - The whole film: more energy in the music
   To see each moment as it was marked, save these notes to a file and run: dart run blaq_reel review app_reels/shots/together.reel --notes <file>
   ```
8. **See each note, then turn it into the smallest `.reel` edit.** Save
   the block to a file and run `review <film>.reel --notes <file>`: it
   draws each note's moment from the draft the page plays, with its spot
   or box marked in orange (a stretch as its first, middle and last
   frames side by side), into `app_reels/out/review/<film>-notes/`, and
   prints each one's path. Look at every one before you edit. The scene
   and the seconds into it name the lines to change: the scene's keys,
   actions and words at about that time; the spot or box names the
   layer. Make every edit for the round at once,
   then `review` (the check) and `render --draft --stills` again: unchanged
   stills are kept, and the page plays the new draft, with the last
   round's notes listed under the new ones (and grey pins on the
   timeline) so the person can check each was answered. A note that needs
   the host or the kit changed: read the code that draws that state
   first, and make every host and kit change for the round at once (each
   change is a rebuild). Repeat until they say yes.
9. **After the yes, render the final** (step 8): full size, the film's
   rate, motion blur if its `export` asks for it. Run `render --draft`
   again first only if the script changed since the draft they approved.

This stop holds under every `asks`, `none` included: wait for their yes
to a draft. Go on without it only when the person has said in their own
words to skip the draft.

The older storyboard (`storyboard <film>.reel`: a page of panels with a
sketch of each shot, played in the browser from the script before
anything is built) is still there for a person who asks for a plan on
paper first. It is not a step of the flow.

**The host and the kit**

**The host** (`app_reels/host.dart`) draws any screen the way the app
does, with **no backend**: its theme, its fonts, the providers that would
reach a server, a database or a platform plugin replaced by fakes with
demo data. Base it on the app's own widget tests, golden tests or
store-screenshot set-up: they already do this. For the plugins themselves,
run `dart run blaq_reel fakes`: it lists the app's plugins and writes
`app_reels/fakes.dart` with stand-ins for the common ones (permissions
granted, online, biometrics passing, preferences in memory); import it in
the host and call `reelFakes()` in `prepare`. Change an answer there to
stage another state (a permission denied). A plugin it lists with no
stand-in needs what calls it replaced in the host. It must put screens on
`Material(type: MaterialType.transparency)`. `init` writes it that way, with
the app's theme when it finds one (`AppTheme.light`, or main.dart's
`ThemeData(…)`), and for an app that draws with `package:material_ui`, with
material_ui's `MaterialApp` and `Material` inside its
`MaterialUiCompatibilityBridge` (never `package:flutter/material.dart`
there), and its theme through `steadyInk(…)` so a tap's ink repeats from
one render to the next. What is left to you is the fakes and demo data.

- **`prepare`** runs once before anything is drawn in a render (either
  lane), where there is no test. `ready` and `settle` take a `WidgetTester`, so they
  run only in the older `flutter test` renderer. Whatever the screens need
  first (fonts loaded at run time, pictures put in the image cache, a gate
  the test harness opens) goes in `prepare`. If the app's screenshot
  harness only opens inside a test, write a test-free version of its
  set-up for `prepare`.
- Fonts the app's pubspec declares load by themselves in a render.
- The first `init` already added the test packages the app's fakes use
  (`flutter_test`, `mocktail`). If the host imports another of the app's
  dev dependencies, run `dart run blaq_reel init` again: it adds it to the
  editor package.

**The kit** (`app_reels/kit.dart`):

- `screens`: **only the screens the brief names**, by id, each with a label
  the person recognises and the demo state it needs (a nested
  `ProviderScope` with its overrides, a fixture id). Choose the moment
  where the feature's result shows (a code already made, a sentence already
  heard), unless the film shows it being made. Demo data that only one
  screen needs stays with that screen. The brief's `features` are kit
  ids (`brief --features` gave them): stage each under that id, in the
  brief's order, and nothing else.
- `type`: the app's faces, `ReelType(headline: ReelFace(…), body:
  ReelFace(…))`, so titles and captions are set in the app's type (else
  BlaqReel's bundled Anton).
- `palette`: the app's real colour tokens, `ReelPalette.fromTokens(page:,
  card:, ink:, inkSoft:, accent:, onAccent:)`, or
  `ReelPalette.fromTheme(theme)` for a `package:flutter` `ThemeData`. A
  material_ui theme is another class, which `fromTheme` does not take:
  pass its colours to `fromTokens` (init writes it so).
- `statusBar`: a widget drawn over the top of each screen (the time,
  signal and battery), when the app's screens leave that strip empty.
- `logos` and `url`, when the app has a mark and a website; `icons`, the
  app's own icons by name, when the film draws one (`icon spark`).
- `statusBar`: leave it out and BlaqReel draws a phone's status bar (9:41,
  the island, signal, Wi-Fi, battery) in near-black over each screen's top
  inset. Over a dark app, `statusBar: const ReelStatusBar(color:
  Color(0xFFFFFFFF))`; the app's own widget if it has one; `const
  SizedBox()` for none.

`app_reels/copy.md` (written in round 3) holds what the app does, in its
own words: every word on screen comes from it or from the brief.

The first build takes **two to four minutes** on a quiet Mac (more on a
busy one); `init && build` starts it during the questions, so the build
after the host and kit is an incremental one, one to two minutes. Later runs
reuse the build, and the render app stays up out of sight for 10 minutes
after each `stills`, so the next one skips its start. If a screen comes
out blank, red or in the wrong fonts on the film's first sheet, see
`reference.md` → When it goes wrong.

**Check (before the person sees the draft):** `doctor` exits 0, and the
film's first sheet shows the app's real screens on the phone, in its own
fonts and theme, with data, not an error or a blank.

### 6. Write the film

Everything the film needs is in the brief (`dart run blaq_reel brief`
prints what each answer means). If something is still open, such as a
feature the brief names that no screen draws, decide it yourself under
`asks: none`; otherwise ask that one thing, in the same shape as the
rounds, and write the answer to the brief.

| The brief says | In the film |
| --- | --- |
| `shape` | The first shape is the film's `size` (9:16 `1080×1920`, 16:9 `1920×1080`, 1:1 `1080×1080`, 4:5 `1080×1350`); each other one a `format` line under `export`, with `output film`. |
| `length` and `pace` | Beats inside takes. A beat is one subject (words, a part, a phone, phones, a flat screen, the mark) and lasts 1.5 to 2.5 s at punchy, 2.5 to 4 s at steady, 4 to 6 s at calm. A take is one scene and one act, and holds three to eight beats. `brief` prints both counts: a 60 s punchy film is about 30 beats in 4 acts. |
| `features` | The film's material, not its scenes. Group them into the acts `brief` names; a feature gets one to three beats inside its act's take, showing the feature happening through the app's seams (below), never a scene of its own. With more features than the beats hold, show the area (phones as scenery, cards fanning, screens bursting out of one), not each screen. |
| `look` | `app colours`: a moving ground in the app's palette (`drift`, `mesh`, `silk` or `aurora`), the page colour as its base and the accent among its moving colours, at least 15 L* apart (`review` checks it), a new ground at each act where it helps. A named ground: its colours, moving. `studio`, `set` and `stage` are lit, not coloured: fine as they are. `image "<path>"`: that picture. A plain colour only for one beat over a busy screen. |
| `joins` | `carry` (the default): every change of subject grows out of what is on screen (step 5's hand-ons); a whole-frame join (`push`, `whip`, `zoom-through`, `cut`, `rings`, `pour`) only between acts, three a film at most, of two kinds at most. A kind by name (`push left`, `crossfade`, `morph`) is that join between acts, with carries inside them. A person's own `varied` is kept: a different join between acts. |
| `sound` | `voice and music`: `music` and a `voice` line a scene. `music only`: `music` and cues. `voice only`: the voice and cues. `none`: cues only. |
| `music` | `find`: the free track you found (step 5), its licence in `app_reels/music/CREDITS.md`. Left out or `pad`: `dart run blaq_reel sfx --pad <length + 1>` and say it is a placeholder. A path: that file, kept in `app_reels/music/`. |
| `title`, `line <n>` | The film's `title`, and the lines in the film's order: each a `voice` line, or (with no voice) words as a beat of their own, word for word. |
| `titles` | `words lead` (the default): the title, then the lines as beats of their own: alone in the frame's middle, large, while the phone is hidden or not yet in, or holding a part between them (`text "Share [part-0] one code."`). Over a phone that is the subject, words are a label of 1.5 s at most. `one title`: the title over the opening only. `none`: no words but the captions. A person's own `words each scene` is kept: a short line over each act. |
| `captions` | `off`: `captions off` under each `voice`. |
| `end card` | `name and address`: a last scene of 2 s with the app's name and the kit's `url` as `text`, the phone hidden. `home screen`: a last scene pulling back from the home screen with the name. `none`: end on the last feature. |
| `extras` | `clips`: `output clips handles 1s`. `alpha`: `output alpha prores`. `layers`: `output layers ground phone app text`. |
| `reference` | How the film moves: its camera, its scene changes and its holds follow the notes you took from it, over `MOTION.md`'s defaults. |
| `style` | The mix of beats: how many are the phone, words leading, or pieces of the app alone, and the techniques it leans on (`TECHNIQUES.md` → How to choose). |

**Choose how each beat looks** (the plan's rows, step 5 item 4). Give
each beat the technique from `TECHNIQUES.md` that shows its action best,
keeping to the style's mix and the variety rules: vary the subject, not
the trim; keep one reveal language; carry, don't join; nothing parks; one
dolly zoom and one celebration a film at most. A technique that explains
nothing the app did is cut. `dart run blaq_reel review <film>` measures
the film the plan made (step 5, item 5).

Write `app_reels/shots/<film>.reel`, the plan at its top. A sketch, the
first act of `TECHNIQUES.md`'s words-led example (the full grammar is
`docs/scene-script.md`; `reference.md` has the lines in brief):

```
// Idea: money you share: someone asks to join, you let them in, and you save for it together.
// Hook: "Money, together." arriving word by word on a dark moving ground, moving by 0.1 s.
// Thread: one shape that keeps changing: their initial, the request, the wallet's balance, the goal, the mark.
// Act 1 "the request" 0–7.6s: join-request · ground silk
//   0.1  words  "Money, together."                 → it blurs out as the next line rises in its place
//   1.8  words  "[who] wants to join."             → the initial held in the line goes on alone
//   3.4  part   the initial, alone, growing        → becomes the request card
//   4.2  part   the code they used; "You let them in." → the iris opens out of the card
// Act 2 "the wallet" 6.8–16s: wallet-detail, goals · ground drift
//   6.8  phone  the shared wallet, turning         → the lens racks onto its balance; it lifts and goes alone
//   8.4  part   the balance card, alone            → turns over to the goal, as flip
//  10.0  part   the goal card; "Save for it together." → the mark grows out of the card
//  12.8  mark   the mark and the name              → (the end)
film "launch"
  size 1080×1920
  fps 30

  music "app_reels/music/bed.m4a"
    fade in 1.2s

  export
    format 9:16
    format 16:9
    output film

  scene "the request" 7.6s
    ground silk #0E0F11 #1B1D22 #FFD97A #B07D00 #3B3F4A speed 0.7 grain 20%
    camera
      at 0s turn -8° tilt 4° distance 24 fov 35° aim x 0 aim y 0 ease cinematic
      at 7.6s turn 10° tilt 8° distance 21 fov 35° aim x 0 aim y 0 ease cinematic
    phone join-request
      hidden
      part AppCard
        id request
        kind card
        alone at 4.2s for 0s place centre
        at 4.2s scale 200%
        at 5.2s move 0 0 0
        at 7.6s move 0 -20 160 ease cinematic
      part AppAvatar
        id who
        kind photo
        lift at 1.8s
        alone at 3.4s for 0s place centre
        at 3.4s scale 150%
        at 4.2s scale 400% ease cinematic
        becomes request at 4.2s for 0.9s
    text "Money, {together}."
      size 64
      colour #FFFFFF
      accent #FFD97A
      shows from 0.1s to 1.8s
      reveal word at 0.1s each 0.22s
      blur out at 1.4s for 0.4s
    text "[who] wants to join."
      size 46
      colour #FFFFFF
      shows from 1.8s to 3.4s
      reveal word at 1.8s each 0.2s
    text "You {let them in}."
      size 36
      colour #FFFFFF
      accent #FFD97A
      at 0s y 220
      shows from 5.3s to 6.8s
      reveal word at 5.3s

  iris through request for 0.8s

  scene "the wallet" 9.2s
    …
```

What to put in:

- **The feature happening.** Every scene shows its feature at work on the
  real screen: speech heard and rows building, an amount keyed in, a
  record arriving, meters filling, a request read and approved with a
  visible tap. Find or write the seam that makes it happen first
  (`reference.md` → Seams: `ReelSeams.follow` for data that arrives or
  grows, `type … into <seam>` for words, `tap` for a press), then write
  the scene around that moment. A screen already in its end state, or a
  card lifting under the same orbit in every scene, is not a scene.
- **Timing from the action.** Each beat is as long as its action and the
  hold after it: speech at a speaking pace, typing at a typing pace, a
  short beat short (`MOTION.md` → Durations, the action table). Beat
  lengths, staggers and holds should differ through the film.
- **Takes**, one an act, each a `scene` on its own clock from 0 s. Inside
  a take the beats hand over (step 5's hand-ons): a phone hidden for a
  beat of words, a part alone, a part that becomes the next, the camera
  into a part. Between takes comes a join, a different one at each change
  of act, chosen from what ends the act: a part that `becomes` or
  `morph`s into the next take, `iris through` or `wipe … from` a part,
  the camera `into` a part and out of the next, a match cut on the same
  screen, words that hold a part across, a `blur`. Three whole-frame
  joins a film at most, two kinds at most, one direction. A plain `crossfade` carries the camera from one take's
  framing to the next and dissolves the screen: it carries only when the
  same phone and screen stay in place. A `reference` in the brief sets
  all of this.
- **The phone**: `phone <kit screen id>`. A **part** (`part <WidgetType>
  [#n]`) is a widget of that screen lifted off the glass: the widget's
  class name as the app's source writes it, `#2` for the second of that
  type. It leaves a `ghost`, `gap`, `well`, `skeleton` or the `original`
  in its slot. Lift what the scene is about, one hero at a time. A card
  lifts best; a row of a list lifts on a background of its own, in its
  card's corners. Leave `focus` out: the rest of the screen stays as it
  is. `focus blur` is a focus pull; `focus dim` turns a light screen grey,
  so keep it for a dark app or a beat that must isolate one part.
- **The camera**: two to four keys a scene, `ease cinematic`, moving with
  the action (in to where the change will happen, back to show the
  result) and differently from the scene before. Larger
  `distance` makes the phone smaller; a larger `aim y` moves it **down**
  in the frame, a negative one lifts it. With a voice-over, keep the
  phone's foot in the top 79% of the frame (captions sit 150 points above
  its foot): `distance` 23 or more with `aim y` about `-0.4`, as the
  starter does. `reference.md` → Framing has the numbers. Key the camera
  at or after a scene's first action, not before it, and end its last
  move at the scene's end: shots are cut at its keys, and a shot before
  the first action or after the last has nothing happening in it.
- **The app acting**: `type "<words>" at … for …` into a host seam (the
  speech seam by default), `tap ["<widget>"]` (a real press, with a touch
  mark drawn on it), `touch ["<widget>"]` (the mark alone, nothing
  pressed), `scroll by <points>`, `drag "<widget>" down <points>` (a real
  drag). Taps are seen: every press shows its mark (`touches` on the phone
  changes the style or turns it off; `touches cursor` is a pointer, for a
  wide film or a web app).
- **Pointing at what happened**: `point` (a ring, brackets or a
  spotlight), `count` (a figure counting in the app's own type), `badge`,
  `pill` ("Saved"), `tip` (naming a control), `mark` (a highlighter across
  words), `scan`, `check`, `pulse`; `reveal roll` turns a list of words on
  a drum. Use one where it says what the app just did; they replace the
  lifts that only pointed. Never two at once on one widget.
- **Leaving the device behind**: a film need not be the phone all the
  way. `frame none` on a phone shows its screen alone on a soft shadow (a
  cleaner shot, or a web or tablet look). `alone at <t> [until <t>] [place
  centre]` on a part fades everything else of its phone (body, screen,
  other parts) and keeps the part, on a soft shadow of its own, at its
  size in the app: bring the camera in to a small one (a photo, a chip,
  one row), or give it `scale` (150% to 250%) so it fills the frame;
  going alone and growing is one move, twice a film at most; `until`
  brings the phone back round it, so a scene can start on one card and
  pull back to where it lives. `turn in` (a preset) brings a part in from
  the side, edge first. On the camera, `into screen at <t> for <t> [to
  fit]` moves in until the screen is the frame and the body is gone: the
  film goes on in the app itself (`out of screen` comes back). A line can
  hold a part between its words, `text "Share [part-0] one code"`: the
  part comes in with the reveal and carries on alone when the words go.
  Use these where a beat is about one piece of the app; a film can be
  mostly device, mostly words, or mostly components.
- **Blur and depth**: `focus on <layer>` on the camera is a lens: what is
  nearer or further goes soft, and a later `focus on` racks to another
  layer (a part rising off a softening screen, words sharp among soft
  pieces of the app). `behind` sets words behind the phone (a huge soft
  word the card stands in front of). `orbit` rings a widget or a lifted
  part with a streak of light once, for the moment it is ready. `blur for
  <t>` is a join out of focus into the next scene. `motion blur` under
  `export` smears what moves fast in the final render (a whip of the
  camera, a card flying in); it costs eight drawings a frame where things
  move fast (frames that hold still or move slowly are drawn once), so use
  it when a film has fast moves. A ghost is soft by default, a space where the
  part was; keep it that way.
- **One continuous take**: a scene can hold several beats (a lift, a
  tap, the camera going into a part) without a join. `becomes <part>`
  turns one part into another of its phone (a card into a row; rows
  folding into their total). Between scenes, `into <part>` at the end of
  one and `out of <part>` at the start of the next, with a cut, is a match
  cut; `iris through <part>` opens the next scene out of a part of this
  one; `wipe star|circle|diamond [from <part>]` grows a shape into it. Use
  one of these where the story carries from one thing to the next, not as
  every join.
- **What only 3D can do**: `drop in` (a preset) lands the phone on its
  shadow; `explode` lifts a phone's parts into layers (turn the phone to
  show them); `fan` spreads them like a hand of cards; `deal in` lands them
  in turn; `becomes … as flip` turns a card over to its other side;
  `becomes` a part of another phone hands a record from one phone to the
  other; `copies <n>` makes a wall of one card; two phones keyed back to
  back (one from turn y 0° to 180°, the other from -180° to 0°) turn over
  to the next screen. On the camera, `follow <part>` keeps a moving part in
  frame and `dolly to <°>` is a dolly zoom (once a film).
- **Rhythm and the end**: `whip left for 0.4s` between two calm scenes;
  several phones along a path and `into phone`, `into phone-1`, … on the
  camera fly from one to the next in one take; `push 160` on words moves
  the phone down to make room for them; `carousel` circles a phone's parts
  round it; `wipe in` over a phone showing the screen before is before and
  after; `clip <name>` plays a recording of the real app (record or import
  it first) for what no seam can drive. End on the app's own mark: `logo
  mark` with `appear bloom|echo|pieces`, the name under it. `burst` is the
  one celebration a film may have, on its one true completion, and never in
  a calm film. A brisk film is short scenes (1.6s to 2.4s) and short joins
  (0.3s to 0.5s), not faster moves.
- **Morphs**: the same `morph <name>` on a part in two neighbouring scenes
  flies it across the join.
- **Titles** (`title`, on the film's clock, over every scene) and **words**
  (`text`, in one scene), with `rise in`, `fade out`, `blur in`, `blur out`
  and other presets. Words can lead a beat on their own (a scene of words
  with the phone `hidden`: every scene needs a `phone` line, so a scene of
  words alone still has one, with `hidden` under it): `reveal word|letter|type|mask|spoken|drop|turn`
  for how they arrive, `{braces}` and `accent` for the word that matters,
  `emphasis box|underline|glow|sheen` to mark it, and `{A|B|C}` with `swap
  each` for a word that changes in place. Pick the reveal from the beat:
  `type` for something typed or asked, `spoken` under a voice, `mask` or
  `word` for a calm title, `drop` or `turn` for one word that must land.
  Keep one through the film; change it once, for the word that must land.
- **Ground**: colours top to bottom, `ground image "<path>"`, or a moving
  ground (`ground silk|mesh|aurora|drift|studio|horizon|edge|corners|…
  <top> <bottom> <moving colours>`, `docs/scene-script.md` → Moving
  grounds), for the film or per scene. Grounds carry as much of a film's
  feel as the camera: choose them with the beat. `studio` when the phone is
  the hero, a calm `drift`, `mesh` or `corners` under a light product act,
  `silk`, `edge` or `horizon` for a dark, cinematic one, plain colour when
  a busy screen or the words carry the beat. Take the colours from the
  app's palette, keep grounds slower than the app, and change them with
  the acts of the film rather than every scene.
- **Sound**: `music "<file>"` (it ducks under the voice by itself), `cue
  sound tap|tick|key|pop|rise|whoosh|chime at <time>`, `voice "<words>" at
  <time>`. Write the cues yourself, as the brief's `cues` says (`taps` when
  left out): `taps`, a `tick` on each tap and nothing else; `some`, also a
  `key` at the start of typing (`auto <layer>.action-<n>` makes it click
  once a letter) and a `rise` or `whoosh` only where a scene earns one, two
  a film at most; `full`, also a `rise` on each lift and a `whoosh` centred
  on each join that is not a cut; `none`, no cues. The editor suggests
  every cue `full` would, but only when it is opened: take out what the
  brief does not want.
- **Export**: the shapes and outputs the person needs (see step 7).

No music file yet? `dart run blaq_reel sfx --pad 31` writes a 31-second
placeholder pad to `app_reels/music/pad-31s.m4a`: `music
"app_reels/music/pad-31s.m4a"`. Say it is a placeholder. Keep a film's
music in `app_reels/music/`, never `app_reels/sound/`, which is ignored by
git, so a teammate's clone would render without it.

A voice line is voiced by Kokoro during the render, and Kokoro reports when
it says each word, which times the captions and the ducking. Kokoro is all
it needs: `doctor` → "Narration" ticks Python and the Kokoro
voice; else run `dart run blaq_reel voice setup` (about 170 MB into
`~/.blaqreel`, 2 to 12 minutes; nothing system-wide). whisper.cpp is
optional: it times a recording the person brings (`take`) and the openai
and say voices. Without it those lines still play with estimated captions,
and the render report's `sound.notes` says so. A line that cannot be voiced
at all (Kokoro not set up) renders silent, and the notes say why.

**Check:** `dart run blaq_reel lsp --check app_reels/shots/<film>.reel`
prints `no problems` (it reads the grammar, checks each `phone`'s
screen is staged in `kit.dart`, and warns of a `part` its screen's code
never builds, naming the screen that does: lift it from that one, or
pick from `screens <id>`'s parts), and `doctor` still exits 0.

**The first sheet's usual faults: write them out now.** Each of these
came up on a first sheet and cost a round of fixes; avoid them in the
script, before anything is drawn.

- **A part on a hidden phone shows from the scene's start.** A part
  lifts at 0 s unless it says otherwise, so a part of a `hidden` phone
  (held in words later, or going alone later) sits in its slot over the
  ground from the first frame. Give it `lift at` the moment its beat
  starts.
- **Words hold a part of a `hidden` phone**, not of a phone faded to
  `opacity 0%`: a faded phone's part is not drawn in the words.

**These fix a beat; they never replace it.** When a planned beat
misbehaves, keep its subject and its hand-on, and fix its timing, its
part, its scale or its keys. A swap to `pulse`, `glow`, `orbit` or
`crossfade` is the last resort: write it into the plan's row with the
reason.


- **A mark on a row below the fold** (a ring, brackets, a pulse on the
  latest row of a long list): the list scrolls it to the middle of the
  screen as the mark starts (about half a second), so the mark's first
  moment is a scroll. For a calmer shot, `scroll … by <points>` (down is
  positive) a second before, then mark it.
- **The app's own dialog over a screen** (a consent, a permission, "are
  you sure?"): a seam's in-between state set off the app's own code (a
  question shown without its answer made the app ask to send figures to an
  AI; it happened in two runs). Before writing the seam, read the
  `opens:` line `screens` printed for its screen: it names each dialog,
  the function it is in and the condition that skips it (`not when
  prefs.sharesFigures`): set that in the fake (the consent already given),
  and land the question and its answer together.
- **A date in a fake that is fixed** ("Expires in 0 days", "3 months
  ago" on a fresh record): the app counts from today, so a date written
  into a fake goes stale. Write fake dates from now
  (`DateTime.now().add(const Duration(days: 7))`).
- **A real company's name in the app's own example text** (an empty
  state's "Spent 760 at …", a hint): `screens` gives each screen's example
  text first among its words; read it before writing the script, and keep
  the phone hidden (`opacity 0%`) until a seam's first result replaces
  it, or stage a state without it. An email address in a fake names its
  provider: use a made-up domain.
- **A value that should arrive is there from the start** (a code, a
  record): a `FutureProvider` keeps its last value when the film replays
  the scene. Key the screen's scope on the seam's value (`reference.md` →
  Seams).
- **A `check` on words** (a shop's name, a total) draws its ring over the
  letters: to mark a value, `orbit` or `pulse` it, and keep `check` for a
  button or a row that was ticked off.
- **Brackets or a ring on a small label** ("INVITE CODE" over the code)
  frame the label: point at the value itself.
- **`point` dims the whole screen** (about a third) while it shows, rings
  and brackets as well as a spot: on a light app use `pulse` or `glow`
  when only the widget should stand out.
- **A highlighter (`mark`) on words that wrap** splits across the line
  break and marks half: mark words that sit on one line (`mark
  "R22,960"`).
- **Several phones in one frame** come out small: bring the camera in
  until each is at least a third of the frame's height. A phone's `x` is
  on the stage, about half as far in the frame (`reference.md` → Units):
  side by side at distance 26 to 28 is `x ±235`. Turn them apart (one
  `turn y 20°`, one `-30°`) and key them to keep moving: phones parked
  side by side, facing the same way, read as a slide. The script's check
  (`review`) flags phones that overlap, and a part shown `alone` with no
  `scale`.
- **A title over the phones as they rise**: give the words their own
  space (`y` well above the phones' top), or start the phones later.
- **Two phones turning back to back** (one turns away as the other turns
  in) show the dark back of one over the other: fade each to `opacity 0%`
  at its edge-on moment and back up after.
- **A key's value holds back to the start**: a phone whose only opacity
  key is `0%` at 3 s is invisible from 0 s; key `opacity 100%` at 0 s too.
- **Buttons that navigate** (an app's `pop` or `go` through go_router)
  throw in the host, which has no router: `touch` and `glow` them instead
  of `tap`.
- **A real company's name on screen**: in the app's own example text
  ("Spent 760 at …"), its sample data, a receipt. Stage made-up names (the
  app's store screenshots usually have some), or start the screen in a
  state that does not show the example. Hiding a widget with `leave gap`
  and `opacity 0%` does not work for one that exists only until a seam
  acts: keep the whole phone at `opacity 0%` until the seam's first
  result has replaced the example, then bring it in.

**Then check it again** (`review`, step 5): with the seams wired, every
stretch flagged as doing nothing should have its action now. Show a new
draft only when the film changed since the person said yes.

### 7. Stills: your checks, then after the yes

The stills are drawn in step 5 (first in `render --draft --stills`),
before the person sees the draft, and again after each note. `stills` and
`render --draft` take seconds, so a busy Mac only gets a note from them.
A final `render`, `export` and
`repeat` first check that the Mac is free: when other programs hold half
its cores or more, they stop before drawing anything (exit 3) and print
what those programs are and what frees each. **Show the person that list
and ask**:
they free the Mac (restart their editor's Dart tools, let another build
finish) and you run it again, or they say to go on and you add `--busy
go`. Never stop their programs yourself.

```bash
dart run blaq_reel stills app_reels/shots/<film>.reel
```

By default it takes four stills a scene (where it shows alone) and one in
the middle of each join, and lays them out on
`app_reels/out/stills/<film>/contact.png`, each labelled with its scene,
time and frame. It draws only the frames it needs: about 20 s for a
60-second film. Its last line says where the time went (`time: … warm-up
9.4 s · draw 5.1 s …`).

**After the first sheet, add `--changed`** every time:

```bash
dart run blaq_reel stills app_reels/shots/<film>.reel --changed
```

It keeps each still whose scene, the joins beside it and the film level
(size, grounds, titles, captions) are unchanged since the last sheet, and
draws only the rest, so a note about one scene redraws that scene's stills
(and the joins it shows in), in a few seconds. The kept stills are byte for
byte what a full run draws; the list marks them `(kept)`. An edit to the
film level, a scene's length or the build redraws everything, by itself.

**Your checks, on every sheet, before the person sees the draft:**

- **Look at `contact.png`** and fix what reads badly: a part that lifted
  the wrong widget, the camera inside the phone or too far, a join that
  hides the morph, a phone turned away that shows its back over another.
- **No words over the app**: not over a phone's screen, a lifted part or
  a floating card, in any still or join. `stills` prints a `warning:`
  under a still where a `text` or `title` runs onto a phone's screen; a
  lifted part or card you check by eye.
- **Each action's moment.** The four stills a scene miss most presses and
  arrivals. Draw them with the sheet, in the same run: `stills <film>
  --also 4.3s,17.4s,38.7s` (0.1 s after a tap, while its mark shows; the
  end of a `type`; just after a record arrives). Work each time out from
  the scene's start (the script's `scene` lengths and joins, or the
  review page's timeline), not by guessing. For one or two moments alone, `--at`
  writes to its own folder and leaves the sheet whole. At full size (open the
  PNG), for every close-up and lift: the touch mark is on what was pressed
  and what it caused happened; **nothing disappears** (every value, row
  and tab bar is there under a close camera); **nothing clips** (no letter
  cut at a lifted part's edge); **nothing doubles** (a lifted part does
  not also show in its slot).

At most three rounds of your own before the person sees the draft.

**After the yes**, run `stills --changed` once more if anything changed
since the last sheet, look, and go on to the render. Under `asks: none`,
the yes to the draft is the only stop: render the final as soon as it
comes, and show the sheet at the hand-over.

A note that changes an answer in the brief ("make it calmer", "drop the
voice") is written to the brief too, `(person)`, so a later session keeps
it.

Editing the `.reel` never rebuilds the app. Editing `host.dart`,
`kit.dart`, the app's Dart or its assets does: the next `stills` or
`render` rebuilds first (a minute or more), so make each round's changes
to them at once.

**Check:** the person said yes to a draft on the review page, and your
own look at its stills finds nothing to fix.

### 8. Render, and export the rest

**Render the final after the yes to a draft.** Without motion blur it
takes under a minute for a 60-second film; with it, one to three. When
it is done the command writes the review page again, playing the film.
The film keeps its frames between renders (cut where scenes start and
end), so a note after the final redraws only the scenes it changed.

**Keep the person told while it runs.** A render or an export run in the
background keeps `progress.json` beside its output (`app_reels/out/render/
<film>/progress.json`, the export's folder): the stage, frames done of all,
the share, frames a second and the time left. Read it every few minutes and
tell the person in a line ("drawing, 41 %, about 6 minutes left"); at the
end, say the speed the summary prints (frames a second, × real time).

```bash
dart run blaq_reel render app_reels/shots/<film>.reel
```

It writes `app_reels/out/render/<film>/<film>.mp4` with its sound mixed
under it (-16 LUFS), prints the path, the frames, the length and how long
it took, and keeps `<film>.report.json`, `<film>.sound.wav` and
`launch.txt` beside it. A 60-second film takes about 1 to 3 minutes with
motion blur, under a minute without.

The `export` block makes the rest, each file in its own launch, each
checked with ffprobe:

```bash
dart run blaq_reel export app_reels/shots/<film>.reel --list           # what it will make
dart run blaq_reel export app_reels/shots/<film>.reel --lock machine   # make them
```

- `format 9:16`, `16:9`, `1:1`, `4:5`: `output film` makes the film in
  every shape listed. A shape keeps the whole frame and widens around it;
  nudge a scene's framing in one shape with `scene <name> x … y … scale …`
  under its `format`.
- `output clips [handles 1s]`: a clip per scene, for editors. No sound.
- `output alpha prores|webm`: the film see-through.
- `output layers ground phone app text [as webm] [scene <name>]`: each
  layer apart, see-through.
- Clips, alpha and layers are made in the **first** shape listed.

`export` and `repeat` find the app and its build from the film's path, as
`render` does, and rebuild it first when it is stale.

When the person needs proof the film renders the same every time (a
release, a bug report, a comparison):

```bash
dart run blaq_reel repeat app_reels/shots/<film>.reel --runs 2 --lock machine
```

It exits 1 if any frame or the sound differs between launches. A
difference at frame 0 only: run it once more before calling it a fault.

**Check:** open the MP4's path, or `ffprobe` it: the length, 30 fps, an
audio stream unless the film is silent. Look at a frame from each scene
(`ffmpeg -i <mp4> -vf fps=1,scale=240:-1,tile=6x5 grid.png`).

### 9. Hand over

Tell the person:

- where every file is;
- what is a placeholder (the synthesized pad, a `say:` draft voice) and
  any licence duty (an OpenAI voice must be disclosed; a track whose
  licence needs a credit, and where the credit goes; the music's entry in
  `app_reels/music/CREDITS.md`);
- that the film is the `.reel` file, which they can edit or ask you to
  edit, and that `app_reels/brief.md` keeps their answers, so the next
  film starts from them without the questions;
- under `asks: none`, what you chose (one line: shape, length, features,
  sound, pace, look) and that a note on any of it is welcome;
- how to open the editor if they want to adjust by hand:

  ```bash
  dart run blaq_reel edit app_reels/shots/<film>.reel
  ```

  It opens that film, building the Mac app first when it is missing or
  stale (the editor has a window, so it is the Mac app, made with Xcode:
  two to four minutes the first time; the film itself never needs a
  build). The editor saves into
  the `.reel`, and reads it again by itself when it changes on disk with
  nothing unsaved. There they can drag parts and keys
  on the canvas, edit the script in its Script pane, set the export,
  render, and pin notes that Claude answers by editing the script (this
  needs the `claude` CLI on the Mac).

## How the machine behaves

- **The build.** `render`, `stills`, `export` and `repeat` find the
  app's build from the film's path and rebuild it when anything it is
  made from changed: the app's `lib/`, `app_reels/**/*.dart`, `assets/`,
  the pubspecs and locks, the editor's `macos/`, or a path-dependency
  package. The headless and web builds keep the files they read and
  rebuild only when one of those holds something new: a change to
  BlaqReel's command line, or a file saved again unchanged, does not.
  `.reel` files, sounds and media are read at run time and never
  cause a rebuild. `--no-build` uses the build as it is.
- **The lanes.** By default the build is the **headless** one
  (`app_reels/editor/build/headless/`): the app's Dart and assets, started
  in Flutter's own runner on the GPU (on Linux with none, the CPU). No
  Xcode build, no window, about half a minute to make. `--lane app`
  renders in the app's **Mac build** instead (`app_reels/editor/build/macos/…`, a profile build,
  made with Xcode in minutes), which `edit` always uses. Stay in one lane
  for a film's stills, draft and final: the two draw alike, not the same
  bytes. Take `--lane app` when a screen calls a plugin's native side
  while it is drawn (headless it gets `MissingPluginException`, as in a
  widget test) and the host cannot stage it without; `lane: app` in
  `app_reels/reel.yaml` keeps it for every render of that app. The
  **browser** lane (`--lane browser`, off a Mac) has one build too, the
  web one, and draws the stills, the draft and the final. The
  headless build is a debug build: an `assert` the app fails draws that
  screen as an error, and the render's log says which.
- **The warm app.** `stills` leaves the render app up, out of sight, for
  10 minutes (`--warm 30` for longer, `--warm off` for none, which also
  tells one that is up to quit). It reads the film afresh each time, takes
  the render lock only while it draws, and quits when its build changes.
  It is watched as a launch is.
- **The render lock.** Only one render runs on a machine at a time.
  `render` and `stills` take the machine's lock themselves: **never wrap
  them in a lock of your own**, or they wait for you forever. `repeat` and
  `export` take it only when asked: pass `--lock machine`. A command that
  is waiting says so, every 10 minutes. If it waits and nothing renders on
  the machine, the lock was left by a killed run: ask the person before
  removing it (`rmdir` the folder the message names).
- **The watchdog.** A launch that draws no first frame in 120 s is killed
  and launched once more; one that prints nothing for 180 s is killed. The
  failure says why, and the hung app's stacks are written beside
  `launch.txt`. On a very loaded machine, raise them
  (`--start-timeout 300`).
- **The window** is out of sight and never takes the focus. `--visible`
  shows it.
- **Time.** Run `render` and `export` in the background when your
  environment allows it, and wait for them. Don't start a second render
  while one runs.

## Taking BlaqReel out of an app

When the person asks for BlaqReel gone from their app (or a clean start):

```bash
dart run blaq_reel remove --dry-run   # what would go
dart run blaq_reel remove --yes       # after the person says yes
```

It removes `app_reels/` (or, with `--keep-films`, all but the brief, the
scripts, the sketches, the copy and the music), the `blaq_reel`
dependency and its overrides (the app's and the pub workspace's),
BlaqReel's `.gitignore` lines, and stops any build or render of the app
still running; then runs `flutter pub get`, after which git shows the app
as it was before BlaqReel. Show the person the dry run's
list and run it only on their yes: files git does not track are gone for
good. `~/.blaqreel` stays.

## Editing an existing film

Read the `.reel` first. Make the smallest edit that does what is asked,
keep its remarks (`//` lines) and its `note` blocks, and never edit a note
someone pinned. A `note` block left open (`status open`) is a request: you
may answer it by editing the script and adding a `reply`. Then `lsp
--check` and `review`, then a draft (step 5: `render --draft --stills`):
look at its sheet, show the review page and wait for the person's yes
before the final, unless they asked for the edit and the render in one
breath ("make it calmer and render it"). Notes they paste from the page
(each with its time and scene) are answered the same way.

## Older JSON reels

The first BlaqReel renders JSON specs (`app_reels/specs/<name>.json`) and
Dart reels inside `flutter test`, with a 2D phone, a browser studio
(`dart run blaq_reel studio`), style packs, 24 narrated looks, voiced
narration aligned word by word, hero clips and device clips. It still
works, on any platform, and is what Linux and Windows have. Use it only
when the person asks for it or already has such a reel: `render <name>`
and `stills <name>` without `.reel` take that path. Everything about it,
including how to work through a promo or a narrated reel with a person,
is in `reference.md` → Older JSON reels.
