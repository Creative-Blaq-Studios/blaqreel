import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Draws a small reel for real and checks what the engine delivers from it:
/// the poster image's size and title, and that a loop has the frames it
/// should and no jump where it starts over. Skipped where FFmpeg or FFprobe
/// is not installed.
bool _has(String tool) {
  try {
    return Process.runSync(tool, ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

final _installed = _has('ffmpeg') && _has('ffprobe');

const _wide = Format('mini', Size(320, 180), pixelRatio: 1);
const _tall = Format('ministry', Size(90, 160), pixelRatio: 1);

final _host = ReelHost(
  wrap: (screen) =>
      Directionality(textDirection: TextDirection.ltr, child: screen),
);

/// A white block crossing a dark panel at 60 logical pixels a second, and
/// never back: a clip whose every frame differs, so a jump where a loop
/// starts over shows.
Reel _moving(Format format) => Reel(
  name: 'moving',
  format: format,
  fps: 10,
  backdrop: const Backdrop(top: Color(0xFFE8E8F0), bottom: Color(0xFFD0D0E0)),
  scenes: [
    Scene(
      name: 'cross',
      length: 4.s,
      camera: Camera.still(const CameraPose()),
      layers: [
        Layer.timed(
          (t) => ColoredBox(
            color: const Color(0xFF203060),
            child: Stack(
              children: [
                Positioned(
                  left: 4 + 60 * secondsOf(t),
                  top: 30,
                  width: 30,
                  height: 60,
                  child: const ColoredBox(color: Color(0xFFFFFFFF)),
                ),
              ],
            ),
          ),
          size: const Size(300, 120),
        ),
      ],
    ),
  ],
);

Map<String, Object?> _probe(String file, {bool frames = false}) =>
    jsonDecode(
          '${Process.runSync('ffprobe', [
            '-v', 'error', //
            '-show_streams',
            if (frames) '-count_frames',
            '-print_format', 'json',
            file,
          ]).stdout}',
        )
        as Map<String, Object?>;

Map<String, Object?> _video(String file, {bool frames = false}) =>
    ((_probe(file, frames: frames)['streams']! as List).first
        as Map<String, Object?>);

/// Every frame of [file] as grey pixels, [w] x [h] each.
List<List<int>> _grey(String file, int w, int h) {
  final r = Process.runSync('ffmpeg', [
    '-v', 'error', //
    '-i', file,
    '-f', 'rawvideo',
    '-pix_fmt', 'gray',
    '-',
  ], stdoutEncoding: null);
  final bytes = r.stdout as List<int>;
  return [
    for (var at = 0; at + w * h <= bytes.length; at += w * h)
      bytes.sublist(at, at + w * h),
  ];
}

double _apart(List<int> a, List<int> b) {
  var sum = 0;
  for (var i = 0; i < a.length; i++) {
    sum += (a[i] - b[i]).abs();
  }
  return sum / a.length;
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('blaq_reel_deliver'));
  tearDown(() => dir.deleteSync(recursive: true));

  group('the poster image', () {
    testWidgets(
      'Given a 16:9 reel, when its poster image is made, then it is a JPEG '
      '1280x720',
      (tester) async {
        final r = ReelRenderer(tester, _moving(_wide), host: _host);
        await r.mount();
        await r.thumbnail('${dir.path}/poster.jpg', at: 2);
        await r.close();
        final s = _video('${dir.path}/poster.jpg');
        expect(
          (s['codec_name'], s['width'], s['height']),
          ('mjpeg', 1280, 720),
        );
      },
      skip: !_installed,
    );

    testWidgets(
      'Given a tall reel, when its poster image is made, then it has the '
      'format\'s own size',
      (tester) async {
        final r = ReelRenderer(tester, _moving(_tall), host: _host);
        await r.mount();
        await r.thumbnail('${dir.path}/poster.jpg', at: 1);
        await r.close();
        final s = _video('${dir.path}/poster.jpg');
        expect((s['width'], s['height']), (90, 160));
      },
      skip: !_installed,
    );

    testWidgets(
      'Given a title, when the poster image is made, then the foot of the '
      'frame is darker behind it',
      (tester) async {
        Future<List<int>> shoot(String name, {String? title}) async {
          final r = ReelRenderer(tester, _moving(_wide), host: _host);
          await r.mount();
          await r.thumbnail('${dir.path}/$name.jpg', at: 2, title: title);
          await r.close();
          return _grey('${dir.path}/$name.jpg', 1280, 720).single;
        }

        // A patch of the dark panel above where the title is set, to the
        // right of the moving block: the scrim is dense there, the title's
        // own type is not.
        double patch(List<int> px) {
          var sum = 0, n = 0;
          for (var y = 360; y < 440; y++) {
            for (var x = 700; x < 1200; x++) {
              sum += px[y * 1280 + x];
              n++;
            }
          }
          return sum / n;
        }

        final bare = await shoot('bare');
        final titled = await shoot('titled', title: 'Small habits, kept');
        expect(patch(titled), lessThan(patch(bare) * 0.8));
        // The top is left alone.
        expect(
          _apart(bare.sublist(0, 1280 * 100), titled.sublist(0, 1280 * 100)),
          lessThan(1),
        );
      },
      skip: !_installed,
    );
  });

  group('a loop', () {
    testWidgets(
      'Given a span, when the loop is made, then the three files have the '
      'frames of the loop, at the width asked for',
      (tester) async {
        final r = ReelRenderer(tester, _moving(_wide), host: _host);
        await r.mount();
        const span = LoopSpan(0.5, 3.5);
        final files = await r.loop(
          span,
          webp: '${dir.path}/m.webp',
          gif: '${dir.path}/m.gif',
          mp4: '${dir.path}/m.mp4',
          width: 160,
          fps: 10,
        );
        await r.close();

        final frames = LoopFrames.of(span, 10);
        expect(frames.length, 27);
        for (final f in [files.gif, files.mp4]) {
          final s = _video(f, frames: true);
          expect((s['width'], s['height']), (160, 90), reason: f);
          expect(s['nb_read_frames'], '${frames.length}', reason: f);
        }
        // Silent.
        expect([
          for (final s in _probe(files.mp4)['streams']! as List) s,
        ], hasLength(1));
      },
      skip: !_installed,
    );

    testWidgets(
      'Given a clip that never repeats, when looped, then where it starts '
      'over is no bigger a step than any other',
      (tester) async {
        final r = ReelRenderer(tester, _moving(_wide), host: _host);
        await r.mount();
        final files = await r.loop(
          const LoopSpan(0.5, 3.5),
          webp: '${dir.path}/m.webp',
          gif: '${dir.path}/m.gif',
          mp4: '${dir.path}/m.mp4',
          width: 160,
          fps: 10,
        );
        await r.close();

        final px = _grey(files.mp4, 160, 90);
        expect(px, hasLength(27));
        // Steps between frames that have nothing blended into them.
        final steps = [
          for (var i = 3; i < px.length - 1; i++) _apart(px[i], px[i + 1]),
        ]..sort();
        final typical = steps[steps.length ~/ 2];
        final seam = _apart(px.last, px.first);
        expect(typical, greaterThan(0.5), reason: 'the clip must move');
        expect(seam, lessThan(typical * 1.5));
      },
      skip: !_installed,
    );
  });
}
