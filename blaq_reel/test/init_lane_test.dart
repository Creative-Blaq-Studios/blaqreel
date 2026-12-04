import 'package:blaq_reel/cli/init.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('init --lane', () {
    test('Given a reel.yaml with no lane, when a lane is set, then it is '
        'added after its lines and the rest is kept', () {
      // Given
      const text = 'name: app\nfps: 30 # kept\n';

      // When
      final out = withReelLane(text, 'auto');

      // Then
      expect(out, startsWith(text));
      expect(out, endsWith('lane: auto\n'));
    });

    test('Given a reel.yaml naming another lane, when a lane is set, then '
        'that line changes and nothing else', () {
      // Given
      const text = 'name: app\nlane: headless\nfps: 30\n';

      // When
      final out = withReelLane(text, 'browser');

      // Then
      expect(out, 'name: app\nlane: browser\nfps: 30\n');
    });

    test('Given a reel.yaml that names the lane already, then nothing '
        'changes', () {
      expect(withReelLane('lane: browser\n', 'browser'), isNull);
    });

    test('Given a file with no last line break, then the lane goes on a '
        'line of its own', () {
      expect(withReelLane('name: app', 'auto'), contains('name: app\n'));
    });
  });
}
