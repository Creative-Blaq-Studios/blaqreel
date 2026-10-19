import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// A line that moves two cards on one word and lifts a third.
Map<String, Object?> _spec(Object? move) => {
  'format': 'vertical',
  'timing': 'read',
  'lines': [
    {
      'screen': 'budgets',
      'say': 'Budgets that [warn you early.]',
      'do': {
        'warn you early.': {
          'move': move,
          'lift': {'type': 'AppCard', 'text': 'Eating out'},
        },
      },
    },
    {'screen': 'end', 'say': 'Know what is left.'},
  ],
};

const _groceries = {
  'type': 'AppCard',
  'text': 'Groceries',
  'z': 120,
  'for': 0.8,
};
const _transport = {
  'type': 'AppCard',
  'text': 'Transport',
  'x': 40,
  'delay': 0.15,
};

void main() {
  group('several of a kind on one word', () {
    test('Given two moves written as a list, when read, then each is an '
        'action of its own on the word', () {
      final line = NarrationScript.fromSpec(
        _spec([_groceries, _transport]),
      )!.lines.first;
      final kinds = [for (final a in line.anchors.single.actions) a.kind.name];
      expect(kinds, ['move', 'move', 'lift']);
    });

    test('Given two moves written as a list, when written back, then they '
        'are a list again, and a single one stays single', () {
      final line = NarrationScript.fromSpec(
        _spec([_groceries, _transport]),
      )!.lines.first;
      final d = (line.toJson()['do']! as Map)['warn you early.']! as Map;
      expect(d['move'], isA<List<Object?>>());
      expect((d['move']! as List).length, 2);
      expect(d['lift'], isA<Map<String, Object?>>());
    });

    test('Given two moves on a word, when planned, then each is numbered and '
        'keeps its own part and timing; the lone lift has no number', () {
      final spec = _spec([_groceries, _transport]);
      final plan = narrationPlan(
        spec,
        readingTiming(NarrationScript.fromSpec(spec)!),
        format: 'vertical',
      );
      final acts = (plan['actions']! as List).cast<Map<String, Object?>>();
      final moves = acts.where((a) => a['kind'] == 'move').toList();
      expect([for (final m in moves) m['n']], [0, 1]);
      expect(
        [for (final m in moves) (m['part']! as Map)['text']],
        ['Groceries', 'Transport'],
      );
      expect(
        (moves[1]['t']! as num) > (moves[0]['t']! as num),
        isTrue,
        reason: 'the second waits its delay',
      );
      expect(
        acts.firstWhere((a) => a['kind'] == 'lift').containsKey('n'),
        isFalse,
      );
    });

    test('Given a single box for a lift, when read, then it is one lift, not '
        'four', () {
      expect(isSeveral('lift', [0.1, 0.2, 0.3, 0.4]), isFalse);
      expect(
        isSeveral('lift', [
          [0.1, 0.2, 0.3, 0.4],
          [0.5, 0.2, 0.3, 0.4],
        ]),
        isTrue,
      );
      expect(
        isSeveral('tap', [
          {'type': 'A'},
          {'type': 'B'},
        ]),
        isFalse,
        reason: 'one finger',
      );
    });
  });
}
