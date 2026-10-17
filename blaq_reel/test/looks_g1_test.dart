import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter_test/flutter_test.dart';

List<Map<String, Object?>> _tips(Map<String, Object?> plan) => [
  for (final a in (plan['actions']! as List).cast<Map<String, Object?>>())
    if (a['kind'] == 'tip') a,
];

/// Two taps: one on a part that goes to the next screen, one on a point.
Map<String, Object?> _taps([Map<String, Object?> extra = const {}]) => {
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
  group('Spotlight Guide', () {
    test('names every tap, in its anchor words', () {
      final tips = _tips(narrationPlan(_taps({'look': 'spot'}), null));
      expect(tips.map((t) => t['text']), ['Plus', 'Save']);
      expect(tips.every((t) => t['implicit'] == true), isTrue);
      // The part, and the point
      expect(tips.first['part'], {'type': 'AddButton'});
      expect(tips.last['at'], [0.5, 0.9]);
    });

    test('is the hand a spec can borrow, and a spec can switch off', () {
      expect(
        _tips(
          narrationPlan(
            _taps({
              'borrow': {'hand': 'spot'},
            }),
            null,
          ),
        ),
        hasLength(2),
      );
      expect(
        _tips(
          narrationPlan(
            _taps({
              'look': 'spot',
              'borrow': {'hand': 'clean'},
            }),
            null,
          ),
        ),
        isEmpty,
      );
      expect(
        _tips(narrationPlan(_taps({'look': 'spot', 'tips': false}), null)),
        isEmpty,
      );
    });

    test('lights only the part a focus names', () {
      final plan = narrationPlan(_taps({'look': 'spot'}), null);
      final focus = (plan['actions']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((a) => a['kind'] == 'focus');
      expect(focus['style'], 'spot');
    });
  });
}
