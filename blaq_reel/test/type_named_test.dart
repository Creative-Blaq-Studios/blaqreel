import 'package:blaq_reel/src/layer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class BudgetRow extends StatelessWidget {
  const BudgetRow({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  test('given the name as the app\'s code has it, then it matches itself in '
      'every build', () {
    expect(isTypeNamed('BudgetRow', 'BudgetRow', web: false), isTrue);
    expect(isTypeNamed('BudgetRow', 'BudgetRow', web: true), isTrue);
  });

  test('given a browser build that numbered a class to tell it from another '
      'of the same name, then the name without the number finds it', () {
    expect(isTypeNamed('BudgetRow0', 'BudgetRow', web: true), isTrue);
    expect(isTypeNamed('BudgetRow12', 'BudgetRow', web: true), isTrue);
    expect(isTypeNamed('_NeedsYou1', '_NeedsYou', web: true), isTrue);
  });

  test('given a build that numbers nothing, then a number is part of the '
      'name', () {
    expect(isTypeNamed('BudgetRow0', 'BudgetRow', web: false), isFalse);
  });

  test('given a longer name that only starts the same, then it is another '
      'type in a browser too', () {
    expect(isTypeNamed('BudgetRowHeader', 'BudgetRow', web: true), isFalse);
    expect(isTypeNamed('BudgetRow0b', 'BudgetRow', web: true), isFalse);
    expect(isTypeNamed('Budget', 'BudgetRow', web: true), isFalse);
  });

  test('given Pick.typeName, then it picks widgets of that name', () {
    final pick = Pick.typeName('BudgetRow');

    expect(pick.test(const BudgetRow()), isTrue);
    expect(pick.test(const SizedBox()), isFalse);
  });
}
