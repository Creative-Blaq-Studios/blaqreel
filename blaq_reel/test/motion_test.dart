import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:blaq_reel/src/narration/motion_moves.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart';

/// [partsSpec] with motion on its words: the camera pushes in on the shop,
/// the lens follows, and the groceries row floats toward the camera.
Map<String, Object?> motionSpec({
  Map<String, Object?> camera = const {'zoom': 1.5, 'turn': -8, 'for': 0.5},
  Map<String, Object?> move = const {'z': 80, 'turn': 12, 'for': 0.6},
}) {
  final spec = partsSpec();
  final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
  final first = (lines[0]['do']! as Map).cast<String, Object?>();
  final second = (lines[1]['do']! as Map).cast<String, Object?>();
  return {
    ...spec,
    'lines': [
      {
        ...lines[0],
        'do': {
          ...first,
          'shop': {
            ...(first['shop']! as Map).cast<String, Object?>(),
            'camera': camera,
            'lens': {'blur': 2, 'for': 0.4},
          },
        },
      },
      {
        ...lines[1],
        'do': {
          ...second,
          'groceries': {
            'move': {'type': 'WalletRow', 'text': 'Groceries', ...move},
          },
        },
      },
    ],
  };
}

NarratedReel _reel(Map<String, Object?> spec) => NarratedReel(
  spec: spec,
  kit: narratedKit(TextEditingController()),
  brand: Brand.from(narratedConfig),
  format: Format.wide,
  end: GlassEnd(
    logo: (t) => const Text('Khumio'),
    logoSize: const Size(340, 110),
    line: 'Spend, say it, done.',
  ),
);

Map<String, Object?> _action(Map<String, Object?> plan, String kind) =>
    (plan['actions']! as List).cast<Map<String, Object?>>().firstWhere(
      (a) => a['kind'] == kind,
    );

double _n(Object? v) => (v! as num).toDouble();

void main() {
  group('motion actions', () {
    test('read a camera move, a lens and a part, and write them back', () {
      // Given motion as a spec writes it
      const camera = {'zoom': 1.3, 'turn': -8, 'for': 1.2, 'ease': 'out'};
      const move = {
        'type': 'WalletRow',
        'text': 'Groceries',
        'z': [0, 120, 90],
        'hold': 1,
      };
      // When they are read
      final c = NarrationAction.fromJson('camera', camera);
      final m = NarrationAction.fromJson('move', move);
      final l = NarrationAction.fromJson('lens', {'focus': 120});
      // Then each knows what it changes, and on what
      expect(c.kind, ActionKind.camera);
      expect(c.options, camera);
      expect(m.part, {'type': 'WalletRow', 'text': 'Groceries'});
      expect(m.options, {
        'z': [0, 120, 90],
        'hold': 1,
      });
      expect(l.options, {'focus': 120});
      // And they are written back as they were
      expect(c.toJson(), camera);
      expect(m.toJson(), move);
    });

    test('say what is wrong with a move, and how to put it right', () {
      // Given moves written wrongly, when they are read, then each says why
      Matcher says(String s) => throwsA(
        isA<FormatException>().having((e) => e.message, 'message', contains(s)),
      );
      expect(
        () => NarrationAction.fromJson('camera', {'pan': 10}),
        says('Camera changes zoom, turn, tilt, roll, x, y'),
      );
      expect(
        () => NarrationAction.fromJson('camera', {'zoom': 0}),
        says('must stay above 0'),
      );
      expect(
        () => NarrationAction.fromJson('camera', {'zoom': 'close'}),
        says('write a number, or a list of numbers'),
      );
      expect(
        () => NarrationAction.fromJson('lens', {'focus': 80, 'ease': 'bounce'}),
        says('not one of cinematic, smooth'),
      );
      expect(
        () => NarrationAction.fromJson('move', {'z': 80}),
        says('move needs the part it moves'),
      );
      expect(
        () => NarrationAction.fromJson('camera', {'for': 2}),
        says('camera changes nothing'),
      );
      expect(
        () => NarrationAction.fromJson('move', {
          'label': 'Save',
          'z': 20,
          'for': 0,
        }),
        says('"for" is 0'),
      );
    });

    test('are timed from their word: over "for", held to the line\'s end or '
        'their "hold", and back over "back"', () {
      // Given a camera move, a lens and a part that stays
      final plan = _reel(
        motionSpec(
          move: const {'z': 80, 'for': 0.6, 'delay': 0.2, 'stay': true},
        ),
      ).plan('motion');
      final cam = _action(plan, 'camera');
      final move = _action(plan, 'move');
      final focus = _action(plan, 'focus');
      final lines = (plan['lines']! as List).cast<Map<String, Object?>>();
      // Then the camera sets off on its word, and is home by the time the
      // next screen starts to arrive
      expect(cam['t'], focus['t']);
      expect(cam['for'], 0.5);
      expect(cam['back'], 0.5);
      final scenes = (plan['scenes']! as List).cast<Map<String, Object?>>();
      final next = _n(scenes[1]['s']);
      expect(_n(cam['e']) + _n(cam['back']), closeTo(next, 1e-3));
      expect(_n(cam['e']), lessThan(_n(lines[0]['e']) + liftHold));
      // And the part waits its delay, and stays until its screen goes
      final lift = (_n(move['t']) * 100).round();
      expect(move['for'], 0.6);
      expect(lift, greaterThan(0));
      final wallet = scenes.firstWhere((s) => s['screen'] == 'wallet');
      expect(move['e'], wallet['e']);
    });

    test('become tracks: each property goes there, holds, and comes back; '
        'a later move takes over', () {
      // Given a push in from 1 s, and another from 2.5 s
      final first = MotionMove(
        at: 1.s,
        travel: 1.s,
        until: 3.s,
        back: 500.ms,
        values: const {
          'zoom': [1.3],
        },
      );
      final tracks = motionTracks([first], rest: const {'zoom': 1, 'turn': 0});
      // Then only what moves has a track
      expect(tracks.keys, ['zoom']);
      final zoom = tracks['zoom']!;
      // And it rests, eases there without a jolt, holds, and comes back
      expect(zoom.at(500.ms), 1);
      expect(zoom.at(1500.ms), closeTo(1.15, 1e-9));
      expect(zoom.at(1100.ms) - 1, lessThan(0.003));
      expect(zoom.at(2.s), closeTo(1.3, 1e-9));
      expect(zoom.at(3.s), closeTo(1.3, 1e-9));
      expect(zoom.at(3500.ms), 1);
      // When a second move starts while the first is held
      final second = MotionMove(
        at: 2500.ms,
        travel: 1.s,
        until: 4.s,
        back: 1.s,
        stays: true,
        values: const {
          'zoom': [1.6],
        },
      );
      final both = motionTracks(
        [second, first],
        rest: const {'zoom': 1},
      )['zoom']!;
      // Then it sets off from where the first had it, and stays
      expect(both.at(2500.ms), closeTo(1.3, 1e-9));
      expect(both.at(3500.ms), closeTo(1.6, 1e-9));
      expect(both.at(10.s), closeTo(1.6, 1e-9));
    });

    test('pass through every value in a list, from its first', () {
      final z = motionTracks(
        [
          MotionMove(
            at: Duration.zero,
            travel: 2.s,
            until: 5.s,
            back: 1.s,
            values: const {
              'z': [300, 0, 40],
            },
          ),
        ],
        rest: const {'z': 0},
      )['z']!;
      expect(z.at(Duration.zero), 300);
      expect(z.at(1.s), closeTo(0, 1e-9));
      expect(z.at(2.s), closeTo(40, 1e-9));
    });

    test('move the reel\'s camera and lens over the look\'s own', () {
      // Given the same reel with and without a camera move and a lens blur
      final plain = _reel(partsSpec()).build('plain');
      final moved = _reel(motionSpec());
      final plan = moved.plan('motion');
      final reel = moved.build('motion');
      final cam = _action(plan, 'camera');
      // When the push in has arrived (the voice has no intro here)
      final at = (_n(cam['t']) + _n(cam['for']) + 0.05).s;
      final before = (_n(cam['t']) - 0.2).s;
      final a = plain.scenes.first.camera.at(at);
      final b = reel.scenes.first.camera.at(at);
      // Then the camera is half as close again, turned, and blurred
      expect(b.zoom / a.zoom, closeTo(1.5, 1e-6));
      expect(b.turn - a.turn, closeTo(-8, 1e-6));
      expect(b.blur - a.blur, closeTo(2, 1e-6));
      // And before its word, it is the look's
      expect(
        reel.scenes.first.camera.at(before).zoom,
        closeTo(plain.scenes.first.camera.at(before).zoom, 1e-9),
      );
    });

    test('lift a moved part off its screen as a copy that opens its slot', () {
      // Given a reel that floats the groceries row toward the camera
      final moved = _reel(motionSpec());
      final plan = moved.plan('motion');
      final reel = moved.build('motion');
      final move = _action(plan, 'move');
      final at = (_n(move['t']) + _n(move['for']) + 0.05).s;
      // When the wallet screen's lifts are read
      final lifts = [
        for (final l in reel.scenes.first.layers)
          for (final lift in l.lifts)
            if (lift.open != null) lift,
      ];
      // Then the row is up, turned, and its slot open
      expect(lifts, hasLength(1));
      final pose = lifts.single.motion.at(at);
      expect(pose.z, closeTo(80, 1e-6));
      expect(pose.turn, closeTo(12, 1e-6));
      expect(pose.opacity, closeTo(1, 1e-6));
      expect(lifts.single.open!.at(at), closeTo(1, 1e-6));
      // And before its word the copy is hidden, the row itself showing
      expect(lifts.single.motion.at((_n(move['t']) - 0.1).s).opacity, 0);
    });

    test('a go waits its own delay, and the end card holds its own hold, so '
        'a scene runs as long as it is dragged', () {
      // Given the draft's save sending the wallet screen, and the end card
      Map<String, Object?> spec({double? delay, double? hold}) {
        final s = partsSpec();
        final lines = (s['lines']! as List).cast<Map<String, Object?>>();
        final first = (lines[0]['do']! as Map).cast<String, Object?>();
        return {
          ...s,
          'lines': [
            {
              ...lines[0],
              // The line's pause grows with it, as the studio's drag does.
              'hold': ?delay,
              'do': {
                ...first,
                'save': {
                  ...(first['save']! as Map).cast<String, Object?>(),
                  if (delay != null) 'go': {'screen': 'wallet', 'delay': delay},
                },
              },
            },
            lines[1],
          ],
          'end': {...(s['end']! as Map).cast<String, Object?>(), 'hold': ?hold},
        };
      }

      List<Map<String, Object?>> scenes(Map<String, Object?> s) =>
          (_reel(s).plan('x')['scenes']! as List).cast<Map<String, Object?>>();
      final plain = scenes(spec());
      // When the go waits 1.5 s and the end card holds 9 s
      final held = scenes(spec(delay: 1.5, hold: 9));
      // Then the draft stays 1.5 s longer, and the card runs 9 s
      expect(_n(held[0]['e']) - _n(plain[0]['e']), closeTo(1.5, 1e-3));
      expect(_n(held.last['e']) - _n(held.last['s']), greaterThanOrEqualTo(9));
      // And the delay is written back as it was given
      expect(
        NarrationAction.fromJson('go', {
          'screen': 'wallet',
          'delay': 1.5,
        }).toJson(),
        {'screen': 'wallet', 'delay': 1.5},
      );
    });

    testWidgets('draws a reel with motion at every moment', (tester) async {
      final reel = _reel(motionSpec()).build('motion');
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      for (var t = 0.0; t < reel.length.inMicroseconds / 1e6; t += 0.3) {
        await r.seek(t.s);
      }
      expect(tester.takeException(), isNull);
      await r.close();
    });
  });
}
