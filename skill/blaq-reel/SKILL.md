---
name: blaq-reel
description: Use when someone wants a promo video, reel, Short, ad, launch film, product walkthrough or explainer of their Flutter app, made from the app's real screens (for social, YouTube or a website; not App Store previews). Works headless from the terminal. It installs BlaqReel, sets the app up (doctor, init, a host that draws the screens with no backend, a kit of the screens the brief names), writes the film as a .reel scene script (scenes, the 3D phone, lifted parts, camera, joins, titles, ground, music, cues, voice-over with captions, export), checks it on a contact sheet of stills, and renders the MP4 and the other shapes. The person opens the editor only if they want to. The 3D path needs a Mac with Xcode and a Metal GPU. Also for editing an existing .reel, exporting clips, shapes or see-through layers, older JSON reels, or questions about how BlaqReel works.
---

# BlaqReel: films from a Flutter app's real screens

BlaqReel puts an app's real widgets, running live, on a 3D phone. A camera
moves round it, parts of the screen lift off the glass, and titles, music,
sound cues and a voice-over play over it. The film is a plain-text
**scene script**, a `.reel` file in the app's `app_reels/shots/`. It is
rendered by a Mac build of the app, frame by frame on a fixed clock, and
encoded with FFmpeg.

You do all of it from the terminal. The person sees a contact sheet of
stills, gives notes in plain words, and gets the MP4. They open the editor
only if they want to adjust by hand.

This file is the flow and the decisions. Read these too:

- `reference.md` (beside this file): every command and option, the
  `.reel` lines in brief, the host and the kit, the build, the lock, the
  watchdog, the output, troubleshooting, and the older JSON reels.
- `MOTION.md` (beside this file): how a film should move. Read it before
  you write a camera key or a part's path.
- `docs/scene-script.md` in the BlaqReel clone (`~/.blaqreel` after
  install): the full `.reel` grammar, every line and value.

Run every command from the app's folder as `dart run blaq_reel <command>`.

## Rules that are never bent

- **Never touch `lib/`, the app's platforms or its pubspec** beyond the one
  dev dependency. Everything BlaqReel adds lives in `app_reels/`.
- **Ask before installing anything system-wide** (Xcode, FFmpeg, Homebrew
  packages, Python, whisper.cpp). Say what it is for and how big it is.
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

## It needs a Mac

The 3D phone is drawn with Flutter GPU on Metal. `render`, `stills`,
`export` and `repeat` of a `.reel`, and the editor, need **a Mac (macOS 12
or newer) with Xcode, its command line tools and a Metal GPU** (any Apple
silicon Mac; a virtual machine without a GPU cannot draw the phone),
Flutter 3.47 or newer, and FFmpeg with libx264.

On Linux or Windows, say so plainly at the start. What still works there:
`init --no-mac`, writing a `.reel` and checking it with `lsp --check`, and
the older JSON reels (the `flutter test` renderer with a 2D phone, the
browser studio, narration; see `reference.md` → Older JSON reels). Offer
those, or to finish the film on a Mac.

## The flow

Eight steps. Each ends in a check: do not go on until it passes. Tell the
person in a line or two what each step did.

### 1. Install BlaqReel

Follow `INSTALL.md` in the BlaqReel repository (in `~/.blaqreel` once
cloned). The repository is private: it needs GitHub access through `gh`
or SSH. In short: clone it to `~/.blaqreel`, link this skill, add
`blaq_reel` as a git `dev_dependency` of the app, and run `flutter pub get`
(from the workspace root in a pub workspace).

**Check:** `dart run blaq_reel --help` lists `doctor`, `init`, `render`,
`stills`, `export` and `edit` (a film's commands are grouped under
"Films"; the older JSON reels' under their own heading).

### 2. Doctor

```bash
dart run blaq_reel doctor          # --json gives ok, platform, and each check's id, ok, required, fix
```

Each ✗ line (required, missing) has its fix under it. Fix what it says. A
○ line is optional or made later by itself (the Mac build): leave it.
Before `init`, the lines about `app_reels/` and the editor package are
expected to fail.
Installing Xcode or FFmpeg (`brew install ffmpeg`) is system-wide: ask
first. A fix that needs `sudo` (Xcode's licence and first launch:
`sudo xcodebuild -license accept && sudo xcodebuild -runFirstLaunch`):
ask the person to run it themselves.

**Check:** every required line in "The Mac editor and 3D renderer" and
"This machine" has a ✓.

### 3. Init

```bash
dart run blaq_reel init
```

It writes `app_reels/`: the host (`host.dart`), the kit (`kit.dart`),
`reel.yaml`, a guide, the older renderer's files, and on a Mac:

- `app_reels/editor/`, a small package of its own with its own macOS
  target and Flutter GPU on. It depends on the app by path and on
  `blaq_reel`. The app's assets and fonts are listed there again through
  links, so they keep their names.
- `app_reels/editor_main.dart`, the launcher. It names no film: `dart run
  blaq_reel edit <film.reel>` opens any one.
- `app_reels/shots/first.reel`, a five-second starter: the kit's first
  screen on the 3D phone, the camera easing round it.

It adds `app_reels/out/` and `app_reels/sound/` to the app's `.gitignore`,
and runs `flutter pub get` in the editor package. Running it again changes
nothing that is there and adds what is missing.

Tell the person, in one line: *"BlaqReel added `app_reels/` (the host, the
kit, the scripts, and a small Mac editor package of its own); your
`lib/`, your platforms and your pubspec are untouched, apart from the dev
dependency."*

What init read is printed: the state management, whether the app draws
with `package:material_ui`, the theme it found, and the colours (a colour
marked `(guessed)` was not named in the source: check it in `reel.yaml`).
Its "Next:" lines are this skill's steps 4 to 8.

**Check:** `app_reels/editor/pubspec.yaml` and `app_reels/shots/first.reel`
exist. Read any line init printed with `!`: they are things to do (most
often "the starter shows `home`, which kit.dart does not stage yet").

### 4. Make the screens draw, and stage the ones the brief names

**The host** (`app_reels/host.dart`) draws any screen the way the app
does, with **no backend**: its theme, its fonts, the providers that would
reach a server, a database or a platform plugin replaced by fakes with
demo data. Base it on the app's own widget tests, golden tests or
store-screenshot set-up: they already do this. It must put screens on
`Material(type: MaterialType.transparency)`. `init` writes it that way, with
the app's theme when it finds one (`AppTheme.light`, or main.dart's
`ThemeData(…)`), and for an app that draws with `package:material_ui`, with
material_ui's `MaterialApp` and `Material` inside its
`MaterialUiCompatibilityBridge` (never `package:flutter/material.dart`
there). What is left to you is the fakes and demo data.

- **`prepare`** runs once before anything is drawn in the Mac build, where
  there is no test. `ready` and `settle` take a `WidgetTester`, so they
  run only in the older `flutter test` renderer. Whatever the screens need
  first (fonts loaded at run time, pictures put in the image cache, a gate
  the test harness opens) goes in `prepare`. If the app's screenshot
  harness only opens inside a test, write a test-free version of its
  set-up for `prepare`.
- Fonts the app's pubspec declares load by themselves in the Mac build.
- If the host imports the app's test fakes (`test/…`, `mocktail`), run
  `dart run blaq_reel init` again: it adds those dev dependencies to the
  editor package.

**The kit** (`app_reels/kit.dart`):

- `screens`: **only the screens the brief names**, by id, each with a label
  the person recognises and the demo state it needs (a nested
  `ProviderScope` with its overrides, a fixture id). Choose the moment
  where the feature's result shows (a code already made, a sentence already
  heard), unless the film shows it being made. Demo data that only one
  screen needs stays with that screen. When the brief names no features,
  stage the app's home and ask what to show.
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
- `logos` and `url`, when the app has a mark and a website.
- `statusBar`: leave it out and BlaqReel draws a phone's status bar (9:41,
  the island, signal, Wi-Fi, battery) in near-black over each screen's top
  inset. Over a dark app, `statusBar: const ReelStatusBar(color:
  Color(0xFFFFFFFF))`; the app's own widget if it has one; `const
  SizedBox()` for none.

Write `app_reels/copy.md`: what the app does, in its own words. On-screen
words come from here.

Then make the starter show a staged screen (stage it as `home`, or change
`phone home` in `first.reel`), and:

```bash
dart run blaq_reel doctor
dart run blaq_reel stills app_reels/shots/first.reel
```

The first `stills` builds the Mac app: **several minutes** (2 to 15 on a
busy machine). Later runs reuse the build, and the render app stays up out
of sight for 10 minutes after each `stills`, so the next one skips its
start.

**Check:** `doctor` exits 0, and you have opened
`app_reels/out/stills/first/contact.png` and looked at it: the app's real
screen on the phone, in its own fonts and theme, with data, not an error
or a blank. If not, see `reference.md` → When it goes wrong.

### 5. Write the film

Take what you need from the brief. Ask in one short message only what you
cannot work out yourself:

| Decide | How |
| --- | --- |
| Where it is posted, so the shape | Reels, Shorts, TikTok: 9:16 (`size 1080×1920`). YouTube, a website: 16:9. A feed: 4:5 or 1:1. Make the film in its main shape; the others come from `export`. |
| How long | 15 to 30 s for social, 20 to 60 s for a site. A scene a feature, 5 to 12 s each. |
| What it shows | The features the brief names, in its order. A scene each, on the screen staged for it. |
| What it says | A title or a few words per scene, from `copy.md`. Short, a verb the person does. |
| Sound | Music (theirs, or a placeholder pad), the suggested cues, a voice-over, or silent. |
| The voice | Kokoro (free, local, publishable) unless they want another. A voice line has captions unless `captions off`. |

Write `app_reels/shots/<film>.reel`. A sketch (the full grammar is
`docs/scene-script.md`; `reference.md` has the lines in brief):

```
film "launch"
  size 1080×1920
  fps 30
  ground #F4F1EA #E4DED2

  title "Share a wallet.\nThen just say it."
    shows from 0.8s to 9s
    at 0s y -350
    rise in at 0.8s for 0.6s

  music "app_reels/music/bed.m4a"
    fade in 1.6s
  voice "Share a wallet with the people you live with." at 1s

  export
    format 9:16
    format 16:9
    output film

  scene "invite" 10s
    camera
      at 0s turn 28° tilt 14° distance 28 fov 35° aim x 0 aim y -0.3 ease cinematic
      at 10s turn 0° tilt 4° distance 23.5 fov 35° aim x 0 aim y -0.45

    phone invite
      part AppCard
        kind card
        lift at 1.6s
        at 1.6s move 0 0 0 out 0 -20 80
        at 3.2s move 0 -40 150 ease spring

  push left for 0.6s

  scene "say-it" 12s
    …
```

What to put in:

- **Scenes**, one a feature, each on its own clock from 0 s, joined by
  `cut` (no line), `crossfade`, `push left|right|up|down` or
  `zoom-through`. Two or three kinds of join a film, one direction. When
  the person has no preference, join with `push` (one way for the whole
  film), or with a `morph` flying a part across a short crossfade. A plain
  crossfade carries the camera from one scene's framing to the next and
  dissolves the screen; use it when asked for, not as the default.
- **The phone**: `phone <kit screen id>`. A **part** (`part <WidgetType>
  [#n]`) is a widget of that screen lifted off the glass: the widget's
  class name as the app's source writes it, `#2` for the second of that
  type. It leaves a `ghost`, `gap`, `well`, `skeleton` or the `original`
  in its slot. Lift what the scene is about, one hero at a time. A card
  lifts best; a row of a list lifts on a background of its own, in its
  card's corners. Leave `focus` out: the rest of the screen stays as it
  is. `focus blur` is a focus pull; `focus dim` turns a light screen grey,
  so keep it for a dark app or a beat that must isolate one part.
- **The camera**: two to four keys a scene, `ease cinematic`. Larger
  `distance` makes the phone smaller; a larger `aim y` moves it **down**
  in the frame, a negative one lifts it. With a voice-over, keep the
  phone's foot in the top 79% of the frame (captions sit 150 points above
  its foot): `distance` 23 or more with `aim y` about `-0.4`, as the
  starter does. `reference.md` → Framing has the numbers.
- **The app acting**: `type "<words>" at … for …` into a host seam (the
  speech seam by default), `tap ["<widget>"]`, `scroll by <points>`.
- **Morphs**: the same `morph <name>` on a part in two neighbouring scenes
  flies it across the join.
- **Titles** (`title`, on the film's clock, over every scene) and **words**
  (`text`, in one scene), with `rise in`, `fade out` and other presets.
- **Ground**: colours top to bottom, or `ground image "<path>"`, for the
  film or per scene. Take the colours from the app's palette.
- **Sound**: `music "<file>"` (it ducks under the voice by itself), `cue
  sound tap|tick|key|pop|rise|whoosh|chime at <time>`, `voice "<words>" at
  <time>`. Write the cues yourself: a `tick` on a tap, `key` at the start
  of typing (`auto <layer>.action-<n>` makes it click once a letter), a
  `rise` on a lift, a `whoosh` centred on each join that is not a cut. The
  editor suggests the same cues, but only when it is opened.
- **Export**: the shapes and outputs the person needs (see step 7).

No music file yet? `dart run blaq_reel sfx --pad 31` writes a 31-second
placeholder pad to `app_reels/music/pad-31s.m4a`: `music
"app_reels/music/pad-31s.m4a"`. Say it is a placeholder. Keep a film's
music in `app_reels/music/`, never `app_reels/sound/`, which is ignored by
git, so a teammate's clone would render without it.

A voice line is voiced by Kokoro during the render, and Kokoro reports when
it says each word, which times the captions and the ducking. Kokoro is all
it needs: `doctor` → "Narration (optional)" ticks Python and the Kokoro
voice; else run `dart run blaq_reel voice setup` (about 170 MB into
`~/.blaqreel`, 2 to 12 minutes; nothing system-wide). whisper.cpp is
optional: it times a recording the person brings (`take`) and the openai
and say voices. Without it those lines still play with estimated captions,
and the render report's `sound.notes` says so. A line that cannot be voiced
at all (Kokoro not set up) renders silent, and the notes say why.

**Check:** `dart run blaq_reel lsp --check app_reels/shots/<film>.reel`
prints `no problems` (it reads the grammar, and checks each `phone`'s
screen is staged in `kit.dart`), and `doctor` still exits 0.

### 6. Stills, then the person's notes

```bash
dart run blaq_reel stills app_reels/shots/<film>.reel
```

By default it takes four stills a scene (where it shows alone) and one in
the middle of each join, and
lays them out on `app_reels/out/stills/<film>/contact.png`, each labelled
with its scene, time and frame. `--at 2s,4.5s,45f` or `--every 1s` pick
other moments. It draws only the frames it needs, so it is much faster than
a render. Its last line says where the time went (`time: … warm-up 7.8 s
· draw 1.3 s …`).

**After the first sheet, add `--changed`** every time:

```bash
dart run blaq_reel stills app_reels/shots/<film>.reel --changed
```

It keeps each still whose scene, the joins beside it and the film level
(size, grounds, titles, captions) are unchanged since the last sheet, and
draws only the rest, so a note about one scene redraws that scene's stills
(and the joins it shows in). The kept stills are byte for byte what a full
run draws; the list marks them `(kept)`. A still in a join replays the
scene before it from its start, so a change to a scene redraws the
neighbour's frames up to the join too. An edit to the film level, a
scene's length or the build redraws everything, by itself.

1. **Look at `contact.png` yourself first.** Fix what reads badly: a part
   that lifted the wrong widget, words over a busy screen or cut off at the
   edge, the camera inside the phone or too far, a title over the part
   being shown, a join that hides the morph. Run `stills` again. At most
   three rounds before you show it.
2. **Show the person the contact sheet** (give its path, or add `--open`),
   and say what the film is, scene by scene.
3. **Take their notes in plain words** ("the card lands too hard", "hold
   here longer", "make it yellow"). Turn each into the smallest `.reel`
   edit that does it, say which lines changed, and show the stills again
   (`stills --changed`). For a note about one moment, `--at` that moment
   first is quicker still; finish with the sheet.

Editing the `.reel` never rebuilds the app. Editing `host.dart`,
`kit.dart`, the app's Dart or its assets does: the next `stills` or
`render` rebuilds first (minutes).

**Check:** the person says it reads right.

### 7. Render, and export the rest

```bash
dart run blaq_reel render app_reels/shots/<film>.reel
```

It writes `app_reels/out/render/<film>/<film>.mp4` with its sound mixed
under it (-16 LUFS), prints the path, the frames, the length and how long
it took, and keeps `<film>.report.json`, `<film>.sound.wav` and
`launch.txt` beside it. A 30-second film takes about 2 to 6 minutes.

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

### 8. Hand over

Tell the person:

- where every file is;
- what is a placeholder (the synthesized pad, a `say:` draft voice) and
  any licence duty (an OpenAI voice must be disclosed);
- that the film is the `.reel` file, which they can edit or ask you to
  edit;
- how to open the editor if they want to adjust by hand:

  ```bash
  dart run blaq_reel edit app_reels/shots/<film>.reel
  ```

  It opens that film, building the Mac app first when it is stale
  (minutes; the film itself never needs a build). The editor saves into
  the `.reel`, and reads it again by itself when it changes on disk with
  nothing unsaved. There they can drag parts and keys
  on the canvas, edit the script in its Script pane, set the export,
  render, and pin notes that Claude answers by editing the script (this
  needs the `claude` CLI on the Mac).

## How the machine behaves

- **The build.** `render`, `stills`, `export`, `repeat` and `edit` find
  the Mac build (the editor package's, `app_reels/editor/build/macos/…`)
  from the film's path and rebuild it when anything it is made from
  changed: the app's `lib/`, `app_reels/**/*.dart`,
  `assets/`, the pubspecs and locks, the editor's `macos/`, or a
  path-dependency package. The build is a **profile** build (`--mode
  debug` for another): several times faster to render than debug, with the
  same pixels. It takes minutes; the first launch of a fresh build is
  slower than the next. `.reel` files, sounds and media are read at run
  time and never cause a rebuild. `--no-build` uses the build as it is.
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

## Editing an existing film

Read the `.reel` first. Make the smallest edit that does what is asked,
keep its remarks (`//` lines) and its `note` blocks, and never edit a note
someone pinned. A `note` block left open (`status open`) is a request: you
may answer it by editing the script and adding a `reply`. Then `lsp
--check`, `stills`, look, and show.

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
