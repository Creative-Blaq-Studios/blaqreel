/// A shot: one of the app's screens live on the real 3D phone, parts of it
/// lifted along curved paths, rendered on BlaqReel's own frame clock in a
/// running app (the macOS editor build), not `flutter test`.
///
/// An app's `app_reels/shot_main.dart`:
///
/// ```dart
/// import 'package:blaq_reel/shot.dart';
///
/// import 'host.dart';
/// import 'kit.dart';
///
/// void main() =>
///     blaqReelShot(host: host, kit: kit, script: 'app_reels/shots/say_it.json');
/// ```
///
/// Imports flutter_scene (through `stage3d.dart`), so an app that shows a
/// shot turns Flutter GPU on (`FLTEnableFlutterGPU`).
library;

export 'src/shot/shot_app.dart' show ShotApp, ShotConfig, blaqReelShot, shotPixelRatio;
export 'src/shot/shot_path.dart';
export 'src/shot/shot_script.dart';
export 'src/shot/shot_stage.dart';
