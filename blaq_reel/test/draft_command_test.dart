import 'dart:io';

import 'package:blaq_reel/cli/cli.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory app;

  setUp(() {
    app = Directory.systemTemp.createTempSync('blaq_reel_draft_cli');
    File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
    Directory('${app.path}/app_reels/specs').createSync(recursive: true);
    File('${app.path}/app_reels/reel.yaml').writeAsStringSync('format: wide\n');
  });

  tearDown(() => app.deleteSync(recursive: true));

  group('the draft command', () {
    test('Given the draft command and a reel that exists, when run without '
        '--force, then it exits 1 and leaves the reel alone', () async {
      final file = File('${app.path}/app_reels/specs/story.json')
        ..createSync(recursive: true)
        ..writeAsStringSync('{"keep": true}');
      final was = Directory.current;
      Directory.current = app;
      try {
        expect(await runCli(['draft', 'story', 'Show', 'a', 'purchase']), 1);
        expect(await runCli(['draft', 'story']), 64);
        expect(await runCli(['draft', 'story', 'x', '--length', 'long']), 64);
        expect(await runCli(['draft', 'story', 'x', '--from', 'nope']), 1);
      } finally {
        Directory.current = was;
      }
      expect(file.readAsStringSync(), '{"keep": true}');
    });
  });
}
