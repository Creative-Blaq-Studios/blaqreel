// The part check: whether the screen a part is lifted from builds the
// part's widget, read from the app's code (lsp --check and review), and
// `screens` leaving static method calls out of a screen's parts.
import 'dart:io';

import 'package:blaq_reel/cli/app_screens.dart';
import 'package:blaq_reel/cli/part_check.dart';
import 'package:blaq_reel/reel_script.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory app;

  void write(String path, String text) => File('${app.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  setUp(() {
    app = Directory.systemTemp.createTempSync('part_check');
    write('pubspec.yaml', 'name: shop\n');
    write('lib/features/pay/views/widgets/pay_card.dart', '''
class PayCard extends StatelessWidget {
  const PayCard({super.key});
}

class ReceiptCard extends StatelessWidget {
  const ReceiptCard({super.key});
  static String word(int n) => '\$n';
}
''');
    write('lib/features/pay/views/screens/pay_screen.dart', '''
import 'package:shop/features/pay/views/widgets/pay_card.dart';
import 'package:shop/features/home/views/screens/home_screen.dart';
import '../../controllers/pay_controller.dart';

class PayScreen extends StatelessWidget {
  Widget build(BuildContext context) => Column(children: [
    const PayCard(),
    Text(ReceiptCard.word(2)),
    // HomeTile() in a comment is not a build.
  ]);
  void open() => push(HomeScreen());
}
''');
    write('lib/features/pay/controllers/pay_controller.dart', '''
final made = HomeTile();
''');
    write('lib/features/home/views/screens/home_screen.dart', '''
import 'package:shop/features/pay/views/widgets/pay_card.dart';

class HomeScreen extends StatelessWidget {
  Widget build(BuildContext context) => Column(children: [
    const ReceiptCard(),
    HomeTile(),
  ]);
}

class HomeTile extends StatelessWidget {}
''');
    write('app_reels/kit.dart', '''
import 'package:shop/features/pay/views/screens/pay_screen.dart';

final kit = ReelKit(screens: {
  'pay': const ReelScreen(PayScreen(), label: 'Pay'),
});
''');
  });
  tearDown(() => app.deleteSync(recursive: true));

  List<PartMiss> check(String parts) => unbuiltParts(
    app.path,
    parseScript('''
film "t"
  size 1080×1920
  scene "paying" 3s
    phone pay
$parts'''),
  );

  test('Given a part the screen builds, then nothing is said', () {
    // When
    final misses = check('      part PayCard\n');

    // Then
    expect(misses, isEmpty);
  });

  test('Given a part another screen builds, and the screen only calls its '
      'static method, then it is a miss that names the screen that builds '
      'it', () {
    // When
    final miss = check('      part ReceiptCard\n').single;

    // Then
    expect(miss.elsewhere, isTrue);
    expect(miss.builtIn, 'lib/features/home/views/screens/home_screen.dart');
    expect(
      miss.message,
      startsWith(
        'scene "paying": part ReceiptCard is not built '
        'by the screen “pay” (PayScreen)',
      ),
    );
  });

  test('Given a part built only by a screen this one opens, or by its '
      'controller, then it is a miss: those are not drawn on it', () {
    // When
    final miss = check('      part HomeTile\n').single;

    // Then
    expect(miss.elsewhere, isTrue);
    expect(miss.screen, 'pay');
  });

  test('Given a part the app never builds, then it is a miss to look at, '
      'not one surely elsewhere', () {
    // When
    final miss = check('      part MadeUpCard\n').single;

    // Then
    expect(miss.elsewhere, isFalse);
    expect(
      miss.message,
      contains(
        'nothing in the app\'s code builds '
        'MadeUpCard',
      ),
    );
  });

  test('Given a phone the kit does not stage, then its parts are not '
      'judged (lsp says the phone is not staged)', () {
    // When
    final misses = unbuiltParts(
      app.path,
      parseScript('''
film "t"
  size 1080×1920
  scene "a" 3s
    phone elsewhere
      part MadeUpCard
'''),
    );

    // Then
    expect(misses, isEmpty);
  });

  test('Given a workspace whose package config writes roots without a last '
      'slash, then the app\'s imports are still followed', () {
    // Given
    write('.dart_tool/package_config.json', '''
{"configVersion": 2, "packages": [
  {"name": "shop", "rootUri": "../", "packageUri": "lib/"},
  {"name": "flutter", "rootUri": "file:///sdk/flutter/packages/flutter", "packageUri": "lib/"}
]}''');

    // When
    final misses = check('      part PayCard\n      part MadeUpCard\n');

    // Then
    expect(misses.single.type, 'MadeUpCard');
  });

  test('Given a screen that calls a widget\'s static method, then screens '
      'does not list it as a part', () {
    // Given
    final texts = [
      File(
        '${app.path}/lib/features/pay/views/screens/pay_screen.dart',
      ).readAsStringSync(),
      File(
        '${app.path}/lib/features/pay/views/widgets/pay_card.dart',
      ).readAsStringSync(),
    ];

    // When
    final parts = screenParts(texts);

    // Then
    expect(parts, ['PayCard']);
  });

  test('Given a class, then builds() leaves out its own constructors and '
      'its static calls', () {
    const text = '''
class ReceiptCard {
  const ReceiptCard();
  ReceiptCard.empty();
  static ReceiptCard of(int n) => ReceiptCard.empty();
}
''';
    expect(builds(text, 'ReceiptCard'), isFalse);
    expect(builds('$text\nfinal r = ReceiptCard();', 'ReceiptCard'), isTrue);
    expect(
      builds('final w = ReceiptCard.of(2);', 'ReceiptCard', statics: {'of'}),
      isFalse,
    );
    expect(builds('final w = ReceiptCard.empty();', 'ReceiptCard'), isTrue);
  });
}
