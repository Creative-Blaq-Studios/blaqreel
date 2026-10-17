import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// A plan with just what delivering reads: `length`, `chapters`, `lines`
/// and `actions`.
Map<String, Object?> _plan({
  double length = 60,
  List<(double, String)> chapters = const [],
  List<Map<String, Object?>> actions = const [],
  int lines = 4,
}) => {
  'length': length,
  'chapters': [
    for (final (i, c) in chapters.indexed)
      {'t': c.$1, 'n': i + 1, 'name': c.$2},
  ],
  'lines': [
    for (var i = 0; i < lines; i++)
      {'i': i, 's': i * 10.0 + 2, 'e': i * 10.0 + 8},
  ],
  'actions': actions,
};

Map<String, Object?> _act(String kind, double t, int line, {double? e}) => {
  't': t,
  'kind': kind,
  'line': line,
  'anchor': 'x',
  'e': ?e,
};

void main() {
  group('chapter times', () {
    test('Given seconds, then they read as YouTube reads them', () {
      expect(chapterTime(0), '0:00');
      expect(chapterTime(5), '0:05');
      expect(chapterTime(65), '1:05');
      expect(chapterTime(600), '10:00');
      expect(chapterTime(3723), '1:02:03');
    });

    test('Given a fraction of a second, then it is rounded', () {
      expect(chapterTime(12.4), '0:12');
      expect(chapterTime(12.6), '0:13');
      expect(chapterTime(-3), '0:00');
    });

    test('Given chapters, then each is a line, time first', () {
      expect(
        chaptersText(const [
          Chapter(0, 'Say it'),
          Chapter(12.4, 'Check it'),
          Chapter(71, 'Share it'),
        ]),
        '0:00 Say it\n0:12 Check it\n1:11 Share it\n',
      );
    });
  });

  group('the chapters in a plan', () {
    test(
      'Given a plan, then its chapters come in order, the first at 0:00',
      () {
        // The first line starts at 0.4 s after an intro: the chapter is
        // still the video's first.
        final c = chaptersOf(
          _plan(chapters: [(30.5, 'Two'), (3.2, 'One'), (50, 'Three')]),
        );
        expect(
          [for (final x in c) (x.t, x.name)],
          [(0.0, 'One'), (30.5, 'Two'), (50.0, 'Three')],
        );
      },
    );

    test('Given chapters with no name or past the end, then they go', () {
      final c = chaptersOf(
        _plan(
          length: 40,
          chapters: [(0, 'One'), (10, '  '), (20, 'Two'), (45, 'Late')],
        ),
      );
      expect([for (final x in c) x.name], ['One', 'Two']);
    });

    test('Given no chapters, then there are none', () {
      expect(chaptersOf(_plan()), isEmpty);
    });
  });

  group('chapters from a script', () {
    Map<String, Object?> spec() =>
        jsonDecode(
              File('../docs/narration-spec.example.json').readAsStringSync(),
            )
            as Map<String, Object?>;

    test('Given a script with an intro, then the chapters move with the voice '
        'and the first is still at 0:00', () {
      // Given the Say it example, planned with no voice (the estimate)
      final plain = narrationPlan(spec(), null);
      // When the same script has a 2.6 s intro before the voice
      final withIntro = narrationPlan({...spec(), 'open': 'mark'}, null);
      final a = chaptersOf(plain), b = chaptersOf(withIntro);
      // Then it has the same chapters, the later ones 2.6 s on
      expect([for (final c in b) c.name], [for (final c in a) c.name]);
      expect(a.map((c) => c.name), ['Say it', 'Check it', 'Share it']);
      for (var i = 1; i < a.length; i++) {
        expect(b[i].t - a[i].t, closeTo(2.6, 1e-6));
      }
      // And the list still starts at the start of the video
      expect((a.first.t, b.first.t), (0, 0));
      expect(chaptersText(b), startsWith('0:00 Say it\n'));
    });
  });

  group('the YouTube rules', () {
    List<Chapter> at(List<double> starts) => [
      for (final (i, t) in starts.indexed) Chapter(t, 'Part ${i + 1}'),
    ];

    test('Given three chapters of ten seconds or more, then they do', () {
      expect(youtubeChaptersProblem(at([0, 12, 25]), 40), isNull);
      // Exactly ten seconds is enough, and so is the last to the end.
      expect(youtubeChaptersProblem(at([0, 10, 20]), 30), isNull);
    });

    test('Given none, then it says no line has one', () {
      expect(youtubeChaptersProblem(const [], 40), contains('"chapter"'));
    });

    test('Given fewer than three, then it says how many there are', () {
      expect(
        youtubeChaptersProblem(at([0, 20]), 40),
        'YouTube needs at least 3 chapters, and there are 2',
      );
      expect(
        youtubeChaptersProblem(at([0]), 40),
        'YouTube needs at least 3 chapters, and there is 1',
      );
    });

    test('Given a chapter under ten seconds, then it names it', () {
      expect(
        youtubeChaptersProblem(at([0, 8, 30]), 50),
        'the chapter "Part 1" is 8 s long, and YouTube needs each to be at '
        'least 10 s',
      );
      // The last chapter counts to the end of the video.
      expect(
        youtubeChaptersProblem(at([0, 12, 25]), 33.9),
        contains('"Part 3" is 8 s long'),
      );
    });

    test('Given times that round, then the rule is on what is written', () {
      // 0:00, 0:10 (9.6 rounds up), 0:20: ten seconds each as listed.
      expect(youtubeChaptersProblem(at([0, 9.6, 20.2]), 31), isNull);
      // 9.4 rounds down to 0:09: nine seconds as listed.
      expect(
        youtubeChaptersProblem(at([0, 9.4, 20]), 31),
        contains('"Part 1" is 9 s long'),
      );
    });
  });

  group('the metadata file', () {
    test(
      'Given chapters, then each runs to the next and the last to the end',
      () {
        expect(
          chaptersFfmetadata(const [
            Chapter(0, 'Say it'),
            Chapter(12.4, 'Check it'),
          ], 27.3),
          ';FFMETADATA1\n'
          '[CHAPTER]\nTIMEBASE=1/1000\nSTART=0\nEND=12400\ntitle=Say it\n'
          '[CHAPTER]\nTIMEBASE=1/1000\nSTART=12400\nEND=27300\n'
          'title=Check it\n',
        );
      },
    );

    test('Given names with the characters the format uses, then they are '
        'escaped', () {
      final text = chaptersFfmetadata(const [
        Chapter(0, r'A=B; C#D \ E'),
        Chapter(5, 'Two'),
      ], 10);
      expect(text, contains(r'title=A\=B\; C\#D \\ E'));
    });
  });

  group('the poster image', () {
    test('Given a number, then it is that time', () {
      final p = pickThumbnail(12.4, length: 40)!;
      expect((p.at, p.title), (12.4, null));
      expect(pickThumbnail('7', length: 40)!.at, 7);
    });

    test('Given at and a title, then both are kept', () {
      final p = pickThumbnail({
        'at': 12.4,
        'title': ' Say it, done ',
      }, length: 40)!;
      expect((p.at, p.title), (12.4, 'Say it, done'));
    });

    test('Given a title alone, then the frame is the default', () {
      final p = pickThumbnail({'title': 'Hello'}, length: 50)!;
      expect((p.at, p.title), (20.0, 'Hello'));
    });

    test('Given a line, then it is when its first action has landed', () {
      // Line 3 (counted from 1) is index 2: a tap at 21.0, a focus at 23.
      final plan = _plan(
        actions: [
          _act('focus', 5, 0, e: 9),
          _act('tap', 21, 2),
          _act('focus', 23, 2, e: 26),
        ],
      );
      final p = pickThumbnail(
        {'line': 3, 'title': 'T'},
        plan: plan,
        length: 60,
      )!;
      expect(p.at, closeTo(21.25, 1e-9));
      expect((p.title, p.how), ('T', 'line 3'));
    });

    test('Given a line whose action is a focus, then it has closed in', () {
      final plan = _plan(actions: [_act('focus', 12, 1, e: 16)]);
      expect(
        pickThumbnail({'line': 2}, plan: plan, length: 60)!.at,
        closeTo(12.6, 1e-9),
      );
    });

    test('Given a line with no action, then it is the middle of the line', () {
      // Line 4 runs from 32 to 38.
      expect(pickThumbnail({'line': 4}, plan: _plan(), length: 60)!.at, 35);
    });

    test('Given a screen change the line caused, then it is not an action', () {
      final plan = _plan(
        actions: [
          {..._act('go', 10, 1), 'implicit': true},
        ],
      );
      expect(pickThumbnail({'line': 2}, plan: plan, length: 60)!.at, 15);
    });

    test('Given nothing, then it is the first focus or lift, just after it '
        'starts', () {
      final plan = _plan(
        actions: [
          _act('tap', 3, 0),
          _act('lift', 14, 1, e: 20),
          _act('focus', 30, 2, e: 34),
        ],
      );
      final p = pickThumbnail(null, plan: plan, length: 60)!;
      expect(p.at, closeTo(14.6, 1e-9));
      expect(p.how, 'first lift');
    });

    test('Given a focus that lets go at once, then it stays inside it', () {
      final plan = _plan(actions: [_act('focus', 14, 0, e: 14.3)]);
      expect(
        pickThumbnail(null, plan: plan, length: 60)!.at,
        closeTo(14.25, 1e-9),
      );
    });

    test('Given no focus or lift, or no plan, then it is 40% in', () {
      final plan = _plan(actions: [_act('tap', 3, 0)]);
      expect(pickThumbnail(null, plan: plan, length: 50)!.at, 20);
      expect(pickThumbnail(null, length: 30)!.at, 12);
    });

    test('Given false, then there is no poster image', () {
      expect(pickThumbnail(false, length: 30), isNull);
    });

    test('Given a time outside the video, then it says so', () {
      expect(
        () => pickThumbnail(99, length: 30),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('outside the video'),
          ),
        ),
      );
      expect(() => pickThumbnail(-1, length: 30), throwsFormatException);
    });

    test('Given a line that does not exist, both keys, a line with no '
        'narration, or nonsense, then it says what is wrong', () {
      String why(Object? key, {Map<String, Object?>? plan}) {
        try {
          pickThumbnail(key, plan: plan, length: 60);
        } on FormatException catch (e) {
          return e.message;
        }
        return '';
      }

      final plan = _plan();
      expect(why({'line': 9}, plan: plan), contains('no line 9'));
      expect(why({'line': 0}, plan: plan), contains('no line 0'));
      expect(why({'line': 1, 'at': 3}, plan: plan), contains('not both'));
      expect(why({'line': 1}), contains('narrated'));
      expect(why('soon'), contains('not a time'));
      expect(why({'when': 3}), contains('give a time'));
    });

    test('Given a format, then the size is YouTube\'s for 16:9 and its own '
        'otherwise', () {
      expect(thumbnailSize(1920, 1080), (1280, 720));
      expect(thumbnailSize(3840, 2160), (1280, 720));
      expect(thumbnailSize(1080, 1920), (1080, 1920));
      expect(thumbnailSize(1080, 1080), (1080, 1080));
      expect(thumbnailSize(1080, 1350), (1080, 1350));
    });
  });

  group('a loop\'s span', () {
    test('Given from-to in seconds, then it reads', () {
      expect(parseLoopSpan('4.5-9.2'), const LoopSpan(4.5, 9.2));
      expect(parseLoopSpan(' 4.5 - 9.2 '), const LoopSpan(4.5, 9.2));
      expect(parseLoopSpan('4.5s–9.2s'), const LoopSpan(4.5, 9.2));
      expect(parseLoopSpan('10-14'), const LoopSpan(10, 14));
    });

    test('Given minutes and seconds, then they read', () {
      expect(parseLoopSpan('0:04.5-0:09'), const LoopSpan(4.5, 9));
      expect(parseLoopSpan('1:02-1:08'), const LoopSpan(62, 68));
    });

    test('Given a spec\'s from and to, then they read', () {
      expect(parseLoopSpan({'from': 4.5, 'to': 9.2}), const LoopSpan(4.5, 9.2));
      expect(parseLoopSpan({'from': '3', 'to': 7}), const LoopSpan(3, 7));
    });

    String why(Object? v, {double? length}) {
      try {
        parseLoopSpan(v, length: length);
      } on FormatException catch (e) {
        return e.message;
      }
      return '';
    }

    test('Given text that is not a span, then it shows how to write one', () {
      expect(why('soon'), contains('like 4.5-9.2'));
      expect(why('4.5'), contains('like 4.5-9.2'));
      expect(why('a-b'), contains('like 4.5-9.2'));
      expect(why({'from': 3}), contains('"from" and "to"'));
    });

    test('Given a span that ends before it starts, then it says so', () {
      expect(why('9.2-4.5'), contains('ends before it starts'));
      expect(why('5-5'), contains('ends before it starts'));
    });

    test('Given a span under a second, then it is too short', () {
      expect(why('4-4.9'), contains('too short'));
      expect(parseLoopSpan('4-5'), const LoopSpan(4, 5));
    });

    test('Given the video\'s length, then the span must be inside it', () {
      expect(why('20-30', length: 25), contains('past the end'));
      expect(why('20-25', length: 25), isEmpty);
      // Without a length (a flag checked before rendering), it is allowed.
      expect(why('20-3000'), isEmpty);
    });
  });

  group('a loop\'s frames', () {
    test('Given 5 s at 20 fps, then 100 are drawn and 6 are blended', () {
      final f = LoopFrames.of(const LoopSpan(4.5, 9.5), 20);
      expect((f.total, f.fade, f.length), (100, 6, 94));
    });

    test('Given a frame, then it is taken at its moment in the span', () {
      final f = LoopFrames.of(const LoopSpan(4.5, 9.5), 20);
      expect(f.timeOf(0), 4.5);
      expect(f.timeOf(20), closeTo(5.5, 1e-9));
      expect(f.timeOf(99), closeTo(9.45, 1e-9));
    });

    test('Given the last frames, then they land on the first slots', () {
      final f = LoopFrames.of(const LoopSpan(0, 5), 20);
      expect(f.slot(0), 0);
      expect(f.slot(93), 93);
      // Frames 94..99 are the blended ones: slots 0..5.
      expect([for (var k = 94; k < 100; k++) f.slot(k)], [0, 1, 2, 3, 4, 5]);
    });

    test('Given the blend, then the head grows from nothing to nearly all', () {
      final f = LoopFrames.of(const LoopSpan(0, 5), 20);
      final w = [for (var j = 0; j < f.fade; j++) f.headWeight(j)];
      expect(w.first, 0);
      expect(w.last, lessThan(1));
      expect(w, orderedEquals([...w]..sort()));
      // The first frame after the blend is the head, alone.
      expect(f.slot(f.fade), f.fade);
    });

    test('Given the shortest loop, then the blend is a third at most', () {
      final f = LoopFrames.of(const LoopSpan(2, 3), 20);
      expect((f.total, f.fade, f.length), (20, 6, 14));
      final g = LoopFrames.of(const LoopSpan(2, 3), 5);
      expect(g.fade, lessThanOrEqualTo(g.total ~/ 3));
    });

    test('Given a format, then the long side is the width asked for, '
        'rounded to even', () {
      expect(loopSize(1920, 1080, 800), (800, 450));
      expect(loopSize(1080, 1920, 800), (450, 800));
      expect(loopSize(1080, 1080, 800), (800, 800));
      expect(loopSize(1080, 1350, 800), (640, 800));
      expect(loopSize(1920, 1080, 801), (802, 450));
    });
  });

  group('what a render is asked to deliver', () {
    test('Given nothing, then chapters and the poster image are made and the '
        'loop is the spec\'s', () {
      const o = DeliverOptions();
      expect((o.chapters, o.thumbnail, o.loop), (true, true, null));
      expect(o.toDefines(), isEmpty);
    });

    test('Given choices, then they travel as defines and come back', () {
      const o = DeliverOptions(
        chapters: false,
        thumbnail: false,
        loop: '4.5-9.2',
        loopWidth: 640,
        loopFps: 15,
      );
      expect(o.toDefines(), {
        'BLAQ_REEL_CHAPTERS': 'off',
        'BLAQ_REEL_THUMBNAIL': 'off',
        'BLAQ_REEL_LOOP': '4.5-9.2',
        'BLAQ_REEL_LOOP_WIDTH': '640',
        'BLAQ_REEL_LOOP_FPS': '15',
      });
      final back = DeliverOptions.fromDefines(
        chapters: 'off',
        thumbnail: 'off',
        loop: '4.5-9.2',
        loopWidth: 640,
        loopFps: 15,
      );
      expect(back.toJob(), o.toJob());
    });

    test('Given defines left empty, then the defaults hold', () {
      final o = DeliverOptions.fromDefines();
      expect(o.toJob(), const DeliverOptions().toJob());
      expect((o.loopWidth, o.loopFps), (800, 20));
    });

    test('Given a job for the worker, then it reads back', () {
      final job = const DeliverOptions(loop: 'off', thumbnail: false).toJob();
      final o = DeliverOptions.fromJob(job);
      expect((o.chapters, o.thumbnail, o.loop), (true, false, 'off'));
      // A job from before these existed has none of the keys.
      expect(DeliverOptions.fromJob({}).chapters, isTrue);
    });

    test('Given the studio\'s query, then 0 turns a checkbox off', () {
      final o = DeliverOptions.fromQuery({
        'chapters': '0',
        'thumbnail': '1',
        'loop': '2-6',
        'loopWidth': '600',
      });
      expect(
        (o.chapters, o.thumbnail, o.loop, o.loopWidth),
        (false, true, '2-6', 600),
      );
      expect(DeliverOptions.fromQuery({}).loop, isNull);
    });

    test('Given a span, a width or a rate that cannot work, then it fails '
        'saying which', () {
      String why(DeliverOptions o, {double? length}) {
        try {
          o.validate(length: length);
        } on FormatException catch (e) {
          return e.message;
        }
        return '';
      }

      expect(why(const DeliverOptions(loop: 'off')), isEmpty);
      expect(why(const DeliverOptions(loop: '3-7'), length: 30), isEmpty);
      expect(why(const DeliverOptions(loop: '7-3')), contains('loop'));
      expect(
        why(const DeliverOptions(loop: '3-70'), length: 30),
        contains('past the end'),
      );
      expect(why(const DeliverOptions(loopWidth: 50)), contains('loop width'));
      expect(why(const DeliverOptions(loopFps: 120)), contains('frame rate'));
    });
  });

  group('file names', () {
    test('Given a final, then everything beside it shares its name', () {
      expect(videoStem('out/promo-wide.mp4'), 'out/promo-wide');
      expect(chaptersPath('out/promo-wide.mp4'), 'out/promo-wide.chapters.txt');
      expect(thumbnailPath('out/promo-wide.mp4'), 'out/promo-wide.jpg');
      expect(loopPath('out/promo-wide.mp4', 'gif'), 'out/promo-wide-loop.gif');
    });

    test('Given a dot in a folder or a name, then only the extension goes', () {
      expect(videoStem('v1.2/my.reel-wide.mp4'), 'v1.2/my.reel-wide');
    });

    test('Given a 4K final, then the loop is the one the HD final has', () {
      expect(
        loopPath('out/promo-wide-4k.mp4', 'mp4'),
        'out/promo-wide-loop.mp4',
      );
      expect(thumbnailPath('out/promo-wide-4k.mp4'), 'out/promo-wide-4k.jpg');
    });
  });
}
