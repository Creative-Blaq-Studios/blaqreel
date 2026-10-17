import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat, PictureRecorder;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, Object?>> _tips(Map<String, Object?> plan) => [
  for (final a in (plan['actions']! as List).cast<Map<String, Object?>>())
    if (a['kind'] == 'tip') a,
];

double _n(Object? x) => (x! as num).toDouble();

/// Two screens: a tap that goes on, then a tap on a point.
Map<String, Object?> _spec([Map<String, Object?> extra = const {}]) => {
  'lines': [
    {
      'screen': 'home',
      'say': 'Tap the [plus] to add a spend.',
      'do': {
        'plus': {
          'tap': {'type': 'AddButton'},
          'go': 'add',
        },
      },
    },
    {
      'screen': 'add',
      'say': 'Pick the [wallet] and then [save,] and done.',
      'do': {
        'wallet': {
          'focus': {'type': 'FieldRow', 'text': 'Wallet'},
        },
        'save,': {
          'tap': [0.5, 0.9],
        },
      },
    },
  ],
  ...extra,
};

void main() {
  group('the tip action', () {
    test('reads true, text alone, a place, and false', () {
      final on = NarrationAction.fromJson('tip', true);
      final text = NarrationAction.fromJson('tip', 'Save');
      final where = NarrationAction.fromJson('tip', {
        'text': 'Save',
        'at': [0.5, 0.9],
        'place': 'below',
        'hold': 2,
      });
      final part = NarrationAction.fromJson('tip', {
        'at': {'type': 'SaveButton'},
      });
      final off = NarrationAction.fromJson('tip', false);
      expect(on.kind, ActionKind.tip);
      expect(on.text, isNull);
      expect(on.toJson(), true);
      expect(text.text, 'Save');
      expect(text.toJson(), 'Save');
      expect(where.box, [0.5, 0.9]);
      expect(where.options, {'place': 'below', 'hold': 2});
      expect(where.toJson(), {
        'text': 'Save',
        'at': [0.5, 0.9],
        'hold': 2,
        'place': 'below',
      });
      expect(part.part, {'type': 'SaveButton'});
      expect(part.text, isNull);
      expect(off.options['off'], isTrue);
      expect(off.toJson(), false);
    });

    test('is parsed from an anchor beside a tap', () {
      final a = parseAnchors('Tap [plus].', {
        'plus': {
          'tap': {'type': 'AddButton'},
          'tip': 'Add',
        },
      }).single.actions;
      expect(a.map((x) => x.kind), [ActionKind.tap, ActionKind.tip]);
      expect(a.last.text, 'Add');
    });
  });

  group('tips in the plan', () {
    test('a look without tips adds none, and a tip written by hand is '
        'drawn over its tap, in its anchor words', () {
      // Given a tip on a tapped anchor, in a look that does not name taps
      final spec = _spec();
      ((spec['lines']! as List).first as Map)['do'] = {
        'plus': {
          'tap': {'type': 'AddButton'},
          'tip': true,
          'go': 'add',
        },
      };
      final tips = _tips(narrationPlan(spec, null));
      // Then one tip: the anchor's words capitalised, on the tap's part
      expect(tips, hasLength(1));
      expect(tips.single['text'], 'Plus');
      expect(tips.single['part'], {'type': 'AddButton'});
      expect(tips.single.containsKey('implicit'), isFalse);
    });

    test('a spec\'s tips name every tap; a tip can say false', () {
      final named = _tips(narrationPlan(_spec({'tips': true}), null));
      expect(named.map((t) => t['text']), ['Plus', 'Save']);
      expect(named.every((t) => t['implicit'] == true), isTrue);
      // The point tap is a point
      expect(named.last['at'], [0.5, 0.9]);
      expect(named.last.containsKey('part'), isFalse);
      // Nothing is named by default
      expect(_tips(narrationPlan(_spec(), null)), isEmpty);
      // A tip written false on one anchor keeps that one off
      final spec = _spec({'tips': true});
      (((spec['lines']! as List).first as Map)['do']! as Map)['plus'] = {
        'tap': {'type': 'AddButton'},
        'tip': false,
      };
      expect(_tips(narrationPlan(spec, null)).map((t) => t['text']), ['Save']);
    });

    test('a tip arrives with the fingertip, on its own screen, and goes '
        'when the next tip comes or the line ends', () {
      final plan = narrationPlan(_spec({'tips': true}), null);
      final actions = (plan['actions']! as List).cast<Map<String, Object?>>();
      final tap = actions.firstWhere((a) => a['kind'] == 'tap');
      final tip = _tips(plan).first;
      // The finger first shows 0.45 s before the press
      expect(_n(tap['t']) - _n(tip['t']), closeTo(tipLead, 0.01));
      // It stays at least 0.6 s, and no later than the screen it is on
      expect(_n(tip['e']) - _n(tip['t']), greaterThanOrEqualTo(0.6));
      final go = actions.firstWhere((a) => a['kind'] == 'go');
      expect(_n(tip['e']), lessThanOrEqualTo(_n(go['t']) + 1e-9));
      // The second is on the second screen: not before it arrives
      final second = _tips(plan).last;
      final scenes = (plan['scenes']! as List).cast<Map<String, Object?>>();
      final add = scenes.firstWhere((s) => s['screen'] == 'add');
      expect(_n(second['t']), greaterThanOrEqualTo(_n(add['s'])));
      // Actions stay in time order
      final ts = [for (final a in actions) _n(a['t'])];
      expect(ts, [...ts]..sort());
    });

    test('hold and place are kept', () {
      // Given a single line, so no screen change cuts the tip short
      final spec = _spec();
      (spec['lines']! as List).removeLast();
      ((spec['lines']! as List).first as Map)['do'] = {
        'plus': {
          'tap': {'type': 'AddButton'},
          'tip': {'text': 'Add', 'place': 'below', 'hold': 1.2},
        },
      };
      final tip = _tips(narrationPlan(spec, null)).single;
      expect(tip['text'], 'Add');
      expect(tip['place'], 'below');
      expect(_n(tip['e']) - _n(tip['t']), closeTo(1.2, 1e-6));
    });
  });

  group('the tip drawn', () {
    const screen = Size(393, 852);

    Future<Color Function(int, int)> paint(
      WidgetTester tester,
      TipPop tip,
      Rect target, {
      Duration at = const Duration(seconds: 2),
    }) async {
      final data = (await tester.runAsync<ByteData?>(() async {
        final recorder = PictureRecorder();
        final canvas = Canvas(recorder);
        canvas.drawRect(
          Offset.zero & screen,
          Paint()..color = const Color(0xFFFFFFFF),
        );
        tip.paint(canvas, screen, at, MoveTarget(target));
        final image = await recorder.endRecording().toImage(393, 852);
        return image.toByteData(format: ImageByteFormat.rawRgba);
      }))!;
      return (int x, int y) {
        final i = (y * 393 + x) * 4;
        return Color.fromARGB(
          255,
          data.getUint8(i),
          data.getUint8(i + 1),
          data.getUint8(i + 2),
        );
      };
    }

    /// The rows (and columns) where something dark was painted.
    ({int top, int bottom, int left, int right}) ink(
      Color Function(int, int) px,
    ) {
      var top = 9999, bottom = -1, left = 9999, right = -1;
      for (var y = 0; y < 852; y++) {
        for (var x = 0; x < 393; x++) {
          if (px(x, y).r < 0.3) {
            top = y < top ? y : top;
            bottom = y > bottom ? y : bottom;
            left = x < left ? x : left;
            right = x > right ? x : right;
          }
        }
      }
      return (top: top, bottom: bottom, left: left, right: right);
    }

    TipPop tip({String text = 'Save', TipPlace place = TipPlace.auto}) =>
        TipPop(
          box: const Rect.fromLTWH(0.5, 0.9, 0, 0),
          at: 1.s,
          until: 5.s,
          text: text,
          place: place,
          fill: const Color(0xFF000000),
          ink: const Color(0xFFFFFFFF),
        );

    test('rises from its arrow, settles and fades', () {
      final t = tip();
      expect(t.shownAt(0.9.s), 0);
      expect(t.scaleAt(0.9.s), 0);
      expect(t.scaleAt(1.s), closeTo(0.8, 1e-9));
      expect(t.scaleAt(2.s), closeTo(1, 1e-9));
      expect(t.shownAt(2.s), 1);
      expect(t.shownAt(5.4.s), 0);
    });

    testWidgets('sits above its part and points down at it', (tester) async {
      const target = Rect.fromLTWH(100, 700, 190, 56);
      final px = await paint(tester, tip(), target);
      final box = ink(px);
      // Above the part, its arrow's tip a few units off the part's top
      expect(box.bottom, lessThan(700));
      expect(box.bottom, greaterThan(700 - 16));
      expect(box.top, greaterThan(700 - 100));
      // Centred on the part, inside the screen
      expect((box.left + box.right) / 2, closeTo(195, 3));
      expect(box.left, greaterThanOrEqualTo(0));
      expect(box.right, lessThan(393));
    });

    testWidgets('goes below a part too near the top, and stays on screen', (
      tester,
    ) async {
      final px = await paint(
        tester,
        tip(text: 'Close this and go back'),
        const Rect.fromLTWH(330, 60, 40, 40),
      );
      final box = ink(px);
      expect(box.top, greaterThan(100));
      // Pushed in from the right edge, the arrow still reaches the part
      expect(box.right, lessThanOrEqualTo(393 - 11));
      expect(box.left, greaterThan(0));
    });

    testWidgets('a place it is told to take, it takes', (tester) async {
      final px = await paint(
        tester,
        tip(place: TipPlace.below),
        const Rect.fromLTWH(100, 300, 190, 56),
      );
      expect(ink(px).top, greaterThan(356));
    });
  });
}
