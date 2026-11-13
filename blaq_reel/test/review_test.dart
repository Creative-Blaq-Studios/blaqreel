import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/review_command.dart';
import 'package:blaq_reel/src/board/board.dart';
import 'package:blaq_reel/src/review/review_page.dart';
import 'package:flutter_test/flutter_test.dart';

const _film = '''
film "promo"
  size 1080×1920
  fps 30
  ground #F4F1EA #E4DED2

  scene "say-it" 10s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone say-it

  crossfade for 1s

  scene "receipt" 6s
    camera
      at 0s turn 0° tilt 0° distance 23
    phone receipt
''';

/// The page's data, as the script on it reads it.
Map<String, Object?> _data(String page) {
  final m = RegExp(r'const D = (\{.*?\});\n').firstMatch(page)!;
  return jsonDecode(m.group(1)!) as Map<String, Object?>;
}

/// [samples] as mono 16-bit little-endian bytes.
List<int> _pcm(List<int> samples) => [
  for (final s in samples) ...[s & 0xFF, (s >> 8) & 0xFF],
];

void main() {
  group('the waveform', () {
    test('given one loud stretch among quiet ones, then its peak is 1 and '
        'the others are their share of it', () {
      final peaks = waveformPeaks(
        _pcm([100, -200, 0, 0, 16000, -32000, 800, 0]),
        count: 4,
      );

      expect(peaks, [200 / 32000, 0, 1, 800 / 32000]);
    });

    test('given silence or no samples, then there is no waveform', () {
      expect(waveformPeaks(_pcm([0, 0, 0, 0]), count: 2), isEmpty);
      expect(waveformPeaks(const []), isEmpty);
    });
  });

  group('the scenes on the timeline', () {
    test('given scenes starting at 0 s and 9 s in a 15 s film, then each '
        'ends where the next starts and the last at the film\'s end', () {
      final scenes = reviewScenes(['a', 'b'], [0, 9], 15);

      expect(scenes, [
        (name: 'a', from: 0.0, to: 9.0),
        (name: 'b', from: 9.0, to: 15.0),
      ]);
    });
  });

  group('the page', () {
    test('given a draft, then it plays it and keeps notes under the app '
        'and the film', () {
      final page = reviewPage(
        film: 'promo',
        app: 'Khumio',
        duration: 15,
        width: 1080,
        height: 1920,
        scenes: reviewScenes(['say-it', 'receipt'], [0, 9], 15),
        video: '../../../app_reels/out/drafts/promo/promo.mp4',
        version: 42,
        made: '12 Nov, 14:03',
      );
      final d = _data(page);

      expect(d['video'], '../../../app_reels/out/drafts/promo/promo.mp4');
      expect(d['isFinal'], false);
      expect(d['version'], '42');
      expect((d['scenes']! as List).length, 2);
      expect(page, contains("'blaqreel.review.' + D.app + '.' + D.film"));
      expect(page, contains('<title>Promo review</title>'));
    });

    test('given a draft, then the player has a mute button, a volume '
        'slider and a full-screen button, each with a key', () {
      final page = reviewPage(
        film: 'promo',
        app: 'Khumio',
        duration: 15,
        width: 1080,
        height: 1920,
        scenes: reviewScenes(['say-it', 'receipt'], [0, 9], 15),
        video: 'promo.mp4',
      );

      expect(page, contains('id="mute"'));
      expect(page, contains('id="vol" min="0" max="1"'));
      expect(page, contains('id="full"'));
      expect(page, contains("e.key === 'm'"));
      expect(page, contains("e.key === 'f'"));
    });

    test('given a draft, then the stage offers 16:9, 9:16, 4:5 and 1:1, and '
        'the tools to comment on the frame and to clip a stretch', () {
      final page = reviewPage(
        film: 'promo',
        app: 'Khumio',
        duration: 15,
        width: 1080,
        height: 1920,
        scenes: reviewScenes(['say-it', 'receipt'], [0, 9], 15),
        video: 'promo.mp4',
        shapes: {'1:1': 'promo-1x1.mp4'},
        strip: {'src': 'promo.strip.jpg', 'count': 15, 'cols': 10},
        script: 'app_reels/shots/promo.reel',
      );
      final d = _data(page);

      expect(
        page,
        contains(
          "[['16:9', 16, 9], ['9:16', 9, 16], ['4:5', 4, 5], ['1:1', 1, 1]]",
        ),
      );
      expect(page, contains('id="tPin"'));
      expect(page, contains('id="tClip"'));
      expect(page, contains("e.key === 'c'"));
      expect(page, contains("e.key === 'r'"));
      expect(d['shapes'], {'1:1': 'promo-1x1.mp4'});
      expect((d['strip']! as Map)['count'], 15);
      expect(d['script'], 'app_reels/shots/promo.reel');
    });

    test('given words that would close the script, then the data cannot '
        'end it early', () {
      final page = reviewPage(
        film: 'promo',
        app: 'App',
        duration: 5,
        width: 1920,
        height: 1080,
        scenes: [(name: '</script><b>', from: 0, to: 5)],
      );

      expect(page, isNot(contains('</script><b>')));
      expect(
        ((_data(page)['scenes']! as List).single as Map)['name'],
        '</script><b>',
      );
    });
  });

  group('the check', () {
    test('given a problem in a scene\'s first shot, then its line names the '
        'stretch of the clock and the scene, not a shot number', () {
      final board = boardOf(_film);
      final shot = board.shots.indexWhere((s) => s.sceneName == 'receipt');

      final line = problemLine(
        board,
        BoardProblem('The phone is out of the frame.', shot: shot),
      );

      expect(
        line,
        matches(
          RegExp(
            r'^fix · 0:\d\d\.\d–0:\d\d\.\d \(receipt, from its start\): '
            r'The phone is out of the frame\.$',
          ),
        ),
      );
    });
  });

  group('writing the page', () {
    late Directory root;
    late File script;
    setUp(() {
      root = Directory.systemTemp.createTempSync('review_test');
      File('${root.path}/pubspec.yaml').writeAsStringSync('name: khumio\n');
      script = File('${root.path}/app_reels/shots/promo.reel')
        ..createSync(recursive: true)
        ..writeAsStringSync(_film);
      script.setLastModifiedSync(DateTime(2026, 11, 12, 10));
    });
    tearDown(() => root.deleteSync(recursive: true));

    File draft() => File('${root.path}/app_reels/out/drafts/promo/promo.mp4')
      ..createSync(recursive: true)
      ..writeAsStringSync('not a real video');

    test('given a draft newer than the script, then the page plays it from '
        'app_reels/out/review/ and says when it was rendered', () async {
      draft().setLastModifiedSync(DateTime(2026, 11, 12, 14, 3));

      final w = await writeReview(
        root.path,
        script,
        boardOf(script.readAsStringSync()),
      );
      final d = _data(w.page.readAsStringSync());

      expect(w.page.path, '${root.path}/app_reels/out/review/promo.html');
      expect(d['video'], '../../../app_reels/out/drafts/promo/promo.mp4');
      expect(d['made'], '12 Nov, 14:03');
      expect(d['app'], 'Khumio');
      expect(d['fps'], 15);
      expect(d['peaks'], isEmpty);
    });

    test('given a draft older than the script, then the page has no video '
        'and names the command that draws one', () async {
      draft().setLastModifiedSync(DateTime(2026, 11, 12, 9));

      final w = await writeReview(
        root.path,
        script,
        boardOf(script.readAsStringSync()),
      );
      final d = _data(w.page.readAsStringSync());

      expect(w.video, isNull);
      expect(d['video'], isNull);
      expect(
        d['command'],
        'dart run blaq_reel render app_reels/shots/promo.reel --draft',
      );
    });

    test('given an export of the film newer than the script and one older, '
        'then only the newer plays in its shape', () async {
      draft().setLastModifiedSync(DateTime(2026, 11, 12, 14));
      File export(String tag) =>
          File('${root.path}/app_reels/out/export/promo/promo-$tag.mp4')
            ..createSync(recursive: true)
            ..writeAsStringSync('not a real video');
      export('1x1').setLastModifiedSync(DateTime(2026, 11, 12, 15));
      export('16x9').setLastModifiedSync(DateTime(2026, 11, 12, 9));

      final w = await writeReview(
        root.path,
        script,
        boardOf(script.readAsStringSync()),
      );
      final d = _data(w.page.readAsStringSync());

      expect(d['shapes'], {
        '1:1': '../../../app_reels/out/export/promo/promo-1x1.mp4',
      });
      expect(d['script'], 'app_reels/shots/promo.reel');
      expect(d['strip'], isNull, reason: 'FFmpeg cannot read a fake video');
    });

    group('with FFmpeg', () {
      final ffmpeg = Process.runSync('which', ['ffmpeg']).exitCode == 0;

      /// A real three-second draft of the film, small.
      Future<void> realDraft() async {
        final f = draft()..deleteSync();
        await Process.run('ffmpeg', [
          '-v',
          'error',
          '-y',
          '-f',
          'lavfi',
          '-i',
          'testsrc=size=108x192:rate=15:duration=16',
          f.path,
        ]);
        f.setLastModifiedSync(DateTime(2026, 11, 12, 14));
      }

      test('given a real draft, then the page has a strip of its frames, '
          'one a second, beside it', () async {
        await realDraft();

        final w = await writeReview(
          root.path,
          script,
          boardOf(script.readAsStringSync()),
        );
        final strip = _data(w.page.readAsStringSync())['strip']! as Map;

        expect(strip['count'], 15, reason: 'the film runs 15 s');
        expect(strip['cols'], 10);
        expect(strip['h'], 160);
        expect(strip['w'], 90);
        expect(strip['src'], startsWith('promo.strip.jpg?v='));
        expect(
          File(
            '${root.path}/app_reels/out/review/promo.strip.jpg',
          ).existsSync(),
          isTrue,
        );
      }, skip: ffmpeg ? false : 'no FFmpeg');

      test('given notes copied from the page, then each moment is drawn '
          'from the draft, a stretch as three frames side by side', () async {
        await realDraft();
        final notes = File('${root.path}/notes.txt')
          ..writeAsStringSync(
            '1. 0:02.0 (say-it, 2.0 s in), on the frame at x 50% y 20%: '
            'Too small.\n'
            '2. 0:10.0–0:12.0 (receipt, 1.0 s in to receipt, 3.0 s in): '
            'Drags.\n',
          );

        final code = await drawNotes(
          root.path,
          script,
          boardOf(script.readAsStringSync()),
          notes.path,
        );
        final dir = '${root.path}/app_reels/out/review/promo-notes';

        expect(code, 0);
        expect(File('$dir/1.png').existsSync(), isTrue);
        expect(File('$dir/2.png').existsSync(), isTrue);
        expect(
          File('$dir/2.png').lengthSync(),
          greaterThan(File('$dir/1.png').lengthSync()),
        );
      }, skip: ffmpeg ? false : 'no FFmpeg');
    });
  });

  group('notes copied from the page', () {
    test('given a note at a moment, one on a spot, one in a box and one on '
        'a stretch, then each is read with its place and words', () {
      final notes = reviewNotesOf('''
Notes on the draft of promo.reel (rendered 13 Nov, 05:28):
1. 0:04.5 (say-it, 4.5 s in): Hold this longer.
2. 0:15.5 (receipt, 4.3 s in), on the frame at x 50% y 12%: Cut off here.
3. 1:01.2 (receipt, 4.3 s in), a box on the frame from x 10% y 30% to x 60% y 42%: Too small.
4. 0:40.0–0:45.8 (receipt, 0.9 s in to receipt, 6.7 s in): Drags.
- The whole film: slower.
To see each moment as it was marked, save these notes to a file and run: …
''');

      expect(notes.map((n) => n.n), [1, 2, 3, 4]);
      expect(notes[0].from, 4.5);
      expect(notes[0].x, isNull);
      expect(notes[0].text, 'Hold this longer.');
      expect((notes[1].x, notes[1].y, notes[1].x2), (0.5, 0.12, null));
      expect(notes[1].text, 'Cut off here.');
      expect(notes[2].from, 61.2);
      expect(
        (notes[2].x, notes[2].y, notes[2].x2, notes[2].y2),
        (0.1, 0.3, 0.6, 0.42),
      );
      expect(notes[2].text, 'Too small.');
      expect((notes[3].from, notes[3].to), (40.0, 45.8));
      expect(notes[3].text, 'Drags.');
    });
  });

  group('copying the notes', () {
    test('given a page served over plain http, then Copy notes copies the '
        'older way, and the box it falls back to closes', () {
      final page = reviewPage(
        film: 'promo',
        app: 'Khumio',
        duration: 15,
        width: 1080,
        height: 1920,
        scenes: const [],
        video: 'promo.mp4',
      );

      expect(page, contains("document.execCommand('copy')"));
      expect(page, contains('id="copybox" hidden role="dialog"'));
      expect(page, contains('id="copyx" aria-label="Close"'));
      expect(page, contains('id="copyclose"'));
      expect(page, contains("if (e.key === 'Escape')"));
    });
  });

  group('notes about the whole film', () {
    test('given the box under the notes, then Enter adds each note to the '
        'list, and Copy notes takes in words still typed in either box', () {
      final page = reviewPage(
        film: 'promo',
        app: 'Khumio',
        duration: 15,
        width: 1080,
        height: 1920,
        scenes: const [],
        video: 'promo.mp4',
      );

      expect(page, contains('<form class="whole" id="wholeform"'));
      expect(
        page,
        contains(
          "if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) "
          '{ e.preventDefault(); addWhole(); }',
        ),
      );
      expect(page, contains('  addSay();\n  addWhole();\n'));
      expect(
        page,
        contains('lines.push(`- The whole film: \${oneLine(w.text)}`)'),
      );
    });
  });
}
