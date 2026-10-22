# Fresh project, headless: render and stills from the terminal

Date: 2026-10-22. Worktrees: BlaqReel `fresh-headless` (`blaqreel-fresh-headless`, off `flutter-bridge`), Khumio `fresh-headless` (`khumio-fresh-headless`, off Khumio's `flutter-bridge`).

**Result: done.** An agent (or a person) never opens the editor. It writes or edits a `.reel`, then:

```bash
cd khumio
dart run blaq_reel stills app_reels/shots/promo.reel     # PNGs + contact.png to read
dart run blaq_reel render app_reels/shots/promo.reel     # the MP4 with its sound
```

Both find the app's Mac build, or build it when it is missing or stale. Both take the machine's render lock themselves, run the app with its window out of sight, and watch it. A launch that never draws, or stops drawing, is killed: it can no longer sit for an hour holding the lock.

## What was built

### `blaq_reel render <film.reel>`

A `.reel` goes through the Mac path. A reel's JSON spec (`render <name>`) keeps the old `flutter test` path, unchanged.

1. **The build.** Where the build lives (`--mode debug|profile|release`, default debug):
   - **An app set up by `init`** has the editor package `app_reels/editor/`. Its build is `app_reels/editor/build/macos/Build/Products/<Mode>/*.app`, made there with `nice flutter build macos --<mode> -t ../editor_main.dart`.
   - **An app without it** (Khumio's bridge, which depends on BlaqReel directly) uses its own `build/…`, made from the app's folder with `-t app_reels/editor_main.dart`.
   - The log goes to `app_reels/out/build/`.

   It is rebuilt when:
   - it is missing;
   - or anything it is made from is newer than its newest product (the executable, `*.debug.dylib`, `kernel_blob.bin`, the App framework).
   - What it is made from:
     - the app's `lib/`, `app_reels/**/*.dart` and `assets/`;
     - the building package's `macos/` (not `Pods`, `ephemeral`, `xcuserdata`);
     - the pubspecs, locks and overrides of the app, the editor package and the workspace;
     - every package taken from a folder of its own. Those are read from the building package's `package_config.json`: anything outside the pub cache and the Flutter SDK. So an edit to BlaqReel itself (a path dependency) rebuilds too.
   - It does not count what the render reads at run time: `.reel` files, `app_reels/out/`, sounds, media.
   - The whole check stats about 770 files and takes 0.4 s on this machine.
   - `--app <.app or executable>` uses that build as it is. `--no-build` uses whatever build is there, saying it is stale.
2. **The launch** is the render mode the editor's Render button uses (`BLAQ_REEL_RENDER`, `BLAQ_REEL_SHOT`, `BLAQ_REEL_ROOT`).
   - It runs under the render lock and the watchdog (below).
   - The window is hidden (below).
   - The app's own lines are shown as they come; progress is shown every 30 s.
3. **The output** is the path the editor's Render button writes: `app_reels/out/render/<film>/<film>.mp4` (`--out` elsewhere), with step 5's mix laid under it. Beside it:
   - `<film>.report.json` (every frame's SHA-256, the sound section);
   - `<film>.sound.wav`;
   - `launch.txt` (everything the app printed).
4. **It prints:**

```
/…/khumio/app_reels/out/render/khumio-promo/khumio-promo.mp4
  900 frames, 30.00 s of video at 30 fps, 6.9 MB; rendered in 5 min 34 s (the launch: 261 s on the frame clock)
  sound: 1 music, 35 cue sounds, 1 voice lines, -16.0 LUFS
  report: /…/khumio-promo.report.json
```

   - The script's folder finds the app: the nearest folder above it with a `pubspec.yaml` and `app_reels/`. So it can be run from anywhere.
   - The film's name comes from the script's first `film "…"` or `scene "…"` line.

### `blaq_reel stills <film.reel>`

- **Which moments:**
  - `--at 0.5s,2s,45f` (seconds, `ms` or frames);
  - `--every 1s`;
  - by default four a scene (6 %, 35 %, 65 % and 94 % of the way through it) and the middle frame of each join: 14 for the promo.
- **Fast: only the frames needed are drawn.** Seeking is not possible on the frame clock: a scene's app has to run from its mount. So each still is replayed from the first frame of the earliest scene showing on it, which is where a full render mounts that scene.
  - Stills that can be reached by carrying on are reached that way. When jumping to the next still's scene start draws fewer frames, the run jumps (`stillRuns`).
  - Only the stills are captured. Nothing is hashed or encoded but them.
  - The warm-up covers the same frames.
- **Out** (`app_reels/out/stills/<film>/`, emptied of last time's PNGs first):
  - `f0287-9.57s.png` and the like;
  - `contact.png`: every still in a grid, each labelled `scene → scene · time · frame`, under a title line. 225 × 400 cells for 9:16, the sheet at most 2,000 px wide, as near 16:10 as the count allows. The promo's is 1,655 × 930.
  - `stills.json`: frames, times, scenes, files, each still's RGBA SHA-256, the runs drawn.
- **The stills are the render's frames, byte for byte.** All 14 promo stills have the same SHA-256 as the full render's frames at those numbers (checked against `khumio-promo.report.json`).

![The promo's contact sheet](contact-promo.png)

### The watchdog (every Mac-path launch)

`AppLaunch` (`lib/src/export/launch.dart`) runs every launch: `render`, `stills`, `repeat`, `export`, `export`'s planning launch and the editor's Export dialog (which uses the queue).

- **Start-up.** The app prints its first line (`blaq_reel shot: started: the first frame is up`) once the engine has drawn its first frame and the render begins.
  - No such line within `--start-timeout` (default 120 s): the app is killed.
  - It is then launched **once more**. A second miss fails.
- **Stall.** Once started, no line for `--stall-timeout` (default 180 s): killed, not retried.
  - The app prints progress at least every 2 s while it draws: `warming up: n/N` in the warm-up pass, which was silent before, and `frame n of N` in the render.
  - It also prints when the 3D stage is up, when the first frame is drawn and when the clip is closing.
  - So the longest quiet stretches left are voicing a line and mixing the sound.
- **A plan launch** (`export` asks the app for its jobs) prints nothing. It must be done within the start-up time.
- **Before a kill,** the hung app's stacks are written next to the launch's log with macOS `sample` (1 s): `launch.txt.hang-1.txt`, `run1/hang-1.txt` and so on. The next hang will show where it was stuck.
- **The kill:** SIGTERM, then SIGKILL after 3 s.
- **The lock is always let go:** after the launch, after a failure, and on Ctrl-C or SIGTERM to the command.
- **The failure says why:** `The render failed: the app drew no first frame in 120 s (2 launches); killed.` and where the log is.
- `--start-timeout off` and `--stall-timeout off` turn the checks off.

### The render lock

`RenderLock` is the `mkdir` lock scripts already use (`until mkdir <lock>; do sleep 30; done … rmdir <lock>`), so commands, the editor and hand-run scripts all take turns. It writes nothing inside the folder, so a hand `rmdir` still works.

- **`render` and `stills` take it by default.** `--lock <folder>` picks another; `--lock none` takes none.
- **The machine's default lock is, in order:**
  1. `$BLAQ_REEL_RENDER_LOCK`;
  2. the folder named on the one line of `~/.blaqreel/render-lock`;
  3. `~/.blaqreel/rendering`.
- **On this machine** I wrote `~/.blaqreel/render-lock` containing `/Volumes/BlaqSSD/work/code/.blaqreel-render-lock`. So every checkout's `render` and `stills` meet the lock the other builders take by hand. The public code names no machine path.
- **`repeat` and `export` take a lock only when asked** (`--lock <folder>`, or `--lock machine`).
  - Their docs and habits say to wrap them in the lock by hand. Taking it by default as well would deadlock against that wrapper.
- **While waiting,** a command says so once, then every 10 minutes: `waiting for the render lock … (held since 15:47; if you took it yourself, pass --lock none)`.

### Other changes

- `repeat` and `export` gained `--start-timeout`, `--stall-timeout` and `--visible`; `export`'s `--lock` now takes `machine` too. Their launches go through `AppLaunch`, and the queue keeps its progress and Stop.
- **Export jobs now open on the first display too.** The runner pinned only `BLAQ_REEL_RENDER` launches there. An export job (`BLAQ_REEL_JOB` alone) opened on whichever display had the focus, which is exactly what changed pixels in step 4.

## The hidden window

**Result: hidden, and identical to a visible-window render. It is the default.** `--visible` (or `BLAQ_REEL_VISIBLE=1`) shows the window as before.

### How it is hidden

`khumio/macos/Runner/MainFlutterWindow.swift`, in any render launch (`BLAQ_REEL_RENDER`, `BLAQ_REEL_JOB` or `BLAQ_REEL_PLAN`):

- **`NSApp.setActivationPolicy(.prohibited)`**, before launch finishes:
  - no Dock icon, no menu bar;
  - the app can never become active, so it can never take the focus;
  - and its window is never ordered onto a screen.
- The window is also:
  - fully clear (`alphaValue = 0`);
  - passing clicks through;
  - without a shadow;
  - out of the Window menu, Mission Control and ⌘`.
- **The window's frame stays where a shown one would be,** on the first display, in sRGB. Its `screen` is the first display, as before.
- **The app is kept out of App Nap** (`beginActivity(.userInitiated, .latencyCritical, .idleSystemSleepDisabled)`) for every render, hidden or not.
  - App Nap throttles the timers of an app with no visible window, and the frame clock's real pauses are timers.
  - `BLAQ_REEL_FLOAT` used to be the only way to get this.
- **The runner prints what macOS made of the window,** two seconds in:

```
blaq_reel window: on display  (AirPlay) (1) (sRGB IEC61966-2.1), window sRGB IEC61966-2.1, hidden (clear)
blaq_reel window: app active false, key false, on screen false, seen false, alpha 0.0
```

Rendering does not need the window. Frames are driven straight through `handleBeginFrame`/`handleDrawFrame` (`FrameDrive.direct`) and read back with `toImage`; the window never showed them anyway. So nothing waits on a vsync or a drawable.

### The proof

The promo, 900 frames with its sound, debug build, all on display 0 (the 75 Hz one):

| Launches | Window | Frames | Sound (decoded PCM) | Frame 0 |
| --- | --- | --- | --- | --- |
| `render` (1) | hidden | — | `2f4b9bae707c` | `99f88eb29c2b` |
| `repeat --runs 2` | hidden | 2 of 2 match on all 900 | both `2f4b9bae707c` | `99f88eb29c2b` |
| `repeat --runs 2 --visible` | shown | 2 of 2 match on all 900 | both `2f4b9bae707c` | `99f88eb29c2b` |
| All five against each other | | **0 of 900 frames differ** | **all the same** | |
| Step 5's `repeat.json` (3) and step 6's (2), made earlier with the window shown | shown | **0 of 900 differ from the hidden render** | `2f4b9bae707c` in all | `99f88eb29c2b` |

- That is three hidden launches, against two shown launches today and five from earlier steps, all identical frame for frame and sample for sample.
- The evidence is in `repeat-hidden.json` and `repeat-visible.json` here, and in `docs/step5/repeat.json` and `docs/step6/repeat.json`.
- **Focus.** A sampler of the front app (`lsappinfo front`, every 0.5 s, over the stills run and the five renders) never once saw the render app in front. In every launch's log the app reports `app active false, key false`.
- **One limit of the visible comparison.** Today's two visible launches ran while the displays were locked (macOS reported `seen false` for the shown window too). The earlier steps' visible launches were made with the displays awake, and they match too.

### Two variants

- `BLAQ_REEL_HIDE=clear` (the default) and `BLAQ_REEL_HIDE=out` (`orderOut` after launch) are both in the runner.
- With the `.prohibited` policy, the window is not ordered onto a screen in either case (`on screen false` above), so the two are the same in practice.
- `out` was not given its own repeat.

### In `init`'s window too

After the setup builder's work was merged in, the window a new project gets is written by `init` from `mainFlutterWindow` (`lib/cli/mac_setup.dart`). That template now holds the same lines as Khumio's runner:

- the `rendering` and `hidden` flags;
- `setActivationPolicy(.prohibited)`, `alphaValue = 0`, `ignoresMouseEvents`;
- the first display for every render kind;
- the window state printed two seconds in;
- the App Nap activity.

`init` used to leave any window that was not `flutter create`'s stock one alone. It now also brings a window written by the earlier template up to date, when that window is untouched. A window the person changed is still kept. Both are tested in `test/mac_setup_test.dart`.

### A new app, from `flutter create` to a video, headless

After the merge, on a new app in my own sandbox (`flutter create --platforms=ios,android`, BlaqReel as a path dev dependency, nothing else):

| Step | Result |
| --- | --- |
| `dart run blaq_reel init --no-ai` | `app_reels/`, the editor package `app_reels/editor/` with its macOS target and the hidden-window runner, the launcher, `shots/first.reel` |
| `dart run blaq_reel stills app_reels/shots/first.reel` | **built the editor package itself** (`flutter build macos --debug -t ../editor_main.dart` in `app_reels/editor/`, 137 s). Then 4 stills, 141 of 150 frames drawn, window `hidden (clear)`, 2 min 40 s in all (`contact-fresh-app.png`) |
| `dart run blaq_reel render app_reels/shots/first.reel` | no rebuild (current); `app_reels/out/render/first/first.mp4`, 150 frames, 5.00 s (ffprobe: h264, 150 frames, 5.000 s); 62 s. The starter has no sound, and it says so |
| `dart run blaq_reel repeat app_reels/shots/first.reel --runs 2 --lock machine` | both match the render on all 150 frames (frame 0 `a15bcc16640d`) |
| the stills against the render | all 4 byte-identical |

![The new app's contact sheet](contact-fresh-app.png)

**Lost line.** In that launch the runner's second window line (`app active …`) was missing from the log. Swift's `print` into a pipe is buffered, and the app's exit does not flush it. Both the template and Khumio's runner now `fflush(stdout)` after each window line. That last change was not rebuilt and rerun.

## Timings

This machine was loaded throughout (load average 18–34, with another builder rendering between my launches).

| What | Time |
| --- | --- |
| Debug Mac build, clean | 366 s |
| Debug Mac build after a BlaqReel edit | 322–580 s |
| Staleness check | 0.4 s |
| `render` of the promo (warm-up 43 s, 900 frames 261 s, mix 7 s) | 5 min 34 s, start to finish |
| `repeat` launches, hidden | 316 s, 409 s |
| `repeat` launches, visible | 336 s, 177 s |
| `stills`, 14 default moments: 883 of 900 frames drawn, 14 captured | 2 min in the app (warm-up 51 s, stills 70 s); 6 min 38 s with its build |
| `stills --at 1s`: 31 frames | 21 s |

- Stills of a film need nearly every frame drawn when every scene has a still, because each scene must be replayed from its mount. They save the capture, hashing and encoding of the other frames: 70 s against 261 s for the render's frames.
- A still early in each scene is much cheaper: `--at 1s` drew 31 frames.

## The watchdog on the real app

| Run | What happened |
| --- | --- |
| `stills … --start-timeout 1` | Launch 1: no first frame in 1 s, its stacks written (`hang-1.txt`, the main thread still in `dyld` loading the app), killed. Launch 2: the same, killed. **Failed**, with "the app drew no first frame in 1 s (2 launches); killed". The lock was gone afterwards. |
| `stills … --stall-timeout 1` | Started; a 1 s quiet stretch after the first frame. **Killed as a stall** ("made no progress for 1 s"), not retried; the lock was gone afterwards. |
| `stills … --stall-timeout 4` | Never quiet for 4 s: ran to the end. |

**On a short timeout the app can finish during the 1 s `sample`.** In both runs above it finished its single still while being sampled. The run still counts as failed: once the watchdog fires, the launch has failed. A real hang does not finish.

## Tests

- **`test/launch_test.dart`** (12), with a scripted fake `Process`:
  - a launch that starts and exits is left alone;
  - a missed start is killed and launched again, then passes;
  - two missed starts fail with the reason;
  - a stall is killed and not retried;
  - steady lines keep a long launch alive;
  - a wedged app that ignores SIGTERM gets SIGKILL;
  - a plan launch must finish within its start;
  - `stop()` ends a launch and its retry;
  - timeouts read as seconds or `off`;
  - the lock waits for another holder, then takes it and lets it go;
  - `around` lets the lock go when the body throws;
  - the machine default's order.
- **`test/stills_test.dart`** (12):
  - moments (seconds, ms, frames, errors);
  - the pick's round trip to the app;
  - the default stills on the promo's shape;
  - `--every`;
  - clamping at the end;
  - `replayFrom`;
  - runs that carry on or jump;
  - one run for stills in every scene;
  - contact sheet layouts, tall and wide;
  - the sheet drawn as a PNG of the layout's size.
- **`test/mac_app_test.dart`** (9), with the editor package's build place and target, and the app's own without one, among them:
  - current when nothing changed;
  - stale on the app's Dart, runner or pubspec;
  - not stale on scripts, outputs, ephemeral files or Pods;
  - stale on a path package's change;
  - missing;
  - path packages leave out the pub cache and the SDK;
  - the app and film name of a script.
- **The whole suite after merging `flutter-bridge` (with the setup work): 1,363 pass, 1 skipped.** Before the merge: 1,333.
  - In the full run, two tests that start `dart run blaq_reel` as a subprocess (`looks --narrated --json`, the LSP over stdio) timed out at 30 s while the CLI recompiled under load.
  - Both pass when rerun.
- **`test/mac_setup_test.dart`** gained 2: `init`'s window hides a render, and an earlier template's window is brought up to date while a changed one is kept.
- `dart analyze` is clean on `blaq_reel`.

## What went wrong on the way

1. **The build step stopped the command silently.** Streams were turned into futures with `asFuture` after the build had ended. A future taken after its stream is done never completes, the VM ran out of work, and `stills` exited 0 after building, saying nothing. Fixed: the futures are taken when the streams are listened to.
2. **A redirect into `app_reels/out/` before the folder existed** lost the first stills run's log. That was my mistake, not the tool's.

## Not done, and caveats

- **The editor's own Render button** still launches with a bare `Process.start`, without the watchdog. It does get the hidden window, since the runner hides any render launch.
  - Its Export dialog is watched (through the queue).
  - I left `studio_app.dart` alone because the parallel builder is changing the editor.
- **The cause of the 22 Oct hang is still not known.**
  - Now every hang is killed with its stacks written.
  - The app says how far it got (started, 3D stage up, first frame drawn, warming up).
  - App Nap is ruled out for every render. It was a likely suspect for a render whose window got covered on a loaded machine.
- **A stale build is rebuilt for any edit to a path package,** BlaqReel's own `lib/cli` included, though the app does not use the CLI. That is safe, but it means extra rebuilds while BlaqReel itself is being worked on.
- **`stills` draws through the film's own frame.** There is no `--format` for an export shape yet.
- **The frame-0 flake was not seen** in these seven launches. The rule stands: a difference from frame 0 means rerun once.

## Files

| Path | What |
| --- | --- |
| `blaq_reel/lib/src/export/launch.dart` | `AppLaunch`, `Watchdog`, `LaunchResult`, `RenderLock` |
| `blaq_reel/lib/src/export/stills.dart` | `StillsPick`, `Moment`, `stillsOf`, `replayFrom`, `stillRuns`, `ContactSheetLayout` (pure Dart) |
| `blaq_reel/lib/src/shot/contact_sheet.dart` | `drawContactSheet` |
| `blaq_reel/lib/src/shot/shot_app.dart` | `BLAQ_REEL_STILLS`, `BLAQ_REEL_WARMUP`, progress lines, the first-frame line |
| `blaq_reel/lib/cli/mac_app.dart` | Finding, checking and building the Mac app (the editor package's, else the app's) |
| `blaq_reel/lib/cli/mac_setup.dart` | `init`'s window template: the hidden window; an earlier template's window brought up to date |
| `blaq_reel/lib/cli/mac_render.dart` | `render` / `stills` for a `.reel`; the shared options |
| `blaq_reel/lib/cli/cli.dart` | Two lines each in `render` and `stills` |
| `blaq_reel/lib/cli/repeat.dart`, `export_command.dart`, `lib/src/export/queue.dart` | Through `AppLaunch` and `RenderLock` |
| `blaq_reel/test/launch_test.dart`, `stills_test.dart`, `mac_app_test.dart` | The tests |
| `khumio/macos/Runner/MainFlutterWindow.swift` (Khumio) | The hidden window, App Nap, the first display for every render kind |
| `docs/fresh/` | This report, `repeat-hidden.json`, `repeat-visible.json`, `contact-promo.png`, `contact-fresh-app.png` |

The commits are listed in the reply that hands this report over. Nothing is pushed.
