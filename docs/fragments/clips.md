# Clips: device clips (for the integration step)

What users can now do, to merge into `reference.md`, `README.md`,
`SKILL.md`, `INSTALL.md` and the changelog.

## What it is

A **device clip** is a recording of the real app on an iOS simulator or an
Android emulator, played inside the phone on a spoken word. It is for the
moments widgets can't draw: a live camera preview, a map, the system share
sheet, a permission dialog, the system keyboard, another app.

The recording is driven by a **flow** (a [Maestro](https://maestro.mobile.dev)
flow, written from the same script), so it does what the voice says. The
command line records it; a reel only reads what it left, and never starts a
simulator from inside `flutter test`.

## The `clip` action

On an anchor word, beside any other action:

```json
"do": {
  "Share": {
    "tap": {"type": "ShareButton", "text": "Share"},
    "clip": {"flow": "share", "speed": "fit", "hold": true}
  }
}
```

`"clip": "share"` is the short form (`{"flow": "share"}`).

| Key | Values | |
| --- | --- | --- |
| `flow` | a name | the flow `app_reels/clips/<name>.yaml`, recorded by `clip record` |
| `file` | a path | a video recorded by hand (`app_reels/clips/map.mp4`), made a clip by `clip import`; instead of `flow` |
| `fit` | `screen` (default), `frame` | `screen` covers the phone's screen edge to edge (a recording of another shape is cropped); `frame` shows the whole recording, contained, on black |
| `speed` | `fit`, or a rate (`1` default) | `fit` stretches or squeezes the clip to fill the rest of its line (from its anchor to the line's last word), between **0.75× and 1.5×**; a rate plays it that much faster (0.25–4) |
| `from`, `to` | seconds into the clip | play only that part |
| `hold` | `true` | after its frames run out, keep the last one until the next screen change |

It starts on its anchor (0.08 s early, as every action) and plays for its
length at its speed. It **stops at the next screen change** (a `go`, a
line's own screen, the end card), whatever its length; with `hold` it holds
its last frame until then.

**Fitting.** When `fit` would need a speed outside 0.75–1.5× (slower reads
as slow motion, faster as a skip), the clip plays at the limit and the plan
carries a `note`, printed once by the render:

```
clip "share": fitting the 1.7 s clip to the line's 3.6 s needs 0.48×; it plays at 0.75× (BlaqReel keeps speed between 0.75× and 1.5×), ending 1.3 s before the line does
```

Add `hold`, record a longer flow, or cut it with `from`/`to`.

### On screen

- It is drawn **in the phone's screen**, not over the frame: masked to the
  screen's corners, moving with the phone, the camera and a screen's push,
  under the fingertip, the spotlights, typed boxes and the moves. A `focus`
  on the same line closes in on the recording.
- It plays in the screen showing at its anchor.
- **It plays under BlaqReel's own status bar.** When a clip is cut, the
  device's bar (its clock, island or notch, icons) is found at the top of the
  first frame (`statusBand`: the marks within the top 3%, down to halfway
  through the plain strip under them) and filled with a stretched sliver of
  the app's background from just below it. The reel's single drawn bar then
  sits over the clip as over any screen: one time, and no island on a phone
  drawn without one. A screen with no bar (marks lower down, or busy all the
  way up) is left alone.
- It fades in and out over two frames (66 ms), so the drawn screen and the
  recording never show through each other.
- A `tap` on the same anchor still draws the fingertip pressing (the
  simulator does not show touches); with no `"press": true` the drawn
  screen does not react underneath.

In the plan the action carries `flow` or `file`, `fit`, `from`, `to`,
`speed` (the rate it plays at), `e` (when it stops), `hold`, and once
recorded `frames` and `fps`; `note` when fitting fell short. Before it is
recorded it is timed as 4 s (`clipLength`).

## Flows

A flow is a Maestro flow in `app_reels/clips/<name>.yaml`. Start one from a
line of the script:

```
dart run blaq_reel clip new share --from trail --line 2
```

It writes:

```yaml
# Device clip "share": the real app for line 2 of the reel "trail", on the screen "home".
#   Tap [Share], and send it to anyone, in any app you like.
# Record it: dart run blaq_reel clip record share
# The clip is cut from the step labelled "clip starts" (or the first step
# after the launch) to when the app settles after the last.
appId: app.example.trailnote
---
- launchApp:
    clearState: false
    # TODO: answer permission prompts up front, or leave them out to film the prompt:
    # permissions: { camera: allow, photos: allow }
# TODO: start on the screen "home". A deep link is quickest:
# - openLink: "yourapp://home"
# or tap your way there here, before the clip starts.
# "Share"
- tapOn:
    text: "Share"
    label: "clip starts"
# This clip plays from here.
# Let the last step finish moving before the recording stops.
- waitForAnimationToEnd
```

- The steps follow the line's anchors **from the one that plays this clip**
  (every anchor, when none does): a `tap` on a part with visible text is
  `tapOn: "<text>"`, a tap on a place `tapOn: {point: "64%,95%"}`, `type`
  is `inputText` (after tapping its field when the field shows text),
  `scroll` is `scroll`. The first of them is labelled `clip starts`.
- Anchors before the clip's are listed as comments: the reel draws them.
- A `go`, `focus`, `lift`, `count`, `pill` or `hero` is a comment (the reel
  draws it). A tap on a part with no text, how to reach the line's screen
  (a deep link), and permissions are TODOs.
- `appId` is `--app-id`, else reel.yaml's `clips.id`, else read from the iOS
  build reel.yaml names (`CFBundleIdentifier`), else a placeholder that
  `clip record` refuses.
- Getting there (a deep link, taps to the right screen, permissions) goes
  **before** the labelled step: only what follows it is in the clip.

Patrol is not supported as a driver (it would need its own build and
runner). Drive the app with Patrol, or by hand, while `clip record --by-hand`
records, or record any way you like and `clip import` the video.

## Recording

```
dart run blaq_reel clip record share [--device ios|android] [--app <build or id>] [--on <simulator>] [--force] [--keep-raw] [--by-hand] [--open]
```

1. Picks the device: **iOS**, the simulator named by `--on` (a name or
   UDID), else reel.yaml's `clips.ios.simulator`, else a booted iPhone,
   else iPhone 17 Pro, else the first iPhone; it boots it if it has to
   (`xcrun simctl boot`, `bootstatus -b`). **Android**, the running emulator
   (`--on` names a serial); it never starts one, and says how when none is
   running.
2. Installs the app **only if told how**: `--app` or reel.yaml's
   `clips.<device>.app` naming a build (a `.app` for the simulator, an
   `.apk`). An id (`--app app.example.trailnote`) or nothing means the app is
   already installed.
3. Sets a clean status bar (below).
4. Starts the screen recording: `xcrun simctl io <udid> recordVideo --codec
   h264`, or `adb shell screenrecord` (pulled off the device after).
5. Runs `maestro test --udid <id> --debug-output …` on the flow, then lets
   the screen settle for 2.5 s.
6. Stops the recording, puts the status bar back, and **shuts the simulator
   down if it booted it**.
7. Cuts the dead time at both ends (below), and writes the clip.

A failing flow stops with Maestro's last lines; the status bar is cleared
and a simulator it booted is shut down whatever happens.

reel.yaml:

```yaml
clips:
  device: ios                 # the default for clip record
  id: app.example.trailnote   # the app's id, for clip new
  ios:
    app: build/ios/iphonesimulator/Runner.app   # flutter build ios --simulator --debug
    simulator: iPhone 17 Pro
  android:
    app: build/app/outputs/flutter-apk/app-debug.apk
    emulator: emulator-5554
```

### Output

```
app_reels/out/clips/<name>/
  clip.mp4                 the cut, H.264 at 30 fps, the recording's size
  frames-<key>/frame-0001.jpg …   its frames for reels (at most 1800 px tall)
  clip.json                what it was made from (the cache record)
  maestro/                 Maestro's debug output of the run
  raw.mp4                  the whole recording, with --keep-raw
```

`clip.json`: `key`, `source` (`flow` or `file`), `input` (the flow's hash,
or the video's), `app` (the build's key, or null when it was already
installed), `platform`, `device`, `fps`, `frames`, `length`, `size`,
`trim` (`from`, `to` on the raw recording's clock), `flow` (when the clip's
first step acted and the last ended, on that clock) and `recorded`.

### Trimming

A recording holds Maestro starting up, the launch, and a wait at the end.
The cut keeps only the clip:

- **Start**: 0.3 s before the screen first moves after being still at the
  moment the labelled step acted, so the clip opens on the screen as it was
  and the movement follows. "Acted" is read from Maestro's log
  (`maestro.Maestro.tap … Tapping on element`), since a step first waits for
  its element and for the screen to settle: in the trial the tap step began
  10 s before it tapped. Without the log, as the step began.
- **End**: 0.5 s after the screen settles for good (the still stretch the
  recording ends on).
- Stillness is FFmpeg's `freezedetect` (noise -60 dB, 0.3 s at least), over
  the recording made steady at 30 fps.
- **Clocks are a guide only.** The simulator stamps frames late when it is
  busy (Maestro reading the screen): by 1–3 s in the trial. So the cut goes
  by what moved, allowing the step's time to be 1 s early. A screen that
  never stops moving (a camera, a looping animation) is cut by the clock
  instead (from the step's time to 1.5 s after the flow), which can be off
  by a second or more: adjust with the action's `from` and `to`, or record
  by hand.
- A simulator writes a frame only when the screen changes, so a recording
  ending on a still screen stops at its last change; the last frame is held
  to when it was really stopped (`tpad`).
- A simulator's recording has decode times that jump back after a long
  still; FFmpeg reads it by its presentation times alone (`-fflags
  +igndts`), or it moves later frames back by the jump.

### Recording by hand

- `clip record <name> --by-hand`: as above, but no flow runs; drive the app
  yourself (or with Patrol, from another terminal) and press Enter to stop.
  The video is kept as `app_reels/clips/<name>.mp4` and imported.
- `clip import <video> [--no-trim]`: a video from anywhere (QuickTime, a
  phone, another tool), cut from where it first moves to where it settles.
- Either plays with `{"clip": {"file": "app_reels/clips/<name>.mp4"}}`.
  Such a clip goes stale when the video changes; `clip import` it again.

### Status bars

So a clip matches BlaqReel's drawn status bar, `clip record` sets:

- **iOS**: `xcrun simctl status_bar <udid> override --time 9:41
  --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active
  --cellularBars 4 --operatorName "" --batteryState charged --batteryLevel
  100`, and `clear` after. iOS writes the time in the simulator's own clock
  format (`09:41` with a 24-hour region).
- **Android**: demo mode (`settings put global sysui_demo_allowed 1`, then
  `com.android.systemui.demo` broadcasts: clock `0941`, battery 100 not
  charging, wifi and mobile at full signal with no data type, no
  notifications), and `exit` after.

## Caching

The key is the flow file's contents, the app build's key (each file's path,
size and time in a `.app`; size and time of an `.apk`), the platform and
the device. `clip record` does nothing when the key matches and every frame
is there (`--force` records again).

A reel uses a clip when its flow is the one recorded and, when reel.yaml
names a build, the build is the one recorded; otherwise it stops with the
command, on one line:

```
The device clip "share" cannot play: the flow changed since it was recorded. Record it first: `dart run blaq_reel clip record share --device ios`
```

Other reasons: `it has not been recorded`, `the app was built again since
it was recorded`, `frame N is missing`; with no flow, how to start one
(`clip new`). The frames folder is named by the key, so a studio that has
read one recording never shows its cached frames for the next.

## Other commands

| Command | |
| --- | --- |
| `dart run blaq_reel clip list` | the flows and imported clips: recorded (length, device) or why not, with the command |
| `dart run blaq_reel doctor` | gains "Device clips (optional)": Maestro, `xcrun simctl`, adb |

Maestro is found at `BLAQ_REEL_MAESTRO`, `~/.maestro/bin/maestro`, or on
the path; adb at `ANDROID_HOME`/`ANDROID_SDK_ROOT`'s `platform-tools`, or
on the path.

## The studio

The editor's **Media** tab lists the device clips with their state (length
and device, or why not and the command), **Play**, and **Record** (or
**Record again**), which runs `clip record` as a job on the default device,
with its progress; the plan is read again when it is done. The Actions
menu gains **Device clip**. The studio's plan times a clip by its recording,
or 4 s before one. Endpoints: `GET /api/clips` (`{clips, jobs}`), `POST
/api/clips/record {name, device}`; videos from `/out/clips/…`. One
recording at a time.

## Decisions

- **The clip sits under BlaqReel's status bar**, with the device's own
  filled in when it is cut: since narrated reels draw one bar over every
  screen, a recording that kept its own showed two (and an island the drawn
  phone does not have). The device's bar is still set clean while recording,
  so a band that is not found still looks right.
- **Drawn in the screen** (a new `Layer.clips` list the stage draws after
  the status bar), not as reel media over the frame, so the mask, the
  camera, focus and the fingertip all apply.
- **`fit`: `screen` is cover, `frame` is contain on black.** A recording
  from an iPhone 17 Pro (402×874) in BlaqReel's phone (393×852) crops 0.3%.
- **Speed 0.75–1.5×** for `fit`; beyond it the limit and a note, never a
  silent distortion.
- **A clip stops at the next screen change**: it belongs to its screen.
- **Maestro** for flows: YAML, iOS and Android, no build of its own.
  Patrol is left to `--by-hand` and `import`.
- **Cut by what moved, not by the clock**, after the trial showed the
  simulator's timestamps running 1–3 s late under Maestro.
- The flow starts from the clip's anchor; earlier anchors are the reel's.
- The CLI never boots an Android emulator (which needs an AVD name and
  minutes); it uses the running one.
- `raw.mp4` is deleted unless `--keep-raw`.

## Limits

- A screen that keeps moving is cut by the clock (see Trimming).
- A clip's frames are 30 fps JPEGs; a long clip makes many files (a 10 s
  clip is 300 frames, about 30 MB).
- The status bar's time format follows the simulator's region; set the
  simulator to a 12-hour region for `9:41`.
- Simulator recordings have no audio, and the simulator draws no touches.
- The first Maestro run on a simulator installs its driver (30–90 s).
- Reels do not notice a new Maestro or simulator version, only the flow and
  the build.
- An app reel.yaml does not name (already installed) is never checked for
  staleness.
- Android was not tried in this build (no emulator was running); the
  commands are the documented ones.

## Dart API

- `package:blaq_reel/clips.dart` (no Flutter): `ClipManifest`,
  `ClipError`, `DeviceClip`, `findClip`, `resolveClips`, `usesClips`,
  `clipActions`, `clipStale`, `clipKey`, `appBuildKey`, `clipAppKey`,
  `clipSettings`, `clipCommand`, `clipSource`, `clipDir`, `clipVideo`,
  `clipFramesDir`, `clipFramesName`, `clipFrameName`, `clipFlowPath`,
  `clipNameOfFile`, `clipPlatforms`, `clipFrameHeight`; `clipSpeed`,
  `clipTrim`, `parseFreezes`, `Still`, `clipSpeedMin`, `clipSpeedMax`,
  `clipLength`, `clipFps`; `clipFlow`, `clipStartLabel`.
- `ActionKind.clip`, `NarrationAction.clipKeys`.
- Engine: `ScreenClip` (frames, fps, at, until, from, speed, fit, backing,
  fade; `drawn(t)`), `Layer.screen(clips:)`.
- CLI (`lib/cli/clips.dart`): `ClipCommand`, `recordClip`, `importClip`,
  `finishClip`, `cutClip`, `detectStills`, `probeVideo`, `steadyFilter`,
  `flowSpan`, `firstAction`, `flowAppId`, `guessAppId`, `clipList`,
  `clipDoctor`, `ClipStudio`, `ClipDevice`, `IosSimulator`,
  `AndroidEmulator`, `ClipRecording`, `maestroPath`, `adbPath`.

## Tests

`test/clips_test.dart`: the action through the model and the plan (forms,
frames, speed fitting, `from`/`to`, `hold`, stopping at a screen change,
timing before recording); `clipSpeed` and its note; `parseFreezes` and
`clipTrim` (a flow past a launch with late stamps, by hand, nothing still);
reading Maestro's commands and log; flow generation from a script; the
cache key, staleness (flow, rebuilt app) and the exact missing-clip
messages; the studio's list and record job. `test/clips_ffmpeg_test.dart`
(skipped without FFmpeg): stills and the cut of a generated video, an
import end to end with a held end. `test/clips_reel_test.dart`: the stage
draws a clip in the screen over its status bar, from its time to its end,
`from` and `speed`, `fit: frame` on black; a narrated reel puts it in the
screen on its word. Nothing in the suite starts a simulator.

## The trial

A throwaway app (a trip-notes screen whose Share button opens the system
share sheet through a method channel) on the iPhone 17 Pro simulator, iOS
build installed from reel.yaml: `clip new share --from trail --line 2`
wrote the flow above (its `appId` read from the build), `clip record share`
booted the simulator, recorded 40–125 s of which Maestro's start-up was
most, cut 1.7 s (the button's press and the share sheet rising and
settling) and shut the simulator down. The narrated reel played it on
"Share" at 0.75× with `hold`, rendered vertical and wide: the drawn screen
crosses into the recording without a jump in the phone's place, the
device's 9:41 bar replaces the drawn one, the fingertip presses over it,
and the end card follows.
