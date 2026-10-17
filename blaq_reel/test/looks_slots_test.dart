import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart' show narratedConfig, narratedKit;

List<Map<String, Object?>> _list(Map<String, Object?> plan, String key) =>
    (plan[key]! as List).cast<Map<String, Object?>>();

double _n(Object? x) => (x! as num).toDouble();

/// Three screens, each brought in by a go, then the end card.
Map<String, Object?> _spec([Map<String, Object?> extra = const {}]) => {
  'format': 'wide',
  'lines': <Map<String, Object?>>[
    {
      'screen': 'home',
      'say': 'This is [home].',
      'chapter': 'Start',
      'do': {
        'home': {'go': 'draft'},
      },
    },
    {
      'screen': 'draft',
      'say': 'Check the [draft].',
      'chapter': 'Check',
      'do': {
        'draft': {'go': 'wallet'},
      },
    },
    {
      'screen': 'wallet',
      'say': 'Then it is [shared].',
      'chapter': 'Share',
      'do': {
        'shared': {'go': 'end'},
      },
    },
  ],
  'end': {'logo': 'wordmark', 'line': 'Spend, say it, done.'},
  ...extra,
};

/// [spec] with [line]'s entries changed by [change].
Map<String, Object?> _line(
  Map<String, Object?> spec,
  int line,
  Map<String, Object?> change,
) => {
  ...spec,
  'lines': [
    for (final (i, l) in (spec['lines']! as List).indexed)
      i == line ? {...(l as Map<String, Object?>), ...change} : l,
  ],
};

/// The `via` of each scene after the first, the end card's last.
List<Object?> _vias(Map<String, Object?> spec, {String format = 'wide'}) => [
  for (final s in _list(narrationPlan(spec, null, format: format), 'scenes'))
    if (s['i'] != 0) s['via'],
];

List<String> _reveals(Map<String, Object?> spec) => [
  for (final l in _list(narrationPlan(spec, null), 'lines')) '${l['reveal']}',
];

Reel _build(Map<String, Object?> spec) => NarratedReel(
  spec: spec,
  kit: narratedKit(TextEditingController()),
  brand: Brand.from(narratedConfig),
  format: Format.wide,
  end: GlassEnd(
    logo: (t) => const Text('Khumio'),
    logoSize: const Size(340, 110),
    line: 'Spend, say it, done.',
  ),
).build('slots');

void main() {
  group('the transition slot', () {
    test('Clean Studio pushes: no via is written', () {
      expect(_vias(_spec()), [null, null, null]);
    });

    test("a look's transition brings each screen it is in force at", () {
      // Given Glass Layers (zoom through) for the reel, Story Ad (cut) for
      // the second chapter
      final spec = _spec({
        'look': 'glass',
        'chapters': {
          'check': {'look': 'story'},
        },
      });
      // Then each go arrives by the look in force at its line
      expect(_vias(spec), ['zoomThrough', 'cut', null]);
    });

    test("a borrowed transition wins over the look's own", () {
      final spec = _spec({
        'look': 'glass',
        'borrow': {'transition': 'clean'},
      });
      expect(_vias(spec), [null, null, null]);
    });

    test("a go's own via wins over the look and its borrow", () {
      // Given a cutting look, and one go asking for a morph, one for a push
      var spec = _spec({'look': 'story'});
      spec = _line(spec, 0, {
        'do': {
          'home': {
            'go': {'screen': 'draft', 'via': 'morph'},
          },
        },
      });
      spec = _line(spec, 1, {
        'do': {
          'draft': {'go': 'wallet', 'via': 'push'},
        },
      });
      final plan = narrationPlan(spec, null);
      // Then the scenes come by the go's own, the end card by none
      expect(_vias(spec), ['morph', null, null]);
      // And the go actions say so too
      final goes = [
        for (final a in _list(plan, 'actions'))
          if (a['kind'] == 'go' && a['screen'] != 'end') a['via'],
      ];
      expect(goes, ['morph', null]);
    });

    test('an unknown via falls back to the look', () {
      final spec = _line(_spec({'look': 'story'}), 0, {
        'do': {
          'home': {
            'go': {'screen': 'draft', 'via': 'wobble'},
          },
        },
      });
      expect(_vias(spec).first, 'cut');
    });

    test('the end card folds only when asked', () {
      expect(_vias(_spec()).last, isNull);
      final asked = _spec({
        'end': {'logo': 'wordmark', 'morph': true},
      });
      expect(_vias(asked).last, 'morph');
      final plan = narrationPlan(asked, null);
      expect((plan['end']! as Map)['morph'], isTrue);
    });
  });

  group('the reveal slot', () {
    test('every line is spoken in Clean Studio', () {
      expect(_reveals(_spec()), everyElement('spoken'));
    });

    test("a line's own reveal wins over the spec's", () {
      final spec = _line(_spec({'reveal': 'mask'}), 1, {'reveal': 'swap'});
      expect(_reveals(spec), ['mask', 'swap', 'mask']);
    });

    test('an unknown reveal is passed over', () {
      final spec = _line(_spec({'reveal': 'mask'}), 0, {'reveal': 'wobble'});
      expect(_reveals(spec).first, 'mask');
    });
  });

  group('the engine', () {
    test('a push brings the next screen in whole from the right', () {
      // Given Clean Studio's push
      final spec = _spec();
      final plan = narrationPlan(spec, null);
      final cut = _n(_list(plan, 'scenes')[1]['s']) - _n(plan['intro']);
      final screens = [
        for (final l in _build(spec).scenes.first.layers)
          if (l.isScreen) l,
      ];
      // When it is half way
      final mid = (cut + 0.12).s;
      // Then the next is opaque and still to the right, sliding in
      expect(screens[1].motion.at(mid).opacity, 1);
      expect(screens[1].slide!.at(mid), inExclusiveRange(0, 1));
      // And the last stays opaque, a third of the way left at most
      expect(screens[0].motion.at(mid).opacity, 1);
      expect(screens[0].slide!.at(mid), inInclusiveRange(-0.3, 0));
      // And once in, the last is gone
      expect(screens[0].motion.at((cut + 0.5).s).opacity, 0);
      expect(screens[1].slide!.at((cut + 0.5).s), closeTo(0, 1e-6));
    });

    test("a look's cut swaps screens outright; its morph covers them", () {
      // Given Story Ad (cut) with the second go by morph
      final spec = _line(_spec({'look': 'story'}), 1, {
        'do': {
          'draft': {'go': 'wallet', 'via': 'morph'},
        },
      });
      final plan = narrationPlan(spec, null);
      final scenes = _list(plan, 'scenes');
      final o = _n(plan['intro']);
      final cut = _n(scenes[1]['s']) - o, morph = _n(scenes[2]['s']) - o;
      final voice = _build(spec).scenes.first;
      final screens = [
        for (final l in voice.layers)
          if (l.isScreen) l,
      ];
      // Then just after the cut the next is in and never slid
      expect(screens[1].motion.at((cut + 0.01).s).opacity, 1);
      expect(screens[1].slide!.at((cut + 0.01).s), 0);
      expect(screens[0].motion.at((cut + 0.01).s).opacity, 0);
      // And mid-morph neither shows, under the shape
      final mid = (morph + morphLength / 2).s;
      expect(screens[1].motion.at(mid).opacity, 0);
      expect(screens[2].motion.at(mid).opacity, 0);
      expect(
        voice.layers.any((l) => l.builder?.call(mid) is MorphShape),
        isTrue,
      );
    });

    test('a zoom through grows the last screen as the next comes up', () {
      final spec = _spec({'look': 'glass'});
      final plan = narrationPlan(spec, null);
      final cut = _n(_list(plan, 'scenes')[1]['s']) - _n(plan['intro']);
      final screens = [
        for (final l in _build(spec).scenes.first.layers)
          if (l.isScreen) l,
      ];
      final after = (cut + 0.42).s;
      expect(screens[0].motion.at(after).scale, greaterThan(1.1));
      expect(screens[1].motion.at(after).scale, closeTo(1, 1e-6));
      expect(screens[1].motion.at(after).opacity, closeTo(1, 1e-6));
    });
  });
}
