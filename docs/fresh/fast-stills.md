# Fast stills: the edit → look loop

Date: 2026-10-22. Worktree `blaqreel-fast-stills`, branch `fast-stills` (off `origin/main`). Nothing pushed.

**Result.** A full contact sheet of a 20 s, 3-scene film went from 28.3 s to 16 s, a note about one scene from 28.3 s (a full sheet, the only way to see everything) to 7–12 s with `stills --changed`, a single still from 7–12 s to 3–6 s, and a full render from 162 s to 54–60 s. Every still is still byte for byte the frame a full render draws, and `repeat` still passes.

## The test bed

- A new `flutter create` app (`fast_app`, iOS and Android), BlaqReel under `dev_dependencies` (git) with a `pubspec_overrides.yaml` pointing at this worktree's `blaq_reel` by path. `init`, then two screens of its own beside the counter: a task list (`Card`s of `ListTile`s) and a week's numbers (`StatCard`s).
- The film, `app_reels/shots/promo.reel`, 20 s at 1080×1920, 30 fps, 600 frames:
  - `home` 7 s: the counter on the 3D phone, the camera easing round it, the `FloatingActionButton` lifted with a spring, two taps;
  - a 0.6 s `push left`;
  - `tasks` 7 s: its own ground, a line of words rising in, the second `Card` lifted;
  - a 0.8 s `crossfade` (one camera through it);
  - `stats` 7.4 s: words, the second `StatCard` lifted and moved;
  - a film-level title over the first scene, and a music pad (`sfx --pad 21`), no voice.
- Every command took the lock `/Volumes/BlaqSSD/work/code/.blaqreel-render-lock` by name. No voice-over, so nothing reached `~/.blaqreel`.

**The machine:** an M4 Mac mini (10 cores, 24 GB), load average 12.7–15.8 for every number below until the last batch (19.8–28.8): another account's Dart tooling kept about seven cores busy all along. Each case was run two or three times; the spread was under 1.3 s for stills and 6 s for renders.

## Where the time went (before)

`stills` and `render` now end with a line that says this, and write a `timings` block; the "before" numbers were taken with that line added and nothing else changed.

### Stills, debug build (the old default)

| Stage | All 14 stills (588 frames) | One still early in a scene (`--at 7.5s`, 34 frames) | Late in a scene (`--at 12.4s`, 181) | In the last scene (`--at 19s`, 193) |
| --- | --- | --- | --- | --- |
| `dart run` itself | 1.2 s | 1.2 s | 1.2 s | 1.2 s |
| staleness check | under 0.05 s | under 0.05 s | under 0.05 s | under 0.05 s |
| launch to first frame | 0.8 s | 0.8 s | 0.8 s | 0.8 s |
| fonts, host, sound, 3D stage | 0.2 s | 0.2 s | 0.2 s | 0.2 s |
| **warm-up pass** | **16.1 s** | **3.5 s** | **7.2 s** | **7.5 s** |
| the frames, drawn | 4.3 s | 0.8 s | 2.1 s | 1.9 s |
| capture (and its SHA-256) | 2.3 s | 0.2 s | 0.2 s | 0.2 s |
| PNGs | 2.6 s | 0.1 s | 0.2 s | 0.1 s |
| contact sheet | 0.3 s | — | — | — |
| quit | under 0.1 s | under 0.1 s | under 0.1 s | under 0.1 s |
| **Wall** | **28.3 s** | **7.1 s** | **12.2 s** | **12.0 s** |

What the numbers said:

1. **The warm-up is most of it** (57 % of a full sheet). Each frame is drawn, given **12 ms of real time**, drawn again and settled, so work the app does off its main isolate (flutter_svg parses icons in an isolate outside debug builds) lands in the caches before the frame is drawn for real. 588 × 12 ms is 7.1 s of plain waiting. The first frames of a mount cost more (the scene finds its parts), and every run ends with 0.7 s of fixed pauses.
2. **Hashing a frame took 140–150 ms**, in debug and in profile alike: `package:crypto` over 8.3 MB. That was most of the stills' capture and, in a render, more than everything else together.
3. **The PNGs** (FFmpeg, one at a time, about 180 ms each) came after the drawing, not beside it.
4. **Launching costs little on this app:** 0.8 s to the first frame, 0.2 s more to be ready. `dart run` itself is another 1.2 s on every call.
5. **A still replays its scene from the frame that scene mounts on.** A still late in a scene costs that scene's frames; a still in a join costs the whole of the earlier scene too.

### Render

| Stage | Debug (old default) | Profile, before the changes |
| --- | --- | --- |
| warm-up | 16.3 s | 11.6 s |
| frames, per frame: draw / read back / SHA-256 / to FFmpeg | 8.7 / 21 / **148** / 54 ms | 3.2 / 22 / **144** / 29 ms |
| the 600 frames on the clock | 141 s (4.3 frames/s) | 119 s (5.0 frames/s) |
| closing the encoder | 0.7 s | 0.6 s |
| the mix | 2.1 s | 1.8 s |
| **Wall** | **162 s** | **135 s** |

**Debug and profile frames are the same.** All 600 frames of the profile render had the same SHA-256 as the debug render's.

### Builds

| Build | Time |
| --- | --- |
| Debug, after an edit to BlaqReel (incremental) | 19–46 s |
| Profile, the first | 95 s |
| Profile, after an edit to BlaqReel | 73–91 s |

## What changed

| | Before | Now |
| --- | --- | --- |
| **Build mode** | debug | **profile** for `render`, `stills`, `export`, `repeat` and `edit` (`--mode debug` keeps the old one). AOT-compiled Dart: a frame draws in 3–4 ms where debug took 9–13, and the first frames of a launch are not compiled as they come. Same pixels (above, and again below). `doctor` names the modes built. |
| **Frame hash** | `package:crypto`, ~145 ms a frame | **CommonCrypto's `CC_SHA256`** through `dart:ffi` (`lib/src/clock/frame_hash.dart`), the same digest, **~5 ms**. `package:crypto` stays the fallback off Apple platforms. |
| **PNGs** | written after the drawing, one at a time | each still's PNG is started as it is captured and made while the next frames draw; the run waits for them only at the end |
| **`stills --changed`** | every call drew every still | each still in `stills.json` has a **key**, a SHA-256 of what its pixels are made from (below); a still whose key is in the last sheet is read back from its PNG, **checked against its recorded hash**, and kept. Only the rest are drawn, in as few runs as before |
| **Warm render app** | every call launched the app | `stills` hands its job to a render app it left up (`--warm` minutes, 10; `off` for none). It reads the film afresh each time, takes the render lock only while it draws and lets it go after, and is watched as a launch is (below) |
| **A display change mid-run** | a render warned; stills said nothing, and could keep such frames forever with `--changed` | the run is **drawn again** once, on the display as it is now; if it changes again, its stills are marked, given no key (so never kept), and the command warns |
| **Where the time went** | — | `render` and `stills` end with `time: check 0.0 s · warm-up 11.3 s · draw 2.3 s · capture 0.4 s · sheet 0.2 s (warm …)`; the report and `stills.json` carry `timings` |

### The key of a still (`lib/src/export/still_keys.dart`)

A frame shows the film level and the scenes on it: one, or two through a join. A scene is drawn on its own clock from its mount, and only a join reaches across two scenes (the camera a crossfade carries, a morph's two parts; `evaluateFilm`). So frame n's key covers:

- the film level as a frame draws it: size, rate, length, grounds, titles;
- n;
- each scene showing on n: its JSON without notes, music or cue sounds, its first frame, and the joins on either side of it;
- the launch: the build (its executable and compiled Dart, by path, size and time), grounds swapped with `BLAQ_REEL_GROUNDS`, alpha and pixel ratio, and the voice-over's captions.

Notes, music, cues, remarks, the export block and other scenes change no key. A scene's length moves every later frame, so it changes them all. `test/still_keys_test.dart` checks each of these on a three-scene film.

### The warm app (`lib/src/export/warm.dart`, `ShotApp._serve`)

- **Starting it.** `stills` launches the Mac build detached, with `BLAQ_REEL_RENDER` set (so the runner hides its window and keeps it out of App Nap) and `BLAQ_REEL_SERVE=<state file>`. The app brings its fonts, host and 3D stage up, listens on 127.0.0.1 and writes `app_reels/out/warm/stills-<mode>.json`: pid, port, a token, its build, the protocol. It is not up within `--start-timeout`: killed, and the call launches cold.
- **A job.** One line of JSON (the token, the lock, the job's environment), then the app's own lines back, then `{"exit": n}`. Jobs are taken one at a time; each reads the `.reel` again, prepares its sound, and draws exactly what a cold launch would, warm-up included.
- **The lock.** The app takes the lock it is given (`mkdir`, the same `RenderLock`) when a job starts and lets it go when it ends. Idle, it holds nothing.
- **The watchdog.** Waiting for the lock is not a stall. Once the app says it holds the lock, a gap of `--stall-timeout` between lines gets its stacks sampled, the app killed (SIGTERM, then SIGKILL), its state file removed, and the lock it held removed. An app that dies mid-job has its lock removed only if it never said it let it go.
- **Ending.** It quits after `--warm` minutes idle; when its state file goes (`--warm off` removes it, and so does a command whose build is newer, which then ends it); when a job fails; or when the command that sent the job goes away mid-job.
- **Why it is safe.** Stills already rest on this: a render's frames are drawn after a warm-up pass that played every frame (taps, typing) in the same process, and a still's after a warm-up of only its own run, and the two match. So nothing a pass leaves behind may reach a frame. A warm job is one more pass in the same process, and keeps its own warm-up. The proof below draws warm stills after other jobs, an edited film among them.

## After

Profile build, warm app, the same film and machine (load 12.7–15.8, the last batch 19.8–28.8).

| Call | Before (debug) | After | |
| --- | --- | --- | --- |
| All 14 stills | 28.3 s | **15.9–16.5 s** | warm-up 11.3 s, draw 2.3 s, capture 0.4 s, sheet 0.2 s |
| One still early in a scene (`--at 7.5s`) | 6.9–7.6 s | **3.1–3.3 s** | warm-up 1.4 s, draw 0.1 s |
| One still late in a scene (`--at 12.4s`) | 11.7–12.6 s | **5.9–6.2 s** | warm-up 4.0 s, draw 0.5 s |
| One still in the last scene (`--at 19s`) | 11.9–12.1 s | **6.4 s** | warm-up 4.2 s, draw 0.6 s |
| **One note about `tasks`** (a lift time), then `stills --changed` | 28.3 s (a full sheet) | **11.4–12.0 s** | 6 drawn, 8 kept (390 frames: the `home → tasks` join replays `home`) |
| One note about `stats`, then `--changed` | 28.3 s | **11.6–12.6 s** | 5 drawn, 9 kept |
| One note about `home`, then `--changed` | 28.3 s | **7.3–8.5 s** | 5 drawn, 9 kept (202 frames) |
| No change, `--changed` | 28.3 s | **2.0–2.9 s** | all 14 read back and checked |
| `render` | 161–164 s | **54–60 s** | warm-up 11.4 s, frames 38–44 s (draw 3.8, read back 22, SHA-256 4.8, FFmpeg 42 ms a frame), mix 2.2 s |
| `render --mode debug` | 161–164 s | about 80 s (its rebuild aside) | frames 56 s: the hash was most of debug's time too |

What each change bought, on the full sheet: profile 28.3 → 20.1 s; the native hash and the PNGs alongside 20.1 → 16.1 s; the warm app another 0.2–0.5 s a call here. On this app the warm app saves little: its launch is 0.2 s and it is ready 0.1 s later. It is there for apps whose launch is long: in the headless report a Khumio `stills --at 1s` took 21 s for 31 frames (debug), nearly all of it start-up.

### The loop, timed

The edits an agent would make for three notes, each followed by `stills --changed` (warm), after a first full sheet:

```
full sheet          15.5 s   check 0.0 s · warm-up 11.2 s · draw 2.2 s · capture 0.4 s · sheet 0.2 s
note on tasks       11.7 s   kept 0.5 s · warm-up 7.7 s · draw 1.4 s · capture 0.2 s · sheet 0.2 s
note on stats       11.7 s   kept 0.4 s · warm-up 7.8 s · draw 1.4 s · capture 0.2 s · sheet 0.2 s
note on home         7.3 s   kept 0.5 s · warm-up 4.3 s · draw 0.7 s · capture 0.1 s · sheet 0.2 s
no change            2.5 s   kept 0.9 s · sheet 0.3 s
```

## The proof

All on the final code (`proof.sh`, then a byte compare of every PNG and hash):

| Check | Result |
| --- | --- |
| Cold stills (`--warm off`), all 14, against a full render's frames (`BLAQ_REEL_FRAMES`, PNGs from the same writer) | **14 of 14 byte-identical** (`cmp`, and each still's SHA-256 against the render report's) |
| Warm stills, all 14, drawn after a warm job on an **edited** film | **14 of 14** |
| Warm `--at 7.5s,12.4s,19s` (early, late, last scene) | **3 of 3** |
| The loop: a full sheet, then three edits (one scene each) with `--changed`, against a full render of the edited film | **14 of 14**, 9 of them kept from earlier sheets |
| `repeat --runs 2` (profile) | **both runs match on all 600 frames**, and the decoded sound sample for sample; both match the proof's render too |
| `render --mode debug` against the profile render | **0 of 600 frames differ** |
| A display change faked on frame 420 of a cold sheet (`BLAQ_REEL_METRICS_AT=420`) | the run was drawn again; all 14 then matched the render |

**One real display change was caught on the way.** In the first proof, the cold sheet's last four stills (frames 414–587) differed from the render. The app had been told, at step 389, that the window's metrics changed (`metrics: 1600.0x960.0 at 1.0x`, held back): the same thing a render warns about ("frames after it may not match another launch"). Stills said nothing then, and `--changed` would have kept those frames for good. That is why a run now redraws itself after such a change. A warm app starting, or quitting, during another app's run was tried four times and caused no such change.

## Tried and dropped

| Idea | Why not |
| --- | --- |
| A shorter warm-up (no 12 ms a frame, fewer frames, skipped for content seen before) | It is two thirds of what is left, but it is what makes a still match a render in an app whose screens do work off the main isolate (flutter_svg's icons in profile and release). Nothing can see that work finish, so anything shorter is a guess. Kept as it is. |
| Scenes in parallel in one launch | One frame clock, one binding: two scenes cannot be on two times at once. Two launches would break the one-render-at-a-time rule. |
| A scene's state cached at keyframes | A scene's state is its widgets' (animations, scroll positions, typed text, the host's own state), which cannot be saved and put back. Replay from the mount stays. |
| Smaller stills for the contact sheet | The sheet takes 0.2–0.3 s; the full-size PNGs are what must match a render. |
| Hashing on isolates | Written first and replaced before it ran: CommonCrypto made it pointless. |

## Not done

- **Khumio was not measured** (the test bed was a new app, as asked). The warm app should matter more there; that is not shown.
- **The `dart run` start (1.2 s a call)** is left: it is pub's, before BlaqReel runs.
- **The warm app is for `stills` only.** `render`, `export` and `repeat` launch fresh: their launch is under 1 % of their time.
- **A render still only warns on a display change**; it does not redraw.
- **`stills --changed` reads its PNGs back through FFmpeg** (0.4–0.9 s for 14).
- **The editor's own Render button** is unchanged (its build's mode is whatever it was built in).
- **Profile builds take longer than debug ones** (73–91 s against 19–46 s after a BlaqReel edit). Editing the `.reel` never builds, so the loop does not pay it. An edit to BlaqReel's own `lib/cli` still rebuilds the app.

## Files

| Path | What |
| --- | --- |
| `blaq_reel/lib/src/export/warm.dart` | `WarmApp` (the command's side), `WarmState`, `buildIdentityOf`, the protocol |
| `blaq_reel/lib/src/export/still_keys.dart` | `stillKey` and what it covers |
| `blaq_reel/lib/src/export/timings.dart` | the `time:` line |
| `blaq_reel/lib/src/clock/frame_hash.dart` | `frameSha256` through CommonCrypto |
| `blaq_reel/lib/src/shot/shot_app.dart` | `BLAQ_REEL_SERVE` (the warm app's side), `BLAQ_REEL_STILLS_KEEP`, keys and kept stills, PNGs alongside, the redraw on a display change, `LaunchStamps` |
| `blaq_reel/lib/cli/mac_render.dart`, `cli.dart` | `--changed`, `--warm`, the time line |
| `blaq_reel/lib/cli/mac_app.dart`, `doctor.dart` | `defaultBuildMode` (profile) |
| `blaq_reel/test/still_keys_test.dart`, `warm_test.dart`, `frame_hash_test.dart`, `mac_app_test.dart` | the tests |
