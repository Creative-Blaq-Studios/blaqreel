import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, Object?>> _list(Map<String, Object?> plan, String key) =>
    (plan[key]! as List).cast<Map<String, Object?>>();

double _n(Object? x) => (x! as num).toDouble();

/// A short reel that uses every move: a typed line, a morph, an orbit, and
/// an end card that morphs in with a button.
Map<String, Object?> _spec({Map<String, Object?>? end}) => {
  'reveal': 'mask',
  'lines': <Map<String, Object?>>[
    {
      'screen': 'home',
      'say': 'Every account in [one place].',
      'reveal': 'type',
      'do': {
        'one place': {
          'orbit': {
            'items': [
              'Cash',
              {'text': 'Card', 'icon': 'card'},
              {'text': 'Bank', 'icon': 'bank'},
            ],
            'lines': 'solid',
          },
        },
      },
    },
    {
      'screen': 'home',
      'say': 'Add a spend and [watch].',
      'do': {
        'watch': {
          'go': {'screen': 'add', 'via': 'morph'},
        },
      },
    },
    {
      'screen': 'add',
      'say': 'Save it, [done].',
      'reveal': 'swap',
      'do': {
        'done': {'go': 'end'},
      },
    },
  ],
  'end': end ?? {'line': 'Money, sorted.'},
};

void main() {
  group('moves in the script', () {
    test('a line reads its reveal, and keeps it when written back', () {
      // Given a line that types its words
      final line = NarratedLine.fromJson({
        'screen': 'home',
        'say': 'Hello [there].',
        'reveal': 'type',
      });
      // Then it says so, and writes it back
      expect(line.reveal, 'type');
      expect(line.toJson()['reveal'], 'type');
      // And a line without one leaves it to the reel
      expect(
        NarratedLine.fromJson({'screen': 'home', 'say': 'Hi.'}).reveal,
        isNull,
      );
    });

    test('a go reads "via", as a map or beside it', () {
      // Given a go by morph written both ways
      final a = NarrationAction.fromJson('go', {
        'screen': 'add',
        'via': 'morph',
      });
      final anchors = parseAnchors('Tap [here].', {
        'here': {'go': 'add', 'via': 'morph'},
      });
      // Then both go to the screen by morph
      expect(a.screen, 'add');
      expect(a.via, 'morph');
      final b = anchors.single.actions.single;
      expect(b.kind, ActionKind.go);
      expect(b.screen, 'add');
      expect(b.via, 'morph');
      // And it writes back as a map; a plain go stays a string
      expect(a.toJson(), {'screen': 'add', 'via': 'morph'});
      expect(NarrationAction.fromJson('go', 'add').toJson(), 'add');
    });

    test('an orbit reads its chips, lines and hub', () {
      // Given an orbit around a part, one around a point, and a bare list
      final part = NarrationAction.fromJson('orbit', {
        'items': [
          'Cash',
          {'text': 'Card', 'icon': 'card'},
        ],
        'lines': true,
        'around': {'type': 'BalanceCard'},
        'hold': 2.5,
      });
      final point = NarrationAction.fromJson('orbit', {
        'items': ['A'],
        'lines': false,
        'around': [0.5, 0.3],
      });
      final bare = NarrationAction.fromJson('orbit', ['A', 'B']);
      // Then each has its chips, its lines and its hub
      expect(part.kind, ActionKind.orbit);
      expect(part.items.map((i) => i.text), ['Cash', 'Card']);
      expect(part.items[1].icon, 'card');
      expect(part.lines, 'dashed');
      expect(part.part, {'type': 'BalanceCard'});
      expect(part.hold, 2.5);
      expect(point.lines, 'none');
      expect(point.box, [0.5, 0.3]);
      expect(bare.items, hasLength(2));
      expect(bare.part, isNull);
      expect(bare.box, isNull);
      // And it writes back as a spec does
      expect(part.toJson(), {
        'items': [
          'Cash',
          {'text': 'Card', 'icon': 'card'},
        ],
        'lines': 'dashed',
        'around': {'type': 'BalanceCard'},
        'hold': 2.5,
      });
      expect((bare.toJson()! as Map)['around'], 'phone');
    });

    test('an end card reads its button as text or a map', () {
      expect(ctaOf({'cta': 'Get it'}), (text: 'Get it', url: null));
      expect(
        ctaOf({
          'cta': {'text': 'Get it', 'url': 'example.com'},
        }),
        (text: 'Get it', url: 'example.com'),
      );
      expect(ctaOf({'cta': ''}), isNull);
      expect(ctaOf({}), isNull);
    });
  });

  group('moves in the plan', () {
    test('each line carries its reveal, the reel\'s by default', () {
      // Given a reel that masks, with lines that type and swap
      final plan = narrationPlan(_spec(), null);
      // Then each line says how its words arrive
      expect(_list(plan, 'lines').map((l) => l['reveal']), [
        'type',
        'mask',
        'swap',
      ]);
      // And with no reveal anywhere, the words are spoken
      final plain = narrationPlan({..._spec()}..remove('reveal'), null);
      expect(_list(plain, 'lines')[1]['reveal'], 'spoken');
    });

    test('a go by morph marks its action and its scene, with a whoosh', () {
      final plan = narrationPlan(_spec(), null);
      final go = _list(
        plan,
        'actions',
      ).firstWhere((a) => a['kind'] == 'go' && a['screen'] == 'add');
      expect(go['via'], 'morph');
      final scene = _list(
        plan,
        'scenes',
      ).firstWhere((s) => s['screen'] == 'add');
      expect(scene['via'], 'morph');
      expect(_n(scene['s']), _n(go['t']));
      expect(
        _list(
          plan,
          'sfx',
        ).any((c) => c['sound'] == 'whoosh' && _n(c['t']) == _n(go['t'])),
        isTrue,
      );
    });

    test('an orbit holds until its line ends and a moment more', () {
      final plan = narrationPlan(_spec(), null);
      final orbit = _list(
        plan,
        'actions',
      ).firstWhere((a) => a['kind'] == 'orbit');
      final line = _list(plan, 'lines').first;
      expect(orbit['items'], [
        {'text': 'Cash', 'icon': null},
        {'text': 'Card', 'icon': 'card'},
        {'text': 'Bank', 'icon': 'bank'},
      ]);
      expect(orbit['lines'], 'solid');
      expect(orbit['around'], 'phone');
      expect(_n(orbit['e']), closeTo(_n(line['e']) + orbitHold, 1e-3));
    });

    test('an orbit with a hold lets go then, but not past a screen change', () {
      final spec = _spec();
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      ((lines[0]['do']! as Map)['one place']! as Map)['orbit'] = {
        'items': ['A'],
        'hold': 30,
      };
      final plan = narrationPlan(spec, null);
      final orbit = _list(
        plan,
        'actions',
      ).firstWhere((a) => a['kind'] == 'orbit');
      final next = _list(plan, 'scenes')[1];
      expect(_n(orbit['e']), closeTo(_n(next['s']), 1e-3));
    });

    test('an end card without a morph or a button is as before', () {
      final plan = narrationPlan(_spec(), null);
      final end = plan['end']! as Map;
      expect(end['morph'], isFalse);
      expect(end['cta'], isNull);
      expect(_n(end['card']), _n(end['s']));
      expect(_n(plan['length']), closeTo(_n(end['s']) + endCardMin, 1e-3));
      expect(
        _list(
          plan,
          'sfx',
        ).where((c) => _n(c['t']) >= _n(end['s'])).map((c) => c['sound']),
        ['chime'],
      );
    });

    test(
      'an end card by morph starts its clock later, whooshes, then chimes',
      () {
        final plan = narrationPlan(
          _spec(end: {'line': 'Money, sorted.', 'morph': true}),
          null,
        );
        final end = plan['end']! as Map;
        final s = _n(end['s']);
        expect(end['morph'], isTrue);
        expect(_list(plan, 'scenes').last['via'], 'morph');
        expect(_n(end['card']), closeTo(s + endMorphCard, 1e-3));
        expect(
          _n(plan['length']),
          closeTo(s + endMorphCard + endCardMin, 1e-3),
        );
        final after = [
          for (final c in _list(plan, 'sfx'))
            if (_n(c['t']) >= s) (_n(c['t']) - s, c['sound']),
        ];
        expect(after.map((c) => c.$2), ['whoosh', 'chime']);
        expect(after.last.$1, closeTo(endMorphLength, 1e-3));
      },
    );

    test('an end card with a button holds for its press, which taps', () {
      final plan = narrationPlan(
        _spec(
          end: {
            'line': 'Money, sorted.',
            'cta': {'text': 'Get the app', 'url': 'example.com'},
          },
        ),
        null,
      );
      final end = plan['end']! as Map;
      final s = _n(end['card']);
      final cta = (end['cta']! as Map).cast<String, Object?>();
      expect(cta['text'], 'Get the app');
      expect(cta['url'], 'example.com');
      expect(_n(cta['at']), closeTo(s + ctaRise, 1e-3));
      expect(_n(cta['press']), closeTo(s + ctaPress, 1e-3));
      expect(_n(plan['length']), closeTo(s + endCardCta, 1e-3));
      expect(
        _list(plan, 'sfx').any(
          (c) =>
              c['sound'] == 'tap' && (_n(c['t']) - s - ctaPress).abs() < 1e-3,
        ),
        isTrue,
      );
    });

    test('an end card after the voice also holds for its button', () {
      final spec = _spec(end: {'cta': 'Get it'});
      (spec['lines']! as List)[2] = <String, Object?>{
        'screen': 'add',
        'say': 'Save it, done.',
      };
      final plan = narrationPlan(spec, null);
      final end = plan['end']! as Map;
      expect(_n(plan['length']), closeTo(_n(end['card']) + endCardCta, 1e-3));
    });
  });
}
