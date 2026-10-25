/// A scene as a document, and the scene at any moment.
///
/// The document ([SceneDoc]) holds the frame, the clock and the layers: the
/// camera, the phone with the app's screen live on it, the parts detached
/// from that screen, and words over the frame. Each layer has keyframes by
/// property ([Prop], [PropTrack], [DocKey], one of four [DocEase]s), the
/// presets dropped on it ([PresetUse]), and app actions on its row
/// ([ActionClip]). A part also has its path ([PathKey]s with bendable
/// handles) and what it leaves behind ([LeaveBehind]).
///
/// A film ([FilmDoc]) holds scenes in order, each on its own clock, the
/// joins between them ([SceneJoin]), the film level above them (titles,
/// grounds, music) and morphs ([MorphPair]); [evaluateFilm] says which
/// scenes show at a moment and how.
///
/// [evaluate] turns a document and a time into a [StageState]: everything
/// the stage draws then. It is pure, so the editor's preview and the render
/// agree. Saved as JSON today ([SceneDoc.toJson], the step-1 shot shape
/// extended); every field maps onto a line of the plain-words script.
library;

export 'src/doc/action.dart';
export 'src/doc/alone.dart';
export 'src/doc/backdrop.dart';
export 'src/doc/become.dart';
export 'src/doc/camera_moves.dart';
export 'src/doc/color.dart';
export 'src/doc/ease.dart';
export 'src/doc/ease_curve.dart';
export 'src/doc/evaluate.dart';
export 'src/doc/film.dart';
export 'src/doc/film_evaluate.dart';
export 'src/doc/figures.dart';
export 'src/doc/film_script.dart';
export 'src/doc/focus.dart';
export 'src/doc/ghost.dart';
export 'src/doc/group_moves.dart';
export 'src/doc/layers.dart';
export 'src/doc/leave.dart';
export 'src/doc/number_look.dart';
export 'src/doc/part_moves.dart';
export 'src/doc/path.dart';
export 'src/doc/preset.dart';
export 'src/doc/prop.dart';
export 'src/doc/scene.dart';
export 'src/doc/scene_script.dart';
export 'src/doc/touch.dart';
export 'src/doc/words.dart';
export 'src/ground_pattern.dart';
export 'src/doc/track.dart';
