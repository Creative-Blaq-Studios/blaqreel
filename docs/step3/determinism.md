# Step 3 · Renders that repeat

**Result: fixed.** The Say it scene now renders byte-identical frames in every fresh launch of the editor app, in both build modes:

| Build | Launches after the fix | Result |
| --- | --- | --- |
| **Debug** (the build `flutter run` gives the editor; its Render button relaunches that same build) | 8 by hand + 6 through `blaq_reel repeat` = **14** | All identical, 150 of 150 frames |
| **Profile** | 10 by hand + 1 writing PNGs + 8 through `blaq_reel repeat` = **19** | All identical, 150 of 150 frames |
| Debug against profile | | **Identical** on all 150 frames (frame 0 `476c999478a2afd2` in both) |

Release was not checked: its sandboxed entitlements stop it starting FFmpeg (step 1, `shot.md`).

Before the fix, 6 debug launches gave 3 different results and 6 profile launches gave 4. Across 18 launches there were 5 different frame-0 hashes, and debug and profile shared them.

## What differed

Only **text drawn under the 3D camera's perspective**: the live screen on the phone, the lifted card, and the ghost left behind. That was always 1 to 3 levels out of 255, on a few dozen anti-aliased glyph edges per frame. The phone, its shadows, icons, pictures and the ground never differed.

Group A against group B, debug build, frame 120. Left: A. Middle: B, with every differing pixel ringed. Right: the differing pixels marked (orange: 1/255, red: 2/255).

![Frame 120, the lifted card](determinism/before-f120-card.png)
![Frame 120, the rows on the screen](determinism/before-f120-rows.png)

In a launch the difference starts at one frame and stays to the end of the shot. The first differing frame changed from launch to launch: frame 0, 51 or 61.

## The cause

**The engine's glyph atlas carries leftover memory into glyph edges, and perspective text reads it.**

1. Impeller draws text from a glyph atlas, a texture holding every glyph drawn so far.
2. A new glyph is drawn into a fresh bitmap and copied into the atlas with a pixel of padding all round. That bitmap comes from `SkBitmap::tryAllocPixels()`, which does not clear memory, and the glyph drawing only writes where the glyph is. So the padding and the glyph's faint outer edge keep whatever bytes that memory last held. (`impeller/typographer/backends/skia/typographer_context_skia.cc`, `UpdateAtlasBitmap` and `BulkUpdateAtlasBitmap`, Flutter 3.47.2.)
3. **Flat text never reads those texels.** Its glyphs are snapped to whole pixels and read at texel centres. That is why step 1's clock proof (flat text, typing, a caret) repeated in every launch.
4. **Text under a perspective transform is read between texels.** Impeller places each glyph's corners through the full matrix and samples the atlas with bilinear filtering. So the edge pixels mix in a little of the padding, and they come out 1 to 3 levels different whenever the leftover bytes differ.
5. What those bytes are depends on the process's history: what was allocated and freed before (Dart's garbage collector freeing objects), address randomisation, and where in the atlas the glyph lands. Where it lands depends on everything drawn earlier, including the "Rendering on the frame clock …" label in the render window, which real window frames draw at wall-clock moments.

This explains every observation:

- **A few outcomes, shared by debug and profile.** The memory history is similar from launch to launch, but not the same.
- **Slower renders hid it, faster ones showed it.** With the label gone, 32 slow launches all matched (6 writing PNGs, 6 with a 60 ms pause per frame, 20 keeping every frame in memory), while fast ones went wrong 4 times in 36.
- **Turning address randomisation off made it rarer, not gone** (1 of 6).
- **Removing the window label fixed frame 0 for most launches.** It changed the atlas layout, not the leftover bytes.
- **The app drew the same thing every time.** A hash of the render tree's text, transforms, opacities and pictures, taken every frame, was identical across 10 launches, including the one whose pixels went wrong from frame 61. So nothing reached the app from outside the clock: not icons on an isolate, image decoding, fonts, timers, shared preferences, the keychain, or the speech seam. The difference is made after the app draws, in the engine's text rasteriser.
- **Step 1's shot matched twice by chance.** With two or three common outcomes, two renders agree often.

Ruled out on the way:

- the warm-up racing;
- shader compiling (Impeller waits for each pipeline);
- flutter_scene's frames in flight (already 0);
- font fallback (every character on screen is in Plus Jakarta Sans);
- typeface objects being remade (all faces are bundled asset fonts, held for the app's life);
- hash-map ordering in the atlas (glyphs are packed in draw order).

## The fix

`FlatTransform` (`blaq_reel/lib/src/stage3d/flat_transform.dart`, exported from `package:blaq_reel/stage3d.dart`) replaces `Transform` wherever the camera tilts a layer:

- the live layers on the 3D stage (the screen, lifted parts, onion skins) in `Stage3D._live`;
- words on the frame (`_TextOnFrame`).

It works in two steps:

1. It draws its child **flat**, by a pure scale (so text snaps to pixels and is read at texel centres), into a layer of its own.
2. It lays that finished picture on the camera's homography with `ImageFilter.matrix`, which samples an ordinary texture whose contents are the same every launch.

The flat picture is drawn at a whole multiple (1 to 3) of its points: as large as the transform shows the layer at its most enlarged corner. So text keeps its detail when the camera brings the card close.

It is a `RenderTransform` underneath. Layout, hit testing and `getTransformTo` are Flutter's own, so the editor's picking, outlines and manipulators are unchanged (a test checks the matrix to the last bit). The editor's preview draws through the same stage, so preview and render still match.

How it looks: new frames differ from the old ones only in the sub-pixel shading of glyph edges. Side by side at 2× they read the same, the new text if anything a touch crisper. The layout, the shadows and the 3D are unchanged.

![Old (left) and new (right), frame 120](determinism/after-f120-card-old-vs-new.png)
![Old (left) and new (right), frame 120, rows](determinism/after-f120-rows-old-vs-new.png)

The window label stays. Atlas layout no longer reaches the pixels, and the fixed runs above kept it.

## The check

```bash
cd khumio
flutter build macos --debug -t app_reels/editor_main.dart     # or --profile
dart run blaq_reel repeat app_reels/shots/say_it.reel --runs 6 [--mode profile | --app <path>]
```

- It launches the built app the way the Render button does (`BLAQ_REEL_RENDER`, `BLAQ_REEL_SHOT`, `BLAQ_REEL_ROOT`), once per run, and reads each report's per-frame SHA-256.
- It prints the launches grouped by result, with the first differing frame and how many frames differ.
- It writes `app_reels/out/repeat/<scene>/repeat.json`, and **exits 1 if any frame differs**.
- It uses libx264 `ultrafast`, since only the raw frames are compared. That is also the fast case, where the fault showed most.

Tests:

- `test/repeat_test.dart`: the grouping.
- `test/flat_transform_test.dart`:
  - how much the picture is enlarged, with and without perspective;
  - it places its child exactly where `Transform` does, about the top left and about the centre;
  - its layers: a scale inside a matrix filter.

The whole suite passes: 1,193 tests. `dart analyze` is clean on `blaq_reel`.

## Evidence

| File | What it is |
| --- | --- |
| `determinism/experiments.txt` | Every run set (104 launches): build, change, speed, launches, groups, first differing frame; frame-0 hashes before the fix |
| `determinism/repeat-debug.json`, `repeat-profile.json` | `blaq_reel repeat` after the fix: 6 debug and 8 profile launches, every frame hash |
| `determinism/before-f120-card.png`, `before-f120-rows.png` | The two debug outcomes at frame 120, differing pixels marked |
| `determinism/before-f000-no-label.png` | With the label gone, a fast launch still off by 1/255 at frame 0: the leftover-memory part |
| `determinism/after-f120-*-old-vs-new.png` | Old text against new |

## Caveats

- **The engine bug is still there.** Any widget drawn under a perspective `Transform` without `FlatTransform` (one the editor itself adds later, say) will flicker by a level or two between launches. `blaq_reel repeat` will catch that. It is worth reporting to Flutter: clearing the glyph bitmap (`tryAllocPixels(kZeroPixels_AllocFlag)` or `eraseColor`) would fix it at the source.
- **Cost.**
  - One offscreen picture per live layer per frame.
  - At ×3, the 393 × 852 pt screen is a 2,358 × 5,112 px texture.
  - Render speed did not change measurably (profile, about 14 s per 150-frame launch with hashing and `ultrafast`).
- **Not re-run.** The step-2 preview-against-render tour. Both now draw through `FlatTransform`, so they should still match within 2/255.
- **Same machine only.** As step 1 says: byte-identical holds on one machine, one macOS and one Flutter.
- **Side note.** The Scan screen's receipt photo path is resolved against the folder the app was launched from, before it moves to `BLAQ_REEL_ROOT`. The Render button launches from the app folder, so it is fine there. A launch from elsewhere just shows the "no photo" stand-in.
- **Disk.** These experiments briefly filled the system disk (raw frames in the scratchpad). That was cleared at once, and nothing outside the scratchpad was touched.
