# Step 1 · The Mac host: Khumio's screens in a native editor window

Date: 2026-10-21. Worktrees: Khumio `flutter-bridge` (`/Volumes/BlaqSSD/work/code/khumio-bridge`), BlaqReel `flutter-bridge` (`/Volumes/BlaqSSD/work/code/blaqreel-bridge`). Nothing committed.

**Result:** both proofs pass.

| Proof | Result |
|---|---|
| 1 · Khumio's screens open in a Mac app | **Pass.** Say it, Scan and Invite mount through the host and kit with no changes to the kit. Against a catalogue drawn by `flutter test` from the same code, 0.03–0.07% of pixels differ by more than 16/255. The differences are edge anti-aliasing (Impeller/Metal against the tester's software renderer), the caret blink and the mic glow's pulse. |
| 4 · Hot reload reaches it | **Pass.** A title change in `say_it_screen.dart` showed after a hot reload, with the staged state kept. The reload took 728 ms (compile 253, reload 114, reassemble 165), and the frame was drawn 115 ms after reassemble. Reverting took 265 ms, and the result matches the first capture apart from the caret. |

## What was added

**BlaqReel** (app-agnostic, exported from `package:blaq_reel/blaq_reel.dart`):

- `blaq_reel/lib/src/editor/screen_mount.dart`
  - `ScreenMount` takes a `ReelHost`, a `ReelScreen` and a `Device` and draws the screen the way the stage draws a screen layer: `MediaQuery(device.media, host.wrap(screen))` at the device's logical size, with the kit's status bar over the top inset, all inside one `RepaintBoundary`. A component screen uses its own size and gets no status bar.
  - `captureBoundary(key, path, pixelRatio:)` writes a PNG from that boundary.
- `blaq_reel/lib/src/editor/editor_app.dart`
  - `blaqReelEditor(host:, kit:, screens:, root:, captureDir:)` is the entry point and `EditorHarness` is the window: the screen at 393×852, fitted to the window.
  - On start it loads the bundled faces, the ground shaders and `host.prepare`. Then it shows each listed screen, waits for it to settle and captures `<id>.png`. With several screens it also re-shows the first and captures `<id>-again.png`.
  - After every hot reload it captures `<id>-reload-<n>.png` and logs how long the reassembled frame took to draw.
  - ← and → step through the kit's screens. C captures the screen showing.
- `blaq_reel/lib/blaq_reel.dart` gains two exports.

**Khumio:**

- `khumio/macos/` (new, from `flutter create --platforms=macos --org com.creativeblaq .`):
  - `Runner/Info.plist` sets `FLTEnableFlutterGPU = true`.
  - `Runner/DebugProfile.entitlements` sets `com.apple.security.app-sandbox = false`, so the editor can read the app folder (the faces, the slip photo, `package_config.json`) and write captures. The Release entitlements stay sandboxed.
- `khumio/.metadata` gets the macOS entry added. `flutter create` had replaced the android, ios and web entries; those are restored. `khumio/analysis_options.yaml` now excludes `macos/**` (added by `flutter create`, and kept).
- `khumio/app_reels/editor_main.dart` (new) is one line: `blaqReelEditor(host: host, kit: kit, screens: const ['say-it'])`.
- `khumio/app_reels/host.dart` adds `prepare: scan.prepare`. `ReelHost.prepare` already existed for test-free use, but Khumio's host never set it.
- `khumio/app_shots/golden/harness/khumio_shot.dart` adds `openShot()`: the faces plus opening the reveal gate, with no tester. `revealShot` now calls it.
- `khumio/app_shots/golden/harness/scan_harness.dart`: the body of `preCapture` moves into `warmSlip()` (no tester), and a new `prepare()` runs `warmSlip()` then `openShot()`. `preCapture` behaves as before: the catalogue test still passes (`flutter test app_reels/render_test.dart --dart-define=BLAQ_REEL_TASK=catalogue`, 45 s).

All plugins build for macOS with no guards needed: speech_to_text, local_auth, flutter_secure_storage, share_plus, connectivity_plus, sqlite, url_launcher, file_selector, flutter_doc_scanner and patrol. The demo-data screens call none of them, because the test overrides replace every provider that would reach them.

## How to run it

```bash
cd /Volumes/BlaqSSD/work/code/khumio-bridge/khumio
flutter run -d macos -t app_reels/editor_main.dart \
  --dart-define=BLAQ_REEL_SCREENS=say-it,scan,invite \
  --dart-define=BLAQ_REEL_CAPTURE=/Volumes/BlaqSSD/work/code/blaqreel-bridge/docs/step1
```

- Without `BLAQ_REEL_SCREENS` it shows Say it.
- Without `BLAQ_REEL_CAPTURE`, captures go to `app_reels/out/editor/`.
- `BLAQ_REEL_ROOT=<app folder>` is only needed when the app is not started from the app folder. `flutter run` starts it from there, so it works out of the box.

To drive it from a script, `flutter run` ignores stdin when stdin is not a terminal, so a FIFO does nothing. Send signals to the `flutter_tools` process instead: `kill -USR1 <pid>` hot reloads and `kill -USR2 <pid>` hot restarts. Stop it with `kill -INT <pid>`, which also quits the app.

## Proof 1 · Khumio's screens open in it

The captures are at 4×, 1572×3408, in `docs/step1/`: `say-it.png`, `scan.png` and `invite.png`. `say-it-again.png` is Say it re-mounted after the other two. The references were drawn by `flutter test` from the same worktree, in `docs/step1/reference/`. The amplified differences (×8) are `diff-say-it.png`, `diff-scan.png` and `diff-invite.png`.

| Screen | Pixels differing by >16/255 | by >48/255 | Where |
|---|---|---|---|
| Say it | 3,618 (0.068%) | 1,565 (0.029%) | glyph edges; the caret (y 205–238, blinking); the mic button's glow (pulsing) |
| Scan | 1,921 (0.036%) | 153 (0.003%) | glyph and photo edges, max 91/255 |
| Invite | 1,694 (0.032%) | 168 (0.003%) | glyph edges, max 96/255 |

Say it re-mounted (`say-it-again.png`) matches the first mount exactly: 0 pixels differ.

The catalogue image the brief named (`Khumio/khumio/app_reels/out/studio/catalogue/screen-1-0.png`, 18 Oct) is stale. Against it, 4.4% of pixels differ, almost all of them at the foot: that image predates the change that drew the phone with nothing at its foot (bottom inset 34 → 0), so the dock sits 20 px higher in it. That is why a fresh reference was drawn from the same code.

The comparison script decodes through ffmpeg (there is no Pillow) and is at `/private/tmp/claude-501/-Volumes-BlaqSSD-work-code-Khumio/d6c154db-383c-4c11-a133-df532ecdd4ea/scratchpad/pixdiff.py`.

## Proof 4 · Hot reload reaches it

1. The title on line 191 of `khumio/lib/features/capture/views/screens/say_it_screen.dart` was changed from `'Say it'` to `'Said it (reloaded)'`, and `kill -USR1` sent a hot reload.
   - `Reloaded 1 of 4242 libraries in 728ms (compile: 253 ms, reload: 114 ms, reassemble: 165 ms)`. The reassembled frame was drawn 115 ms later.
   - `say-it-reload-1.png` shows the new title with the heard sentence, three rows and totals kept. It differs from the first capture in 0.62% of pixels, only in the title band (y 80–108) and the caret.
2. The file was restored from a copy, and a second hot reload ran.
   - `Reloaded 1 of 4242 libraries in 265ms (compile: 54, reload: 94, reassemble: 55)`.
   - `say-it-reload-2.png` matches the first capture apart from the caret (508 pixels, 0.009%).
3. `git status` shows `khumio/lib/` unchanged.

## Problems found and how they were handled

1. **A GlobalKey carried one screen's state into the next (fixed).** The first version kept one `GlobalKey` on the capture boundary across screen changes. Flutter moves a GlobalKey's subtree to wherever it is next built, so going from Invite to Say it updated Invite's `ProviderScope` with Say it's overrides. Riverpod asserted ("Replaced the override of type Null…"), and Say it lost its staged session, showing "Listening…" with no rows. Each mount now gets a fresh key. This matters for the editor: a key that outlives a screen must never sit above the host's scopes.
2. **macOS stops drawing frames for a covered window.** When the editor window was behind other windows, `endOfFrame` never completed and captures stalled until the window came forward. A fallback now draws a warm-up frame when vsync has not come within 100 ms, so captures still land. But the app's animations do not advance on warm-up frames: a capture taken while hidden showed Say it's rows still faded out. For the proofs, the window was brought forward (System Events `frontmost`). Later steps should drive frames from the reel's own clock, as the renderer does in tests, rather than rely on window vsync.
3. **`flutter run` does not read stdin without a terminal.** Hot reload is triggered with `SIGUSR1` instead (see above).
4. **The sandbox would block the host.** Bundled faces (`loadBundledFonts` finds `package_config.json` from the working directory), the slip photo (a relative path) and the capture writes all need the app folder, so the debug sandbox is off.
5. **The named catalogue reference is stale.** Handled by drawing a fresh catalogue (see Proof 1).
6. **Live screens are not frozen.** The caret blinks and the mic glow pulses on real time, so a live capture matches a test frame only up to that animation phase. Exact parity needs the reel's clock driving the screen (`ReelStage` + `time`), which is the next step anyway.

## What could block the later steps

- **A clock for frames.** The live host runs on wall time and window vsync. Scrubbing, exact stills and hidden windows need the stage driven by a reel clock. Gesture presses can work the way the web live preview's `_press` does.
- **Signing and sandbox.** The editor build needs the sandbox off, or an entitlement for the app folder, and any distribution needs signing. That is fine for a local dev tool.
- **Flutter GPU.** `FLTEnableFlutterGPU` is set, but nothing in this step used it. The log shows Impeller (MetalSDF) running. Another workstream added `flutter_scene` to BlaqReel's pubspec during this work, and the editor still built and ran with it in the graph.
- **The host's test-only hooks.** `ready` and `settle` take a `WidgetTester`. Any other app needs a `prepare` too, or the editor shows its pre-font gate.
- **Shared harness gates.** `khumio_shot.dart` keeps a process-wide `_ready` gate. That is fine in one window, but the editor will need to know about it if it ever mounts the host before `prepare` finishes.
