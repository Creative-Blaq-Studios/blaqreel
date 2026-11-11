import 'dart:io';

import 'package:blaq_reel/cli/app_screens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory app;

  setUp(() => app = Directory.systemTemp.createTempSync('blaq_reel_screens'));
  tearDown(() => app.deleteSync(recursive: true));

  void write(String path, String text) => File('${app.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(text);

  /// A small Riverpod app: a shop screen whose widget reads the basket, a
  /// controller that reads a repository, a model, and a test harness that
  /// overrides the basket.
  void shop() {
    write(
      'pubspec.yaml',
      'name: shop\ndependencies:\n  flutter:\n'
          '    sdk: flutter\n',
    );
    write('lib/features/basket/models/item.dart', '''
class Item {
  const Item({required this.name, this.pence = 0, required Tag this.tag});
  final String name;
  final int pence;
  final Tag? tag;
}

class Tag {
  const Tag(this.label);
  final String label;
}
''');
    write('lib/features/basket/controllers/basket_controller.dart', '''
import 'package:shop/features/basket/models/item.dart';

final basketProvider = StreamProvider.autoDispose<List<Item>>((ref) {
  return ref.watch(storeProvider).items();
});
final storeProvider = Provider<Store>((ref) => Store());
''');
    write('lib/features/basket/views/screens/basket_screen.dart', '''
import 'package:shop/features/basket/controllers/basket_controller.dart';
import 'package:shop/features/basket/views/widgets/basket_list.dart';

class BasketScreen extends HookConsumerWidget {
  const BasketScreen({super.key, this.shopId});

  /// Which shop.
  final String? shopId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => const Column(
    children: [Text('Your basket'), BasketList(), Text("Pay now")],
  );
}

class _Hidden extends StatelessWidget {}
''');
    write('lib/features/basket/views/widgets/basket_list.dart', '''
Future<bool> confirmEmpty(BuildContext context, Basket basket) async {
  if (basket.isEmpty) return true;
  return AppAlert.show(context, title: 'Empty your basket?');
}

class BasketList extends ConsumerWidget {
  const BasketList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(basketProvider).valueOrNull ?? const [];
    return Text('Nothing here yet');
  }
}
''');
    write('test/support/harness.dart', '''
final overrides = [
  basketProvider.overrideWith((ref) => Stream.value(kItems)),
];
''');
    write('test/basket_test.dart', '''
void main() {
  basketProvider.overrideWith((ref) => Stream.value(const []));
}
''');
  }

  group('the app\'s screens', () {
    test('given no words, then every screen is on a line with its '
        'constructor', () {
      // Given a shop
      shop();

      // When its screens are listed
      final out = describeScreens(app.path, []);

      // Then the one screen is there, the key left out
      expect(out, contains('1 screens in lib'));
      expect(
        out,
        contains(
          'BasketScreen({String? shopId})  '
          'lib/features/basket/views/screens/basket_screen.dart',
        ),
      );
    });

    test('given a screen\'s name, then what its widgets read, the harness\'s '
        'override of it, its words and its types are given; the '
        'controller\'s own reads are not', () {
      // Given a shop
      shop();

      // When the basket is described
      final out = describeScreens(app.path, ['basket']);

      // Then the basket its list reads, with the harness's override first
      expect(
        out,
        contains(
          'reads: basketProvider  StreamProvider.autoDispose<List<Item>>',
        ),
      );
      expect(
        out,
        contains(
          "the app's tests (2×): test/support/harness.dart:2  "
          'basketProvider.overrideWith((ref) => Stream.value(kItems)),',
        ),
      );
      expect(out, isNot(contains('storeProvider')));
      // And the words on it, and the item and the tag it names
      expect(
        out,
        contains(
          '"Your basket", "Pay now", "Empty your basket?", "Nothing here yet"',
        ),
      );
      expect(
        out,
        contains(
          'Item({required String name, int pence = 0, required Tag tag})',
        ),
      );
      expect(out, contains('Tag(String label)'));
      // And the dialog its list can open, by its title
      expect(
        out,
        contains(
          'opens: "Empty your basket?" '
          '(lib/features/basket/views/widgets/basket_list.dart:3, in '
          'confirmEmpty, not when basket.isEmpty)',
        ),
      );
    });

    test('given a word that names no screen, then it says how to list '
        'them', () {
      shop();
      expect(
        describeScreens(app.path, ['nothing']),
        contains('`dart run blaq_reel screens` lists them all'),
      );
    });
  });

  group('reading Dart', () {
    test('given brackets inside strings and comments, then the match is the '
        'real one', () {
      const text = "f(a, ')', /* ) */ b) // )";
      expect(balanced(text, 1), "(a, ')', /* ) */ b)");
    });

    test('given a screen in a views folder, then its feature is the folder '
        'above views', () {
      expect(
        featureDir('lib/features/a/views/screens/a.dart'),
        'lib/features/a',
      );
      expect(featureDir('lib/screens/home/home.dart'), 'lib/screens');
    });
  });
}
