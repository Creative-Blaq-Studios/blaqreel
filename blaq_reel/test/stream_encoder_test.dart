import 'dart:io';
import 'dart:typed_data';

import 'package:blaq_reel/src/clock/frame_encoder.dart';
import 'package:blaq_reel/src/clock/mpeg_ts.dart';
import 'package:flutter_test/flutter_test.dart';

/// Whether FFmpeg runs here: the clip tests are skipped where it does not.
final _ffmpeg = () {
  try {
    return Process.runSync('ffmpeg', ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}();

void _run(List<String> args) {
  final r = Process.runSync('ffmpeg', ['-v', 'error', '-y', ...args]);
  if (r.exitCode != 0) fail('ffmpeg ${args.join(' ')}\n${r.stderr}');
}

/// The MP4's top-level boxes, in order: `moov` before `mdat` is a clip
/// that plays before it has all arrived.
List<String> _boxes(String file) {
  final b = File(file).readAsBytesSync();
  final d = ByteData.sublistView(b);
  final names = <String>[];
  var at = 0;
  while (at + 8 <= b.length) {
    var size = d.getUint32(at);
    if (size == 1) size = d.getUint64(at + 8);
    names.add(String.fromCharCodes(b.sublist(at + 4, at + 8)));
    if (size < 8) break;
    at += size;
  }
  return names;
}

/// What FFmpeg says of [file]'s streams.
String _streams(String file) =>
    '${Process.runSync('ffmpeg', ['-hide_banner', '-i', file]).stderr}';

void main() {
  test('Given a film of 900 frames and 30 s of sound, when room is kept '
      'for its index, then it is several times the 17 KB it takes', () {
    // Given, when
    final room = StreamEncoder.indexRoom(900, 30);

    // Then
    expect(room, greaterThan(4 * 17071));
    expect(StreamEncoder.indexRoom(1800, 60), greaterThan(room));
  });

  group('A browser\'s stream, written once', () {
    late Directory dir;
    late Uint8List stream;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('stream_encoder');
      if (!_ffmpeg) return;
      // Ten frames of H.264 with no B-frames, as a browser encodes.
      _run([
        '-f', 'lavfi', '-i', 'testsrc2=size=64x64:rate=10:duration=1', //
        '-c:v', 'libx264', '-bf', '0', '-pix_fmt', 'yuv420p',
        '-f', 'h264', '${dir.path}/s.h264',
      ]);
      _run([
        '-f', 'lavfi', '-i', 'sine=frequency=440:duration=1', //
        '-ar', '48000', '-ac', '2', '${dir.path}/mix.wav',
      ]);
      // As the page sends it: each frame its length and its bytes.
      final framed = BytesBuilder(copy: false);
      for (final f in annexBFrames(
        File('${dir.path}/s.h264').readAsBytesSync(),
      )) {
        framed
          ..add((ByteData(4)..setUint32(0, f.length)).buffer.asUint8List())
          ..add(f);
      }
      stream = framed.takeBytes();
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('Given the mix comes after the first of the stream, when the clip '
        'is written, then it holds the frames and the sound, its index at '
        'its head', () async {
      // Given
      final out = '${dir.path}/film.mp4';
      final e = StreamEncoder.start(
        out,
        fps: 10,
        frames: 10,
        sound: Future.delayed(
          const Duration(milliseconds: 200),
          () => '${dir.path}/mix.wav',
        ),
      );

      // When
      final half = stream.length ~/ 2;
      final first = e.add(Uint8List.sublistView(stream, 0, half));
      final second = e.add(Uint8List.sublistView(stream, half));
      await Future.wait([first, second]);
      await e.close();

      // Then
      expect(e.withSound, isTrue);
      expect(e.frames, 10);
      final said = _streams(out);
      expect(said, contains('Video: h264'));
      expect(said, contains('Audio: aac'));
      expect(said, contains('bt709'));
      final boxes = _boxes(out);
      expect(boxes.indexOf('moov'), lessThan(boxes.indexOf('mdat')));
    }, skip: _ffmpeg ? false : 'no FFmpeg');

    test('Given no mix, when the clip is written, then it holds the frames '
        'alone', () async {
      // Given
      final out = '${dir.path}/silent.mp4';
      final e = StreamEncoder.start(out, fps: 10, frames: 10);

      // When
      await e.add(stream);
      await e.close();

      // Then
      expect(e.withSound, isFalse);
      final said = _streams(out);
      expect(said, contains('Video: h264'));
      expect(said, isNot(contains('Audio:')));
      final boxes = _boxes(out);
      expect(boxes.indexOf('moov'), lessThan(boxes.indexOf('mdat')));
    }, skip: _ffmpeg ? false : 'no FFmpeg');
  });
}
