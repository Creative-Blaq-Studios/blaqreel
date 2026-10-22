# Fresh project, headless: the setup half

> Since then, a fresh-install rehearsal's fixes changed parts of this
> (`setup-fix.md` beside this file): `init` writes a Mac-path host and
> points at the `.reel` flow, `edit <film.reel>` opens the editor on any
> film, and `export` and `repeat` build a stale app first.

What a new app gets from `blaq_reel doctor` and `blaq_reel init` now, so the
Mac editor and its 3D renderer build and render with no hand work. Branch
`fresh-setup`, off `flutter-bridge`. The render side (a `.reel` render and
stills command, a hidden window, a start-up timeout) is a separate branch.

## What a new user runs

From the app's folder (in a pub workspace, `flutter pub get` from its root):

```bash
# 1. blaq_reel under dev_dependencies (INSTALL.md step 4), then:
flutter pub get
dart run blaq_reel doctor            # what is missing, each with its fix
dart run blaq_reel init              # app_reels/, and on a Mac app_reels/editor/
#    write app_reels/host.dart (theme, fonts, no backend) and stage screens
#    in app_reels/kit.dart; run init again if the host imports test fakes
dart run blaq_reel doctor            # every required line ✓
dart run blaq_reel stills app_reels/shots/first.reel   # builds the Mac app first
dart run blaq_reel repeat app_reels/shots/first.reel --runs 2 --lock machine
dart run blaq_reel edit app_reels/shots/first.reel     # the editor
```

## What was built

| Piece | Where | What it does |
| --- | --- | --- |
| `doctor` | `lib/cli/doctor.dart` | One check list, printed as text or `--json` (`ok`, `platform`, `app`, and each check's `group`, `id`, `name`, `ok`, `required`, `fix`). Exits 1 when a required line is missing. |
| …this Mac | `machineChecks` | macOS 12+ and the chip, a GPU with Metal (`system_profiler SPDisplaysDataType`), Xcode (`xcodebuild -version`), its first launch and licence (`-checkFirstLaunchStatus`), the command line tools (`xcode-select -p`), CocoaPods (optional). Off a Mac, one line: 3D rendering needs a Mac, and what still works there (not a failure). |
| …tools | `toolChecks` | Flutter ≥ 3.47.0 (flutter_scene 0.24.3's floor, from `flutter --version --machine`; a 3.47.0 pre-release fails), FFmpeg, libx264, and the four filters the mixes use. |
| …the app | `editorChecks` | The editor package; blaq_reel in its `dependencies` (a dev dependency there is called out: its shaders would be left out); the app by path; every dev dependency `app_reels/` imports; the app's assets, fonts, shaders and their links; the macOS target; `FLTEnableFlutterGPU` on (and Impeller not off); no app sandbox in both entitlements files; BlaqReel's window (optional); the launcher; each `shots/*.reel` read with no errors and every phone's screen staged in `kit.dart`; the packages resolved since the pubspec changed; built (optional). |
| `init` on a Mac | `lib/cli/mac_setup.dart` (`setUpMac`) | After the old `app_reels/` files, unless `--no-mac`: the editor package, its links, its macOS target, Info.plist, entitlements and window, the launcher, the starter, then `flutter pub get` there (`--no-pub` skips). Prints each thing made, and notes (a starter screen the kit does not stage). |
| A home in a new kit | `lib/cli/init.dart` (`AppHome`) | When `lib/main.dart` has `home: [const] Widget(literals…)` and the widget is public, a new kit stages it as `'home'`, as main.dart writes it (`flutter create`'s `MyHomePage(title: …)`), so the starter shows a real screen with no hand work. Anything made from variables is left for the person. |
| The starter | `lib/src/script/starter.dart` | `starterScript(name, screen, label)`: one scene, 5 s, 1080×1920 at 30 fps, the screen on the 3D phone, the camera from turn −22° tilt 10° distance 24 to turn 10° tilt 4° distance 21.5, cinematic. Written the way the editor writes it (opening and saving it changes nothing but keeps its remark). Pure Dart, so the CLI writes it. |
| A missing `.reel` | `studio_app.dart` (`writeStarter`) | When the editor is opened on a `.reel` that is not there (and no `.json` to import), it writes the starter on the kit's first screen, and the status line says so. A render of a missing file still fails. |
| A screen the kit lacks | `shot_stage.dart` | The phone shows "No screen “x” in the kit. Stage it in app_reels/kit.dart: …" instead of failing on a null. |
| Finding the app | `editor_app.dart` (`reelAppFolder`) | The editor run from `app_reels/editor/` (as `flutter run` does) or opened from its build folder walks up to the folder that holds `app_reels/reel.yaml`. |
| Finding the build | `repeat.dart` (`builtAppExecutable`) | `repeat` and `export` look in `app_reels/editor/build/…` first, then the app's own `build/` (an app that kept blaq_reel in its dependencies, like Khumio's bridge). Now they find it from the film's path and rebuild it when stale, as `render` does (`mac_render.dart`, `macAppOf`). |
| Watchers | `studio.dart`, `live_build.dart` | The browser studio no longer rebuilds when the editor package's builds or packages change. |

`cli.dart` only registers `DoctorCommand` in place of `_Doctor` (moved, with `handBoxNotes`, to `doctor.dart`), and gives `init` its `--mac` and `--pub` flags and the call to `setUpMac`.

## Where blaq_reel goes: a package of its own (a)

**Chosen: `app_reels/editor/`, a small Flutter package with its own pubspec and macOS target, that depends on the app by path and on blaq_reel.** The app keeps blaq_reel as a dev dependency (for `dart run blaq_reel` and the `flutter test` renderer), its own pubspec gains nothing else, and no platform folder is added to it.

### (b) blaq_reel as a dev dependency cannot work

flutter_scene's shaders are compiled by its build hook into its own package folder (`flutter_scene_generated/<target>/`) and shipped as **assets listed in flutter_scene's pubspec**. In Flutter 3.47.2:

- `packages/flutter_tools/lib/src/asset.dart`, around line 423: "To avoid bundling assets from dev_dependencies … `if (!includeAssetsFromDevDependencies && dependency.isExclusiveDevDependency) continue;`". The only caller that sets it is `commands/test.dart:804`, so a dev dependency's assets reach `flutter test` and nothing else.
- `build_system/targets/native_assets.dart:416`: `includeDevDependencies = !buildMode.isRelease`, so the hook does run in a debug build, writes the shaders, and then they are not bundled.
- Tried: the editor package with blaq_reel moved to `dev_dependencies`, `flutter build bundle --debug -t reels/editor_main.dart`: `build/flutter_assets/packages/` held `cupertino_icons` and `fresh_app` only, no `flutter_scene` and no `blaq_reel`. Step 1 met the same at run time ("The engine shader bundle is missing", `docs/step1/shot.md`).

### (c) blaq_reel in the app's dependencies works, at a cost

It is what Khumio's bridge does. But every build of the app, release included, on every platform, then runs flutter_scene's hook and ships its shaders for that platform (measured in the pub cache: `metal_ios` 4.6 MB, `opengl_es_vulkan` 9.1 MB, `metal_desktop` 4.6 MB, `opengl_es` 4.7 MB; 5.7 MB under `packages/flutter_scene` in a macOS build) plus flutter_scene's and blaq_reel's own assets.

### (a) in practice

- **It builds and renders**: on a new `flutter create` app and on Khumio (below), each `.app` with `packages/flutter_scene/flutter_scene_generated/metal_desktop/` inside.
- **The app's own assets keep their names.** In a dependency, an app's `assets/images/badge.png` becomes `packages/fresh_app/assets/images/badge.png` and its `Anton` face `packages/fresh_app/Anton`, so `Image.asset('assets/…')` and `fontFamily: 'Anton'` in the app's code would miss. The editor's pubspec lists the app's `assets`, `fonts` and `shaders` again, as written, and `init` links the folders they name (`app_reels/editor/assets → ../../assets`; a path under `lib/` or another folder a package needs is linked one level deeper, `lib/pictures → ../../../lib/pictures`). Flutter lets the root package read assets through links (its outside-the-package check, `asset.dart` around line 1370, is for dependencies). The fresh app's build had `assets/images/badge.png` and both `Anton` and `packages/fresh_app/Anton` in its `FontManifest.json`, and the frame shows the badge and the Anton heading.
- **Dev dependencies.** An app's dev dependencies are not its dependents', so a host that imports the app's test fakes needs them itself. `init` follows the imports of every `app_reels/*.dart` (and the files they reach by relative imports, such as `test/support/`) and adds the app's dev dependencies among them to the editor's `dependencies`, as the app names them. Khumio's host reached `flutter_test` and `mocktail`; `patrol`, `build_runner`, `drift_dev` stayed out.
- **Same versions, same overrides.** The app's (or the workspace root's) `pubspec.lock` is copied in before the first `pub get`, so the editor resolves the same versions. The app's `dependency_overrides` go into the editor's pubspec and a `pubspec_overrides.yaml` into the editor's own (git-ignored there), each relative `path` moved to the new folder, and an override of the app itself dropped (it is a path dependency already).
- **Workspaces.** The editor is not a workspace member: it resolves on its own, through the app's path, and the workspace's pubspec is not touched. Khumio (`resolution: workspace`) resolved and built that way.
- **Not the `app_reels/` folder itself**, so the old renderer's files (`host.dart`, `kit.dart`, `render_test.dart`) stay in the app's analysis context and `flutter test app_reels/render_test.dart` is unchanged. The launcher is `app_reels/editor_main.dart`, built with `-t ../editor_main.dart`.

## What was tested

### A new `flutter create` app (`reel-sandbox/fresh_app`, iOS and Android only, plus an image asset and the Anton font)

1. blaq_reel under `dev_dependencies` (git) with a local `pubspec_overrides.yaml` to this worktree; `flutter pub get`.
2. `doctor`: the Mac and tool lines ✓; "no app_reels/" and "the editor package" ✗ with `dart run blaq_reel init`; exit 1.
3. `init` (47 s): the old `app_reels/` files, a kit with `'home': const ReelScreen(MyHomePage(title: 'Flutter Demo Home Page'), …)`, `app_reels/editor/` (pubspec, overrides copied, `.gitignore`, the `assets` link, macOS target, Flutter GPU on, both entitlements, the window), the launcher, `shots/first.reel`, `pub get`.
4. `init` again: "already set up"; every file under `app_reels/` the same size and time as before.
5. `doctor`: every required line ✓ (only "not built yet", optional), exit 0; `--json` gives `ok: true`, 41 checks.
6. `flutter build macos --debug -t ../editor_main.dart`: built (11 min the first time, 5 min 42 s the second, with the machine loaded).
7. `repeat app_reels/shots/first.reel --runs 2`: 150 frames each, identical byte for byte (70.9 s, then 20.6 s). A launch with `BLAQ_REEL_FRAMES=75,149`: the real home screen on the 3D phone, the badge picture and the Anton heading drawn from the app's own assets (`fresh-app-first-f75.jpg`).
8. The editor opened (no render) from `app_reels/editor/` with `first.reel` moved away: it found the app's folder and wrote the starter, the same as init's.
9. A scene on a screen the kit does not stage (`phone nowhere`) rendered with the placeholder (`missing-screen-f30.jpg`).
10. `dart analyze` at the app's root: only the old host template's unused `services.dart` import (it was already there).

The app's own `pubspec.yaml` changed only by the dev dependency, `.gitignore` by `app_reels/out/` and `app_reels/sound/`; no `macos/` was added to it.

### Khumio (`reel-sandbox/khumio`, a detached worktree of `reel-fresh`, removed afterwards)

1. blaq_reel under `khumio/pubspec.yaml`'s `dev_dependencies`; a root `pubspec_overrides.yaml` to this worktree, and to BlaqForm and BlaqMenu (the throwaway checkout sits a folder deeper than Khumio's own, so their relative paths miss); `flutter pub get` from the root.
2. `doctor`: app_reels/ and the editor package ✗, exit 1.
3. `init`: 55 screens surveyed; Khumio's main.dart has no `home:` (it is `MaterialApp.router`), so the kit stages nothing and init says the starter's `home` is not staged yet. The editor's `pub get` resolved standalone beside the workspace, with the root's overrides copied.
4. The host, as the skill has an agent write it: screens through the store shots' harness (`khumioShot`, `revealShot`, `settleIcons`), with `prepare: openShot` for the editor; `khumio_shot.dart` taken from the bridge, which adds that test-free `openShot`. The kit stages `'home': ReelScreen(HomeScreen(), …)`.
5. `init` again: "added what app_reels/ now needs" (`flutter_test`, `mocktail`), `pub get`.
6. `doctor`: every required line ✓, exit 0.
7. `flutter build macos --debug`: built in 14 min 27 s (loaded machine).
8. `repeat --runs 2`: 150 frames each, identical (313 s, then 92 s). Frame 75: Khumio's Home with the marketing household, in Gabarito and Plus Jakarta Sans, on the 3D phone (`khumio-first-f75.jpg`).

`khumio/pubspec.yaml` changed only by the dev dependency; no `khumio/macos/`.

### Tests

- `test/mac_setup_test.dart`, 26 tests on scratch apps in temporary folders, with `flutter create` and `pub get` faked: the editor's pubspec, links, lock, plist and entitlements, window, launcher and starter; a second run changes nothing and runs nothing; the person's launcher, scene, window, overrides and pubspec remark are kept; a host importing test fakes adds `mocktail` (not `build_runner`); new asset folders and faces are added and linked; a workspace member's lock and overrides come across, moved; an unstaged kit gives a `home` starter and a note; kit screens, `main.dart` homes, relative paths, plists, the YAML writer and starters with odd screen names; every doctor line, on a good Mac, on one with only the command line tools and no GPU, on Linux, with an old Flutter, with no FFmpeg, before and after init, and with each thing that breaks a render; the report and the JSON; and the editor's starter for a missing scene, with and without a staged screen.
- `dart analyze`: no issues.
- Full `flutter test` in `blaq_reel/` on the committed tree: 1,329 passed, 1 skipped. (A first run, while the CLI was being recompiled after the pubspec change, had two 30-second timeouts in tests that start `dart run blaq_reel`, `looks_test` and `lsp_test`; with the CLI compiled first they pass.)

## What failed, and what is open

- **yaml_edit's `appendToList`** put an asset appended to `flutter: assets:` under the next key (`fonts:`). The update now writes the whole list again with the new entries at its end.
- **Not tried for real**: `doctor` on Linux or Windows (unit-tested with a fake platform); a release-mode editor build; `flutter run` and hot reload from `app_reels/editor/` (the same target as the build, so expected to work); an app whose assets carry `flavors`, `platforms` or `transformers` (copied as written, untested in a build); deferred components.
- **Khumio's host needed `openShot`**, a test-free way to load its faces and open the harness's gate, which lives in Khumio's `app_shots/`, not in `app_reels/`. Any app whose shot harness only opens inside a test needs the same; the skill should say so.
- **The kit is read as text** (`'id': ReelScreen(`), for the starter's screen and the doctor's check. A kit built another way (a map spread from elsewhere) reads as staging nothing: the doctor then flags the scene's screen even though it may be there.
- **The window** is BlaqReel's copy of Khumio's `MainFlutterWindow.swift`, kept in `mac_setup.dart` (`mainFlutterWindow`) and written only over the stock one. A hidden-window change for headless renders goes there, and an editor package made before it keeps the old one until it is replaced.
- **Builds are slow on this machine** (5 to 14 minutes for a debug build at load ~25); the first render launch of a fresh build is 3 to 4 times slower than the next.
- **The old host template** still imports `package:flutter/services.dart` for its commented font loader, an analyzer warning in a new app.
