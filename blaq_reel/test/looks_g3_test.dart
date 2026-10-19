import 'dart:math' as math;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart'
    show exampleSpec, exampleTake, narratedConfig, narratedHost, narratedKit;

const _mine = ['macro', 'neon', 'data', 'tunnel', 'orbit'];

/// A whole screen that logs its label when it is tapped.
class _Tapper extends StatelessWidget {
  final String label;
  final List<String> log;

  const _Tapper(this.label, this.log);

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: () => log.add(label),
    child: const ColoredBox(color: Color(0xFFEEEEEE), child: SizedBox.expand()),
  );
}

final _brand = Brand.from(narratedConfig);

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// The Say it reel worn in [id] alone (or [extra] over it), built for
/// [format].
Reel _wear(
  String? id,
  Format format, {
  Map<String, Object?> extra = const {},
  Map<String, Object?>? spec,
}) {
  final s = {...(spec ?? exampleSpec()), ...extra};
  if (id != null) s['look'] = id;
  if (spec == null) {
    for (final l in (s['lines']! as List).cast<Map<String, Object?>>()) {
      l.remove('look');
    }
    (s['end']! as Map).remove('look');
  }
  return NarratedReel(
    spec: s,
    kit: narratedKit(TextEditingController()),
    brand: _brand,
    format: format,
    timing: spec == null ? exampleTake() : null,
    app: 'Khumio',
    end: GlassEnd(
      logo: (t) => const Text('Khumio'),
      logoSize: const Size(340, 110),
      line: 'Spend, say it, done.',
    ),
  ).build('look-g3');
}

Iterable<Layer> _screens(Reel reel) =>
    reel.scenes.first.layers.where((l) => l.isScreen);

void main() {
  group('the dark looks of the third set', () {
    for (final id in _mine) {
      test('$id is dark, with a dark phone, in every format', () {
        final info = lookInfo(id)!;
        expect(info.preview.dark, isTrue);
        expect(info.origin, 'new');
        for (final format in [Format.wide, Format.vertical]) {
          final look = buildLook(id, _brand, LookContext(format: format));
          expect(look.tokens.ground.light, isFalse, reason: '$id ground');
          expect(
            look.device.body!.computeLuminance(),
            lessThan(0.05),
            reason: '$id phone body',
          );
          expect(look.light, isFalse);
        }
      });
    }

    test("Data Panels' line reads on its accent block for any brand", () {
      for (final accent in const [
        Color(0xFF7C6CF0),
        Color(0xFFFFD97A),
        Color(0xFF1B2A6B),
        Color(0xFFE23D3D),
        Color(0xFF3DDC97),
      ]) {
        final brand = Brand(
          ink: _brand.ink,
          accent: accent,
          paper: _brand.paper,
          display: 'Roboto',
          text: 'Roboto',
        );
        final look = buildLook('data', brand, LookContext(format: Format.wide));
        expect(
          _contrast(look.tokens.ink, look.tokens.plate),
          greaterThanOrEqualTo(4.5),
          reason: 'accent $accent',
        );
      }
    });
  });

  group('the lens', () {
    test('Macro Dark draws through one, and Clean Studio does not', () {
      final macro = _wear('macro', Format.wide);
      final clean = _wear('clean', Format.wide);
      expect(macro.scenes.first.camera.lensed, isTrue);
      expect(clean.scenes.first.camera.lensed, isFalse);
      final pose = macro.scenes.first.camera.at(3.s);
      expect(pose.lens, isNotNull);
      expect(pose.lens!.active, isTrue);
      expect(clean.scenes.first.camera.at(3.s).lens, isNull);
    });

    test('a close camera glides across the phone, the lens staying put', () {
      final cam = _wear('macro', Format.wide).scenes.first.camera;
      final early = cam.at(1.s), late = cam.at(20.s);
      expect(late.pan, isNot(early.pan));
      // The sharp zone moves the other way, to hold still in the frame
      final glide = (late.pan - early.pan) / 360;
      final shift = late.lens!.focus - early.lens!.focus;
      expect(shift.dx, closeTo(-glide.dx, 1e-6));
      expect(shift.dy, closeTo(-glide.dy, 1e-6));
      final clean = _wear('clean', Format.wide).scenes.first.camera;
      expect(clean.at(20.s).pan, clean.at(1.s).pan);
    });

    testWidgets('draws at twice the size for a 4K render', (tester) async {
      final reel = _wear('macro', Format.wide);
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      tester.state<ReelStageState>(find.byType(ReelStage)).renderScale = 2;
      await r.seek(6.s);
      final image = await r.capture(scale: 0.5);
      expect(image.width, Format.wide.pixels.width ~/ 2);
      await r.close();
    });
  });

  group('one take', () {
    test('a look that flies lays a body under each spot on the path', () {
      final tunnel = _wear('tunnel', Format.wide);
      final clean = _wear('clean', Format.wide);
      final bodies = tunnel.scenes.first.layers.where((l) => !l.isScreen);
      expect(clean.scenes.first.layers.where((l) => !l.isScreen), hasLength(1));
      expect(bodies.length, _screens(tunnel).length);
      // And every screen waits further down the path than the one before
      final z = [
        for (final l in _screens(tunnel)) l.motion.z.at(Duration.zero),
      ];
      expect(z.first, 0);
      for (var i = 1; i < z.length; i++) {
        expect(z[i], lessThan(z[i - 1]));
      }
    });

    test('a screen comes to rest where the camera lands', () {
      final reel = _wear('tunnel', Format.wide);
      final scenes =
          (narrationPlan(exampleSpec(), exampleTake())['scenes']! as List)
              .cast<Map<String, Object?>>();
      double at(int i) => (scenes[i]['s']! as num).toDouble();
      final second = _screens(reel).elementAt(1);
      // Once the camera has flown to the second screen, it is on the camera
      final landed = (at(1) + 1).s;
      expect(second.motion.z.at(landed), closeTo(0, 1e-6));
      expect(second.motion.x.at(landed), closeTo(0, 1e-6));
      expect(second.motion.opacity.at(landed), greaterThan(0.99));
      // Before it, dim and small in the distance
      final before = second.motion.opacity.at(1.s);
      expect(before, allOf(greaterThan(0.1), lessThan(0.9)));
      expect(second.motion.z.at(1.s), lessThan(-300));
      // And once the camera has gone on, it has passed, and is gone
      final gone = (at(2) + 1).s;
      expect(second.motion.z.at(gone), greaterThan(300));
      expect(second.motion.opacity.at(gone), 0);
    });

    test('borrowing the transition lets any look fly', () {
      final reel = _wear(
        'clean',
        Format.wide,
        extra: {
          'borrow': {'transition': 'tunnel'},
        },
      );
      expect(
        reel.scenes.first.layers.where((l) => !l.isScreen).length,
        greaterThan(1),
      );
    });

    test('the end card comes by the camera pushing through, not a fade', () {
      TransitionKind last(Reel r) => r.transitions.last.kind;
      expect(last(_wear('tunnel', Format.wide)), TransitionKind.zoomThrough);
      expect(last(_wear('macro', Format.wide)), TransitionKind.zoomThrough);
      expect(last(_wear('clean', Format.wide)), TransitionKind.fade);
      expect(last(_wear('glass', Format.wide)), TransitionKind.fade);
      // The reel is as long as it was: only the overlap grew
      expect(
        _wear('tunnel', Format.wide).length,
        _wear('clean', Format.wide).length,
      );
    });

    test('flies only where a look says: other chapters push as they did', () {
      final spec = exampleSpec();
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      for (final l in lines) {
        l.remove('look');
      }
      final reel = _wear(
        'clean',
        Format.wide,
        extra: {
          'chapters': {
            'end': {'look': 'clean'},
          },
        },
      );
      // Clean Studio alone: one body, no flight
      expect(reel.scenes.first.layers.where((l) => !l.isScreen), hasLength(1));
    });

    test('a focus lets go and a lifted part comes down before the camera '
        'flies on', () {
      Map<String, Object?> leaving() => {
        'format': 'wide',
        'lines': [
          {
            'screen': 'wallet',
            'say':
                'See the [groceries], and look closely at the [rent] '
                'before you [go on].',
            'do': {
              'rent': {
                'focus': {'type': 'WalletRow', 'text': 'Rent'},
              },
              'groceries': {
                'lift': {'type': 'WalletRow', 'text': 'Groceries'},
              },
              'go on': {'go': 'home'},
            },
          },
          {'screen': 'home', 'say': 'Here we are.'},
        ],
      };
      final scenes = (narrationPlan(leaving(), null)['scenes']! as List)
          .cast<Map<String, Object?>>();
      final arrives = (scenes[1]['s']! as num).toDouble().s;
      // Flying: let go before the camera sets off (a third of the 1.25 s
      // flight before the screen is due)
      final tunnel = _screens(_wear('tunnel', Format.wide, spec: leaving()));
      final spots = tunnel.first.spotlights;
      expect(
        spots.firstWhere((s) => s.zoom > 1.4).until,
        lessThan(arrives - 300.ms),
      );
      expect(
        spots.firstWhere((s) => s.zoom < 1.4).until,
        lessThan(arrives - 400.ms),
      );
      // Pushing: held until it must let go for the next screen to arrive
      // clear, and no sooner
      final clean = _screens(_wear('clean', Format.wide, spec: leaving()));
      final held = clean.first.spotlights.firstWhere((s) => s.zoom > 1.4).until;
      expect(held, lessThanOrEqualTo(arrives - (focusLand * 1000).round().ms));
      expect(
        held,
        greaterThanOrEqualTo(arrives - (focusLand * 1000 + 10).round().ms),
      );
    });

    test('a go can name the fly itself, whatever the look, in either form', () {
      Map<String, Object?> spec(Object? go, [String? via]) => {
        'format': 'wide',
        'look': 'clean',
        'lines': [
          {
            'screen': 'home',
            'say': 'Go to the [wallets], then on to the [draft].',
            'do': {
              'wallets': {'go': go, 'via': ?via},
              'draft': {'go': 'draft'},
            },
          },
          {'screen': 'wallet', 'say': 'Here.'},
          {'screen': 'draft', 'say': 'And here.'},
        ],
      };
      List<Object?> vias(Map<String, Object?> s) => [
        for (final sc
            in (narrationPlan(s, null)['scenes']! as List)
                .cast<Map<String, Object?>>())
          sc['via'],
      ];
      // In the go's own map, and beside it: only that go flies
      expect(vias(spec({'screen': 'wallet', 'via': 'fly'})).take(3), [
        null,
        'fly',
        null,
      ]);
      expect(vias(spec('wallet', 'fly')).take(3), [null, 'fly', null]);
      expect(vias(spec('wallet')).take(3), [null, null, null]);
      // The camera flies to the second screen and the third is brought as the
      // look brings screens: a body under each spot, the third sharing the
      // second's
      final reel = _wear(
        'clean',
        Format.wide,
        spec: spec({'screen': 'wallet', 'via': 'fly'}),
      );
      final screens = _screens(reel).toList();
      expect(reel.scenes.first.layers.where((l) => !l.isScreen), hasLength(2));
      expect(screens[1].motion.z.at(Duration.zero), lessThan(-300));
      expect(
        screens[2].motion.z.at(Duration.zero),
        screens[1].motion.z.at(Duration.zero),
      );
      // Without it, nothing flies
      final plain = _wear('clean', Format.wide, spec: spec('wallet'));
      expect(plain.scenes.first.layers.where((l) => !l.isScreen), hasLength(1));
    });

    for (final id in ['tunnel', 'macro', 'clean']) {
      testWidgets('a real press lands on its own screen in $id', (
        tester,
      ) async {
        // Given three screens that log a tap, a press on each of the first two
        final log = <String>[];
        final kit = ReelKit(
          screens: {
            'a': ReelScreen(_Tapper('a', log), label: 'A'),
            'b': ReelScreen(_Tapper('b', log), label: 'B'),
            'c': ReelScreen(_Tapper('c', log), label: 'C'),
          },
        );
        Map<String, Object?> press(String go) => {
          'tap': {'type': '_Tapper', 'press': true},
          'go': go,
        };
        final spec = {
          'format': 'wide',
          'look': id,
          'lines': [
            {
              'screen': 'a',
              'say': 'Press [here] now.',
              'do': {'here': press('b')},
            },
            {
              'screen': 'b',
              'say': 'And [again] now.',
              'do': {'again': press('c')},
            },
            {'screen': 'c', 'say': 'Done.'},
          ],
        };
        final reel = NarratedReel(
          spec: spec,
          kit: kit,
          brand: _brand,
          format: Format.wide,
        ).build('presses');
        final r = ReelRenderer(tester, reel, host: narratedHost);
        await r.mount();
        // When it plays, the camera flying between them
        final end = reel.length.inMicroseconds / 1e6;
        for (var t = 0.0; t < end; t += 0.05) {
          await r.seek(Duration(microseconds: (t * 1e6).round()));
        }
        // Then each press reached the screen it was made on, not one the
        // camera had passed or one still ahead
        expect(log, ['a', 'b']);
        await r.close();
      });
    }

    testWidgets('a screen waiting out of sight is not drawn before the fonts '
        'are in', (tester) async {
      // Given a second screen that overflows until the host has loaded
      final fonts = ValueNotifier(false);
      addTearDown(fonts.dispose);
      final kit = ReelKit(
        screens: {
          'one': const ReelScreen(
            ColoredBox(color: Color(0xFFFFFFFF)),
            label: 'One',
          ),
          'two': ReelScreen(
            ValueListenableBuilder<bool>(
              valueListenable: fonts,
              builder: (_, loaded, _) => Row(
                children: [SizedBox(width: loaded ? 100 : 700, height: 20)],
              ),
            ),
            label: 'Two',
          ),
        },
      );
      final spec = {
        'format': 'wide',
        'look': 'tunnel',
        'lines': [
          {
            'screen': 'one',
            'say': 'Go on to the [next] one.',
            'do': {
              'next': {'go': 'two'},
            },
          },
          {'screen': 'two', 'say': 'And here it is.'},
        ],
      };
      final reel = NarratedReel(
        spec: spec,
        kit: kit,
        brand: _brand,
        format: Format.wide,
      ).build('late-fonts');
      final host = ReelHost(
        wrap: narratedHost.wrap,
        ready: (t) async {
          fonts.value = true;
        },
      );
      final r = ReelRenderer(tester, reel, host: host);
      // When it is mounted, the first frame is drawn after `ready` ran
      await r.mount();
      await r.seek(0.s);
      // Then nothing overflowed on the way
      expect(tester.takeException(), isNull);
      await r.close();
    });
  });

  group('what a part does when it leaves the screen', () {
    Map<String, Object?> spec() => {
      'format': 'wide',
      'lines': [
        {
          'screen': 'wallet',
          'say': 'See the [rent] and your [groceries].',
          'do': {
            'rent': {
              'focus': {'type': 'WalletRow', 'text': 'Rent'},
            },
            'groceries': {
              'lift': {'type': 'WalletRow', 'text': 'Groceries'},
            },
          },
        },
      ],
      'end': {'logo': 'wordmark', 'line': 'Done.'},
    };

    Lift lift(Reel r) => _screens(r).first.lifts.single;

    test('it rises where it sits by default', () {
      final l = lift(_wear('clean', Format.wide, spec: spec()));
      expect(l.to, isNull);
      expect(l.travel, isNull);
      expect(l.glass, isNull);
    });

    test('Data Panels flies it out toward the line, and the camera lets go '
        'of the focus', () {
      final reel = _wear('data', Format.wide, spec: spec());
      final l = lift(reel);
      // It lands beside the line, to the left of the phone and low
      expect(l.to, isNotNull);
      expect(l.to!.dx, lessThan(-300));
      expect(l.travel!.at(Duration.zero), 0);
      final up = _screens(reel).first.spotlights.firstWhere((s) => s.zoom == 1);
      // All the way there before it comes back for the end card
      expect(l.travel!.at(up.until), closeTo(1, 1e-6));
      final spots = _screens(reel).first.spotlights;
      final focus = spots.firstWhere((s) => s.zoom > 1);
      expect(focus.until, lessThan(up.at));
      // Where Clean Studio keeps the focus until the line is done
      final clean = _wear('clean', Format.wide, spec: spec());
      final cs = _screens(clean).first.spotlights;
      expect(
        cs.firstWhere((s) => s.zoom == 1.55).until,
        greaterThan(cs.firstWhere((s) => s.zoom == 1.28).at),
      );
    });

    test('Orbit Rings fans it out beside the phone, tilted', () {
      final reel = _wear('orbit', Format.wide, spec: spec());
      final l = lift(reel);
      expect(l.to!.dx, greaterThan(150));
      final up = _screens(reel).first.spotlights.firstWhere((s) => s.zoom == 1);
      expect(l.motion.roll.at(up.at + 900.ms), isNot(0));
      expect(l.motion.roll.at(Duration.zero), 0);
    });

    test('Neon Tech gives a lifted part an edge of light', () {
      expect(lift(_wear('neon', Format.wide, spec: spec())).glass, isNotNull);
    });

    test('a callout and a fan land inside the frame in every format', () {
      for (final id in ['data', 'orbit']) {
        for (final format in Format.all) {
          final l = lift(_wear(id, format, spec: spec()));
          // From the screen's centre, in screen units: no further than the
          // frame is wide, whichever way it goes
          expect(l.to!.dx.abs(), lessThan(1100), reason: '$id ${format.name}');
          expect(l.to!.dy.abs(), lessThan(1100), reason: '$id ${format.name}');
        }
      }
    });
  });

  group('what a look knows of the frame it paints', () {
    final look = buildLook('clean', _brand, LookContext(format: Format.wide));
    const stage = Size(640, 360);

    LookFrame frame({double t = 0, CameraPose pose = const CameraPose()}) =>
        LookFrame(
          look: look,
          t: t,
          strength: 1,
          phone: const Rect.fromLTWH(300, 20, 140, 300),
          pose: pose,
          chapters: const [0.2, 5, 9],
        );

    test('the chapter it is in', () {
      expect(frame(t: 0).chapter, 0);
      expect(frame(t: 4.9).chapter, 0);
      expect(frame(t: 5).chapter, 1);
      expect(frame(t: 12).chapter, 2);
    });

    test('a point in the world lands on the frame, nearer ones larger', () {
      final f = frame();
      final (middle, scale) = f.project(0, 0, stage: stage);
      expect(middle.dx, closeTo(320, 1e-6));
      expect(middle.dy, closeTo(180, 1e-6));
      expect(scale, closeTo(1, 1e-6));
      final (_, near) = f.project(0, 0, toward: 300, stage: stage);
      final (_, far) = f.project(0, 0, toward: -300, stage: stage);
      expect(near, greaterThan(1));
      expect(far, lessThan(1));
      final (across, _) = f.project(100, 0, stage: stage);
      expect(across.dx, closeTo(420, 1e-6));
    });

    test('a flat panel in the world is drawn from its own corner', () {
      final f = frame();
      final m = f.plane(const Size(100, 50), stage: stage);
      // Its middle is where the world's middle is
      final p = MatrixUtils.transformPoint(m, const Offset(50, 25));
      expect(p.dx, closeTo(320, 1e-6));
      expect(p.dy, closeTo(180, 1e-6));
      // Moved across and turned, it still starts from where it says
      final t = f.plane(
        const Size(100, 50),
        across: 200,
        turn: 20,
        stage: stage,
      );
      final q = MatrixUtils.transformPoint(t, const Offset(50, 25));
      expect(q.dx, closeTo(520, 1e-6));
    });
  });
}
