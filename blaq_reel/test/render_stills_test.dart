import 'dart:io';

import 'package:blaq_reel/cli/board_command.dart';
import 'package:blaq_reel/src/shot/shot_app.dart' show ShotConfig;
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('render --stills', () {
    test('given the stills first, then the launch reads their moments and '
        'folder, and keeps unchanged ones', () {
      // Given what `render --stills` passes the app
      final config = ShotConfig.read(
        'app_reels/shots/film.reel',
        env: {
          'BLAQ_REEL_RENDER': '/app/app_reels/out/render/film',
          'BLAQ_REEL_STILLS_FIRST': 'auto:4:1.1s,4.95s',
          'BLAQ_REEL_STILLS_OUT': '/app/app_reels/out/stills/film',
          'BLAQ_REEL_STILLS_KEEP': '1',
        },
      );

      // Then the film still renders, with its stills drawn first
      expect(config.stills, isNull);
      expect(config.stillsFirst?.words, 'auto:4:1.1s,4.95s');
      expect(config.stillsOut, '/app/app_reels/out/stills/film');
      expect(config.keepStills, isTrue);
    });
  });

  group('the board\'s real frames', () {
    late Directory root;
    late File script;
    setUp(() {
      root = Directory.systemTemp.createTempSync('blaq_reel_real');
      script = File('${root.path}/app_reels/shots/film.reel')
        ..createSync(recursive: true)
        ..writeAsStringSync('film film\n');
      script.setLastModifiedSync(DateTime(2026, 1, 1));
    });
    tearDown(() => root.deleteSync(recursive: true));

    File touch(String path, DateTime at) => File('${root.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync('x')
      ..setLastModifiedSync(at);

    test('given a finished film newer than the draft, then the board plays '
        'the film', () {
      touch('app_reels/out/drafts/film/film.mp4', DateTime(2026, 1, 2));
      touch('app_reels/out/render/film/film.mp4', DateTime(2026, 1, 3));
      touch('app_reels/out/render/film/film.report.json', DateTime(2026, 1, 3));

      final real = realFrames(root.path, 'film', script);

      expect(real.draft, 'app_reels/out/render/film/film.mp4');
      expect(real.isFinal, isTrue);
    });

    test('given a render of the film running, then the board plays the '
        'draft, not the half-written film', () {
      touch('app_reels/out/drafts/film/film.mp4', DateTime(2026, 1, 2));
      touch('app_reels/out/render/film/film.mp4', DateTime(2026, 1, 3));
      touch('app_reels/out/render/film/film.report.json', DateTime(2026, 1, 3));
      touch('app_reels/out/render/film/render.pid', DateTime(2026, 1, 3));

      final real = realFrames(root.path, 'film', script);

      expect(real.draft, 'app_reels/out/drafts/film/film.mp4');
      expect(real.isFinal, isFalse);
    });

    test('given a film rendered before the script last changed, then it is '
        'left out', () {
      touch('app_reels/out/render/film/film.mp4', DateTime(2025, 12, 31));
      touch(
        'app_reels/out/render/film/film.report.json',
        DateTime(2025, 12, 31),
      );

      expect(realFrames(root.path, 'film', script).draft, isNull);
    });
  });
}
