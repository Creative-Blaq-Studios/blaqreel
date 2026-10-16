import 'dart:ui' show ImageByteFormat, PictureRecorder;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _ink = Color(0xFF17181A);
const _card = Color(0xFF00AA00);

/// The figure a count runs over.
class Figure extends StatelessWidget {
  /// A figure.
  const Figure({super.key});

  @override
  Widget build(BuildContext context) => const Text(
    '999',
    style: TextStyle(fontSize: 40, color: Color(0xFFFFFFFF)),
  );
}

/// A button to press.
class SaveKey extends StatelessWidget {
  /// A button.
  const SaveKey({super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 160,
    height: 56,
    alignment: Alignment.center,
    color: const Color(0xFF3355FF),
    child: const Text('Save'),
  );
}

/// A dark screen: a green card holding a figure, a button, a field.
class _Screen extends StatelessWidget {
  final TextEditingController field;

  const _Screen(this.field);

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF330000),
    child: Stack(
      children: [
        Positioned(
          left: 40,
          top: 100,
          width: 300,
          height: 60,
          child: Container(
            color: _card,
            alignment: Alignment.centerLeft,
            child: const Figure(),
          ),
        ),
        const Positioned(left: 116, top: 600, child: SaveKey()),
        Positioned(
          left: 40,
          top: 300,
          width: 300,
          child: EditableText(
            controller: field,
            focusNode: FocusNode(),
            style: const TextStyle(fontSize: 18, color: Color(0xFFFFFFFF)),
            cursorColor: const Color(0xFFFFFFFF),
            backgroundCursorColor: const Color(0xFF888888),
          ),
        ),
      ],
    ),
  );
}

final _host = ReelHost(
  wrap: (screen) => Directionality(
    textDirection: TextDirection.ltr,
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 15, color: _ink),
      child: screen,
    ),
  ),
);

/// A small frame with one phone at half size, centred: a point on the
/// screen at (x, y) is at (180 + (x - 196.5) / 2, 320 + (y - 426) / 2).
Reel _reel(Layer layer) => Reel(
  name: 'moves',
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
      layers: [layer],
    ),
  ],
);

Offset _onStage(double x, double y) =>
    Offset(180 + (x - 196.5) / 2, 320 + (y - 426) / 2);

/// The frame at [t], and a reader of its pixels.
Future<Color Function(Offset)> _frame(
  WidgetTester tester,
  Reel reel,
  Duration t,
) async {
  final r = ReelRenderer(tester, reel, host: _host);
  await r.mount();
  for (var s = Duration.zero; s < t; s += 100.ms) {
    await r.seek(s);
  }
  await r.seek(t);
  final image = await r.capture();
  final rgba = (await tester.runAsync(
    () => image.toByteData(format: ImageByteFormat.rawRgba),
  ))!;
  await r.close();
  return (Offset p) {
    final i = (p.dy.round() * image.width + p.dx.round()) * 4;
    return Color.fromARGB(
      255,
      rgba.getUint8(i),
      rgba.getUint8(i + 1),
      rgba.getUint8(i + 2),
    );
  };
}

/// Whether any pixel within [r] of [at] passes [test].
bool _near(
  Color Function(Offset) px,
  Offset at,
  int r,
  bool Function(Color) test,
) {
  for (var dy = -r; dy <= r; dy++) {
    for (var dx = -r; dx <= r; dx++) {
      if (test(px(at + Offset(dx.toDouble(), dy.toDouble())))) return true;
    }
  }
  return false;
}

void main() {
  group('the pointer', () {
    const screen = Size(393, 852);
    final stops = [
      const PointerStop(Duration(seconds: 2), Offset(100, 600)),
      const PointerStop(
        Duration(seconds: 4),
        Offset(200, 300),
        until: Duration(seconds: 5),
      ),
      const PointerStop(Duration(seconds: 8), Offset(330, 760), layer: 1),
    ];

    test('is not there until it comes, then arrives before the press', () {
      expect(pointerAt(stops, Duration.zero, screen), isNull);
      final arrived = pointerAt(stops, 2.s - pointerArrive, screen)!;
      expect(arrived.point, const Offset(100, 600));
      expect(arrived.alpha, 1);
      // On the way it is between where it waited and the stop
      final going = pointerAt(stops, 2.s - pointerArrive - 150.ms, screen)!;
      expect((going.point - const Offset(100, 600)).distance, greaterThan(1));
    });

    test('presses with a ripple, then rests nearby', () {
      final down = pointerAt(stops, 2.s + 20.ms, screen)!;
      expect(down.press, greaterThan(0.5));
      expect(down.ripple, isNotNull);
      final rest = pointerAt(stops, 3.s, screen)!;
      expect(rest.press, 0);
      expect(rest.ripple, isNull);
      expect((rest.point - const Offset(100, 600)).distance, lessThan(16));
    });

    test('is an I-beam over typing, an arrow again after', () {
      expect(pointerAt(stops, 4.5.s, screen)!.beam, 1);
      expect(pointerAt(stops, 4.5.s, screen)!.point, const Offset(200, 300));
      expect(pointerAt(stops, 5.4.s, screen)!.beam, 0);
    });

    test('fades between screens when the next stop is far, and comes back', () {
      // Given a far stop on another screen, with time between
      final gone = [
        for (var t = 5.0; t < 8.0; t += 0.05)
          pointerAt(stops, t.s, screen)!.alpha,
      ];
      expect(gone.reduce((a, b) => a < b ? a : b), 0);
      final there = pointerAt(stops, 8.s - pointerArrive, screen)!;
      expect(there.alpha, 1);
      expect(there.layer, 1);
      expect(there.point, const Offset(330, 760));
    });

    test('glides without fading to a near stop on the same screen', () {
      final near = [
        const PointerStop(Duration(seconds: 2), Offset(100, 600)),
        const PointerStop(Duration(seconds: 4), Offset(150, 640)),
      ];
      for (var t = 2.0; t < 4.0; t += 0.05) {
        expect(pointerAt(near, t.s, screen)!.alpha, 1);
      }
    });

    testWidgets('draws over the screen at a tap, in place of the fingertip', (
      tester,
    ) async {
      final px = await _frame(
        tester,
        _reel(
          Layer.screen(
            _Screen(TextEditingController()),
            taps: [Tap(where: Pick.type<SaveKey>(), at: 2.s, sound: null)],
            pointer: const Pointer(),
          ),
        ),
        2.5.s,
      );
      // The white arrow, its tip resting just past the button's centre
      final tip = _onStage(196, 628);
      expect(
        _near(px, tip + const Offset(5, 7), 6, (c) => c.r > 0.9 && c.b > 0.9),
        isTrue,
      );
    });
  });

  group('a count', () {
    test('writes the figure easing out from its start to its end', () {
      const count = CountUp(
        box: Rect.fromLTWH(0, 0, 1, 0.1),
        at: Duration(seconds: 1),
        end: Duration(seconds: 2),
        to: 18240.5,
        prefix: 'R',
      );
      expect(count.textAt(Duration.zero), 'R0.00');
      expect(count.textAt(2.s), 'R18,240.50');
      // Eased out: past halfway at the middle
      final mid = double.parse(
        count.textAt(1.5.s).substring(1).replaceAll(',', ''),
      );
      expect(mid, greaterThan(18240.5 / 2));
    });

    testWidgets('covers the figure in the colour behind it', (tester) async {
      // Given a count over the green card's figure, the box running past it
      final px = await _frame(
        tester,
        _reel(
          Layer.screen(
            _Screen(TextEditingController()),
            moves: [
              CountUp(
                box: Rect.fromLTWH(40 / 393, 100 / 852, 300 / 393, 60 / 852),
                at: 1.s,
                end: 2.s,
                to: 12,
                decimals: 0,
              ),
            ],
          ),
        ),
        1.5.s,
      );
      // Then where the box runs past the number, it is the card's green,
      // read from the screen, not a white fallback
      final c = px(_onStage(320, 130));
      expect(c.g, greaterThan(0.6));
      expect(c.r, lessThan(0.1));
    });
  });

  group('a pill', () {
    const pill = PillPop(
      box: Rect.fromLTWH(0.5, 0.5, 0, 0),
      at: Duration(seconds: 1),
      until: Duration(seconds: 3),
      text: 'Saved',
      tick: true,
    );

    test('pops past its size, settles, and fades at its end', () {
      expect(pill.shownAt(0.9.s), 0);
      final sizes = [for (var t = 1.0; t < 1.5; t += 0.02) pill.scaleAt(t.s)];
      expect(sizes.first, closeTo(0.6, 0.02));
      expect(sizes.reduce((a, b) => a > b ? a : b), closeTo(1.04, 0.01));
      expect(pill.scaleAt(2.s), closeTo(1, 1e-9));
      expect(pill.shownAt(2.s), 1);
      expect(pill.shownAt(3.3.s), 0);
    });

    testWidgets('draws over the dim, beside its part', (tester) async {
      final px = await _frame(
        tester,
        _reel(
          Layer.screen(
            _Screen(TextEditingController()),
            moves: [
              PillPop(
                where: Pick.type<SaveKey>(),
                at: 1.s,
                until: 4.s,
                text: 'Saved',
                tick: true,
                fill: const Color(0xFFFFFFFF),
                ink: _ink,
                accent: const Color(0xFFFF00FF),
              ),
            ],
          ),
        ),
        2.s,
      );
      // Its white fill above the button, and the tick's magenta disc
      final above = _onStage(196, 600 - 10 - 19.5);
      // (test fonts draw the words as blocks: look over them)
      expect(
        _near(
          px,
          above + const Offset(6, -7),
          2,
          (c) => c.r > 0.9 && c.g > 0.9,
        ),
        isTrue,
      );
      expect(
        _near(px, above, 30, (c) => c.r > 0.8 && c.b > 0.8 && c.g < 0.3),
        isTrue,
      );
    });
  });

  group('focus brackets', () {
    test('paint at every moment without error', () {
      for (final t in [0.0, 0.1, 0.25, 0.5, 1.0]) {
        final recorder = PictureRecorder();
        paintBrackets(
          Canvas(recorder),
          const Rect.fromLTWH(20, 20, 200, 80),
          t: t.s,
          at: Duration.zero,
          shown: 1,
          color: const Color(0xFFFFD97A),
          bounds: const Rect.fromLTWH(0, 0, 240, 400),
        );
        recorder.endRecording().dispose();
      }
    });

    testWidgets('close in on the part in their colour', (tester) async {
      final px = await _frame(
        tester,
        _reel(
          Layer.screen(
            _Screen(TextEditingController()),
            spotlights: [
              Spotlight(
                box: const Rect.fromLTWH(0.2, 0.4, 0.6, 0.2),
                at: 1.s,
                until: 4.s,
                zoom: 1,
                brackets: const Color(0xFF00FFFF),
              ),
            ],
          ),
        ),
        2.s,
      );
      // The top-left bracket: just outside the box's corner
      final corner = _onStage(0.2 * 393 - 8.5, 0.4 * 852 - 8.5);
      bool cyan(Color c) => c.g > 0.7 && c.b > 0.7 && c.r < 0.4;
      expect(_near(px, corner + const Offset(6, 0), 3, cyan), isTrue);
      // And no ring: nothing of it halfway along the top edge
      expect(_near(px, _onStage(196.5, 0.4 * 852 - 8.5), 2, cyan), isFalse);
    });
  });

  group('a narrated reel with every move', () {
    testWidgets('draws in each format at every kind of moment', (tester) async {
      final field = TextEditingController();
      final spec = <String, Object?>{
        'hand': 'cursor',
        'focusStyle': 'brackets',
        'lines': [
          {
            'screen': 'one',
            'say': 'It counts to [twelve], then [this] and [that].',
            'do': {
              'twelve': {
                'count': {
                  'to': 12,
                  'part': {'type': 'Figure'},
                },
              },
              'this': {
                'focus': {'type': 'SaveKey'},
              },
              'that': {
                'focus': [0.1, 0.1, 0.8, 0.1],
                'style': 'ring',
              },
            },
          },
          {
            'screen': 'one',
            'say': 'Type [a note here] and press [save].',
            'do': {
              'a note here': {
                'type': {
                  'text': 'A note',
                  'into': {'type': 'EditableText'},
                },
              },
              'save': {
                'tap': {'type': 'SaveKey'},
                'pill': {
                  'text': 'Saved',
                  'at': {'type': 'SaveKey'},
                  'tick': true,
                },
              },
            },
          },
          {
            'screen': 'two',
            'say': 'And it is [done].',
            'do': {
              'done': {
                'tap': [0.5, 0.5],
                'pill': {
                  'text': 'Done',
                  'at': [0.5, 0.4],
                },
                'count': {
                  'to': 99.5,
                  'box': [0.1, 0.11, 0.7, 0.07],
                  'prefix': r'$',
                  'bg': '#00AA00',
                },
              },
            },
          },
        ],
      };
      final kit = ReelKit(
        screens: {
          'one': ReelScreen(_Screen(field), label: 'One'),
          'two': ReelScreen(_Screen(TextEditingController()), label: 'Two'),
        },
      );
      for (final format in Format.all) {
        field.clear();
        final reel = NarratedReel(
          spec: spec,
          kit: kit,
          brand: Brand.from(
            const ReelConfig(
              name: 'moves',
              colors: {
                'ink': _ink,
                'accent': Color(0xFFFFD97A),
                'paper': Color(0xFFF5ECD9),
              },
              fonts: {'display': 'Roboto', 'text': 'Roboto'},
            ),
          ),
          format: format,
        ).build('moves');
        final r = ReelRenderer(tester, reel, host: _host);
        await r.mount();
        for (var t = 0.0; t < secondsOf(reel.length); t += 0.2) {
          await r.seek(t.s);
        }
        await r.close();
      }
      // The real field was typed into under the I-beam
      expect(field.text, 'A note');
    });
  });
}
