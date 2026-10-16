import 'dart:io';

import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs FFmpeg for real on generated test tones, to hear that what [mixArgs]
/// builds does what it says: the music falls under the speech and no
/// further, and the master lands on its level. Skipped where FFmpeg is not
/// installed.
final _ffmpeg = () {
  try {
    return Process.runSync('ffmpeg', ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}();

ProcessResult _run(List<String> args) {
  final r = Process.runSync('ffmpeg', args);
  if (r.exitCode != 0) fail('ffmpeg ${args.join(' ')}\n${r.stderr}');
  return r;
}

/// The mean level, in dB, of the part of [file] near [hz] between [start]
/// and [start] + [length] seconds: the music (440 Hz) or the voice (1500 Hz)
/// on its own, whatever else is in the mix.
double _level(String file, double hz, double start, double length) {
  final r = _run([
    '-nostats',
    '-hide_banner',
    '-ss',
    '$start',
    '-t',
    '$length',
    '-i',
    file,
    '-af',
    'bandpass=f=$hz:width_type=h:w=80,volumedetect',
    '-f',
    'null',
    '-',
  ]);
  return double.parse(
    RegExp(r'mean_volume: (-?[\d.]+) dB').firstMatch('${r.stderr}')![1]!,
  );
}

/// The integrated loudness of [file], in LUFS.
double _lufs(String file) {
  final r = _run(['-nostats', '-i', file, '-af', 'ebur128', '-f', 'null', '-']);
  final out = '${r.stderr}';
  final summary = out.substring(out.lastIndexOf('Summary:'));
  return double.parse(RegExp(r'I:\s+(-?[\d.]+) LUFS').firstMatch(summary)![1]!);
}

void main() {
  late Directory dir;
  late String video, music, voice;

  setUpAll(() {
    if (!_ffmpeg) return;
    dir = Directory.systemTemp.createTempSync('blaq_reel_audio');
    video = '${dir.path}/v.mp4';
    music = '${dir.path}/music.wav';
    voice = '${dir.path}/voice.wav';
    // A silent picture, a steady 440 Hz bed, and a 1500 Hz "voice" that is
    // only there while someone speaks: 3-6.5 s and 10-12 s.
    _run([
      '-y', '-loglevel', 'error', //
      '-f', 'lavfi', '-i', 'color=c=black:s=64x64:d=20:r=10',
      '-pix_fmt', 'yuv420p', video,
    ]);
    _run([
      '-y', '-loglevel', 'error', //
      '-f', 'lavfi', '-i', 'sine=f=440:r=48000:d=20',
      '-af', 'volume=0.3', music,
    ]);
    _run([
      '-y', '-loglevel', 'error', //
      '-f', 'lavfi', '-i', 'sine=f=1500:r=48000:d=20',
      '-af',
      "volume='0.3*(between(t,3,6.5)+between(t,10,12))':eval=frame",
      voice,
    ]);
  });

  tearDownAll(() {
    if (_ffmpeg) dir.deleteSync(recursive: true);
  });

  /// Mixes as the renderer does: listen, then lay down.
  String mixed(Soundtrack soundtrack, String name) {
    String resolve(String s) => s;
    final listen = measureArgs(
      video: video,
      length: 20.s,
      soundtrack: soundtrack,
      cues: const [],
      resolve: resolve,
    )!;
    final stats = LoudnessStats.parse('${_run(listen).stderr}');
    expect(stats, isNotNull);
    final out = '${dir.path}/$name.mp4';
    _run(
      mixArgs(
        video: video,
        out: out,
        length: 20.s,
        soundtrack: soundtrack,
        cues: const [],
        resolve: resolve,
        measured: stats,
      )!,
    );
    return out;
  }

  Soundtrack track({
    List<({Duration start, Duration end})>? speech,
    double? loudness,
  }) => Soundtrack(
    music: Music(music, fadeIn: Duration.zero, fadeOut: 100.ms, gain: 0),
    voice: [VoiceLine(Duration.zero, voice, 'Hello')],
    speech: speech ?? const [],
    loudness: loudness,
  );

  final speech = [
    (start: 3.s, end: 5.s),
    (start: 5.5.s, end: 6.5.s),
    (start: 10.s, end: 12.s),
  ];

  group('keyframed ducking, heard', () {
    test('Given speech, then the music sits 14 dB down under it, starts '
        'falling before it, and is back after it', () {
      final out = mixed(track(speech: speech), 'keyframed');
      double bed(double at, [double length = 0.2]) =>
          _level(out, 440, at, length);

      final open = bed(1, 1.5); // before anyone speaks
      expect(bed(4, 1), closeTo(open - 14, 1), reason: 'under the first line');
      expect(
        bed(5.2, 0.2),
        closeTo(open - 14, 1),
        reason:
            'in the gap '
            'between two sentences, held down',
      );
      expect(bed(10.5, 1), closeTo(open - 14, 1), reason: 'under the second');

      // The fall starts 0.2 s early: down by the first word, and not yet
      // moving a moment before the fall begins.
      expect(bed(2.5, 0.2), closeTo(open, 1));
      expect(bed(2.9, 0.1), lessThan(open - 3), reason: 'falling');
      expect(bed(3.05, 0.2), closeTo(open - 14, 1.5), reason: 'down');

      // The release takes 0.6 s from the last word at 6.5 s.
      expect(bed(6.6, 0.1), lessThan(open - 8), reason: 'still mostly down');
      expect(bed(7.3, 1), closeTo(open, 1), reason: 'back');
      expect(bed(8.5, 1), closeTo(open, 1));
      expect(bed(14, 4), closeTo(open, 1), reason: 'after the second line');
    });

    test('Given speech, then the voice sits more than 10 dB over the bed '
        'while it speaks', () {
      final out = mixed(track(speech: speech), 'keyframed2');
      expect(_level(out, 1500, 4, 1) - _level(out, 440, 4, 1), greaterThan(10));
    });

    test('Given the same soundtrack with no speech given, then the old '
        'compressor still ducks, if not to a depth or time we choose', () {
      final out = mixed(track(), 'compressed');
      final open = _level(out, 440, 1, 1.5);
      expect(_level(out, 440, 4, 1), lessThan(open - 1));
    });
  }, skip: _ffmpeg ? null : 'ffmpeg is not installed');

  group('the master, heard', () {
    test('Given -16 and -14, then each mix lands within a quarter of a LU '
        'of its target', () {
      for (final target in [-16.0, -14.0]) {
        final out = mixed(
          track(speech: speech, loudness: target),
          'master${target.abs().round()}',
        );
        expect(_lufs(out), closeTo(target, 0.25), reason: '$target LUFS');
      }
    });
  }, skip: _ffmpeg ? null : 'ffmpeg is not installed');
}
