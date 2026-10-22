// The scene a new project starts from: one screen of the app on the 3D
// phone for five seconds, the camera easing round it. `blaq_reel init`
// writes it as `app_reels/shots/first.reel`, and the editor writes it when
// the scene it is opened on is not there yet, so nobody starts from an
// empty file. Plain text, so the command line (pure Dart) can write it.
import 'lexer.dart';

/// The starter scene's script: a scene called [name], five seconds long,
/// showing the kit's screen [screen] on the phone while the camera turns
/// slowly from the left to the right of it and comes a little closer.
///
/// It frames the phone a little above the middle (`aim y -0.45` lifts it;
/// `distance 23.5` keeps it about 57% of the frame's height), so its foot
/// stays above about 76% of the frame: clear of captions, whose pill sits
/// 150 points above the frame's foot, when the film gets a voice-over.
/// [label] (what people call the screen) goes in the remark at the top.
///
/// It is written the way the editor writes a scene, so opening and saving
/// it changes nothing.
String starterScript({
  required String name,
  required String screen,
  String? label,
}) {
  String word(String w) => isBareWord(w) ? w : quote(w);
  final what = label == null || label == screen ? screen : '$label ($screen)';
  return '''
// A first scene: $what on the 3D phone, the camera easing round it.
scene ${quote(name)} 5s
  size 1080×1920
  fps 30

  camera
    at 0s turn -22° tilt 10° distance 25 fov 35° aim x 0 aim y -0.45 ease cinematic
    at 5s turn 10° tilt 4° distance 23.5 fov 35° aim x 0 aim y -0.45 ease cinematic

  phone ${word(screen)}
''';
}
