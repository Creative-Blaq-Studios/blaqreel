/// A film drawn in a browser (`blaq_reel render --lane browser`): the web
/// twin of `package:blaq_reel/editor.dart`'s render, for machines where a
/// browser reaches the GPU and Flutter's own headless runner does not.
///
/// An app's `app_reels/web_main.dart` is
///
/// ```dart
/// import 'package:blaq_reel/web.dart';
///
/// import 'host.dart';
/// import 'kit.dart';
///
/// void main() => blaqReelWeb(host: host, kit: kit);
/// ```
///
/// It compiles for the web only (it talks to the page's server through the
/// browser); nothing else in the package imports it.
library;

export 'src/web/web_app.dart' show blaqReelWeb;
