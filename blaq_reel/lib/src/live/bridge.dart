/// How the live preview talks to the studio's editor around it: the
/// editor's page posts messages into the preview's frame and reads the ones
/// it posts back, and every file the reel reads comes through the studio.
///
/// A web build gets [StudioBridge] from `bridge_web.dart`; anywhere else
/// (the VM, a test) gets the quiet one in `bridge_none.dart`.
library;

export 'bridge_none.dart' if (dart.library.js_interop) 'bridge_web.dart';
