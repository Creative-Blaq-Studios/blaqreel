import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/src/check.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _plan() =>
    jsonDecode(File('../docs/narration-plan.example.json').readAsStringSync())
        as Map<String, Object?>;

void main() {
  group('the actions of a plan', () {
    test('Given the Say it plan, when its actions are collected, then each '
        'has its kind, time, line, word and target in time order', () {
      // Given a narrated plan
      final plan = _plan();
      // When the check collects its actions
      final actions = checkActions(plan);
      // Then every plan action is there, in time order
      final planned = (plan['actions']! as List).length;
      expect(actions, hasLength(planned));
      expect(
        actions.map((a) => a.at).toList(),
        orderedEquals([...actions.map((a) => a.at)]..sort()),
      );
      // And the mic tap carries its word, its line and what it taps
      final tap = actions.firstWhere((a) => a.kind == 'tap');
      expect(tap.word, 'mic');
      expect(tap.line, isNotNull);
      expect(tap.say, contains('[mic]'));
      expect(tap.at, closeTo(4.46, 1e-3));
    });

    test('Given a part, a box and a screen, then each is described in '
        'words', () {
      expect(
        describeTarget({
          'part': {'type': 'AppBtn', 'text': 'Done · 3'},
        }),
        'AppBtn "Done · 3"',
      );
      expect(
        describeTarget({
          'part': {'label': 'Say it'},
        }),
        'label "Say it"',
      );
      expect(
        describeTarget({
          'box': [0.5, 0.25],
        }),
        'box [0.50, 0.25]',
      );
      expect(
        describeTarget({'kind': 'go', 'screen': 'wallet'}),
        'screen wallet',
      );
      expect(describeTarget({'kind': 'lift'}), isNull);
    });
  });

  group('the moments to take stills at', () {
    const frame = 1 / 30;
    CheckAction at(String kind, double t, {double? until}) =>
        CheckAction(kind, t, until: until);

    test('Given actions, then a still comes at each word time between a '
        'first frame and a last one', () {
      final moments = checkMoments(
        [at('focus', 4, until: 6), at('tap', 7.1), at('go', 7.44)],
        length: 20,
        frame: frame,
      );
      expect(moments.map((m) => m.name), [
        'first',
        'focus',
        'tap',
        'go',
        'last',
      ]);
      expect(moments.first.at, 0);
      expect(moments.last.at, closeTo(20 - frame, 1e-9));
    });

    test('Given actions at one word time, then they share a still named '
        'after them all', () {
      final moments = checkMoments(
        [at('tap', 7.1), at('focus', 7.12), at('lift', 12)],
        length: 20,
        frame: frame,
      );
      expect(moments.map((m) => m.name), [
        'first',
        'tap+focus',
        'lift',
        'last',
      ]);
      expect(moments[1].actions, hasLength(2));
      expect(moments[1].at, 7.1);
    });

    test('Given a tap, a focus, a go and a hear, then each is shot when its '
        'effect is in the picture', () {
      // A tap is made at its word
      expect(shotOffset(at('tap', 5)), 0);
      // A focus has closed in, a screen has arrived
      expect(shotOffset(at('focus', 5)), 0.7);
      expect(shotOffset(at('go', 5)), 0.7);
      // A focus that is over sooner is shot inside it
      expect(shotOffset(at('focus', 5, until: 5.4)), closeTo(0.32, 1e-9));
      // A heard line is shot when its words are said
      expect(shotOffset(at('hear', 9, until: 15)), closeTo(6.2, 1e-9));
    });

    test('Given an action at the very end, then its still is kept inside '
        'the video', () {
      final moments = checkMoments(
        [at('focus', 19.9)],
        length: 20,
        frame: frame,
      );
      expect(moments[1].shot, lessThan(20));
    });

    test('Given a moment, then its file is numbered, named and timed', () {
      final m = CheckMoment('tap', 12.43, 12.43, const []);
      expect(checkFileName(3, m), '03-tap-12.4s.png');
    });
  });

  group('the report', () {
    CheckReport report() => CheckReport(
      reel: 'explainer',
      format: 'wide',
      length: 59.1,
      stills: [
        const CheckStill(
          n: 0,
          file: '00-first-0.0s.png',
          name: 'first',
          at: 0,
          shot: 0,
        ),
        CheckStill(
          n: 1,
          file: '01-tap-7.1s.png',
          name: 'tap',
          at: 7.1,
          shot: 7.1,
          actions: const [
            CheckAction(
              'tap',
              7.1,
              line: 2,
              say: 'Tap the [mic],',
              word: 'mic',
              target: 'label "Say it"',
            ),
          ],
          findings: const [
            CheckFinding(
              CheckCode.tapNotFound,
              7.1,
              'tap on label "Say it": the part was not found on screen',
            ),
          ],
        ),
      ],
    );

    test('Given a report, when it is written and read, then nothing is '
        'lost', () {
      final back = CheckReport.parse(jsonEncode(report().toJson()));
      expect(back.reel, 'explainer');
      expect(back.stills, hasLength(2));
      expect(back.problems.single.code, CheckCode.tapNotFound);
      expect(back.stills[1].actions.single.word, 'mic');
    });

    test('Given a problem, then the summary names its time, line and word '
        'and the page lists it', () {
      final lines = checkSummary(report(), page: 'file:///x/index.html');
      expect(lines.first, startsWith('✗ explainer wide: 2 stills, 1 problem'));
      expect(lines[1], contains('7.1 s'));
      expect(lines[1], contains('line 3: "Tap the mic,", on "mic"'));
      final html = checkIndexHtml(report());
      expect(html, contains('<!doctype html>'));
      expect(html, contains('01-tap-7.1s.png'));
      expect(html, contains('<mark>mic</mark>'));
      expect(html, contains('tap-not-found'));
    });

    test('Given no problems, then the summary says so', () {
      final clean = CheckReport(
        reel: 'r',
        format: 'wide',
        length: 1,
        stills: const [],
      );
      expect(checkSummary(clean).single, '✓ r wide: 0 stills, no problems');
    });
  });
}
