/// BlaqReel's own frame clock, for rendering inside a running app (the
/// macOS editor) rather than `flutter test`: hold the app's frames, step
/// them at exact times, capture the stage, encode the frames.
///
/// Unlike `package:blaq_reel/blaq_reel.dart`, this library does not import
/// `flutter_test`, so an app can use it.
library;

export 'src/clock/clock_timers.dart';
export 'src/clock/frame_capture.dart';
export 'src/clock/frame_clock.dart';
export 'src/clock/frame_encoder.dart';
