import 'dart:async';
import 'dart:io';

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/cli/cli.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

final _hasFfmpeg = () {
  try {
    return Process.runSync('ffmpeg', ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}();

/// The size of the video in [file], read from what FFmpeg says about it.
Size _sizeOf(String file) {
  final r = Process.runSync('ffmpeg', ['-hide_banner', '-i', file]);
  final m = RegExp(r'Video: .*?, (\d+)x(\d+)').firstMatch('${r.stderr}')!;
  return Size(double.parse(m[1]!), double.parse(m[2]!));
}

bool _hasAudio(String file) =>
    '${Process.runSync('ffmpeg', ['-hide_banner', '-i', file]).stderr}'
        .contains('Audio:');

double _lufs(String file) {
  final r = Process.runSync('ffmpeg', [
    '-nostats',
    '-i',
    file,
    '-af',
    'ebur128',
    '-f',
    'null',
    '-',
  ]);
  final out = '${r.stderr}';
  final summary = out.substring(out.lastIndexOf('Summary:'));
  return double.parse(RegExp(r'I:\s+(-?[\d.]+) LUFS').firstMatch(summary)![1]!);
}

const _tiny = Format('tiny', Size(64, 64), pixelRatio: 1);

final _host = ReelHost(
  wrap: (screen) =>
      Directionality(textDirection: TextDirection.ltr, child: screen),
);

Reel _reel({
  List<CaptionCue> captions = const [],
  Soundtrack soundtrack = const Soundtrack(),
  Duration length = const Duration(seconds: 1),
  double pace = 1,
}) => Reel(
  name: 'tiny',
  format: _tiny,
  fps: 10,
  pace: pace,
  captions: captions,
  soundtrack: soundtrack,
  backdrop: const Backdrop(top: Color(0xFF202030), bottom: Color(0xFF080810)),
  scenes: [
    Scene(
      name: 'one',
      length: length,
      camera: Camera.still(const CameraPose(zoom: 0.5)),
      layers: [Layer.screen(const ColoredBox(color: Color(0xFFFFFFFF)))],
    ),
  ],
);

void main() {
  group('videoSize', () {
    test('Given a 4K render, then every format is drawn at twice its size '
        'each way', () {
      Size at(Format f) => videoSize(f.pixels, fourKScale);
      expect(at(Format.wide), const Size(3840, 2160));
      expect(at(Format.vertical), const Size(2160, 3840));
      expect(at(Format.square), const Size(2160, 2160));
      expect(at(Format.portrait), const Size(2160, 2700));
    });

    test('Given the usual render, then the size is the format\'s', () {
      expect(videoSize(Format.wide.pixels, 1), const Size(1920, 1080));
    });

    test('Given half size, then it is half, rounded to even numbers', () {
      expect(videoSize(Format.wide.pixels, 0.5), const Size(960, 540));
      // 1350 / 2 = 675 is odd, which H.264 in 4:2:0 cannot take.
      expect(videoSize(Format.portrait.pixels, 0.5), const Size(540, 676));
    });
  });

  group('captions', () {
    CaptionCue cue(num from, num to, String text) =>
        CaptionCue(from.s, to.s, text);

    test('Given cues past the end of the video, then they are dropped or '
        'cut to it', () {
      final shown = captionsWithin([
        cue(0.5, 2, 'One.'),
        cue(3, 6, 'Two, cut.'),
        cue(5, 6, 'Three, past the end.'),
      ], 4.s);
      expect(
        [for (final c in shown) (c.start, c.end, c.text)],
        [(500.ms, 2.s, 'One.'), (3.s, 4.s, 'Two, cut.')],
      );
    });

    test('Given cues with no length, no words, or out of order, then the '
        'empty ones go and the rest are sorted', () {
      final shown = captionsWithin([
        cue(2, 3, 'Second.'),
        cue(1, 1, 'No length.'),
        cue(1, 2, '   '),
        cue(0, 1, 'First.'),
      ], 10.s);
      expect([for (final c in shown) c.text], ['First.', 'Second.']);
    });

    test('Given a video, then .srt and .vtt are written beside it with its '
        'name', () {
      final dir = Directory.systemTemp.createTempSync('blaq_reel_captions');
      addTearDown(() => dir.deleteSync(recursive: true));
      final files = writeCaptions('${dir.path}/promo-wide.mp4', [
        cue(0.5, 2, 'Paid for the groceries again.'),
        cue(2.2, 3.9, 'Split it with Sam in two taps.'),
      ]);
      expect(
        [for (final f in files) f.uri.pathSegments.last],
        ['promo-wide.srt', 'promo-wide.vtt'],
      );
      expect(
        File('${dir.path}/promo-wide.srt').readAsStringSync(),
        startsWith(
          '1\n00:00:00,500 --> 00:00:02,000\nPaid for the groceries again.\n',
        ),
      );
      final vtt = File('${dir.path}/promo-wide.vtt').readAsStringSync();
      expect(vtt, startsWith('WEBVTT\n'));
      expect(vtt, contains('00:00:02.200 --> 00:00:03.900\n'));
    });

    test(
      'Given a name with dots in it, then only the extension is replaced',
      () {
        final dir = Directory.systemTemp.createTempSync('blaq_reel_captions');
        addTearDown(() => dir.deleteSync(recursive: true));
        Directory('${dir.path}/v1.2').createSync();
        writeCaptions('${dir.path}/v1.2/my.reel-wide.mp4', [cue(0, 1, 'Hi.')]);
        expect(File('${dir.path}/v1.2/my.reel-wide.srt').existsSync(), isTrue);
        expect(File('${dir.path}/v1.2/my.reel-wide.vtt').existsSync(), isTrue);
      },
    );

    test('Given no cues, then nothing is written and old files are left', () {
      final dir = Directory.systemTemp.createTempSync('blaq_reel_captions');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/a.srt').writeAsStringSync('mine');
      expect(writeCaptions('${dir.path}/a.mp4', const []), isEmpty);
      expect(File('${dir.path}/a.srt').readAsStringSync(), 'mine');
      expect(File('${dir.path}/a.vtt').existsSync(), isFalse);
    });

    test('Given a length, then the files hold only what shows in it', () {
      final dir = Directory.systemTemp.createTempSync('blaq_reel_captions');
      addTearDown(() => dir.deleteSync(recursive: true));
      writeCaptions('${dir.path}/a.mp4', [
        cue(0, 1, 'Early.'),
        cue(5, 6, 'Late.'),
      ], length: 3.s);
      final srt = File('${dir.path}/a.srt').readAsStringSync();
      expect(srt, contains('Early.'));
      expect(srt, isNot(contains('Late.')));
    });
  });

  group('reel.yaml loudness', () {
    String load(String? loudness) {
      final dir = Directory.systemTemp.createTempSync('blaq_reel_yaml');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/reel.yaml').writeAsStringSync(
        'name: tiny\n${loudness == null ? '' : 'loudness: $loudness\n'}',
      );
      return '${dir.path}/reel.yaml';
    }

    test('Given no key, then the master is -16', () {
      expect(ReelConfig.load(load(null)).loudness, -16);
    });

    test('Given social, a number or standard, then each is read', () {
      expect(ReelConfig.load(load('social')).loudness, -14);
      expect(ReelConfig.load(load('-14')).loudness, -14);
      expect(ReelConfig.load(load('-18.5')).loudness, -18.5);
      expect(ReelConfig.load(load('standard')).loudness, -16);
    });

    test('Given a level no one means, then it fails naming the file', () {
      final path = load('"loud"');
      expect(
        () => ReelConfig.load(path),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains(path), contains('social')),
          ),
        ),
      );
    });
  });

  group('the render command', () {
    /// What `render --help` prints.
    Future<String> help() async {
      final out = StringBuffer();
      await runZoned(
        () => runCli(['render', '--help']),
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => out.writeln(line),
        ),
      );
      return '$out';
    }

    test(
      'Given --help, then 4K, loudness and the quick renders are there',
      () async {
        final text = await help();
        expect(text, contains('--4k'));
        expect(text, contains('--loudness'));
        expect(text, contains('social'));
        expect(text, contains('--quick'));
        expect(text, contains('--half'));
      },
    );

    test(
      'Given 4K and a quick render together, then it is a usage error',
      () async {
        expect(await runCli(['render', 'promo', '--4k', '--half']), 64);
        expect(await runCli(['render', 'promo', '--4k', '--quick']), 64);
      },
    );

    test(
      'Given a loudness that is not one, then it is a usage error',
      () async {
        expect(await runCli(['render', 'promo', '--loudness', 'loud']), 64);
        expect(await runCli(['render', 'promo', '--loudness', '5']), 64);
      },
    );
  });

  group('rendering a reel', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('blaq_reel_out'));
    tearDown(() => dir.deleteSync(recursive: true));

    final captions = [
      CaptionCue(200.ms, 600.ms, 'First.'),
      CaptionCue(700.ms, 900.ms, 'Second.'),
      CaptionCue(5.s, 6.s, 'Past the end.'),
    ];

    testWidgets('Given a reel with captions, when rendered, then .srt and '
        '.vtt sit beside the video with the same name', (tester) async {
      final r = ReelRenderer(
        tester,
        _reel(captions: captions),
        host: _host,
        sfxDir: '${dir.path}/sound',
      );
      await r.mount();
      await r.video('${dir.path}/tiny-wide.mp4');
      await r.close();

      expect(File('${dir.path}/tiny-wide.mp4').existsSync(), isTrue);
      final srt = File('${dir.path}/tiny-wide.srt').readAsStringSync();
      expect(srt, contains('00:00:00,200 --> 00:00:00,600\nFirst.'));
      expect(srt, contains('Second.'));
      expect(srt, isNot(contains('Past the end')));
      expect(File('${dir.path}/tiny-wide.vtt').existsSync(), isTrue);
    }, skip: !_hasFfmpeg);

    testWidgets('Given a reel at a pace, when rendered, then captions stay '
        'on the video\'s clock and are cut to the video\'s length', (
      tester,
    ) async {
      // Two seconds of reel at twice the speed: a one second video.
      final r = ReelRenderer(
        tester,
        _reel(
          length: 2.s,
          pace: 2,
          captions: [
            CaptionCue(300.ms, 800.ms, 'In.'),
            CaptionCue(1500.ms, 1800.ms, 'After the video ends.'),
          ],
        ),
        host: _host,
      );
      await r.mount();
      await r.video('${dir.path}/paced.mp4');
      await r.close();

      final srt = File('${dir.path}/paced.srt').readAsStringSync();
      expect(srt, contains('00:00:00,300 --> 00:00:00,800\nIn.'));
      expect(srt, isNot(contains('After')));
    }, skip: !_hasFfmpeg);

    testWidgets('Given a reel with no captions, when rendered, then no '
        'caption files appear', (tester) async {
      final r = ReelRenderer(tester, _reel(), host: _host);
      await r.mount();
      await r.video('${dir.path}/plain.mp4');
      await r.close();
      expect(File('${dir.path}/plain.srt').existsSync(), isFalse);
      expect(File('${dir.path}/plain.vtt').existsSync(), isFalse);
    }, skip: !_hasFfmpeg);

    testWidgets('Given fourK, when rendered, then the video is twice the '
        'format\'s size each way, and otherwise the format\'s', (tester) async {
      final r = ReelRenderer(tester, _reel(), host: _host);
      await r.mount();
      await r.video('${dir.path}/hd.mp4');
      await r.video('${dir.path}/uhd.mp4', fourK: true);
      await r.close();
      expect(_sizeOf('${dir.path}/hd.mp4'), const Size(64, 64));
      expect(_sizeOf('${dir.path}/uhd.mp4'), const Size(128, 128));
    }, skip: !_hasFfmpeg);

    testWidgets('Given a preview, when rendered, then it is full size unless '
        'half is asked for, and writes no captions unless asked', (
      tester,
    ) async {
      final r = ReelRenderer(tester, _reel(captions: captions), host: _host);
      await r.mount();
      await r.preview('${dir.path}/full.mp4');
      await r.preview('${dir.path}/half.mp4', half: true);
      await r.preview('${dir.path}/quick.mp4', captions: true);
      await r.close();
      expect(_sizeOf('${dir.path}/full.mp4'), const Size(64, 64));
      expect(_sizeOf('${dir.path}/half.mp4'), const Size(32, 32));
      expect(File('${dir.path}/full.srt').existsSync(), isFalse);
      expect(File('${dir.path}/half.srt').existsSync(), isFalse);
      expect(File('${dir.path}/quick.srt').existsSync(), isTrue);
    }, skip: !_hasFfmpeg);

    group('the master', () {
      // A pad under three seconds of picture: music the renderer makes
      // itself, so the loudness is its own doing.
      Reel pad({double? loudness}) => _reel(
        length: 3.s,
        soundtrack: Soundtrack(
          music: const Music(
            Music.pad,
            fadeIn: Duration(milliseconds: 200),
            fadeOut: Duration(milliseconds: 300),
          ),
          speech: [(start: 1.s, end: 2.s)],
          loudness: loudness,
        ),
      );

      Future<double> lufs(
        WidgetTester tester,
        Reel reel,
        String name, {
        double? forced,
        double fallback = -16,
      }) async {
        final r = ReelRenderer(
          tester,
          reel,
          host: _host,
          sfxDir: '${dir.path}/sound',
          loudness: forced,
          defaultLoudness: fallback,
        );
        await r.mount();
        await r.video('${dir.path}/$name.mp4');
        await r.close();
        expect(_hasAudio('${dir.path}/$name.mp4'), isTrue);
        return _lufs('${dir.path}/$name.mp4');
      }

      testWidgets('Given reel.yaml\'s level, the soundtrack\'s and the '
          'render\'s, then the most specific wins and each lands on its '
          'level', (tester) async {
        // The app's default alone.
        expect(
          await lufs(tester, pad(), 'yaml', fallback: -18),
          closeTo(-18, 0.5),
        );
        // The reel's own beats it.
        expect(
          await lufs(tester, pad(loudness: -14), 'reel', fallback: -18),
          closeTo(-14, 0.5),
        );
        // This render's beats both.
        expect(
          await lufs(
            tester,
            pad(loudness: -14),
            'render',
            forced: -20,
            fallback: -18,
          ),
          closeTo(-20, 0.5),
        );
      }, skip: !_hasFfmpeg);
    });
  });
}
