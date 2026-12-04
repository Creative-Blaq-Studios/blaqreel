// A film's sound for the browser lane. The page that draws the film has no
// files or processes, and the command that serves it is plain Dart, which
// the film's model (it names colours and curves with Flutter's types) is
// not. So the sound is made here, in Flutter's own test runner (`flutter
// test`, on any system, with no build of the app), beside the page as it
// draws: every voice line voiced and its captions timed first, for the
// page to draw; then the mix, while the frames are drawn; then, once they
// are encoded, the mix laid under them (or, when the command wrote it into
// the clip with them, only checked).
//
// It talks to the command through files in the render's folder, named for
// the film: `<film>.mp4` is the film, and it writes `<film>.captions.json`
// and `<film>.mix.json` (the mix's WAV), waits for `<film>.frames.ok`
// (which holds `laid` when the clip has the mix), and writes
// `<film>.sound.json`.
import 'dart:convert';
import 'dart:io';

import '../doc/film.dart';
import '../ffmpeg_path.dart';
import 'film_sound.dart';

/// What every line the sound host prints starts with.
const soundLineMark = 'blaq_reel sound: ';

/// Makes the sound of the film `BLAQ_REEL_SHOT` names for the frames in
/// the folder `BLAQ_REEL_RENDER` (see the file's head), for the app in
/// `BLAQ_REEL_ROOT`. [wait] is how long it waits for the frames.
Future<void> runSoundHost(
  Map<String, String> env, {
  Duration wait = const Duration(hours: 6),
}) async {
  final root = env['BLAQ_REEL_ROOT']!;
  final script = env['BLAQ_REEL_SHOT']!;
  final out = env['BLAQ_REEL_RENDER']!;
  // Until the film is read, its files are named for the script.
  var stem = '$out/${script.split('/').last.split('.').first}';
  void say(String s) => stdout.writeln('$soundLineMark$s');
  void put(String file, Object? json) {
    final tmp = File('$file.tmp')..writeAsStringSync(jsonEncode(json));
    tmp.renameSync(file);
  }

  try {
    Directory.current = root;
    final film = FilmDoc.load(script);
    stem = '$out/${film.name}';
    final sound = await FilmSound.prepare(
      film,
      root: root,
      ffmpeg: reelFfmpeg(root: root, environment: env),
      log: say,
    );
    put('$stem.captions.json', [
      for (final p in sound.captions.phrases)
        [
          p.from,
          p.to,
          for (final w in p.words) [w.word, w.start, w.end],
        ],
    ]);
    // Mixed while the frames are drawn, so the command can write the mix
    // into the clip with them: `<film>.mix.json` names the WAV (null:
    // nothing to hear).
    final String? wav;
    try {
      wav = await sound.mix('$stem.mp4');
    } on Object {
      put('$stem.mix.json', {'wav': null});
      rethrow;
    }
    put('$stem.mix.json', {'wav': wav});
    final ok = File('$stem.frames.ok'), failed = File('$stem.frames.failed');
    final watch = Stopwatch()..start();
    while (!ok.existsSync()) {
      if (failed.existsSync() || watch.elapsed > wait) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final mix = Stopwatch()..start();
    // `laid` in the file: the clip was written with the mix under it.
    final laid = await sound.lay(
      '$stem.mp4',
      log: say,
      laid: ok.readAsStringSync().trim() == 'laid',
    );
    put('$stem.sound.json', {
      'sound': laid,
      'ms': mix.elapsedMicroseconds / 1000,
    });
  } on Object catch (e, st) {
    put('$stem.sound.json', {'error': '$e', 'stack': '$st'});
  }
}
