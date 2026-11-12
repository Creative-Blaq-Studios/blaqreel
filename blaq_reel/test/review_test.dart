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
  });
}
