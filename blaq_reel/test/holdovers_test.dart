// The step 1 and 2 holdovers: an impact word, a stretching word, a drawn
// frame, a figure that leads and counts; the bloom, sky and frost grounds;
// a selection, bars over changing words, a voice message, a timer, a hover,
// a glow, a labelled pointer, a part stepping in, a label on a part, a
// callout; the kit's icons, a clock and a curve; and a phone's fade taking
// its body.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/src/board/board.dart';
import 'package:blaq_reel/src/board/board_page.dart';
import 'package:blaq_reel/src/ground.dart';
import 'package:blaq_reel/src/script/parser.dart';
import 'package:blaq_reel/src/shot/action_marks.dart';
import 'package:blaq_reel/src/words/kinetic_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _accent = Color(0xFF2563EB);

/// A scene holding [body] (indented under the scene), as a script.
String _scene(String body) =>
    'scene "s" 4s\n'
    '  size 1080×1920\n'
    '  fps 30\n'
    '${body.split('\n').map((l) => '  $l').join('\n')}\n';

SceneDoc _read(String body) => sceneFromScript(_scene(body));

Future<Uint8List> _pixels(WidgetTester tester, GlobalKey key) async {
  final ro = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await ro.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    return bytes!.buffer.asUint8List();
  }))!;
}

Color _at(Uint8List rgba, int width, int x, int y) {
  final i = (y * width + x) * 4;
  return Color.fromARGB(rgba[i + 3], rgba[i], rgba[i + 1], rgba[i + 2]);
}

/// [painter] over a white [size] box, as pixels.
Future<Uint8List> _paint(
  WidgetTester tester,
  CustomPainter painter, {
  Size size = const Size(300, 300),
  Color ground = const Color(0xFFFFFFFF),
}) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    Align(
      alignment: Alignment.topLeft,
      child: RepaintBoundary(
        key: key,
        child: Container(
          width: size.width,
          height: size.height,
          color: ground,
          child: CustomPaint(painter: painter),
        ),
      ),
    ),
  );
  return _pixels(tester, key);
}

/// How many pixels of [rgba] differ from white.
int _inked(Uint8List rgba) {
  var n = 0;
  for (var i = 0; i < rgba.length; i += 4) {
    if (rgba[i] < 240 || rgba[i + 1] < 240 || rgba[i + 2] < 240) n++;
  }
  return n;
}

void main() {
  group('the lines read and write back', () {
    test('given every new line, when read and written, then the script '
        'comes back the same', () {
      final source = _scene('''
ground bloom #0B0B0F #15151C #FFF6DC #FFD97A #F6F1E4 at 1s for 0.9s

phone join-request
  touches cursor label "You"
  select "MAKA · 4821" at 1s for 0.7s
  redact "R0" at 0.5s for 1.8s
  wave "Listening" place below at 0.8s for 2.4s
  timer "Listening" at 0.8s for 2.4s
  hover "Admin" at 0.6s for 0.4s
  glow "Approve as member" at 1s for 1s

  part _NeedsYou
    kind card
    step in from bottom at 1s for 0.7s until 3s
    label "Did it go off?" at 0.5s place below

text "So {many} slips."
  reveal impact at 0.4s
  emphasis frame at 0.3s
  stretch "o" to 6 at 0.9s for 1s
  callout part-0 at 1.1s for 0.6s
  count to 14000 from 50000 as "R#,##0" at 0.3s for 1.4s

icon mic camera users spark
  size 64
  working at 0s for 2.4s
  light at 0.6s each 0.9s

clock
  size 190
  run at 0.2s for 2s turns 6

curve "Spend|Say it|Done"
  draw at 0.3s for 1.6s''');
      final doc = parseScript(source);
      expect(doc.errors, isEmpty);
      final written = sceneToScript(sceneFromScript(source));
      expect(sceneToScript(sceneFromScript(written)), written);
      expect(
        sceneToScript(SceneDoc.fromJson(sceneFromScript(written).toJson())),
        written,
      );
      // Every line comes through, as written.
      for (final line in source.split('\n')) {
        if (line.trim().isEmpty) continue;
        expect(written, contains(line.trim()), reason: line);
      }
    });

    test('given the new lines, then the model holds what they say', () {
      final s = _read('''
phone say-it
  touches cursor label "You"
  part AppCard
    step in from left at 1s
    label "Over its limit" at 0.8s
text "So many slips."
  reveal lead
  stretch "o" to 6
icon spark
  working at 0s for 2s''');
      expect(s.phone.touchLabel, 'You');
      expect(s.parts.single.stepIn!.side, StepSide.left);
      expect(s.parts.single.stepIn!.length, StepIn.defaultLength);
      expect(s.parts.single.label!.text, 'Over its limit');
      expect(s.texts[0].words.reveal, WordReveal.lead);
      expect(s.texts[0].words.stretch!.to, 6);
      expect(s.texts[1].figure, FigureKind.icon);
      expect(s.texts[1].icons, ['spark']);
      expect(s.texts[1].working!.length, 2);
    });
  });

  group('the script says what will not work', () {
    test('given a ring working round words, a stretch of a letter the words '
        'lack, and a callout to nothing, then each is a warning', () {
      final doc = parseScript(
        _scene('''
phone home
text "Saved."
  working at 0s for 1s
  stretch "z" to 4
  callout part-9 at 1s'''),
      );
      expect(doc.errors, isEmpty);
      final said = [for (final d in doc.diagnostics) d.message].join('\n');
      expect(said, contains('“working” turns a ring round an icon'));
      expect(said, contains('The words have no “z” to stretch'));
      expect(said, contains('No layer here is called “part-9”'));
    });

    test('given an icon line, then it takes any of the kit\'s names', () {
      final doc = parseScript(_scene('phone home\nicon spark mic wallet'));
      expect(doc.errors, isEmpty);
    });
  });

  group('words', () {
    test('given an impact, then every unit lands at once and the reveal '
        'lasts as long as its ring', () {
      final starts = unitStarts(WordReveal.impact, ['Done.', 'Now'], 0.1);
      expect(starts, [0, 0]);
      expect(revealLength(WordReveal.impact, starts), impactRing);
    });

    test('given a lead, then the accent words start first and the rest '
        'build as they shrink into the line', () {
      final starts = unitStarts(
        WordReveal.lead,
        ['72%', 'of', 'the', 'fund'],
        0.1,
        accent: [true, false, false, false],
      );
      expect(starts[0], 0);
      expect(starts[1], leadRest);
      expect(starts[3], closeTo(leadRest + 0.2, 1e-9));
      expect(leadAt(0).placed, 0);
      expect(leadAt(leadHold + leadShrink).placed, 1);
      expect(
        revealLength(WordReveal.lead, starts),
        closeTo(leadRest + 0.2 + WordReveal.lead.unitLength, 1e-9),
      );
    });

    test('given a stretch to 6, then the letter is written once at its '
        'start, six times at its end, and more in between', () {
      const s = StretchLook(letter: 'o', to: 6, at: 1, length: 1);
      expect(stretchAt(s, 0).whole, 1);
      expect(stretchAt(s, 1).whole, 6);
      final mid = stretchAt(s, 0.4);
      expect(mid.whole, inInclusiveRange(2, 5));
      expect(stretchedWords('So many slips.', 'o', 6), 'Soooooo many slips.');
      expect(stretchIndex('Share [part-0] one', 'o'), 'Share [part-0] '.length);
      final look = const WordsLook(stretch: s);
      expect(stretchWords('So many', look, 0, 0.5).now, 'So many');
      expect(stretchWords('So many', look, 0, 3).now, 'Soooooo many');
    });

    test('given a count on the words, then their accent figure counts from '
        'its from to its to, written as it says', () {
      final c = ActionClip(
        kind: ActionKind.count,
        at: 1,
        length: 1,
        from: 50000,
        to: 14000,
        format: 'R#,##0',
      );
      expect(countedWords('{R14,000} to go.', c, 0), '{R50,000} to go.');
      expect(countedWords('{R14,000} to go.', c, 2), '{R14,000} to go.');
      final pct = ActionClip(kind: ActionKind.count, at: 0, length: 1, to: 72);
      expect(countedWords('{72%} saved', pct, 1), '{72%} saved');
      expect(countedWords('{72%} saved', pct, 0), '{0%} saved');
    });

    testWidgets('given an impact line, when it lands, then it draws large '
        'first and its own size at rest', (tester) async {
      Future<Rect> inked(double t) async {
        final key = GlobalKey();
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: 400,
                  height: 200,
                  child: Center(
                    child: KineticText(
                      raw: 'Done.',
                      t: t,
                      look: const WordsLook(reveal: WordReveal.impact),
                      style: const TextStyle(
                        fontSize: 40,
                        color: Color(0xFF000000),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final rgba = await _pixels(tester, key);
        var l = 400, r = 0;
        for (var y = 0; y < 200; y++) {
          for (var x = 0; x < 400; x++) {
            if (_at(rgba, 400, x, y).a > 0.5 && _at(rgba, 400, x, y).r < 0.3) {
              l = x < l ? x : l;
              r = x > r ? x : r;
            }
          }
        }
        return Rect.fromLTRB(l.toDouble(), 0, r.toDouble(), 1);
      }

      final early = await inked(0.1), rest = await inked(5);
      expect(early.width, greaterThan(rest.width * 1.1));
    });
  });

  group('figures', () {
    test('given icons lighting 0.9 s apart, then each is dim before its '
        'turn, lit in it, back after it; the last stays lit', () {
      const p = FigurePlay(at: 1, each: 0.9);
      expect(lightAt(p, 1, 3, 1).dim, 1);
      expect(lightAt(p, 1, 3, 2.2).lit, closeTo(1, 1e-9));
      expect(lightAt(p, 1, 3, 3.5).lit, 0);
      expect(lightAt(p, 2, 3, 9).lit, closeTo(1, 1e-9));
    });

    test('given a clock running 12 turns, then its hand has made them by '
        'its end and its ring is full', () {
      const p = FigurePlay(at: 0, length: 2, turns: 12);
      expect(runAt(p, 0).turns, 0);
      expect(runAt(p, 2).turns, 12);
      expect(runAt(p, 2).ring, 1);
    });

    test('given a curve of three labels, then they sit evenly along it and '
        'each pops on as the line reaches it', () {
      expect(curveLabels('Spend|Say it|Done'), ['Spend', 'Say it', 'Done']);
      final places = curvePlaces(3);
      expect(places.first, closeTo(0.12, 1e-9));
      expect(places.last, closeTo(0.88, 1e-9));
      expect(pointAt(0.1, places.first), 0);
      expect(pointAt(1, places.first), closeTo(1, 1e-9));
    });
  });

  group('parts', () {
    test('given a part stepping in from the top, then it waits off the '
        'frame, lands in its slot over the screen, and goes back from its '
        'until', () {
      final s = _read('''
phone say-it
  part _NeedsYou
    step in from top at 1s for 0.6s until 3s''');
      expect(evaluate(s, 0.5).parts.single.pose.y, -StepIn.away);
      expect(evaluate(s, 0.5).parts.single.lifted, isTrue);
      expect(evaluate(s, 2).parts.single.pose.y, 0);
      expect(evaluate(s, 2).parts.single.pose.z, StepIn.over);
      expect(evaluate(s, 3.9).parts.single.pose.y, -StepIn.away);
    });

    test('given a label on a part, then it is there from its time, aging '
        'from then', () {
      final s = _read('''
phone say-it
  part AppCard
    label "Over its limit" at 0.8s''');
      expect(evaluate(s, 0.5).parts.single.label, isNull);
      expect(evaluate(s, 1.3).parts.single.label!.age, closeTo(0.5, 1e-9));
    });
  });

  group('marks on the screen', () {
    MarkTarget target(ActionKind kind, double age, {double length = 1}) =>
        MarkTarget(
          clip: ActionClip(kind: kind, at: 0, length: length),
          age: age,
          rect: const Rect.fromLTWH(60, 140, 180, 40),
        );

    testWidgets('given a voice message playing, then a plate of bars is '
        'drawn beside the widget', (tester) async {
      final rgba = await _paint(
        tester,
        ActionMarksPainter([
          target(ActionKind.wave, 0.8, length: 2),
        ], const MarkColours(accent: _accent)),
      );
      expect(_inked(rgba), greaterThan(2000));
    });

    testWidgets('given a timer, then it writes the time it has run', (
      tester,
    ) async {
      expect(ActionMarksPainter.timerWords(3.24), '0:03.2');
      expect(ActionMarksPainter.timerWords(72.0), '1:12.0');
      final rgba = await _paint(
        tester,
        ActionMarksPainter([
          target(ActionKind.timer, 1),
        ], const MarkColours(accent: _accent)),
      );
      expect(_inked(rgba), greaterThan(300));
    });

    testWidgets('given a glow and a hover, then each draws on the widget '
        'while it plays and nothing after', (tester) async {
      for (final k in [ActionKind.glow, ActionKind.hover]) {
        final during = await _paint(
          tester,
          ActionMarksPainter([target(k, 0.4)], const MarkColours()),
        );
        final after = await _paint(
          tester,
          ActionMarksPainter([target(k, 2)], const MarkColours()),
        );
        expect(_inked(during), greaterThan(_inked(after)), reason: k.key);
      }
    });

    testWidgets('given bars over changing words, then each bar covers its '
        'words while the clip holds and is gone after', (tester) async {
      MarkTarget bars(double age) => MarkTarget(
        clip: ActionClip(kind: ActionKind.redact, at: 0, length: 2),
        age: age,
        rect: const Rect.fromLTWH(20, 20, 200, 80),
        bars: const [
          Rect.fromLTWH(20, 20, 120, 20),
          Rect.fromLTWH(20, 70, 90, 20),
        ],
      );
      final held = await _paint(
        tester,
        ActionMarksPainter([bars(1)], const MarkColours()),
      );
      expect(_at(held, 300, 60, 30).r, lessThan(0.2));
      final gone = await _paint(
        tester,
        ActionMarksPainter([bars(2.5)], const MarkColours()),
      );
      expect(_at(gone, 300, 60, 30).r, greaterThan(0.9));
    });

    testWidgets('given a selection half way, then the first half of the '
        'words is washed in the accent', (tester) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: Text(
              'MAKA 4821',
              key: key,
              style: const TextStyle(fontSize: 30, color: Color(0xFF000000)),
            ),
          ),
        ),
      );
      final para = tester.renderObject<RenderParagraph>(find.byKey(key));
      expect(ActionMarksPainter.wordLines(para, 'maka').length, 1);
      expect(ActionMarksPainter.selected(0.5, 1), closeTo(0.5, 1e-9));
    });
  });

  group('grounds', () {
    Future<Color> pixel(
      WidgetTester tester,
      GroundPattern p,
      double change,
      Offset at,
    ) async {
      final rgba = await _paint(
        tester,
        _GroundPainter(p, change),
        size: const Size(90, 160),
        ground: const Color(0xFF0B0B0F),
      );
      return _at(rgba, 90, at.dx.round(), at.dy.round());
    }

    testWidgets('given a bloom, then its corner is dark before it blooms '
        'and light once it has', (tester) async {
      final before = await pixel(
        tester,
        GroundPattern.bloom,
        0,
        const Offset(4, 4),
      );
      final after = await pixel(
        tester,
        GroundPattern.bloom,
        1,
        const Offset(4, 4),
      );
      expect(before.computeLuminance(), lessThan(0.05));
      expect(after.computeLuminance(), greaterThan(0.5));
    });

    testWidgets('given a sky and a frost, then each draws over its ground', (
      tester,
    ) async {
      for (final p in [GroundPattern.sky, GroundPattern.frost]) {
        final c = await pixel(tester, p, 0, const Offset(45, 80));
        expect(c.computeLuminance(), greaterThan(0.02), reason: p.key);
      }
    });
  });

  group('the storyboard', () {
    test('given the new actions, then the board says what each does and '
        'its page plays them', () {
      final b = boardOf(
        _scene('''
phone join-request
  select "MAKA" at 0.5s for 0.6s
  glow "Admin" at 1s for 0.8s
  part AppCard
    step in at 1.5s
    label "Asked" at 2s'''),
      );
      final said = b.shots.expand((s) => s.actions).join('\n');
      expect(said, contains('“MAKA” is selected'));
      expect(said, contains('A light fills Admin'));
      expect(said, contains('AppCard steps in over the screen'));
      expect(said, contains('A label on AppCard: “Asked”'));
      final page = boardPage(b, app: 'app');
      for (final k in ['select', 'redact', 'wave', 'timer', 'hover', 'glow']) {
        expect(page, contains("case '$k'"), reason: k);
      }
      expect(page, contains('function drawFigure'));
      expect(page, contains('function drawCallouts'));
    });
  });

  group('a phone\'s fade', () {
    test('given a phone rising in, then its opacity says how much of it '
        'shows, and its body stays a body (the stage fades the two '
        'together)', () {
      final s = _read('''
phone say-it
  rise in at 0s for 0.6s''');
      final early = evaluate(s, 0.05);
      expect(early.phone.opacity, lessThan(0.5));
      expect(early.body, 1);
    });
  });
}

class _GroundPainter extends CustomPainter {
  _GroundPainter(this.pattern, this.change);

  final GroundPattern pattern;
  final double change;

  @override
  void paint(Canvas canvas, Size size) => paintGround(
    canvas,
    size,
    3,
    GroundMotion(
      pattern: pattern,
      colours: const [Color(0xFFFFF6DC), Color(0xFFFFD97A), Color(0xFFF6F1E4)],
      light: false,
      change: change,
    ),
    const Color(0xFF0B0B0F),
    const Color(0xFF15151C),
  );

  @override
  bool shouldRepaint(_GroundPainter old) => true;
}
