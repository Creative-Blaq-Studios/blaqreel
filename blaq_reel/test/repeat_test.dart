import 'package:blaq_reel/cli/repeat.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RepeatResult', () {
    test('runs with the same frames are one group', () {
      // Given three runs whose frames all match
      final runs = {
        'run1': ['a', 'b', 'c'],
        'run2': ['a', 'b', 'c'],
        'run3': ['a', 'b', 'c'],
      };

      // When they are compared
      final r = RepeatResult.of(runs);

      // Then they are the same, in one group
      expect(r.same, isTrue);
      expect(r.groups, [
        ['run1', 'run2', 'run3'],
      ]);
      expect(r.describe(3).single, contains('All 3 renders match'));
    });

    test('a run that flips from a frame on is its own group', () {
      // Given two outcomes, the second differing from frame 1 on
      final runs = {
        'run1': ['a', 'b', 'c'],
        'run2': ['a', 'x', 'y'],
        'run3': ['a', 'b', 'c'],
      };

      // When they are compared
      final r = RepeatResult.of(runs);

      // Then they fall in two groups, and the difference is located
      expect(r.same, isFalse);
      expect(r.groups, [
        ['run1', 'run3'],
        ['run2'],
      ]);
      expect(r.differences.single, (first: 1, count: 2));
      expect(r.describe(3)[2], contains('from frame 1, 2 of 3 frames differ'));
    });

    test('runs of different lengths never match', () {
      // Given a run with a frame fewer
      final runs = {
        'run1': ['a', 'b'],
        'run2': ['a'],
      };

      // When they are compared
      final r = RepeatResult.of(runs);

      // Then the missing frame counts as a difference
      expect(r.same, isFalse);
      expect(r.differences.single, (first: 1, count: 1));
    });
  });
}
