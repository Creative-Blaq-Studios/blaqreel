import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('hear', () {
    test('reads as text, or text with a cue, and writes back the same', () {
      // Given a hear written both ways
      final short = NarrationAction.fromJson('hear', '842 at Fynbos Market');
      final long = NarrationAction.fromJson('hear', {
        'text': '842 at Fynbos Market',
        'cue': 'scan',
      });

      // Then each keeps its text and cue, and writes itself back as written
      expect(short.kind, ActionKind.hear);
      expect(short.text, '842 at Fynbos Market');
      expect(short.toJson(), '842 at Fynbos Market');
      expect(long.options['cue'], 'scan');
      expect(long.toJson(), {'text': '842 at Fynbos Market', 'cue': 'scan'});
    });

    test('the plan hears each word a beat after it is said', () {
      // Given a line whose anchor is heard, with no voice yet (even timing)
      final plan = narrationPlan({
        'lines': [
          {
            'screen': 'say-it',
            'say': 'Just say it: [Fynbos Market eight forty-two.]',
            'do': {
              'Fynbos Market eight forty-two.': {'hear': 'Fynbos Market 842'},
            },
          },
        ],
      }, null);

      // When its actions are read
      final hear = (plan['actions']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((a) => a['kind'] == 'hear');
      final words = (hear['words']! as List).cast<Map<String, Object?>>();

      // Then the app's speech seam hears the written words in order, after
      // the anchor starts, each no earlier than the last
      expect(hear['cue'], 'speech');
      expect([for (final w in words) w['w']], ['Fynbos', 'Market', '842']);
      final times = [for (final w in words) (w['t']! as num).toDouble()];
      expect(times.first, greaterThan((hear['t']! as num).toDouble()));
      for (var i = 1; i < times.length; i++) {
        expect(times[i], greaterThanOrEqualTo(times[i - 1]));
      }
    });

    test('a hearing hands over everything heard by a moment', () {
      // Given words heard over a second
      const h = Hearing('speech', [
        (Duration(milliseconds: 200), 'Fynbos'),
        (Duration(milliseconds: 500), 'Fynbos Market'),
        (Duration(milliseconds: 900), 'Fynbos Market 842'),
      ]);

      // Then before the first word nothing is heard, and later all so far
      expect(h.heardAt(Duration.zero), isNull);
      expect(h.heardAt(const Duration(milliseconds: 600)), 'Fynbos Market');
      expect(h.heardAt(const Duration(seconds: 2)), 'Fynbos Market 842');
    });
  });
}
