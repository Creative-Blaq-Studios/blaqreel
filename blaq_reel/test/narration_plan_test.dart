import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';

import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Say it test run: the example spec, and the times a Kokoro take gave
/// it (from the example plan).
Map<String, Object?> _spec() =>
    jsonDecode(File('../docs/narration-spec.example.json').readAsStringSync())
        as Map<String, Object?>;

Map<String, Object?> _example() =>
    jsonDecode(File('../docs/narration-plan.example.json').readAsStringSync())
        as Map<String, Object?>;

Timing _take() {
  final plan = _example();
  return Timing(
    source: 'kokoro:af_heart',
    audio: 'app_reels/voice/say-it/take.wav',
    length: 27.3,
    matched: 61,
    words: [
      for (final l in (plan['lines']! as List).cast<Map<String, Object?>>())
        for (final (i, w)
            in (l['words']! as List).cast<Map<String, Object?>>().indexed)
          WordTime(
            '${w['w']}',
            (w['s']! as num).toDouble(),
            (w['e']! as num).toDouble(),
            l['i']! as int,
            i,
          ),
    ],
  );
}

List<Map<String, Object?>> _list(Map<String, Object?> plan, String key) =>
    (plan[key]! as List).cast<Map<String, Object?>>();

double _n(Object? x) => (x! as num).toDouble();

void main() {
  group('the plan', () {
    late Map<String, Object?> plan;
    setUp(() => plan = narrationPlan(_spec(), _take(), format: 'wide'));

    test('splits scenes on each go, and the end card on go "end"', () {
      // Given the Say it spec and its take
      // When it is planned
      final scenes = _list(plan, 'scenes');
      // Then a scene runs on each screen until the next go
      expect(scenes.map((s) => s['screen']), [
        'home',
        'say',
        'draft',
        'wallet',
        'end',
      ]);
      // And a go after a tap on the same anchor comes 0.34 s after it
      expect(_n(scenes[0]['e']), closeTo(4.54 - actionLead + goAfterTap, 1e-3));
      // And go "end" lands on its anchor, with the card to the end
      expect(_n(scenes[4]['s']), closeTo(25.169 - actionLead, 1e-3));
      expect(_n(scenes[4]['e']), _n(plan['length']));
      expect(scenes[4]['label'], 'End card');
      // (at least long enough for the card's line and address)
      expect(_n(plan['length']), closeTo(25.089 + endCardMin, 1e-3));
    });

    test('when a line cuts to its screen with its own via, then the scene '
        'arrives by it', () {
      // Given the second line asking, with a morph, for a screen nothing
      // brings it to
      final spec = _spec();
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      lines[1] = {...lines[1], 'screen': 'draft', 'via': 'morph'}..remove('do');
      lines[2] = {...lines[2], 'screen': 'draft'};
      // When it is planned
      final p = narrationPlan(spec, _take(), format: 'wide');
      // Then the cut to it carries the morph, and so does its scene
      final cut = _list(
        p,
        'actions',
      ).firstWhere((a) => a['kind'] == 'go' && a['implicit'] == true);
      expect(cut['via'], 'morph');
      final scene = _list(
        p,
        'scenes',
      ).firstWhere((s) => s['screen'] == 'draft');
      expect(scene['via'], 'morph');
    });

    test('fires every action 0.08 s before its first word', () {
      final actions = _list(plan, 'actions');
      final tap = actions.firstWhere((a) => a['anchor'] == 'mic');
      expect(tap['kind'], 'tap');
      expect(_n(tap['t']), closeTo(4.54 - 0.08, 1e-3));
      expect(tap['box'], [0.645, 0.954]);
      final type = actions.firstWhere((a) => a['kind'] == 'type');
      expect(_n(type['t']), closeTo(6.8 - 0.08, 1e-3));
      expect(type['into'], hasLength(4));
      // And the actions come in time order
      final times = [for (final a in actions) _n(a['t'])];
      expect(times, [...times]..sort());
      // And they match the prototype's plan
      final example = _list(_example(), 'actions');
      expect(actions.map((a) => a['kind']), example.map((a) => a['kind']));
      for (var i = 0; i < actions.length; i++) {
        expect(_n(actions[i]['t']), closeTo(_n(example[i]['t']), 1e-3));
      }
    });

    test('types each word as it is said, spreading the ones not said', () {
      final type = _list(
        plan,
        'actions',
      ).firstWhere((a) => a['kind'] == 'type');
      final words = (type['words']! as List).cast<Map<String, Object?>>();
      expect(words.map((w) => w['w']).join(' '), type['text']);
      // "spent" is said at 6.86 and "at" at 8.86: R760 sits between them
      final r760 = words.firstWhere((w) => w['w'] == 'R760');
      expect(_n(r760['t']), closeTo((6.86 + 8.86) / 2 - typedLead, 1e-3));
      final at = words.firstWhere((w) => w['w'] == 'at');
      expect(_n(at['t']), closeTo(8.86 - typedLead, 1e-3));
    });

    test('holds a focus until the next in its line, or the line end + 0.7 s, '
        'and a lift until it must come down before the next screen', () {
      final focus = [
        for (final a in _list(plan, 'actions'))
          if (a['kind'] == 'focus') a,
      ];
      expect(focus.map((f) => f['anchor']), ['amount', 'shop', 'wallet']);
      expect(_n(focus[0]['e']), _n(focus[1]['t']));
      expect(_n(focus[1]['e']), _n(focus[2]['t']));
      expect(_n(focus[2]['e']), closeTo(16.1 + focusHold, 1e-3));
      // And a lift lets go a second after its line, or in time to be down
      // as the next screen (here the end card) starts to arrive
      final lift = _list(
        plan,
        'actions',
      ).firstWhere((a) => a['kind'] == 'lift');
      final endCard = _n(_list(plan, 'scenes').last['s']);
      expect(
        _n(lift['e']),
        closeTo(math.min(24.06 + liftHold, endCard - liftLand), 1e-3),
      );
      expect(_n(lift['e']), lessThan(24.06 + liftHold));
    });

    test('merges speech across gaps under 0.6 s, and cues each screen', () {
      final speech = _list(plan, 'speech');
      final example = _list(_example(), 'speech');
      expect(speech, hasLength(example.length));
      for (var i = 0; i < speech.length; i++) {
        expect(_n(speech[i]['s']), closeTo(_n(example[i]['s']), 1e-3));
        expect(_n(speech[i]['e']), closeTo(_n(example[i]['e']), 1e-3));
      }
      final sfx = _list(plan, 'sfx');
      expect(sfx.map((s) => s['sound']), [
        'tap',
        'whoosh',
        'tap',
        'whoosh',
        'tap',
        'whoosh',
        'chime',
      ]);
    });

    test('bands the looks from the reel, the lines and the end card', () {
      final looks = _list(plan, 'looks');
      expect(looks.map((l) => l['look']), [
        'kinetic',
        'clean',
        'glass',
        'glow',
      ]);
      expect(looks.map((l) => l['part']), [
        'Hook',
        'Steps',
        'Payoff',
        'End card',
      ]);
      // A band starts as its first line comes on screen: 0.3 s before its
      // first word ("Tap", at 4.02)
      expect(_n(looks[1]['s']), closeTo(4.02 - lineLead, 1e-3));
    });

    test('keeps a line on screen until its last word has lit', () {
      final lines = _list(plan, 'lines');
      Map<String, Object?> show(int l) =>
          (lines[l]['show']! as Map).cast<String, Object?>();
      // "Tap the mic," ends as the next line starts: it stays until "mic,"
      // (said at 4.54) has lit, and the next line takes over then
      expect(_n(show(1)['e']), closeTo(4.54 + lineLinger, 1e-3));
      expect(_n(show(2)['s']), _n(show(1)['e']));
      // A line with room after it hands over 0.3 s before the next starts
      expect(_n(show(0)['e']), closeTo(4.02 - lineLead, 1e-3));
      // And the last one stays until the end card
      expect(_n(show(6)['e']), closeTo(25.089, 1e-3));
    });

    test('numbers chapters from where their lines start', () {
      final chapters = _list(plan, 'chapters');
      expect(chapters.map((c) => c['name']), [
        'Say it',
        'Check it',
        'Share it',
      ]);
      expect(_n(chapters[0]['t']), 0);
      expect(_n(chapters[1]['t']), closeTo(12.62 - 0.25, 1e-3));
    });

    test('labels scenes with the kit and names the reel', () {
      final p = narrationPlan(
        _spec(),
        _take(),
        name: 'say-it',
        labels: {'say': 'Say it'},
      );
      expect(p['reel'], 'say-it');
      expect(p['format'], 'vertical');
      expect(_list(p, 'scenes')[1]['label'], 'Say it');
      expect(_list(p, 'scenes')[0]['label'], 'Home');
    });
  });

  group('timing', () {
    test('a timing that no longer fits falls back to the estimate', () {
      // Given a spec whose first line changed after it was voiced
      final spec = _spec();
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      lines[0] = {...lines[0], 'say': 'Bought groceries again?'};
      // When it is planned with the old take
      final plan = narrationPlan(spec, _take());
      // Then the estimate is used, and the plan says the take is stale
      final timing = plan['timing']! as Map<String, Object?>;
      expect(timing['stale'], isTrue);
      expect(timing['source'], 'estimate');
      expect(_list(plan, 'lines')[0]['words'], hasLength(3));
    });

    test('no timing at all is the estimate, and not stale', () {
      final plan = narrationPlan(_spec(), null);
      final timing = plan['timing']! as Map<String, Object?>;
      expect(timing['stale'], isFalse);
      expect(timing['source'], 'estimate');
    });

    test('an intro moves the voice after it', () {
      final spec = {
        ..._spec(),
        'open': {'logo': 'mark', 'length': 2.0},
      };
      final plan = narrationPlan(spec, _take());
      expect(_n(plan['intro']), 2.0);
      expect(_n(_list(plan, 'lines')[0]['s']), closeTo(2.0, 1e-3));
      expect(_n(_list(plan, 'scenes')[0]['s']), closeTo(2.0, 1e-3));
      expect(_list(plan, 'looks').first['part'], 'Intro');
    });

    test(
      'a reel with no voice and a length reads at the speed that fits it',
      () {
        // Given the example read with no voice, at its own pace and fitted to
        // 40 s and to 26 s
        Map<String, Object?> read([num? length]) => {
          ..._spec(),
          'timing': 'read',
          'length': ?length,
        };
        final own = narrationPlan(read(), null);
        final long = narrationPlan(read(40), null);
        final short = narrationPlan(read(26), null);
        // Then each runs its length, and says the speed it read at
        expect(own['fit'], isNull);
        expect(_n(long['length']), closeTo(40, 0.3));
        expect(_n(short['length']), closeTo(26, 0.3));
        final slow = (long['fit']! as Map)['cps']! as num;
        final fast = (short['fit']! as Map)['cps']! as num;
        expect(slow, lessThan(fast));
      },
    );

    test('a lift waits, rises and stays up for its own times', () {
      // Given the example's first lift with its own delay and hold
      final spec = _spec();
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      final before = _list(narrationPlan(spec, null), 'actions');
      final lift = before.firstWhere((a) => a['kind'] == 'lift');
      final line = lines[lift['line']! as int];
      final d = (line['do']! as Map).cast<String, Object?>();
      final target = d[lift['anchor']]! as Map;
      d[lift['anchor']! as String] = {
        ...target.cast<String, Object?>(),
        'lift': {
          ...((target['lift'] is Map ? target['lift'] : {'box': target['lift']})
                  as Map)
              .cast<String, Object?>(),
          'delay': 0.5,
          'hold': 1.2,
          'rise': 0.8,
        },
      };
      // When it is planned
      final after = _list(
        narrationPlan(spec, null),
        'actions',
      ).firstWhere((a) => a['kind'] == 'lift');
      // Then it starts half a second after its word and is up 1.2 s
      expect(_n(after['t']), closeTo(_n(lift['t']) + 0.5, 1e-3));
      expect(_n(after['e']) - _n(after['t']), closeTo(1.2, 1e-3));
      expect(after['rise'], 0.8);
    });

    test('lists the intro\'s lines and logo with when each is on screen', () {
      // Given an intro of two lines and the mark, its logo held 3 s
      final spec = {
        ..._spec(),
        'open': {
          'logo': 'mark',
          'lines': ['Who paid?', 'Not again.'],
          'logoFor': 3,
        },
      };
      // When it is planned
      final plan = narrationPlan(spec, null);
      final intro = _n(plan['intro']);
      final parts = _list(plan, 'introParts');
      // Then its length makes room for the longer hold
      expect(intro, closeTo(2 * 1.4 + 3, 1e-9));
      // And the lines share the time before the logo, which holds 3 s
      expect(parts.map((p) => p['kind']), ['line', 'line', 'logo']);
      final logoAt = intro + 0.8 - 3;
      expect(_n(parts.last['s']), closeTo(logoAt, 1e-3));
      expect(_n(parts[0]['s']), closeTo(0.12, 1e-3));
      expect(_n(parts[1]['s']), closeTo(logoAt / 2 + 0.12, 1e-3));
      expect(_n(parts[1]['e']), closeTo(logoAt - 0.45, 1e-3));
      expect(parts.first['text'], 'Who paid?');
    });

    test('a line on a screen nothing brings cuts to it as it starts', () {
      final plan = narrationPlan({
        'lines': [
          {'screen': 'home', 'say': 'This is home.'},
          {'screen': 'wallet', 'say': 'And this is the wallet.'},
        ],
        'end': {'line': 'Bye.'},
      }, null);
      final scenes = _list(plan, 'scenes');
      expect(scenes.map((s) => s['screen']), ['home', 'wallet', 'end']);
      final line1 = _list(plan, 'lines')[1];
      expect(_n(scenes[1]['s']), closeTo(_n(line1['s']) - actionLead, 1e-3));
      // And with no go "end", the card follows the voice
      expect(_n(scenes[2]['s']), greaterThan(_n(line1['e'])));
      expect(
        _n(plan['length']),
        closeTo(_n(scenes[2]['s']) + endCardAfter, 1e-3),
      );
    });
  });

  group('captions', () {
    test('cues hold at most two rows of 42, break at full stops, and never '
        'overlap', () {
      final script = NarrationScript.fromSpec(_spec())!;
      final cues = captionCues(script, _take());
      expect(cues.first.text, 'Paid for the groceries again?');
      expect(cues.first.end.inMilliseconds, 1870);
      for (final c in cues) {
        final rows = c.text.split('\n');
        expect(rows.length, lessThanOrEqualTo(2));
        expect(rows.every((r) => r.length <= 42), isTrue);
      }
      for (var i = 1; i < cues.length; i++) {
        expect(cues[i].start, greaterThanOrEqualTo(cues[i - 1].end));
      }
      // And an offset moves them onto the video's clock
      final later = captionCues(script, _take(), offset: 2);
      expect(later.first.start, cues.first.start + const Duration(seconds: 2));
    });

    test('write as SubRip and WebVTT', () {
      final script = NarrationScript.fromSpec(_spec())!;
      final cues = captionCues(script, _take());
      final srt = captionsSrt(cues);
      expect(srt, startsWith('1\n00:00:00,000 --> 00:00:01,870\n'));
      expect(captionsVtt(cues), startsWith('WEBVTT\n'));
    });
  });

  group('outputs', () {
    test('the voice script gives windows, screens, capitals and pauses', () {
      // Given the Say it script and its estimate
      final script = NarrationScript.fromSpec(_spec())!;
      final target = estimateTiming(script);
      // When the voice script is written
      final text = voiceScript(
        script,
        target,
        title: 'SAY IT · a Khumio walkthrough',
      );
      // Then it heads with the pace, length and tone
      expect(
        text,
        startsWith('SAY IT · a Khumio walkthrough · voice script\n'),
      );
      expect(text, contains('Pace 150 words a minute'));
      expect(text, contains('Tone: warm, unhurried, like showing a friend.'));
      // And each line has its window and screen, anchors in capitals
      expect(text, contains('01  0:00.4–'));
      expect(text, contains('HOME'));
      expect(text, contains('Tap the MIC,'));
      expect(text, contains('on “mic” → tap, go'));
      expect(text, contains('Khumio WRITES IT DOWN: the AMOUNT'));
      // And a long anchor is left as written, its cue shortened
      expect(text, contains('I spent seven hundred'));
      expect(text, contains('“I spent seven hundred …” → type'));
      expect(text, contains('pause 0.3 s'));
    });

    test('the TTS text marks holds for the voice tool', () {
      final script = NarrationScript.fromSpec(_spec())!;
      final eleven = ttsText(script);
      expect(
        eleven.split('\n').first,
        "Paid for the groceries again? Don't type it in. "
        '<break time="0.3s" />',
      );
      expect(eleven.split('\n')[1], 'Tap the mic,');
      expect(ttsText(script, tags: true), contains('[short pause]'));
      expect(ttsText(script, provider: 'kokoro'), isNot(contains('<break')));
    });
  });
}
