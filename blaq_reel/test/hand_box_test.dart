import 'package:blaq_reel/cli/narration_check.dart';
import 'package:blaq_reel/cli/narration_inventory.dart';
import 'package:flutter_test/flutter_test.dart';

/// A catalogue with a card and a round button that carries a label, on a
/// 400 by 800 screen.
NarrationInventory _inventory() => NarrationInventory.from(
  catalogue: {
    'screens': [
      {
        'id': 'home',
        'label': 'Home',
        'kind': 'screen',
        'screen': 'HomeScreen',
        'image': 'screen-0.png',
        'width': 400.0,
        'height': 800.0,
        'parts': [
          {
            'name': '_RecentActivity',
            'text': 'Activity',
            'rect': [20.0, 400.0, 360.0, 200.0],
            'pick': "Pick.typeName('_RecentActivity')",
          },
          {
            'name': '_Mic',
            'text': null,
            'rect': [160.0, 700.0, 80.0, 80.0],
            'pick': "Pick.typeName('_Mic')",
            'label': 'Say it',
          },
        ],
      },
    ],
  },
  inventory: null,
  kit: null,
  host: null,
  picture: (image) => image,
);

Map<String, Object?> _spec(Map<String, Object?> action) => {
  'lines': [
    {
      'screen': 'home',
      'say': 'Look at [this].',
      'do': {'this': action},
    },
  ],
};

void main() {
  group('Hand-measured boxes', () {
    test('Given a box that is a part to within 80% overlap, when the script '
        'is checked, then it warns and names the part by its label', () {
      // Given a focus on a box a little off the mic: [0.4, 0.875, 0.2, 0.1]
      final spec = _spec({
        'focus': [0.41, 0.88, 0.2, 0.1],
      });
      // When it is checked for warnings
      final warnings = warnNarration(spec, _inventory());
      // Then it names the mic by its label, and is a warning, not a failure
      expect(warnings, hasLength(1));
      expect(warnings.single.rule, 'hand-box');
      expect(warnings.single.warning, isTrue);
      expect(warnings.single.line, 0);
      expect(warnings.single.message, contains('{"label":"Say it"}'));
      expect(warnings.single.toJson(), containsPair('warning', true));
      expect(
        checkNarration(spec, _inventory()).map((p) => p.rule),
        isNot(contains('hand-box')),
      );
    });

    test('Given a part with no label, then the warning names it by type and '
        'text, and a box under `into` is caught too', () {
      final spec = _spec({
        'type': {
          'text': 'hello',
          'into': [0.05, 0.5, 0.9, 0.25],
        },
      });
      final warnings = warnNarration(spec, _inventory());
      expect(warnings.single.message, contains('"type":"_RecentActivity"'));
      expect(warnings.single.message, contains('"text":"Activity"'));
    });

    test('Given boxes that only partly cover a part, a point, or a part '
        'already named, then nothing is flagged', () {
      final inventory = _inventory();
      for (final action in <Map<String, Object?>>[
        // Half the card: an overlap of 50%, well under 80%
        {
          'focus': [0.05, 0.5, 0.9, 0.125],
        },
        // A point
        {
          'tap': [0.5, 0.5],
        },
        // A part by its label
        {
          'tap': {'label': 'Say it'},
        },
      ]) {
        expect(warnNarration(_spec(action), inventory), isEmpty);
      }
    });

    test('Given a Dart reel with a box written out, then the line and the '
        'Pick to use instead are named, and a box in pixels is left', () {
      const source = '''
final a = 1;
Spotlight(
  box: const Rect.fromLTWH(0.05, 0.5, 0.9, 0.25),
  at: 1.s,
);
Spotlight(box: Rect.fromLTWH(10, 20, 300, 100));
''';
      final warnings = warnDartBoxes(source, _inventory());
      expect(warnings.single.line, 2);
      expect(warnings.single.warning, isTrue);
      expect(
        warnings.single.message,
        contains("Pick.typeName('_RecentActivity')"),
      );
    });
  });
}
