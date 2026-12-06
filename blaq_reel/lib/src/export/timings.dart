// Where a `render` or `stills` run's time went, in one line: the command's
// own stages (the build check, the lock, the launch) and the app's (the
// warm-up, the frames, the PNGs), from the `timings` block the app writes
// into its report or `stills.json`. Pure Dart, so it is tested apart.

/// The app's stages, in the order they are shown, with their words.
const _appStages = [
  // The browser lane: Chrome starting, then the page loading the app.
  ('chrome', 'Chrome'),
  ('pageLoad', 'page'),
  ('fonts', 'fonts'),
  ('hostPrepare', 'host'),
  ('soundPrepare', 'sound'),
  ('stage3d', '3D stage'),
  ('settle', 'settle'),
  ('keep', 'kept'),
  ('warmUp', 'warm-up'),
  ('draw', 'draw'),
  ('capture', 'capture'),
  ('frames', 'frames'),
  ('encoderClose', 'encode'),
  ('soundMix', 'mix'),
  // The PNGs are made while the frames draw: this is the wait after.
  ('png', 'PNGs'),
  ('contactSheet', 'sheet'),
];

/// The time line for a run: [spent] is the command's (`check`, `lock`,
/// `launch` to the app's first line, `app` the whole launch); [timings] the
/// app's `timings` block (`at`: moments, `ms`: stretches), or null.
String timingLine(Map<String, Duration> spent, Map<String, Object?>? timings) {
  String secs(num ms) => '${(ms / 1000).toStringAsFixed(1)} s';
  final parts = <String>[];
  void add(String words, Duration? d) {
    if (d != null) parts.add('$words ${secs(d.inMicroseconds / 1000)}');
  }

  add('check', spent['check']);
  add('build', spent['build']);
  add('warm start', spent['warm start']);
  if ((spent['lock'] ?? Duration.zero) > const Duration(milliseconds: 200)) {
    add('lock', spent['lock']);
  }
  add('launch', spent['launch']);
  final ms = (timings?['ms'] as Map?)?.cast<String, Object?>() ?? const {};
  for (final (key, words) in _appStages) {
    final v = ms[key];
    if (v is num && v >= 50) parts.add('$words ${secs(v)}');
  }
  // The quit: from the app's last moment to the launch's end.
  final at = (timings?['at'] as Map?)?.cast<String, Object?>() ?? const {};
  final first = DateTime.tryParse('${at['firstFrame']}');
  final done = DateTime.tryParse('${at['done']}');
  final app = spent['app'], launch = spent['launch'];
  if (first != null && done != null && app != null && launch != null) {
    final quit = app - launch - done.difference(first);
    if (quit >= const Duration(milliseconds: 50)) add('quit', quit);
  }
  return parts.join(' · ');
}
