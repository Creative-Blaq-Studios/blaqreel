import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, Object?>> _actions(Map<String, Object?> plan) =>
    (plan['actions']! as List).cast<Map<String, Object?>>();

Map<String, Object?> _first(Map<String, Object?> plan, String kind) =>
    _actions(plan).firstWhere((a) => a['kind'] == kind);

double _n(Object? x) => (x! as num).toDouble();

/// A spec with every move: a cursor, a count, a pill and both focus styles.
Map<String, Object?> _spec({Object? focusStyle}) => {
  'hand': 'cursor',
  'focusStyle': ?focusStyle,
  'lines': [
    {
      'screen': 'home',
      'say': 'Your balance counts up to [eighteen thousand], then [Recent].',
      'do': {
        'eighteen thousand': {
          'count': {
            'to': 18240.5,
            'box': [0.1, 0.2, 0.5, 0.05],
            'prefix': 'R',
          },
        },
        'Recent': {
          'focus': [0.05, 0.5, 0.9, 0.1],
        },
      },
    },
    {
      'screen': 'add',
      'say': 'Hit [save] and it is kept.',
      'do': {
        'save': {
          'tap': {'type': 'SaveButton'},
          'pill': {
            'text': 'Saved',
            'at': {'type': 'SaveButton'},
            'tick': true,
          },
        },
      },
    },
  ],
};

void main() {
  group('the moves in a spec', () {
    test('a count reads its target and settings', () {
      // Given a count on a box, and one on a part
      final a = NarrationAction.fromJson('count', {
        'to': 18240.5,
        'from': 100,
        'box': [0.1, 0.2, 0.5, 0.05],
        'prefix': 'R',
        'decimals': 2,
        'group': ' ',
        'bg': '#15171C',
      });
      final b = NarrationAction.fromJson('count', {
        'to': 12,
        'part': {'type': 'BalanceFigure'},
      });
      // Then the target and settings are kept, and it writes back the same
      expect(a.kind, ActionKind.count);
      expect(a.box, [0.1, 0.2, 0.5, 0.05]);
      expect(a.options['prefix'], 'R');
      expect(a.options['group'], ' ');
      expect(a.toJson(), {
        'to': 18240.5,
        'from': 100,
        'prefix': 'R',
        'decimals': 2,
        'group': ' ',
        'bg': '#15171C',
        'box': [0.1, 0.2, 0.5, 0.05],
      });
      expect(b.part, {'type': 'BalanceFigure'});
      expect(b.box, isNull);
    });

    test('a pill reads text alone, a point or a part', () {
      final plain = NarrationAction.fromJson('pill', 'Sent');
      final point = NarrationAction.fromJson('pill', {
        'text': 'Saved',
        'at': [0.5, 0.8],
        'tick': true,
        'hold': 2,
      });
      final part = NarrationAction.fromJson('pill', {
        'text': 'Saved',
        'at': {'type': 'SaveButton'},
        'place': 'below',
      });
      expect(plain.text, 'Sent');
      expect(plain.toJson(), 'Sent');
      expect(point.box, [0.5, 0.8]);
      expect(point.options, {'tick': true, 'hold': 2});
      expect(part.part, {'type': 'SaveButton'});
      expect(part.toJson(), {
        'text': 'Saved',
        'at': {'type': 'SaveButton'},
        'place': 'below',
      });
    });

    test('a focus style may sit in the target or beside it', () {
      // Given the three ways a spec writes a bracketed focus
      final inPart = NarrationAction.fromJson('focus', {
        'type': 'Row',
        'style': 'brackets',
      });
      final inBox = NarrationAction.fromJson('focus', {
        'box': [0.1, 0.2, 0.3, 0.4],
        'style': 'brackets',
      });
      final beside = parseAnchors('See [this].', {
        'this': {
          'focus': [0.1, 0.2, 0.3, 0.4],
          'style': 'brackets',
        },
      }).single.actions.single;
      // Then each is a focus with the style, the part without it
      expect(inPart.part, {'type': 'Row'});
      expect(inPart.options['style'], 'brackets');
      expect(inBox.box, [0.1, 0.2, 0.3, 0.4]);
      expect(beside.kind, ActionKind.focus);
      expect(beside.options['style'], 'brackets');
      expect(beside.toJson(), {
        'box': [0.1, 0.2, 0.3, 0.4],
        'style': 'brackets',
      });
      // And a plain focus writes back as before
      expect(NarrationAction.fromJson('focus', [0.1, 0.2, 0.3, 0.4]).toJson(), [
        0.1,
        0.2,
        0.3,
        0.4,
      ]);
    });

    test('a line with moves writes back what it read', () {
      final line = NarratedLine.fromJson(
        (_spec()['lines']! as List).first as Map<String, Object?>,
      );
      final again = NarratedLine.fromJson(line.toJson());
      expect(again.toJson(), line.toJson());
    });
  });

  group('the moves in the plan', () {
    test('a count runs over its anchor, at least 0.8 s, with its format', () {
      final plan = narrationPlan(_spec(), null, format: 'wide');
      final c = _first(plan, 'count');
      expect(_n(c['e']) - _n(c['t']), greaterThanOrEqualTo(countMin));
      expect(c['box'], [0.1, 0.2, 0.5, 0.05]);
      expect(c['to'], 18240.5);
      expect(c['from'], 0.0);
      expect(c['prefix'], 'R');
      // 18240.5 has a fraction: two places unless told
      expect(c['decimals'], 2);
      expect(c['group'], ',');
      expect(c['point'], '.');
    });

    test('a pill holds to its line end + 0.6 s and pops', () {
      final plan = narrationPlan(_spec(), null);
      final p = _first(plan, 'pill');
      final line = (plan['lines']! as List)[1] as Map<String, Object?>;
      expect(_n(p['e']), closeTo(_n(line['e']) + pillHold, 1e-3));
      expect(p['part'], {'type': 'SaveButton'});
      expect(p['tick'], isTrue);
      expect(p['glow'], isTrue);
      expect(p['place'], 'above');
      final sfx = (plan['sfx']! as List).cast<Map<String, Object?>>();
      expect(sfx.any((s) => s['sound'] == 'pop' && s['t'] == p['t']), isTrue);
    });

    test('a pill with a hold stays that long', () {
      final spec = _spec();
      final lines = spec['lines']! as List;
      spec['lines'] = [
        lines[0],
        {
          ...(lines[1] as Map<String, Object?>),
          'do': {
            'save': {
              'pill': {'text': 'Saved', 'hold': 1.5},
            },
          },
        },
      ];
      final p = _first(narrationPlan(spec, null), 'pill');
      expect(_n(p['e']) - _n(p['t']), closeTo(1.5, 1e-3));
    });

    test('a focus carries its style: the reel default, else a ring', () {
      String style(Map<String, Object?> spec) =>
          '${_first(narrationPlan(spec, null), 'focus')['style']}';
      expect(style(_spec()), 'ring');
      expect(style(_spec(focusStyle: 'brackets')), 'brackets');
    });

    test('the plan says which pointer taps', () {
      expect(narrationPlan(_spec(), null)['pointer'], 'cursor');
      expect(
        narrationPlan({..._spec()}..remove('hand'), null)['pointer'],
        'finger',
      );
    });
  });

  group('formatFigure', () {
    test('groups thousands and keeps its places', () {
      expect(formatFigure(18240.5, prefix: 'R'), 'R18,240.50');
      expect(formatFigure(1234567, decimals: 0), '1,234,567');
      expect(formatFigure(999.999, decimals: 2), '1,000.00');
      expect(formatFigure(12.5, decimals: 1, suffix: ' kg'), '12.5 kg');
    });

    test('takes any separators, and puts a minus sign first', () {
      expect(
        formatFigure(18240.5, group: ' ', point: ',', prefix: '€'),
        '€18 240,50',
      );
      expect(formatFigure(-1234.5, prefix: r'$'), r'-$1,234.50');
      expect(formatFigure(-0.001), '0.00');
    });
  });
}
