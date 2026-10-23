/// Promo videos made from a Flutter app's real screens.
///
/// A [Reel] is a run of [Scene]s joined by [Transition]s, over a
/// [Backdrop]. Each scene has a [Camera], [Layer]s in 3D — any widget, or one
/// of the app's screens with parts that [Lift] off it, fingers that [Tap]
/// it, [Scroll]s and [TypeText] — and [Words] over the top. A [Soundtrack]
/// carries music, voice-over and cues. A [ReelHost] draws the app's
/// screens; a [ReelRenderer] draws the reel frame by frame inside
/// `flutter test` and pipes it to FFmpeg. Style packs in
/// `package:blaq_reel/packs.dart` build whole reels from a few slots.
library;

export 'src/audio.dart';
export 'src/backdrop.dart';
export 'src/beats/reel_beats.dart';
export 'beats.dart';
export 'clock.dart';
export 'src/camera.dart';
export 'src/clips/screen_clip.dart';
export 'src/deliver.dart';
export 'src/editor/editor_app.dart'
    show EditorHarness, blaqReelEditor, reelAppFolder;
export 'src/editor/screen_mount.dart';
export 'src/fonts.dart';
export 'src/format.dart';
export 'src/ground.dart';
export 'src/layer.dart';
export 'src/looks/bleed.dart';
export 'src/looks/blocks.dart';
export 'src/looks/clean.dart';
export 'src/looks/data.dart';
export 'src/looks/drawn.dart';
export 'src/looks/glass.dart';
export 'src/looks/glow.dart';
export 'src/looks/hero.dart';
export 'src/looks/kinetic.dart';
export 'src/looks/look.dart';
export 'src/looks/macro.dart';
export 'src/looks/neon.dart';
export 'src/looks/orbit.dart';
export 'src/looks/pills.dart';
export 'src/looks/registry.dart';
export 'src/looks/saas.dart';
export 'src/looks/shapes.dart';
export 'src/looks/spot.dart';
export 'src/looks/steps.dart';
export 'src/looks/story.dart';
export 'src/looks/tilt.dart';
export 'src/looks/tunnel.dart';
export 'src/looks/type.dart';
export 'src/looks/violet.dart';
export 'src/looks/wall.dart';
export 'src/looks/words.dart';
export 'src/media.dart';
export 'src/narration/deliver.dart';
export 'src/narration/deliver_ffmpeg.dart';
export 'src/narration/languages.dart';
export 'src/narration/model.dart';
export 'src/narration/narrated.dart';
export 'src/narration/outputs.dart';
export 'src/narration/plan.dart';
export 'src/narration/variant_files.dart';
export 'src/narration/variants.dart';
export 'src/palette.dart';
export 'src/reel_type.dart';
export 'src/motion.dart';
export 'src/moves/brackets.dart';
export 'src/moves/counter.dart';
export 'src/moves/cursor.dart';
export 'src/moves/diagram.dart';
export 'src/moves/diagram_build.dart';
export 'src/moves/move.dart';
export 'src/moves/moves.dart';
export 'src/moves/pill.dart';
export 'src/moves/tip.dart';
export 'src/reel.dart';
export 'src/reel_locale.dart';
export 'src/render.dart';
export 'src/runner.dart';
export 'src/seams.dart';
export 'src/shot/touch_mark.dart' show ReelTouches;
export 'src/scene.dart';
export 'src/status_bar.dart';
export 'src/spec.dart';
export 'src/stage.dart';
export 'src/time.dart';
export 'src/words.dart';
