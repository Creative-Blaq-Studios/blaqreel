import 'dart:io';

import 'package:blaq_reel/cli/app_fakes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;

  void file(String path, String text) => File('${tmp.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() => tmp = Directory.systemTemp.createTempSync('app_fakes_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('given a test harness with provider overrides, fakes many tests '
      'import, and plain tests, when searched, then the harness and the '
      'fakes come first and the plain tests not at all', () {
    file(
      'test/support/app_harness.dart',
      'Widget harness(Widget w) => ProviderScope(overrides: [], '
          'child: MaterialApp(home: w));',
    );
    file('test/support/fakes.dart', 'class FakeWallets extends Fake {}');
    for (var i = 0; i < 12; i++) {
      file(
        'test/screen_${i}_test.dart',
        "import 'support/fakes.dart';\nvoid main() {}",
      );
    }
    file('lib/main.dart', 'ProviderScope(overrides: [])');
    final found = appFakes(tmp.path);
    expect(
      found.take(2),
      unorderedEquals([
        'test/support/app_harness.dart',
        'test/support/fakes.dart',
      ]),
    );
    expect(found.where((f) => f.endsWith('_test.dart')), isEmpty);
    expect(found, isNot(contains('lib/main.dart')));
  });

  test('given an app with no tests, when searched, then nothing', () {
    file('lib/main.dart', 'void main() {}');
    expect(appFakes(tmp.path), isEmpty);
  });
}
