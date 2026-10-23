import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A button as an app's design system has one: a title and a callback.
class _Btn extends StatelessWidget {
  const _Btn(this.title, this.onTap);

  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      GestureDetector(onTap: onTap, child: Text(title));
}

void main() {
  testWidgets('Given a button and a copy of it, when a seam presses it, then '
      'its own callback runs once and every match is named for the touch '
      'mark', (tester) async {
    // Given "Save" twice (the screen's and a lifted copy) and "Skip"
    final pressed = <String>[];
    List<Element> touched = const [];
    void heard() => touched = ReelTouches.last;
    ReelTouches.addListener(heard);
    addTearDown(() => ReelTouches.removeListener(heard));
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            _Btn('Save', () => pressed.add('Save')),
            _Btn('Skip', () => pressed.add('Skip')),
            _Btn('Save', () => pressed.add('Save')),
          ],
        ),
      ),
    );

    // When a seam presses Save
    final found = ReelSeams.press<_Btn>(
      (b) => b.onTap(),
      where: (b) => b.title == 'Save',
    );

    // Then it was pressed once, and both matches were named for the mark
    expect(found, isTrue);
    expect(pressed, ['Save']);
    expect(touched, hasLength(2));
    // And a button that is not there is not pressed
    expect(
      ReelSeams.press<_Btn>((b) => b.onTap(), where: (b) => b.title == 'Go'),
      isFalse,
    );
    expect(pressed, ['Save']);
  });

  testWidgets('Given a field, when words are typed into it again and again, '
      'then it holds only the latest words, its cursor at the end', (
    tester,
  ) async {
    // Given a field
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(child: TextField(controller: controller)),
      ),
    );

    // When the words so far are typed a letter at a time, then the scene
    // starts again
    for (final typed in ['H', 'Ho', 'How', '', 'H']) {
      ReelSeams.typeInto(typed);
    }

    // Then the field holds the last words, not all of them added up
    expect(controller.text, 'H');
    expect(controller.selection, const TextSelection.collapsed(offset: 1));
  });

  test('given a value a seam sets, when followed, then the stream gives '
      'its value now and each time it changes', () async {
    // Given a value that starts at nothing
    final filled = ValueNotifier<double>(0);
    addTearDown(filled.dispose);

    // When it is followed and changed twice
    final got = <String>[];
    final sub = ReelSeams.follow(
      filled,
      (v) => '${(v * 100).round()}%',
    ).listen(got.add);
    await Future<void>.delayed(Duration.zero);
    filled.value = 0.5;
    filled.value = 1;
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    filled.value = 0.2;
    await Future<void>.delayed(Duration.zero);

    // Then each value came through once, and none after it stopped
    expect(got, ['0%', '50%', '100%']);
  });

  test('given words typed into speech, then all but the last two words are '
      'settled, and silence settles nothing', () async {
    // Given speech that is listened to
    final speech = ReelSpeech();
    final heard = <ReelHeard>[];
    final sub = speech.heard.listen(heard.add);

    // When a sentence is heard a word at a time, and then silence
    speech
      ..hear('Fynbos')
      ..hear('Fynbos Market R842')
      ..hear('Fynbos Market R842 for groceries')
      ..hear('');
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    // Then the settled part trails two words behind
    expect(heard, const [
      ReelHeard('Fynbos', 0),
      ReelHeard('Fynbos Market R842', 6),
      ReelHeard('Fynbos Market R842 for groceries', 18),
      ReelHeard('', 0),
    ]);
    expect(speech.now, const ReelHeard('', 0));
  });
}
