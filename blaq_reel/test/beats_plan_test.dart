import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'beats_synth.dart';
import 'narrated_test.dart'
    show exampleSpec, exampleTake, narratedConfig, narratedKit;

double _n(Object? x) => (x! as num).toDouble();

List<Map<String, Object?>> _list(Map<String, Object?> plan, String key) =>
    (plan[key]! as List).cast<Map<String, Object?>>();

/// The Say it example, with [beats] and [music] set, planned with [grid]'s
/// beats handed over (or none).
Map<String, Object?> _plan({
  Object? beats,
  Object? music,
  BeatGrid? grid,
  Map<String, Object?>? spec,
}) {
  var s = {...(spec ?? exampleSpec()), 'beats': ?beats, 'music': ?music};
  if (grid != null) s = withBeatGrid(s, grid);
  return narrationPlan(s, exampleTake(), format: 'wide');
}

/// A grid that falls near the example's screen changes (4.80, 13.34, 19.88
/// and 25.089 s) and its look changes (3.72 and 20.66 s, as their lines come
/// on screen), none exactly on
/// them.
BeatGrid _nearGrid() => const BeatGrid(
  bpm: 100,
  confidence: 0.9,
  barConfidence: 0.9,
  length: 40,
  beats: [0.5, 3.75, 4.74, 6, 13.42, 14, 19.8, 20.7, 24, 25.16, 26, 27],
  downbeats: [4.74, 25.16],
);

void main() {
  group('Given a narrated plan and the music\'s beats', () {
    late Map<String, Object?> baseline;

    setUp(() => baseline = _plan());

    test('when beats is not asked for, then the plan is as it was', () {
      // Given the grid handed over but no beats key
      final plan = _plan(grid: _nearGrid());
      // Then nothing differs
      expect(plan, baseline);
      expect(plan.containsKey('beats'), isFalse);
    });

    test('when beats is asked for with no grid, then the plan is as it '
        'was', () {
      expect(_plan(beats: true), baseline);
    });

    test('when screen changes are near a beat, then each moves onto it and '
        'says so', () {
      // Given beats within 0.12 s of three of the four screen changes
      final plan = _plan(beats: true, grid: _nearGrid());
      final gos = _list(plan, 'actions').where((a) => a['kind'] == 'go');
      final times = {for (final g in gos) g['anchor']: _n(g['t'])};
      // Then each tapped change lands on its beat
      expect(times['mic'], 4.74);
      expect(times['writes it down'], 13.42);
      expect(times['save'], 19.8);
      // And the one before its word does not move after it (the beat at
      // 25.16 is past the word at 25.169 less 0.02 s)
      expect(times['Spend, say it, done.'], 25.089);
      // And a moved change carries where it was and which beat it is
      final mic = gos.firstWhere((g) => g['anchor'] == 'mic');
      expect(mic['beat'], {'was': 4.8, 'n': 3, 'bar': true});
      expect(
        gos.firstWhere((g) => g['anchor'] == 'Spend, say it, done.'),
        isNot(contains('beat')),
      );
      // And the scenes and their sounds follow the changes
      final scenes = _list(plan, 'scenes');
      expect(scenes.map((s) => _n(s['s'])), [0, 4.74, 13.42, 19.8, 25.089]);
      expect(scenes[1]['beat'], mic['beat']);
      expect(scenes[0], isNot(contains('beat')));
      final whooshes = _list(plan, 'sfx').where((f) => f['sound'] == 'whoosh');
      expect(whooshes.map((f) => _n(f['t'])), [4.74, 13.42, 19.8]);
      expect(whooshes.every((f) => f.containsKey('beat')), isTrue);
    });

    test('when it snaps, then no word, tap, focus or lift moves', () {
      final plan = _plan(beats: true, grid: _nearGrid());
      expect(_list(plan, 'lines'), baseline['lines']);
      expect(_list(plan, 'captions'), baseline['captions']);
      expect(plan['speech'], baseline['speech']);
      for (final kind in ['tap', 'type', 'focus', 'lift']) {
        expect(
          _list(plan, 'actions').where((a) => a['kind'] == kind),
          _list(baseline, 'actions').where((a) => a['kind'] == kind),
          reason: kind,
        );
      }
    });

    test('when the looks change near a beat, then they change on it', () {
      final plan = _plan(beats: true, grid: _nearGrid());
      final looks = _list(plan, 'looks');
      // Given 3.72 and 20.66 in the plan as it was
      expect(_list(baseline, 'looks').map((l) => _n(l['s'])), [
        0,
        3.72,
        20.66,
        25.089,
      ]);
      // Then they are the beats at 3.75 and 20.7
      expect(looks.map((l) => _n(l['s'])), [0, 3.75, 20.7, 25.089]);
      expect(looks[1]['beat'], {'was': 3.72, 'n': 2, 'bar': false});
      expect(looks[0], isNot(contains('beat')));
      expect(_n(looks[0]['e']), 3.75);
    });

    test('when the tolerance is small, then only what is within it moves', () {
      // Given 0.05 s: the looks are 0.03 and 0.04 s from their beats, the
      // screen changes 0.06 s or more
      final plan = _plan(beats: {'within': 0.05}, grid: _nearGrid());
      final gos = _list(plan, 'actions').where((a) => a['kind'] == 'go');
      expect(gos.map((g) => _n(g['t'])), [4.8, 13.34, 19.88, 25.089]);
      expect(_list(plan, 'looks').map((l) => _n(l['s'])), [
        0,
        3.75,
        20.7,
        25.089,
      ]);
    });

    test('when snapping to bars, then only a bar start will do', () {
      final plan = _plan(beats: {'snap': 'bar'}, grid: _nearGrid());
      final gos = _list(plan, 'actions').where((a) => a['kind'] == 'go');
      // Given bars at 4.74 and 25.16 only
      expect(gos.map((g) => _n(g['t'])), [4.74, 13.34, 19.88, 25.089]);
    });

    test('when a screen change follows a tap, then it stays after the '
        'press', () {
      // Given a beat 0.1 s before the change at 13.34, which is 0.24 s
      // after its tap
      const grid = BeatGrid(
        bpm: 100,
        confidence: 0.9,
        beats: [13.24],
        downbeats: [13.24],
        length: 40,
      );
      final plan = _plan(beats: true, grid: grid);
      final go = _list(
        plan,
        'actions',
      ).firstWhere((a) => a['kind'] == 'go' && a['anchor'] == 'writes it down');
      // Then it does not go: the press (13.0 s) needs 0.25 s to be seen
      expect(_n(go['t']), 13.34);
    });

    test('when a line cuts to its screen, then the cut stays before the '
        'line\'s first word', () {
      // Given the second line asking for a screen nothing brings it to
      final spec = exampleSpec();
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      lines[1] = {...lines[1], 'screen': 'draft'}..remove('do');
      lines[2] = {...lines[2], 'screen': 'draft'};
      final base = _plan(spec: spec);
      final cut = _list(
        base,
        'actions',
      ).firstWhere((a) => a['kind'] == 'go' && a['implicit'] == true);
      final firstWord = _n(
        ((_list(base, 'lines')[_n(cut['line']).toInt()]['words']! as List).first
            as Map)['s'],
      );
      // When the beats are 0.1 s either side of the cut
      final earlier = BeatGrid(
        bpm: 100,
        confidence: 0.9,
        beats: [_n(cut['t']) - 0.1, firstWord + 0.04],
        downbeats: const [],
        length: 40,
      );
      final plan = _plan(beats: true, grid: earlier, spec: spec);
      final moved = _list(
        plan,
        'actions',
      ).firstWhere((a) => a['kind'] == 'go' && a['implicit'] == true);
      // Then it moves earlier, onto the beat before the word, not later
      expect(_n(moved['t']), closeTo(_n(cut['t']) - 0.1, 1e-6));
      expect(_n(moved['t']), lessThan(firstWord));
    });

    test('when the end card follows the voice on its own, then it arrives on '
        'a beat', () {
      // Given an ending with no go: the card comes after the last line
      final spec = exampleSpec();
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      lines[6] = {...lines[6], 'screen': 'wallet'}..remove('do');
      final base = _plan(spec: spec);
      final at = _n(_list(base, 'scenes').last['s']);
      // When there is a beat 0.07 s after it
      final grid = BeatGrid(
        bpm: 100,
        confidence: 0.9,
        beats: [at + 0.07, at + 0.6],
        downbeats: const [],
        length: 60,
      );
      final plan = _plan(beats: true, grid: grid, spec: spec);
      // Then the end card, its chime and the length follow the beat
      final end = _list(plan, 'scenes').last;
      expect(_n(end['s']), closeTo(at + 0.07, 1e-3));
      expect(end['beat'], isNotNull);
      expect(_n(plan['length']), closeTo(_n(base['length']) + 0.07, 1e-3));
      expect(
        _list(plan, 'sfx').lastWhere((f) => f['sound'] == 'chime')['beat'],
        isNotNull,
      );
    });

    test('whatever the phase of the beats, no action leaves its word or its '
        'tap, and nothing moves more than the tolerance', () {
      // Given a beat every 0.4 s at many phases
      var moves = 0;
      for (var phase = 0.0; phase < 0.4; phase += 0.037) {
        final grid = regularGrid(150, 40, first: phase);
        final plan = _plan(beats: true, grid: grid);
        final actions = _list(plan, 'actions');
        final was = _list(baseline, 'actions');
        expect(actions.length, was.length);
        for (final a in actions) {
          final before = was.firstWhere(
            (b) =>
                b['kind'] == a['kind'] &&
                b['line'] == a['line'] &&
                b['anchor'] == a['anchor'],
          );
          final moved = _n(a['t']) - _n(before['t']);
          // Then nothing but a screen change moves
          if (a['kind'] != 'go') {
            expect(moved, 0, reason: '${a['kind']} at phase $phase');
            continue;
          }
          expect(moved.abs(), lessThanOrEqualTo(narratedWithin + 1e-9));
          if (moved == 0) continue;
          moves++;
          // And a moved change is on a beat
          expect(
            grid.beats.any((b) => (b - _n(a['t'])).abs() < 1e-3),
            isTrue,
            reason: 'go at ${a['t']} at phase $phase',
          );
          final line = _list(plan, 'lines')[a['line']! as int];
          final label = a['anchor'];
          final tap = actions.where(
            (t) =>
                t['kind'] == 'tap' &&
                t['line'] == a['line'] &&
                t['anchor'] == label,
          );
          if (tap.isNotEmpty) {
            // After a press has landed
            expect(
              _n(a['t']),
              greaterThanOrEqualTo(_n(tap.first['t']) + 0.25 - 1e-9),
            );
          } else {
            // Before its word
            final word = _list({
              'a': line['anchors'],
            }, 'a').firstWhere((x) => x['label'] == label)['s'];
            expect(_n(a['t']), lessThan(_n(word)));
          }
        }
        // And the scenes still run in order
        final starts = [for (final s in _list(plan, 'scenes')) _n(s['s'])];
        expect([...starts]..sort(), starts);
      }
      // And it did move screen changes, else this proves nothing
      expect(moves, greaterThan(8));
    });
  });

  group('Given music that starts so a bar lands on the end card', () {
    test('when endOnBeat is set, then the music starts that far in', () {
      // Given bars every 2 s from 0.1 s, and an end card at 25.089 s
      final grid = regularGrid(120, 80, first: 0.1);
      final plan = _plan(music: {'endOnBeat': true}, grid: grid);
      final beats = plan['beats']! as Map<String, Object?>;
      // Then the first bar at or after it is 26.1 s: the music starts
      // 1.011 s in, and a bar starts as the card arrives
      expect(_n(beats['offset']), closeTo(1.011, 1e-3));
      expect(beats['endOnBeat'], isTrue);
      expect(beats['snap'], isNull);
      expect(
        grid
            .shifted(_n(beats['offset']))
            .downbeats
            .any((b) => (b - 25.089).abs() < 1e-3),
        isTrue,
      );
      // And nothing is snapped
      expect(_list(plan, 'actions'), _list(_plan(), 'actions'));
    });

    test('when it is set with beats, then the end card stays where the '
        'voice put it and the rest snaps to the shifted beats', () {
      final grid = regularGrid(120, 80, first: 0.1);
      final plan = _plan(beats: true, music: {'endOnBeat': true}, grid: grid);
      final offset = _n((plan['beats']! as Map)['offset']);
      final end = _list(plan, 'scenes').last;
      expect(_n(end['s']), 25.089);
      expect(end, isNot(contains('beat')));
      // Every moved change is on a beat of the shifted grid
      final shifted = grid.shifted(offset);
      for (final g in _list(plan, 'actions').where((a) => a['kind'] == 'go')) {
        if (!g.containsKey('beat')) continue;
        expect(shifted.beats.any((b) => (b - _n(g['t'])).abs() < 1e-3), isTrue);
      }
    });

    test('when the music has no later bar, then it is left and says so', () {
      final grid = regularGrid(120, 20, first: 0.1);
      final plan = _plan(music: {'endOnBeat': true}, grid: grid);
      final beats = plan['beats']! as Map<String, Object?>;
      expect(beats['offset'], 0);
      expect((beats['notes']! as List).join(' '), contains('no bar start'));
    });

    test('when the bars are a guess, then it says the bar may not be the '
        'one heard', () {
      final grid = regularGrid(120, 80, first: 0.1, barConfidence: 0.1);
      final plan = _plan(music: {'endOnBeat': true}, grid: grid);
      expect(
        ((plan['beats']! as Map)['notes']! as List).join(' '),
        contains('a guess'),
      );
    });

    test('when offset is "auto", then a bar starts on the first screen '
        'change', () {
      // Given the first change at 4.8 s, and bars from 0.1 s every 2 s
      final grid = regularGrid(120, 80, first: 0.1);
      final plan = _plan(music: {'offset': 'auto'}, grid: grid);
      // Then the first bar at or after it is 6.1 s: 1.3 s in
      expect(_n((plan['beats']! as Map)['offset']), closeTo(1.3, 1e-3));
    });
  });

  group('Given a narrated reel built with music and its beats', () {
    test('when endOnBeat is set, then the music starts at the plan\'s '
        'offset', () {
      // Given the Say it reel, bars every 2 s from 0.1 s, a bed to play
      final grid = regularGrid(120, 80, first: 0.1);
      final reel = NarratedReel(
        spec: withBeatGrid({
          ...exampleSpec(),
          'music': {'endOnBeat': true},
        }, grid),
        kit: narratedKit(TextEditingController()),
        brand: Brand.from(narratedConfig),
        format: Format.wide,
        timing: exampleTake(),
        music: const Music('bed.mp3', gain: -8),
      ).build('say-it');
      // Then the bed starts 1.011 s in and keeps its level
      final music = reel.soundtrack.music!;
      expect(music.offset.inMicroseconds / 1e6, closeTo(1.011, 1e-3));
      expect(music.gain, -8);
      expect(music.path, 'bed.mp3');
    });

    test('when the spec does not sync, then the music is as given', () {
      final reel = NarratedReel(
        spec: exampleSpec(),
        kit: narratedKit(TextEditingController()),
        brand: Brand.from(narratedConfig),
        format: Format.wide,
        timing: exampleTake(),
        music: const Music('bed.mp3', offset: Duration(seconds: 3)),
      ).build('say-it');
      expect(reel.soundtrack.music!.offset, const Duration(seconds: 3));
    });
  });
}
