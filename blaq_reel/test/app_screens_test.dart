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

  group('a kit to start from', () {
    /// A café app: its menu screen reads the orders (faked by the tests'
    /// shared list), the total (worked out from them), and the time of day
    /// (worked out from a clock nothing fakes).
    void cafe() {
      write(
        'pubspec.yaml',
        'name: cafe\ndependencies:\n  hooks_riverpod: ^2.0.0\n',
      );
      write('lib/menu/providers.dart', '''
final ordersProvider = StreamProvider<List<int>>((ref) => api.orders());
final totalProvider = Provider<int>((ref) {
  return ref.watch(ordersProvider).value?.length ?? 0;
});
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
final greetingProvider = Provider<String>((ref) {
  final now = ref.watch(clockProvider)();
  return now.hour < 12 ? 'Good morning' : 'Good day';
});
final tabProvider = StateProvider<int>((ref) => 0);
final settingsProvider = FutureProvider<Settings>((ref) => api.settings());
''');
      write('lib/menu/views/widgets/send_order.dart', '''
Future<bool> sendOrder(BuildContext context, WidgetRef ref) async {
  final settings = await ref.read(settingsProvider.future);
  if (settings.sendsWithoutAsking) return true;
  return AppAlert.show(context, title: 'Send this order to the kitchen?');
}
''');
      write('lib/menu/views/screens/menu_screen.dart', '''
import 'package:cafe/menu/providers.dart';
import 'package:cafe/menu/views/widgets/send_order.dart';

class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key, required this.tableId});
  final String tableId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(totalProvider);
    ref.watch(greetingProvider);
    ref.watch(tabProvider);
    return const Text('Today');
  }
}
''');
      write('test/support/harness.dart', '''
List<Override> cafeOverrides() => [
  ordersProvider.overrideWith((ref) => Stream.value([1, 2])),
  ...baseOverrides,
];
final baseOverrides = <Override>[
  tabProvider.overrideWith((ref) => 1),
  totalProvider.overrideWithValue(2),
];
List<Override> _local() => [ordersProvider.overrideWithValue(const []), tabProvider.overrideWithValue(0)];
''');
    }

    test('given the tests\' shared lists, then each is found with what it '
        'fakes (the lists it spreads too), and a private one is not', () {
      cafe();
      final lists = overrideLists([
        (
          path: 'test/support/harness.dart',
          text: File(
            '${app.path}/test/support/harness.dart',
          ).readAsStringSync(),
        ),
      ]);
      expect(lists.map((l) => l.name), ['cafeOverrides', 'baseOverrides']);
      expect(lists.first.fakes, {
        'ordersProvider',
        'tabProvider',
        'totalProvider',
      });
      expect(lists.first.call, 'cafeOverrides()');
    });

    test('given a screen whose reads follow from the faked ones but one '
        'reads the clock, then only the clock is left to fake', () {
      cafe();
      final out = describeScreens(app.path, ['menu'], kit: true);
      expect(out, contains('cafeOverrides()  test/support/harness.dart:1'));
      expect(out, contains('faked by cafeOverrides(…)'));
      expect(
        out,
        contains("import 'package:hooks_riverpod/hooks_riverpod.dart';"),
      );
      expect(
        out,
        contains("import 'package:cafe/menu/views/screens/menu_screen.dart';"),
      );
      expect(out, contains("'menu': ReelScreen("));
      expect(
        out,
        contains('// the shared lists leave clockProvider: most need nothing'),
      );
      expect(out, isNot(contains('// greetingProvider')));
      expect(out, contains('child: MenuScreen(tableId: /* String */),'));
      expect(out, contains("label: 'Menu',"));
      // And the dialog it opens on its own, with the fake that keeps it shut
      expect(
        out,
        contains(
          '// KEEP SHUT: "Send this order to the kitchen?" opens over the '
          'film unless settings.sendsWithoutAsking: fake settingsProvider so '
          'it holds',
        ),
      );
    });

    test('given words, then each names its best screen, and a name reads as '
        'a label', () {
      DartClass c(String name) =>
          (name: name, path: 'lib/$name.dart', header: '', body: '');
      final all = [
        c('WalletDetailScreen'),
        c('WalletScreen'),
        c('WalletsPage'),
      ];
      expect(bestScreen('wallet', all)!.name, 'WalletScreen');
      expect(bestScreen('wallet-detail', all)!.name, 'WalletDetailScreen');
      expect(bestScreen('nothing', all), isNull);
      expect(screenLabel('JoinRequestScreen'), 'Join request');
      expect(screenLabel('AIChatPage'), 'AI chat');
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

  group('a screen\'s parts', () {
    test('given a screen that imports another screen it opens and a widget '
        'of its own, then its files are its own and the widget\'s, not the '
        'other screen\'s', () {
      // Trial 5: receipt review imports scan review to open it, and
      // `screens` offered scan review's _RecordCard as receipt review's.
      const dir = 'lib/features/capture/views';
      final receipt = (
        path: '$dir/screens/receipt_review_screen.dart',
        text: '''
import 'package:app/features/capture/views/screens/scan_review_screen.dart';
import 'package:app/features/capture/views/widgets/photo_preview.dart';
''',
      );
      final scan = (
        path: '$dir/screens/scan_review_screen.dart',
        text: 'class _RecordCard {}',
      );
      final photo = (
        path: '$dir/widgets/photo_preview.dart',
        text: 'class PhotoPreview {}',
      );
      final byPath = {
        for (final s in [receipt, scan, photo]) s.path: s,
      };
      expect(featureFiles(receipt, byPath, 'app').map((s) => s.path), [
        receipt.path,
        photo.path,
      ]);
      expect(isScreenFile('lib/a/b_page.dart'), isTrue);
      expect(isScreenFile('$dir/widgets/photo_preview.dart'), isFalse);
    });

    test('given a screen that builds its own cards and Flutter\'s widgets, '
        'then the parts are the app\'s components, in order, counted, '
        'never its own constructors or Flutter\'s', () {
      const screen = '''
class BalanceCard extends StatelessWidget {
  const BalanceCard({super.key, required this.amount});
  final int amount;
}

class HomeScreen extends StatelessWidget {
  Widget build(BuildContext context) => Column(children: [
    const BalanceCard(amount: 3),
    AppCard(child: Text('Goals')),
    AppCard(child: Text('Budgets')),
    ListTile(title: Text('x')),
    ElevatedButton(onPressed: null, child: Text('Pay')),
    SpendChart.weekly(data),
    PrimaryBtn(label: 'Add'),
    Row(children: []),
  ]);
}
''';
      expect(screenParts([screen]), [
        'BalanceCard',
        'AppCard ×2',
        'SpendChart',
        'PrimaryBtn',
      ]);
    });
  });
}
