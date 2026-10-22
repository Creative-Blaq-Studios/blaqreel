// The scene script's reader, writer and help (pure Dart): canonical text
// reads and writes back unchanged; every problem has its place, a plain
// message and, where it can, a quick fix; autocomplete and hover come
// from the one list of words.
import 'package:blaq_reel/doc.dart'
    show DocEase, LeaveBehind, PartKind, Prop, Presets;
import 'package:blaq_reel/reel_script.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every kind of line the script has, written canonically.
const everything = '''scene "everything" 6.5s
  size 1080×1920
  fps 60
  ground #101014 #202028CC

  camera
    at 0s turn -40° tilt 24° distance 30 fov 35° aim x 0 aim y 0.6 ease cinematic
    at 1.2s turn -22° tilt 8° distance 22.5 aim x 0.15
    at 2s fov 40° ease linear

  text "Spend, say it, done."
    shows from 1s
    at 0s y -330
    rise in at 1s for 0.6s

  text "Second \\"quoted\\" words"
    id title
    name "The title"
    size 60
    weight 600
    colour #FF6B00
    shows from 0.5s to 4s
    hidden
    at 0s x 10 z 5 turn x 10° turn y -5° turn z 3.5° scale 106% opacity 0% tint #FF6B00 40% blur 2 ease spring
    at 1s opacity 100%
    preset "Wobble" at 2s for 0.4s
      at 0% turn z -4°
      at 50% turn z 4° ease spring
    fade out at 3.5s for 0.5s
      no keys

  phone say-it-live
    name "Say it"
    hidden
    focus blur
    at 0s turn y 12°
    at 2s turn y 0° ease cinematic
    pop at 0s for 0.5s
    tap "Done" at 4s for 0.15s

    part SayItTranscript
      kind card
      lift at 1.2s
      leave well
      shadow 30%
      ghost 20% blur 3 saturation 0% patch #FFFFFF
      at 1.2s move 0 0 0 out 0 -10 120
      at 2s scale 110% corners 12
      at 2.8s move -40 -110 170 bend 70 -60 40 ease spring
      at 4.4s move 30 -200 230 in -40 30 -20
      lift off at 4.4s for 0.8s
        at 0% z 0 scale 100%
        at 100% z 200 scale 108%
      type "Fynbos Market R842" at 1.8s for 1.8s
      type "Second" into notes on "Field" at 3.7s for 0.5s

    part AppCard #2
      id card-b
      name "The other card"
      hidden
      at 0s move 0 0 0
      scroll by 240 at 1s for 1.2s
      scroll "Rows" by -80.5 at 3s for 0.3s
''';

void main() {
  group('Canonical text', () {
    test('given every kind of line, when read and written, then the text '
        'comes back unchanged', () {
      final doc = parseScript(everything);
      expect(doc.diagnostics, isEmpty);
      expect(writeScript(doc.root!), everything);
    });

    test('given the scene line, when read, then its name and length are '
        'its values', () {
      final root = parseScript(everything).root!;
      expect(root.str('name'), 'everything');
      expect(root.dbl('length'), 6.5);
      expect(root.child('size')!.values['size'], (1080, 1920));
      expect(root.child('fps')!.values['fps'], 60);
      expect(root.child('ground')!.values['colours'], [0xFF101014, 0xCC202028]);
    });

    test('given a percent, when read, then it is the factor exactly', () {
      final text = everything.replaceFirst('scale 106%', 'scale 106.5%');
      final l = parseScript(text).lines.whereType<ScriptLine>().firstWhere(
        (l) => l.has('scale') && l.has('tint'),
      );
      expect(l.values['scale'], 1.065);
      expect(l.values['opacity'], 0.0);
      // #FF6B00 at 40%: alpha 102.
      expect(l.values['tint'], 0x66FF6B00);
    });

    test('given loose but readable text, when written, then it comes out '
        'canonical', () {
      const loose = '''scene "x" 5s
  phone p
    part T
      at 1s   turn z 18 ease   smooth   move 0 0 70
''';
      final doc = parseScript(loose);
      // A move and a turn on one line is a problem: the turn goes apart.
      expect(doc.errors.single.message, contains('A line with move'));
      const ok = '''scene "x" 5s
  phone p
    part T
      at 1s  turn z 18deg   ease smooth
''';
      final d2 = parseScript(ok);
      expect(d2.diagnostics, isEmpty);
      expect(
        writeScript(d2.root!),
        'scene "x" 5s\n  phone p\n    part T\n      at 1s turn z 18° ease smooth\n',
      );
    });
  });

  group('Numbers', () {
    test('given every alpha, when written as a percent and read back, then '
        'it is the same alpha', () {
      for (var a = 0; a <= 255; a++) {
        expect(alphaOf(double.parse(fmtAlpha(a))), a, reason: 'alpha $a');
      }
    });

    test('given factors on the millionth grid, when written as percents '
        'and read back, then they are the same doubles', () {
      for (final f in [0.0, 1.0, 1.06, 0.15, 0.000001, 12.345678, -0.4]) {
        expect(percentToFactor(fmtPercent(f)), f, reason: '$f');
      }
      expect(fmtPercent(1.06), '106');
      expect(fmtPercent(0.28), '28');
      expect(fmtPercent(-0.005), '-0.5');
    });

    test('given numbers, when written, then without trailing zeros or -0', () {
      expect(fmtNum(22.5), '22.5');
      expect(fmtNum(30), '30');
      expect(fmtNum(-0.0), '0');
      expect(fmtNum(0.1 + 0.2), '0.3');
      expect(fmtNum(1e-7), '0');
      expect(shiftPoint('5', -2), '0.05');
      expect(shiftPoint('-40', -2), '-0.4');
    });
  });

  group('Problems', () {
    Diagnostic only(String text) {
      final d = parseScript(text);
      expect(d.diagnostics, hasLength(1), reason: '${d.diagnostics}');
      return d.diagnostics.single;
    }

    String at(String text, Diagnostic d) =>
        parseScript(text).where(d.span.start);

    test('given "ease smoth", when read, then it says which ease it means, '
        'on that word, and the fix makes it smooth', () {
      const t =
          'scene "x" 5s\n  phone p\n    part T\n'
          '      at 1s move 0 0 70 ease smoth\n';
      final d = only(t);
      expect(d.message, 'Unknown ease “smoth”. Did you mean smooth?');
      expect(t.substring(d.span.start, d.span.end), 'smoth');
      expect(at(t, d), '4:30');
      expect(d.fix!.label, 'Change to smooth');
      final fixed = d.fix!.apply(t);
      expect(fixed, contains('ease smooth'));
      expect(parseScript(fixed).diagnostics, isEmpty);
    });

    test('given a time with no unit, then the fix adds the s', () {
      const t = 'scene "x" 5s\n  phone p\n    at 2 x 10\n';
      final d = only(t);
      expect(d.message, 'Write the time with its unit: 2s.');
      expect(parseScript(d.fix!.apply(t)).diagnostics, isEmpty);
    });

    test('given "lift at 1" with no unit, then it asks for the unit and '
        'does not crash', () {
      const t = 'scene "x" 5s\n  phone p\n    part T\n      lift at 1\n';
      final d = only(t);
      expect(d.message, 'Write the time with its unit: 1s.');
      expect(parseScript(d.fix!.apply(t)).diagnostics, isEmpty);
    });

    test('given a percent with no %, then the fix adds it', () {
      const t = 'scene "x" 5s\n  phone p\n    at 2s opacity 40\n';
      final d = only(t);
      expect(d.message, 'Write it as a percent: 40%.');
      expect(parseScript(d.fix!.apply(t)).diagnostics, isEmpty);
    });

    test('given words without quotes, then the fix quotes them', () {
      const t = 'scene x 5s\n  phone p\n';
      final d = only(t);
      expect(d.message, 'Put the words in quotes: "x".');
      expect(parseScript(d.fix!.apply(t)).diagnostics, isEmpty);
    });

    test('given a mistyped line, then it suggests the line it means', () {
      const t = 'scene "x" 5s\n  phone p\n    part T\n      leav ghost\n';
      final d = only(t);
      expect(d.message, 'Unknown “leav” in a part. Did you mean leave?');
      expect(parseScript(d.fix!.apply(t)).diagnostics, isEmpty);
    });

    test(
      'given a mistyped two-word preset, then the fix covers both words',
      () {
        const t = 'scene "x" 5s\n  phone p\n    rise inn at 1s for 0.6s\n';
        final d = only(t);
        expect(d.message, contains('Did you mean rise in?'));
        expect(parseScript(d.fix!.apply(t)).diagnostics, isEmpty);
      },
    );

    test('given an unknown look, then it lists the five', () {
      final d = only(
        'scene "x" 5s\n  phone p\n    part T\n      leave nothing\n',
      );
      expect(
        d.message,
        'Unknown look “nothing”: write one of original, ghost, gap, well or '
        'skeleton.',
      );
    });

    test('given half a two-word clause, then it says how it goes on', () {
      final d = only('scene "x" 5s\n  phone p\n    at 1s turn 5°\n');
      expect(d.message, '“turn” goes on: turn x, turn y or turn z.');
    });

    test('given a clause twice, then it says so', () {
      final d = only('scene "x" 5s\n  phone p\n    at 1s x 1 x 2\n');
      expect(d.message, '“x” is set twice on this line.');
    });

    test('given a line held twice that a block holds once, then the second '
        'is named with the first\'s line', () {
      final d = only('scene "x" 5s\n  fps 30\n  fps 60\n  phone p\n');
      expect(d.message, 'There is a “fps” line here already (line 2).');
    });

    test('given no phone, then the scene asks for one', () {
      final d = only('scene "x" 5s\n  fps 30\n');
      expect(d.message, contains('A scene needs its phone'));
    });

    test('given path keys out of time order, then the late one is named', () {
      final d = only(
        'scene "x" 5s\n  phone p\n    part T\n'
        '      at 2s move 0 0 0\n      at 1s move 1 1 1\n',
      );
      expect(d.message, contains('in time order'));
      expect(d.message, contains('line 4'));
    });

    test('given a bend on a line with no move, then it says where it goes', () {
      final d = only(
        'scene "x" 5s\n  phone p\n    part T\n      at 2s bend 0 1 0\n',
      );
      expect(
        d.message,
        '“bend” bends the path, so it goes on a line with move.',
      );
    });

    test('given a key after the scene ends, then a warning, not an error', () {
      final d = only('scene "x" 5s\n  phone p\n    at 6s x 1\n');
      expect(d.severity, Severity.warning);
      expect(d.message, 'This key is after the scene ends (5s).');
      expect(parseScript('scene "x" 5s\n  phone p\n    at 6s x 1\n').ok, true);
    });

    test('given a part that moves and leaves its original, then a warning '
        'that it shows twice', () {
      final d = only(
        'scene "x" 5s\n  phone p\n    part T\n      leave original\n'
        '      at 1s move 0 -10 120\n',
      );
      expect(d.severity, Severity.warning);
      expect(d.message, contains('shows it twice'));
      // A part that stays in its slot may leave its original
      expect(
        parseScript(
          'scene "x" 5s\n  phone p\n    part T\n      leave original\n'
          '      at 1s move 0 0 0\n',
        ).diagnostics,
        isEmpty,
      );
    });

    test('given corners on the phone, then a warning that they do nothing', () {
      final d = only('scene "x" 5s\n  phone p\n    at 1s corners 8\n');
      expect(d.severity, Severity.warning);
      expect(d.message, contains('own corners'));
    });

    test(
      'given a tab, an odd indent or a line too deep, then each is said',
      () {
        expect(
          parseScript('scene "x" 5s\n\tphone p\n').diagnostics.first.message,
          contains('not a tab'),
        );
        expect(
          parseScript('scene "x" 5s\n   phone p\n').diagnostics.first.message,
          'Indent by two spaces for each step in.',
        );
        expect(
          parseScript(
            'scene "x" 5s\n  phone p\n      x 1\n',
          ).diagnostics.first.message,
          contains('indented too far'),
        );
      },
    );

    test('given an unclosed quote, then it says so', () {
      expect(
        parseScript('scene "x 5s\n  phone p\n').diagnostics.first.message,
        'These words have no closing quote.',
      );
    });

    test('given two layers with one id, then the second is named', () {
      final d = only(
        'scene "x" 5s\n  phone p\n    part A\n      id same\n'
        '    part B\n      id same\n',
      );
      expect(d.message, contains('Two layers have the id “same”'));
    });

    test('given a note, then nothing reads it', () {
      final d = parseScript(
        '// A note.\nscene "x" 5s\n  // Another.\n  phone p\n',
      );
      expect(d.diagnostics, isEmpty);
      expect(d.root!.child('phone'), isNotNull);
    });
  });

  group('Autocomplete', () {
    const head = 'scene "x" 5s\n  phone p\n    part T\n';

    List<String> at(String line) {
      final text = '$head      $line';
      return [for (final s in complete(text, text.length).items) s.label];
    }

    test('given "leave ", then the five looks, from the registry', () {
      expect(at('leave '), [for (final l in LeaveBehind.values) l.word]);
      expect(at('leave '), ['original', 'ghost', 'gap', 'well', 'skeleton']);
    });

    test('given "leave g", then the looks starting with g', () {
      expect(at('leave g'), ['ghost', 'gap']);
    });

    test('given "ease ", then the four eases', () {
      expect(at('at 1s move 0 0 0 ease '), [
        for (final e in DocEase.values) e.key,
      ]);
    });

    test('given a part\'s line start, then every line a part can hold', () {
      final heads = at('');
      expect(heads, containsAll(['at', 'leave', 'lift at', 'kind', 'type']));
      for (final p in Presets.all) {
        expect(heads, contains(p.name.toLowerCase()));
      }
    });

    test('given "lift", then at and off', () {
      expect(at('lift '), ['at', 'off']);
    });

    test('given "at 1s ", then the path and the looks; after move, only '
        'the path\'s', () {
      final open = at('at 1s ');
      expect(open, containsAll(['move', 'bend', 'turn x', 'scale', 'ease']));
      final path = at('at 1s move 0 0 0 ');
      expect(path, ['bend', 'in', 'out', 'ease']);
    });

    test('given "at 1s turn ", then x, y and z', () {
      expect(at('at 1s turn '), ['x', 'y', 'z']);
    });

    test('given "kind ", then the kinds', () {
      expect(at('kind '), [for (final k in PartKind.values) k.key]);
    });

    test('given the camera, then its properties, not a layer\'s', () {
      const text = 'scene "x" 5s\n  camera\n    at 1s ';
      final items = [
        for (final s in complete(text, text.length).items) s.label,
      ];
      expect(items, [
        'turn',
        'tilt',
        'distance',
        'fov',
        'aim x',
        'aim y',
        'ease',
      ]);
    });

    test('given a suggestion, then it carries its help', () {
      final ghost = complete(
        '$head      leave ',
        '$head      leave '.length,
      ).items.firstWhere((s) => s.label == 'ghost');
      expect(ghost.about, LeaveBehind.ghost.about);
    });
  });

  group('Hover', () {
    test('given the mouse on a word, then what it means', () {
      final h = hover(everything, everything.indexOf('leave well') + 7)!;
      expect(h.title, 'well');
      expect(h.about, LeaveBehind.softWell.about);
      final s = hover(everything, everything.indexOf('scale 110%') + 1)!;
      expect(s.about, Prop.scale.about);
    });
  });

  group('Notes', () {
    test('given notes, when the scene is written afresh with a value '
        'changed, then each note stays above its line and the changed line '
        'is named', () {
      const old =
          '// The hero shot.\nscene "x" 5s\n  phone p\n'
          '    // Lift it high.\n    at 1s x 10\n    at 2s x 20\n';
      const fresh = 'scene "x" 5s\n  phone p\n    at 1s x 12\n    at 2s x 20\n';
      final m = mergeNotes(old, fresh);
      expect(
        m.text,
        '// The hero shot.\nscene "x" 5s\n  phone p\n'
        '    // Lift it high.\n    at 1s x 12\n    at 2s x 20\n',
      );
      expect(m.changed, {4});
    });

    test('given a note above a line that goes, then it moves to the next', () {
      const old =
          'scene "x" 5s\n  phone p\n    // Gone soon.\n'
          '    pop at 1s for 0.5s\n    at 2s x 20\n';
      const fresh = 'scene "x" 5s\n  phone p\n    at 2s x 20\n';
      expect(
        mergeNotes(old, fresh).text,
        'scene "x" 5s\n  phone p\n    // Gone soon.\n    at 2s x 20\n',
      );
    });

    test('given no notes, then the result is the fresh text', () {
      final m = mergeNotes(everything, everything);
      expect(m.text, everything);
      expect(m.changed, isEmpty);
    });
  });

  group('Targets', () {
    test('given lines, then each points at its layer and key', () {
      final doc = parseScript(everything);
      ScriptTarget? of(String s) =>
          doc.lines[doc.lineAt(everything.indexOf(s))]?.target;
      expect(of('at 2.8s move')!.kind, TargetKind.path);
      expect(of('at 2.8s move')!.layer, 'part-0');
      expect(of('at 2.8s move')!.t, 2.8);
      expect(of('at 2s scale')!.kind, TargetKind.key);
      expect(of('part AppCard')!.layer, 'card-b');
      expect(of('lift off')!.index, 0);
      expect(of('type "Second"')!.index, 1);
      expect(of('tap "Done"')!.layer, 'phone');
      expect(of('  text "Spend')!.layer, 'text-0');
      expect(of('id title')!.layer, 'title');
      expect(of('at 1.2s turn')!.layer, 'camera');
    });
  });
}
