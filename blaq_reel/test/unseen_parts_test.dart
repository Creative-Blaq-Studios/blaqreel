// A part never found on any frame its scene drew is never drawn: the
// render says so, so a film that shows only its ground where a card
// should be is caught before the person sees it.
import 'package:blaq_reel/cli/mac_render.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _check(double t, Map<String, bool> found) => {
  't': t,
  'scenes': [
    {
      'scene': 'help',
      'parts': {
        for (final e in found.entries)
          e.key: {'quad': null, 'same': null, 'found': e.value},
      },
    },
  ],
};

void main() {
  test('given a part found on no frame and one found from its third, then '
      'only the first is named', () {
    final report = {
      'checks': [
        _check(0, {'status': false, 'field': false}),
        _check(0.5, {'status': false, 'field': false}),
        _check(1, {'status': false, 'field': true}),
      ],
    };

    final lines = unseenParts(report);

    expect(lines, hasLength(1));
    expect(lines.single, startsWith('part status in scene "help" was never'));
  });

  test('given a report from before parts said whether they were found, '
      'then nothing is said', () {
    final report = {
      'checks': [
        {
          't': 0,
          'scenes': [
            {
              'scene': 'help',
              'parts': {
                'status': {'quad': null, 'same': null},
              },
            },
          ],
        },
      ],
    };

    expect(unseenParts(report), isEmpty);
  });

  test('given a part the render left out with a warning that named it, '
      'then it is not said a second time', () {
    final report = {
      'checks': [
        {
          't': 0,
          'scenes': [
            {
              'scene': 'together',
              'parts': {
                'budget': {'quad': null, 'found': false, 'leftOut': true},
                'goal': {'quad': null, 'found': false},
              },
            },
          ],
        },
      ],
    };

    final lines = unseenParts(report);

    expect(lines, hasLength(1));
    expect(lines.single, startsWith('part goal in scene "together" was never'));
  });
}
