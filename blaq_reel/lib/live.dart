/// The studio's live preview: an app's reels drawn in a browser, as they
/// will render, at the speed the editor plays them.
///
/// `blaq_reel studio` builds the app's `app_reels/live.dart` for the web and
/// shows it in the editor. That file holds only this:
///
/// ```dart
/// import 'package:blaq_reel/live.dart';
///
/// import 'host.dart';
/// import 'kit.dart';
///
/// void main() => blaqReelLive(host: host, kit: kit);
/// ```
library;

export 'src/live/live.dart' show LivePreview, blaqReelLive;
