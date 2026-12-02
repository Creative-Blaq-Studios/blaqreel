/// The browser lane's sound (`blaq_reel render --lane browser`): a small
/// program of its own, compiled once into the film package's build folder
/// and started in Flutter's own runner beside each render, from a file the
/// command writes:
///
/// ```dart
/// import 'package:blaq_reel/sound_host.dart';
///
/// void main() => blaqReelSoundHost();
/// ```
library;

import 'dart:io';

import 'src/sound/sound_host.dart';

export 'src/sound/sound_host.dart' show soundLineMark;

/// Makes the film's sound (see [runSoundHost]) and quits.
void blaqReelSoundHost() {
  runSoundHost(Platform.environment).then((_) => exit(0));
}
