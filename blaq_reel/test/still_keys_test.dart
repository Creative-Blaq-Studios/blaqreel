import 'package:blaq_reel/src/doc/film.dart';
import 'package:blaq_reel/src/export/still_keys.dart';
import 'package:blaq_reel/src/export/timings.dart';
import 'package:flutter_test/flutter_test.dart';

// Three scenes of 7 s, 7 s and 7.4 s at 30 fps, a 0.6 s push and a 0.8 s
// crossfade: home on frames 0–209, tasks 192–401, stats 378–599.
const film = '''
film "keys"
  size 1080×1920
  fps 30
  ground #F3EEFB #DCD0F2
  music "app_reels/music/pad-21s.m4a"

  title "Count on it."
    shows from 0.6s to 6.2s
    at 0s y -380

  scene "home" 7s
    camera
      at 0s turn -24° tilt 10° distance 27 fov 35° aim x 0 aim y -0.2 ease cinematic
      at 7s turn 8° tilt 4° distance 23.5 fov 35° aim x 0 aim y -0.45

    phone home
      part FloatingActionButton
        kind button
        lift at 2.4s

  push left for 0.6s

  scene "tasks" 7s
    camera
      at 0s turn 18° tilt 8° distance 25 fov 35° aim x 0 aim y -0.3 ease cinematic

    phone tasks
      part Card #2
        kind card
        lift at 2s

  crossfade for 0.8s

  scene "stats" 7.4s
    camera
      at 0s turn -6° tilt 3° distance 22.5 fov 35° aim x 0 aim y -0.45 ease cinematic

    phone stats
      part StatCard #2
        kind card
        lift at 2.4s
''';

/// Frames showing each scene alone, and through each join.
const homeOnly = [0, 100, 191];
const pushJoin = [192, 200, 209];
const tasksOnly = [210, 300, 377];
const fadeJoin = [378, 390, 401];
const statsOnly = [402, 500, 599];
const all = [...homeOnly, ...pushJoin, ...tasksOnly, ...fadeJoin, ...statsOnly];

Map<int, String> keysOf(
  String script, {
  Map<String, Object?> launch = const {},
}) {
  final f = FilmDoc.fromScript(script);
  return {for (final n in all) n: stillKey(f, n, launch: launch)};
}

/// The frames whose keys differ between [a] and [b].
List<int> changed(String a, String b) {
  final x = keysOf(a), y = keysOf(b);
  return [
    for (final n in all)
      if (x[n] != y[n]) n,
  ];
}

void main() {
  group('still keys', () {
    test('the same script gives the same keys, and every frame its own', () {
      final a = keysOf(film), b = keysOf(film);
      expect(a, b);
      expect(a.values.toSet().length, all.length);
    });

    test('a change in one scene changes only the frames it shows on', () {
      final edited = film.replaceFirst('lift at 2s', 'lift at 2.5s');
      expect(changed(film, edited), [...pushJoin, ...tasksOnly, ...fadeJoin]);
    });

    test('notes, music, remarks and the export block change nothing', () {
      final edited = film
          .replaceFirst(
            'music "app_reels/music/pad-21s.m4a"',
            'music "app_reels/music/pad-21s.m4a"\n    fade in 0.5s',
          )
          .replaceFirst(
            '  scene "tasks" 7s\n',
            '  scene "tasks" 7s\n    // a remark\n    note "lift it higher"\n',
          )
          .replaceFirst(
            '  fps 30\n',
            '  fps 30\n  export\n    quality draft\n',
          );
      expect(FilmDoc.fromScript(edited).scenes[1].notes, hasLength(1));
      expect(changed(film, edited), isEmpty);
    });

    test('the film level changes every frame', () {
      expect(
        changed(film, film.replaceFirst('Count on it.', 'Count on us.')),
        all,
      );
      expect(changed(film, film.replaceFirst('#F3EEFB', '#FFFFFF')), all);
    });

    test('a join changes the scenes either side of it, not the others', () {
      // The same length, another kind: stats keeps its frames.
      final edited = film.replaceFirst(
        'push left for 0.6s',
        'crossfade for 0.6s',
      );
      expect(changed(film, edited), [
        ...homeOnly,
        ...pushJoin,
        ...tasksOnly,
        ...fadeJoin,
      ]);
    });

    test('a longer scene moves every later frame', () {
      final edited = film.replaceFirst('scene "home" 7s', 'scene "home" 7.5s');
      expect(changed(film, edited), all);
    });

    test('a different launch (another build) matches nothing', () {
      final a = keysOf(film, launch: {'build': 'one'});
      final b = keysOf(film, launch: {'build': 'two'});
      for (final n in all) {
        expect(a[n], isNot(b[n]));
      }
    });
  });

  group('the time line', () {
    test('names the command and the app stages that took time', () {
      final line = timingLine(
        {
          'check': const Duration(milliseconds: 400),
          'lock': Duration.zero,
          'launch': const Duration(milliseconds: 1600),
          'app': const Duration(milliseconds: 9000),
        },
        {
          'at': {
            'firstFrame': '2026-10-22T19:00:00.000',
            'done': '2026-10-22T19:00:07.000',
          },
          'ms': {'fonts': 20.0, 'warmUp': 4200.0, 'draw': 1500.5, 'png': 310},
        },
      );
      expect(
        line,
        'check 0.4 s · launch 1.6 s · warm-up 4.2 s · draw 1.5 s · '
        'PNGs 0.3 s · quit 0.4 s',
      );
    });

    test('Given the browser lane\'s timings, then Chrome\'s start and the '
        'page\'s load are named, not counted as the quit', () {
      // When
      final line = timingLine(
        {
          'launch': const Duration(milliseconds: 100),
          'app': const Duration(milliseconds: 20100),
        },
        {
          'at': {
            'firstFrame': '2026-12-02T22:00:00.000',
            'done': '2026-12-02T22:00:20.000',
          },
          'ms': {'chrome': 700.0, 'pageLoad': 3100.0, 'frames': 14600.0},
        },
      );

      // Then
      expect(line, 'launch 0.1 s · Chrome 0.7 s · page 3.1 s · frames 14.6 s');
    });

    test('without the app\'s timings, the command\'s alone', () {
      expect(
        timingLine({'check': const Duration(seconds: 2)}, null),
        'check 2.0 s',
      );
    });
  });
}
