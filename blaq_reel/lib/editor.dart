/// BlaqReel's editor: a Mac app built together with the app whose screens
/// it shows, over one scene file. Layers on the left, the live stage in the
/// middle, the Inspector on the right, the Timeline along the foot.
///
/// An app's `app_reels/editor_main.dart`:
///
/// ```dart
/// import 'package:blaq_reel/editor.dart';
///
/// import 'host.dart';
/// import 'kit.dart';
///
/// void main() =>
///     blaqReelStudio(host: host, kit: kit, shot: 'app_reels/shots/say_it.json');
/// ```
///
/// Imports flutter_scene (the stage is the 3D one), so the app turns
/// Flutter GPU on (`FLTEnableFlutterGPU`).
library;

export 'shot.dart';
export 'src/editor/studio/controller.dart';
export 'src/editor/studio/manipulate.dart';
export 'src/editor/studio/studio_app.dart';
export 'src/editor/studio/viewport.dart'
    show
        ViewportOverlay,
        handleOverlay,
        ViewportScope,
        StageViewport,
        pathOverlay,
        selectionOverlay;
