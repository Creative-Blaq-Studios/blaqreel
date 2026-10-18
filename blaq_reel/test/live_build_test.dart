import 'dart:io';

import 'package:blaq_reel/cli/live_build.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory app;
  setUp(() {
    app = Directory.systemTemp.createTempSync('blaq_reel_live');
    File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
    Directory('${app.path}/app_reels').createSync();
    File('${app.path}/app_reels/host.dart').writeAsStringSync('// host\n');
    File('${app.path}/app_reels/reel.yaml').writeAsStringSync('format: wide\n');
  });
  tearDown(() => app.deleteSync(recursive: true));

  test('Given an app with the web platform, a host and a kit, when the live '
      'preview is prepared, then app_reels/live.dart runs them', () {
    Directory('${app.path}/web').createSync();
    File('${app.path}/app_reels/kit.dart').writeAsStringSync('// kit\n');
    expect(LiveBuild(Project(app)).prepare(), isNull);
    final entry = File('${app.path}/app_reels/live.dart').readAsStringSync();
    expect(entry, contains("import 'package:blaq_reel/live.dart';"));
    expect(entry, contains('blaqReelLive(host: host, kit: kit)'));
  });

  test('Given an app with no kit, then the entry runs the host alone', () {
    Directory('${app.path}/web').createSync();
    expect(LiveBuild(Project(app)).prepare(), isNull);
    final entry = File('${app.path}/app_reels/live.dart').readAsStringSync();
    expect(entry, contains('blaqReelLive(host: host)'));
    expect(entry, isNot(contains("import 'kit.dart';")));
  });

  test('Given an entry the app already has, then it is kept as it is', () {
    Directory('${app.path}/web').createSync();
    File('${app.path}/app_reels/live.dart').writeAsStringSync('// mine\n');
    expect(LiveBuild(Project(app)).prepare(), isNull);
    expect(
      File('${app.path}/app_reels/live.dart').readAsStringSync(),
      '// mine\n',
    );
  });

  test('Given an app with no web platform, then the live preview says how '
      'to add it, and writes nothing', () {
    final why = LiveBuild(Project(app)).prepare();
    expect(why, contains('flutter create --platforms web .'));
    expect(File('${app.path}/app_reels/live.dart').existsSync(), isFalse);
  });

  test('Given a build in progress or done, then the editor is told its state '
      'and the app folder the preview reads from', () {
    final json = LiveBuild(Project(app)).toJson();
    expect(json['state'], 'off');
    expect(json['root'], app.path);
  });
}
