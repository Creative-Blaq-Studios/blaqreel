import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs FFmpeg and FFprobe for real on small generated pictures: chapters
/// really are in the MP4, the poster image really is a JPEG of the size
/// asked for, and the three loops really have the frames they should.
/// Skipped where FFmpeg or FFprobe is not installed.
bool _has(String tool) {
  try {
    return Process.runSync(tool, ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

final _installed = _has('ffmpeg') && _has('ffprobe');

ProcessResult _run(String exe, List<String> args) {
  final r = Process.runSync(exe, args);
  if (r.exitCode != 0) fail('$exe ${args.join(' ')}\n${r.stderr}');
  return r;
}

void _ffmpeg(List<String> args) =>
    _run('ffmpeg', ['-y', '-loglevel', 'error', ...args]);

/// What FFprobe says about [file]: its streams and its chapters.
Map<String, Object?> _probe(String file, {bool frames = false}) =>
    jsonDecode(
          '${_run('ffprobe', [
            '-v', 'error', //
            '-show_streams',
            '-show_chapters',
            '-show_format',
            if (frames) '-count_frames',
            '-print_format', 'json',
            file,
          ]).stdout}',
        )
        as Map<String, Object?>;

List<Map<String, Object?>> _streams(Map<String, Object?> probe) =>
    (probe['streams']! as List).cast<Map<String, Object?>>();

void main() {
  late Directory dir;

  setUpAll(() {
    if (_installed) {
      dir = Directory.systemTemp.createTempSync('blaq_reel_deliver');
    }
  });
  tearDownAll(() {
    if (_installed) dir.deleteSync(recursive: true);
  });

  group('chapters in the MP4', () {
    late String video;

    setUp(() {
      video = '${dir.path}/talk.mp4';
      // Thirty seconds of a small picture with a tone under it.
      _ffmpeg([
        '-f', 'lavfi', '-i', 'color=c=black:s=64x64:d=30:r=10', //
        '-f', 'lavfi', '-i', 'sine=f=440:r=44100:d=30',
        '-c:v', 'libx264', '-pix_fmt', 'yuv420p',
        '-c:a', 'aac', '-shortest',
        video,
      ]);
    });

    test(
      'Given chapters, when embedded, then the player\'s list has them and the '
      'streams are as they were',
      () async {
        final before = _probe(video);
        await embedChapters(video, const [
          Chapter(0, 'Say it'),
          Chapter(12.4, 'Check it = "done"'),
          Chapter(21, 'Share it'),
        ], 30);

        final after = _probe(video);
        final chapters = (after['chapters']! as List)
            .cast<Map<String, Object?>>();
        expect(chapters, hasLength(3));
        expect(
          [for (final c in chapters) double.parse('${c['start_time']}')],
          [0, 12.4, 21],
        );
        expect(
          [for (final c in chapters) double.parse('${c['end_time']}')],
          [12.4, 21, 30],
        );
        expect(
          [for (final c in chapters) (c['tags']! as Map)['title']],
          ['Say it', 'Check it = "done"', 'Share it'],
        );
        // Copied, not encoded again: the same picture and sound codecs (the
        // chapters add a data track of their own).
        List<Object?> codecs(Map<String, Object?> probe) => [
          for (final s in _streams(probe))
            if (s['codec_type'] != 'data') s['codec_name'],
        ];
        expect(codecs(after), codecs(before));
        expect(codecs(after), ['h264', 'aac']);
        expect(
          double.parse('${(after['format']! as Map)['duration']}'),
          closeTo(
            double.parse('${(before['format']! as Map)['duration']}'),
            0.1,
          ),
        );
        // Nothing left beside the video.
        expect(File('$video.chapters.mp4').existsSync(), isFalse);
      },
      skip: !_installed,
    );

    test('Given a video that is not there, when embedded, then it fails and '
        'leaves nothing behind', () async {
      await expectLater(
        embedChapters('${dir.path}/none.mp4', const [
          Chapter(0, 'A'),
          Chapter(5, 'B'),
        ], 10),
        throwsA(isA<ProcessException>()),
      );
      expect(File('${dir.path}/none.mp4.chapters.mp4').existsSync(), isFalse);
    }, skip: !_installed);
  });

  group('the poster image', () {
    test(
      'Given a picture, when made into a JPEG at a size, then it is a JPEG of '
      'that size',
      () async {
        final png = '${dir.path}/still.png';
        _ffmpeg([
          '-f', 'lavfi', '-i', 'testsrc=s=192x108:d=1:r=1', //
          '-frames:v', '1',
          png,
        ]);
        await pngToJpeg(png, '${dir.path}/poster.jpg', width: 128, height: 72);
        final s = _streams(_probe('${dir.path}/poster.jpg')).single;
        expect((s['codec_name'], s['width'], s['height']), ('mjpeg', 128, 72));
      },
      skip: !_installed,
    );

    test('Given no size, then the picture keeps its own', () async {
      final png = '${dir.path}/still2.png';
      _ffmpeg([
        '-f', 'lavfi', '-i', 'testsrc=s=96x54:d=1:r=1', //
        '-frames:v', '1',
        png,
      ]);
      await pngToJpeg(png, '${dir.path}/own.jpg');
      final s = _streams(_probe('${dir.path}/own.jpg')).single;
      expect((s['width'], s['height']), (96, 54));
    }, skip: !_installed);
  });

  group('a loop', () {
    const fps = 10, count = 20;
    late String frames;

    setUp(() {
      frames = Directory('${dir.path}/frames').path;
      Directory(frames).createSync(recursive: true);
      _ffmpeg([
        '-f', 'lavfi', '-i', 'testsrc=s=96x64:d=2:r=$fps', //
        '-start_number', '0',
        '$frames/%04d.png',
      ]);
    });
    tearDown(() => Directory(frames).deleteSync(recursive: true));

    test('Given a loop\'s frames, when encoded, then the GIF and the MP4 have '
        'every frame, and the MP4 is silent', () async {
      final files = await encodeLoop(
        frames,
        fps: fps,
        webp: '${dir.path}/loop.webp',
        gif: '${dir.path}/loop.gif',
        mp4: '${dir.path}/loop.mp4',
      );
      expect(files.gif, '${dir.path}/loop.gif');

      final gif = _streams(_probe(files.gif, frames: true)).single;
      expect((gif['codec_name'], gif['width'], gif['height']), ('gif', 96, 64));
      expect(gif['nb_read_frames'], '$count');

      final mp4 = _streams(_probe(files.mp4, frames: true));
      expect(mp4, hasLength(1));
      expect(mp4.single['codec_name'], 'h264');
      expect(mp4.single['nb_read_frames'], '$count');
      expect(mp4.single['pix_fmt'], 'yuv420p');
      expect(mp4.single['r_frame_rate'], '$fps/1');
    }, skip: !_installed);

    test('Given frames of an odd size, when encoded, then the MP4 is padded to '
        'an even one', () async {
      final odd = Directory('${dir.path}/odd')..createSync();
      _ffmpeg([
        '-f', 'lavfi', '-i', 'testsrc=s=95x63:d=1:r=$fps', //
        '-start_number', '0',
        '${odd.path}/%04d.png',
      ]);
      final files = await encodeLoop(
        odd.path,
        fps: fps,
        webp: '${dir.path}/odd.webp',
        gif: '${dir.path}/odd.gif',
        mp4: '${dir.path}/odd.mp4',
      );
      final s = _streams(_probe(files.mp4)).single;
      expect((s['width'], s['height']), (96, 64));
    }, skip: !_installed);

    test(
      'Given an animated WebP encoder, when encoded, then the WebP has the '
      'frames too; given none, then it says so and the others are made',
      () async {
        final files = await encodeLoop(
          frames,
          fps: fps,
          webp: '${dir.path}/loop2.webp',
          gif: '${dir.path}/loop2.gif',
          mp4: '${dir.path}/loop2.mp4',
        );
        final encoder = await webpEncoder('ffmpeg');
        if (encoder == null) {
          expect(files.webp, isNull);
          expect(files.notes.single, contains('no animated WebP'));
          expect(files.all, ['${dir.path}/loop2.gif', '${dir.path}/loop2.mp4']);
          return;
        }
        expect(files.notes, isEmpty);
        expect(files.all.first, '${dir.path}/loop2.webp');
        final bytes = File('${dir.path}/loop2.webp').readAsBytesSync();
        // A RIFF WebP with an animation header and one chunk a frame.
        expect(ascii.decode(bytes.sublist(0, 4)), 'RIFF');
        expect(ascii.decode(bytes.sublist(8, 12)), 'WEBP');
        final text = latin1.decode(bytes);
        expect(text, contains('ANIM'));
        expect(RegExp('ANMF').allMatches(text), hasLength(count));
      },
      skip: !_installed,
    );
  });
}
