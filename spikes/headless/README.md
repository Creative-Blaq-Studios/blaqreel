# headless_spike

Evaluation spike: BlaqReel's 3D stage drawn in Flutter's headless runner
(`flutter_tester`, the program behind `flutter test`), with no Xcode and no
desktop build. It asks one question: can a `.reel` film be rendered without
a Mac app?

```bash
tool/run.sh                  # a Mac: the real GPU (Metal). Linux: the runner's software GPU
BACKEND=vulkan tool/run.sh   # name the runner's backend yourself
```

It builds `lib/main.dart` as a plain asset bundle (`flutter build bundle`,
which never calls Xcode), starts the runner with `--enable-impeller
--enable-flutter-gpu`, and draws 30 frames at 1080 x 1920 on BlaqReel's
frame clock (`package:blaq_reel/clock.dart`): the 3D phone, its shadow, and
a live Flutter screen on the glass. Two frames go to `out/`.

## What it found (29 November 2026, Flutter 3.47.2, flutter_scene 0.24.3, an Apple M4)

| Run | A frame (median of 30) | Notes |
| --- | --- | --- |
| Mac, the runner on Metal | 8 ms | bundle built in 3 to 21 s; nothing patched |
| Mac, the runner's software GPU | 367 ms | needs the shader override below |
| Debian container, no GPU, 10 cores | 384 ms | git, curl, unzip and the Flutter SDK; no compiler; the first build, cold, took 89 s |
| The same, 4 cores | 494 ms | |

The software and Metal frames match to the eye: SSIM 0.9997, PSNR 52.7 dB.

- **The frame clock runs unchanged.** The runner starts a normal app, so
  `FrameClock` holds, steps and captures as it does in the Mac build.
- **A bundle build packs Android's shaders.** `flutter build bundle` copies
  a package's platform-filtered assets as Android's whatever
  `--target-platform` says (`CopyFlutterBundle` in Flutter's tool), so
  flutter_scene's Vulkan shaders go in and its Metal ones are left out.
  On Linux that is the right pack. On a Mac `tool/run.sh` copies the Metal
  pack in beside it.
- **flutter_scene picks its shaders by operating system.** On a Mac it
  loads the Metal pack, while the runner's default there is software
  Vulkan, so every shader fails to unpack. Pointing the runner at Metal
  (`--impeller-backend=metal`) avoids it. The software run on a Mac was
  made with a one-line change to flutter_scene's
  `runtime_target_io.dart`, not kept here.
- **`flutter test --enable-impeller --enable-flutter-gpu`** reaches the
  same runner and drew the stage on Linux. Under the test binding the 3D
  layer lands a frame or two late and the stage leaves a timer pending,
  which is one more reason to start the runner as a normal app.
- **A machine with no fonts draws no text.** In the bare container every
  label was blank, with no error; with one font package (`fonts-roboto`)
  the text drew. Fonts an app bundles were not tested.

## Not covered

Windows. A Mac with the Command Line Tools and no Xcode.

## Since the spike

A whole film was rendered this way, and it is now a lane of the command
line: `render`, `stills`, `export` and `repeat` take `--lane headless`
(the default) or `--lane app`. The build, its Metal shaders and the
launcher are in `blaq_reel/lib/cli/headless_app.dart`; the reference's
"The build, the lock and the watchdog" says how the lanes differ. The
Metal pack ships inside the flutter_scene package, so every Mac has it.

Khumio's launch film (996 frames, sound) then rendered whole in the
Debian container: 23 minutes on the software GPU, 0.992 SSIM against the
Mac's film on average. It first stopped at one scene, reading a screen's
pixels back: the warm-up had queued far more 3D drawing than the
software GPU could keep up with, and a read waits behind all of it. The
frame clock now lets at most two frames' drawing wait on the GPU
(`FrameClock.gpuAhead`). Half of those 23 minutes was the warm-up pass,
which on a software GPU waited for every frame to be drawn. The pass no
longer renders the phones (what it is for happens in the app's screens):
584 s became 9 to 16 s, and all 996 frames after it came out the same to
the byte. On the Mac, 8 of the draft's 498 frames differ from before by
one pixel at a phone's edge, one step of 255.
