# Style packs and building blocks

## Style packs

`import 'package:blaq_reel/packs.dart';` Each pack is a cut with slots:
give it a brand, screens and words; it supplies the camera, timing,
transitions and layout for each format.

| Pack | Shape |
| --- | --- |
| `GlassLayers` | Intro → beats: one word each, the screen's cards lift off as glass layers, focus follows them → end card over the screens fanned out. The studio's main pack. |
| `KineticLaunch` | Lines arrive word by word with the key part in the accent; devices sweep in beside them. |
| `DarkGlow` | One unbroken camera past glowing screens on a dark ground, a title and line at each. |
| `StoryAd` | Hook → problem → meet the app → Glass beats → proof → call to action, with voice-over per part and the music ducked under it. |

<table>
  <tr>
    <td width="50%"><img src="../media/pack-glass-layers.jpg" alt="Glass Layers: the word Share beside a phone whose wallet card and bill card float off it"><br><b>GlassLayers</b></td>
    <td width="50%"><img src="../media/pack-kinetic-launch.jpg" alt="Kinetic Launch: the line Spend, say it, done with say it highlighted, beside a phone sweeping in"><br><b>KineticLaunch</b></td>
  </tr>
  <tr>
    <td><img src="../media/pack-dark-glow.jpg" alt="Dark Glow: a glowing phone on a dark ground with the title Shared money and a line beneath"><br><b>DarkGlow</b></td>
    <td><img src="../media/pack-story-ad.jpg" alt="Story Ad: the hook Who still owes for the fibre? typed on a dark ground"><br><b>StoryAd</b></td>
  </tr>
</table>

All four from the same Khumio screens, wide format. Each is also a look a
narrated reel can wear (`glass`, `kinetic`, `glow`, `story`).

## The building blocks

`import 'package:blaq_reel/blaq_reel.dart';`

| Block | |
| --- | --- |
| `Reel`, `Scene`, `Transition` | Scenes on their own clocks, overlapping through cut, fade, swing, zoom-through, wipe or rise. `Reel.pace` and `steady` scenes set how fast it plays. |
| `Layer.screen`, `Layer.component`, `Layer.timed`, `Motion`, `Glass` | A screen on a device, a piece of the app on its own, a widget rebuilt from the clock; each with its own motion tracks and a slab edge. |
| `Lift`, `Pick` | A part of a screen coming off toward the camera, live (it shows what the screen does after it lifts), found by type, text, position or nesting. It leaves an empty slot in the screen as it rises. |
| `Tap`, `Scroll`, `TypeText` | A finger with a ripple (and a real tap), the real scrollable scrolled, keys typed into the real field through its formatters. `Tap.onScreen` taps a place. |
| `Spotlight`, `TypeBox`, `ScreenMove`, `Pointer` | A focus on a part with the rest dimmed, words drawn into a box as said, counts, pills, tips and orbits over a screen, a desktop pointer. |
| `Camera`, `Shot`, `CameraPose`, `Lens` | Tilt, turn, roll, zoom, pan, focus and aperture, eased or tracked; depth of field over the whole frame, except the part in focus and what is above it, which stay live and sharp. |
| `Words`, `Reveal` | Letters or words rising, typed or faded, or spoken (each word lighting at its time); accent markup, wrapping, plates. |
| `Backdrop`, `GroundMotion`, `GroundPattern`, `GroundShaders` | Gradient grounds, the eleven moving patterns (`GroundMotion.of(palette)` in the app's colours), a picture (`image`), a ground handing over to another, and the shaders (silk, mesh, grain). |
| `ReelPalette`, `GroundMood` | The colour roles every ground is painted from (`base`, `baseDeep`, `surface`, `tint`, `glow`, `companions`, `accent`, `onAccent`, `ink`, `inkSoft`), from the app's tokens (`fromTokens`), a `ThemeData` (`fromTheme`) or an accent (`fromSeed`); `light`, `dark` and `inMood` for the same app on another ground. Mixed in OKLab. |
| `Media`, `MediaMove`, `TapHand`, `ReelImage`, `ScreenClip` | Pictures and clips in the frame, how they move, a hand for taps, a picture decoded for the test's clock, a recording in a phone's screen. |
| `Track`, `Ease`, `TimeWarp`, `ReelClock` | Values over time, eases, slow motion, frame `n` at `n / fps`. |
| `Soundtrack`, `Music`, `VoiceLine`, `Cue`, `Sfx` | Music, voice-over, ducking under exact speech stretches, loudness, cues, built-in sounds. |
| `Look`, `NarratedReel` | A narrated reel's look, and the reel built from a spec, its plan and its timing. |
| `ReelHost`, `ReelKit`, `ReelSpec`, `ReelRenderer`, `blaqReelMain` | The adapter, the kit, specs, rendering (video, stills, posters, loops), and the test entry the CLI drives. |

Plain Dart, with no Flutter, for tools: `package:blaq_reel/narration.dart`
(the script, timing, plan, looks catalogue, delivery, languages),
`package:blaq_reel/beats.dart`, `package:blaq_reel/hero.dart`,
`package:blaq_reel/clips.dart`.
