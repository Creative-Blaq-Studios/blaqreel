import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/clips.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _red = Color(0xFF330000);
const _bar = Color(0xFF00AA00);
const _magenta = Color(0xFFFF00FF);
const _cyan = Color(0xFF00FFFF);

/// A PNG of [w]×[h] pixels, all [c].
Uint8List _png(int w, int h, Color c) {
  int ch(double v) => (v * 255).round();
  final raw = BytesBuilder();
  for (var y = 0; y < h; y++) {
    raw.addByte(0);
    for (var x = 0; x < w; x++) {
      raw.add([ch(c.r), ch(c.g), ch(c.b)]);
    }
  }
  final crcTable = List<int>.generate(256, (n) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = c & 1 != 0 ? 0xEDB88320 ^ (c >>> 1) : c >>> 1;
    }
    return c;
  });
  int crc(List<int> b) {
    var c = 0xFFFFFFFF;
    for (final x in b) {
      c = crcTable[(c ^ x) & 0xFF] ^ (c >>> 8);
    }
    return c ^ 0xFFFFFFFF;
  }

  List<int> u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
  final out = BytesBuilder()..add([137, 80, 78, 71, 13, 10, 26, 10]);
  void chunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    out
      ..add(u32(data.length))
      ..add(body)
      ..add(u32(crc(body)));
  }

  chunk('IHDR', [...u32(w), ...u32(h), 8, 2, 0, 0, 0]);
  chunk('IDAT', ZLibEncoder().convert(raw.toBytes()));
  chunk('IEND', const []);
  return out.toBytes();
}

/// Frames of a clip in [dir]: [n] magenta, then [n] cyan, [w]×[h].
String _frames(Directory dir, {int n = 10, int w = 40, int h = 87}) {
  final magenta = _png(w, h, _magenta), cyan = _png(w, h, _cyan);
  for (var i = 0; i < 2 * n; i++) {
    File(
      '${dir.path}/${clipFrameName(i)}'.replaceAll('.jpg', '.png'),
    ).writeAsBytesSync(i < n ? magenta : cyan);
  }
  return dir.path;
}

final _host = ReelHost(
  wrap: (screen) =>
      Directionality(textDirection: TextDirection.ltr, child: screen),
);

/// One phone at half size in a small frame; a point (x, y) on its screen
/// is at (180 + (x - 196.5) / 2, 320 + (y - 426) / 2).
Reel _reel(List<ScreenClip> clips) => Reel(
  name: 'clips',
  backdrop: const Backdrop(
    top: Color(0xFF000000),
    bottom: Color(0xFF000000),
    vignette: 0,
  ),
  format: const Format('small', Size(360, 640), pixelRatio: 1),
  scenes: [
    Scene(
      name: 'one',
      length: 6.s,
      camera: Camera.still(const CameraPose(zoom: 0.5)),
      layers: [
        Layer.screen(
          const ColoredBox(color: _red),
          statusBar: const ColoredBox(color: _bar),
          clips: clips,
        ),
      ],
    ),
  ],
);

Offset _onStage(double x, double y) =>
    Offset(180 + (x - 196.5) / 2, 320 + (y - 426) / 2);

/// The colours at [points] (on the screen) in [reel]'s frame at each of
/// [times], played up to each in turn.
Future<List<List<Color>>> _colours(
  WidgetTester tester,
  Reel reel,
  List<double> times,
  List<Offset> points,
) async {
  final r = ReelRenderer(tester, reel, host: _host);
  await r.mount();
  final out = <List<Color>>[];
  var s = 0.0;
  for (final t in times) {
    for (; s < t; s += 0.1) {
      await r.seek(s.s);
    }
    await r.seek(t.s);
    final image = await r.capture();
    final rgba = (await tester.runAsync(
      () => image.toByteData(format: ImageByteFormat.rawRgba),
    ))!;
    out.add([
      for (final p in points)
        () {
          final q = _onStage(p.dx, p.dy);
          final i = (q.dy.round() * image.width + q.dx.round()) * 4;
          return Color.fromARGB(
            255,
            rgba.getUint8(i),
            rgba.getUint8(i + 1),
            rgba.getUint8(i + 2),
          );
        }(),
    ]);
  }
  await r.close();
  return out;
}

bool _like(Color a, Color b) =>
    ((a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs()) < 0.12;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('blaq_clip_frames'));
  tearDown(() => dir.deleteSync(recursive: true));
  const middle = Offset(196, 500),
      bar = Offset(196, 25),
      top = Offset(196, 120);

  testWidgets('a clip plays in the screen, over its status bar, from its '
      'time until it stops', (tester) async {
    // Given a clip of 1 s of magenta then 1 s of cyan, at 10 fps, playing
    // from 1 s to 4 s
    final frames = _frames(dir);
    final reel = _reel([
      ScreenClip(frames: frames, fps: 10, at: 1.s, until: 4.s),
    ]);
    // When drawn before, during and after it
    final c = await _colours(tester, reel, [0.5, 1.5, 2.6, 4.5], [middle, bar]);
    // Then the screen shows, then the clip (over the bar too, and its last
    // frame held once its frames run out), then the screen again
    expect(_like(c[0][0], _red), isTrue, reason: '${c[0][0]}');
    expect(_like(c[0][1], _bar), isTrue, reason: '${c[0][1]}');
    expect(_like(c[1][0], _magenta), isTrue, reason: '${c[1][0]}');
    expect(_like(c[1][1], _magenta), isTrue, reason: '${c[1][1]}');
    expect(_like(c[2][0], _cyan), isTrue, reason: '${c[2][0]}');
    expect(_like(c[3][0], _red), isTrue, reason: '${c[3][0]}');
  });

  testWidgets('from skips into it, and speed plays it faster', (tester) async {
    final frames = _frames(dir);
    final skipped = await _colours(
      tester,
      _reel([
        ScreenClip(frames: frames, fps: 10, at: 1.s, until: 4.s, from: 1),
      ]),
      [1.3],
      [middle],
    );
    expect(_like(skipped[0][0], _cyan), isTrue, reason: '${skipped[0][0]}');
    final fast = await _colours(
      tester,
      _reel([
        ScreenClip(frames: frames, fps: 10, at: 1.s, until: 4.s, speed: 2),
      ]),
      [1.3, 1.65],
      [middle],
    );
    expect(_like(fast[0][0], _magenta), isTrue, reason: '${fast[0][0]}');
    expect(_like(fast[1][0], _cyan), isTrue, reason: '${fast[1][0]}');
  });

  testWidgets('fit frame shows the whole recording on black', (tester) async {
    // Given square frames, contained in the tall screen
    final frames = _frames(dir, w: 40, h: 40);
    final c = await _colours(
      tester,
      _reel([
        ScreenClip(
          frames: frames,
          fps: 10,
          at: 0.5.s,
          until: 4.s,
          fit: BoxFit.contain,
        ),
      ]),
      [1.0],
      [const Offset(196, 426), top],
    );
    expect(_like(c[0][0], _magenta), isTrue, reason: '${c[0][0]}');
    expect(
      _like(c[0][1], const Color(0xFF000000)),
      isTrue,
      reason: '${c[0][1]}',
    );
  });

  test('a narrated reel places its clip in the screen showing on its word', () {
    // Given a spec with a clip on a word, found
    final frames = _frames(dir);
    final spec = resolveClips({
      'lines': [
        {
          'screen': 'home',
          'say': 'Tap [Share] and send it anywhere you like today.',
          'do': {
            'Share': {
              'clip': {'flow': 'share', 'speed': 'fit', 'fit': 'frame'},
            },
          },
        },
      ],
    }, clip: (_) => DeviceClip(frames, 10, 20));
    final reel = NarratedReel(
      spec: spec,
      kit: const ReelKit(
        screens: {'home': ReelScreen(ColoredBox(color: _red), label: 'Home')},
      ),
      brand: Brand.from(
        const ReelConfig(
          name: 'test',
          colors: {
            'ink': Color(0xFF111111),
            'accent': Color(0xFFFFD97A),
            'paper': Color(0xFFF5ECD9),
          },
          fonts: {'display': 'Roboto', 'text': 'Roboto'},
        ),
      ),
      format: Format.vertical,
    );
    final plan = reel.plan('clip');
    final a = (plan['actions']! as List).cast<Map<String, Object?>>().single;
    final built = reel.build('clip');
    final clips = [
      for (final s in built.scenes)
        for (final l in s.layers) ...l.clips,
    ];
    // Then one screen carries it, from its word for its fitted length
    expect(clips, hasLength(1));
    final c = clips.single;
    double sec(Duration d) => d.inMicroseconds / 1e6;
    expect(c.frames, frames);
    expect(c.fps, 10);
    expect(c.fit, BoxFit.contain);
    expect(c.speed, a['speed']);
    expect(sec(c.at), closeTo((a['t']! as num).toDouble(), 1e-3));
    expect(sec(c.until), closeTo((a['e']! as num).toDouble(), 1e-3));
    expect(sec(c.until) - sec(c.at), closeTo(2 / c.speed, 1e-2));
  });
}
