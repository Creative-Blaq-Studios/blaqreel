// The check a person's machine gets before anything is installed:
// check-machine.sh at the repository's root, plain shell, read-only.
@TestOn('mac-os || linux')
library;

import 'dart:io';

import 'package:blaq_reel/cli/setup_check.dart' show setupSizes;
import 'package:flutter_test/flutter_test.dart';

final _script = File('../check-machine.sh');

/// The value the script gives [name] (`CLT_DL=852`).
int _sized(String text, String name) =>
    int.parse(RegExp('\\b$name=(\\d+)').firstMatch(text)!.group(1)!);

/// Runs the script with only the system's own tools and [bin] on the path.
Future<ProcessResult> _run(Directory bin, List<String> args) => Process.run(
  'sh',
  [_script.path, ...args],
  environment: {
    'PATH': '${bin.path}:/usr/bin:/bin:/usr/sbin:/sbin',
    'HOME': Platform.environment['HOME']!,
  },
  includeParentEnvironment: false,
);

void main() {
  late Directory bin;
  setUp(() => bin = Directory.systemTemp.createTempSync('check_machine'));
  tearDown(() => bin.deleteSync(recursive: true));

  void stub(String name, String body) {
    final f = File('${bin.path}/$name')
      ..writeAsStringSync('#!/bin/sh\n$body\n');
    Process.runSync('chmod', ['+x', f.path]);
  }

  test('given the script and setup, then their sizes agree, so the plan '
      'before Flutter and setup after it say the same', () {
    final text = _script.readAsStringSync();
    expect(_sized(text, 'CLT_DL'), setupSizes.commandLineTools.download);
    expect(_sized(text, 'CLT_DISK'), setupSizes.commandLineTools.disk);
    expect(_sized(text, 'FLUTTER_DL'), setupSizes.flutter.download);
    expect(_sized(text, 'FLUTTER_DISK'), setupSizes.flutter.disk);
    expect(_sized(text, 'FFMPEG_BREW_DL'), setupSizes.ffmpegBrew.download);
    expect(_sized(text, 'FFMPEG_BREW_DISK'), setupSizes.ffmpegBrew.disk);
    expect(_sized(text, 'FFMPEG_APT_DL'), setupSizes.ffmpegApt.download);
    expect(_sized(text, 'FFMPEG_APT_DISK'), setupSizes.ffmpegApt.disk);
    expect(_sized(text, 'FONTS_APT_DL'), setupSizes.fontsApt.download);
  });

  test('given a Flutter older than 3.47 and no FFmpeg, then both are in the '
      'plan with their commands and a total at the speed given, nothing is '
      'installed, and it exits 2', () async {
    stub('flutter', 'echo "Flutter 3.40.1 • channel stable"');
    final r = await _run(bin, ['--speed', '50']);
    final out = '${r.stdout}';
    expect(r.exitCode, 2, reason: out);
    expect(out, contains('✗ Flutter 3.47 or newer (found 3.40.1)'));
    expect(out, contains('Flutter 3.47.2: 2.3 GB download'));
    expect(out, contains('flutter_infra_release/releases/stable/'));
    expect(out, contains('FFmpeg with libx264'));
    expect(out, contains('at 50 Mbit/s'));
    expect(out, contains('Nothing has been installed'));
    expect(out, isNot(contains('git version')));
  });

  test('given Flutter 3.47 and FFmpeg with libx264, then nothing required is '
      'missing and it exits 0', () async {
    stub('flutter', 'echo "Flutter 3.47.2 • channel stable"');
    stub('ffmpeg', 'echo " V....D libx264  H.264"');
    final r = await _run(bin, ['--offline']);
    final out = '${r.stdout}';
    if (Platform.isMacOS &&
        Process.runSync('xcode-select', ['-p']).exitCode != 0) {
      return; // A Mac without the command line tools needs them first.
    }
    expect(r.exitCode, 0, reason: out);
    expect(out, contains('Nothing to install'));
    expect(out, contains('Speed: not measured'));
  });
}
