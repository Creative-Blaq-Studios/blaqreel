import 'dart:io';

import 'package:blaq_reel/cli/clips.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/clips.dart';
import 'package:flutter_test/flutter_test.dart';

bool _has(String exe) {
  try {
    return Process.runSync(exe, ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// A video that is still for 1.5 s, moves for 1.5 s, and is still for 2 s:
/// a grey card, the test pattern, then a held frame.
Future<void> _video(String path) async {
  final r = await Process.run('ffmpeg', [
    '-hide_banner',
    '-y',
    '-f',
    'lavfi',
    '-i',
    'color=c=gray:s=120x260:r=30:d=1.5',
    '-f',
    'lavfi',
    '-i',
    'testsrc2=s=120x260:r=30:d=1.5',
    '-f',
    'lavfi',
    '-i',
    'color=c=navy:s=120x260:r=30:d=2',
    '-filter_complex',
    '[0:v][1:v][2:v]concat=n=3:v=1:a=0',
    '-c:v',
    'libx264',
    '-pix_fmt',
    'yuv420p',
    path,
  ]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
}

void main() {
  final skip = _has('ffmpeg') ? null : 'FFmpeg is not installed';

  test(
    'the stills of a generated video are found and its dead time cut',
    () async {
      // Given a recording by hand: still, moving, still
      final dir = Directory.systemTemp.createTempSync('blaq_clip_ff');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/raw.mp4';
      await _video(path);
      final probe = await probeVideo('ffmpeg', path);
      expect(probe.length, closeTo(5, 0.05));
      expect(probe.size, [120, 260]);
      // When its stills are found and it is trimmed
      final still = await detectStills('ffmpeg', path, probe.length);
      final cut = clipTrim(length: probe.length, still: still);
      // Then it starts just before it moves and ends just after it settles
      expect(still.first.s, 0);
      expect(still.first.e, closeTo(1.5, 0.1));
      expect(still.last.s, closeTo(3.0, 0.1));
      expect(cut.from, closeTo(1.2, 0.1));
      expect(cut.to, closeTo(3.5, 0.1));
    },
    skip: skip,
  );

  test(
    'a recording held to when it stopped, cut, framed and recorded',
    () async {
      // Given an app with a recording made by hand that stopped 1 s after
      // its last frame (a simulator writes no frames while nothing changes)
      final root = Directory.systemTemp.createTempSync('blaq_clip_imp');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/pubspec.yaml').writeAsStringSync('name: x\n');
      File('${root.path}/app_reels/reel.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('out: app_reels/out\nffmpeg: ffmpeg\n');
      Directory('${root.path}/app_reels/clips').createSync();
      await _video('${root.path}/app_reels/clips/sheet.mp4');
      // When it is imported
      final result = await importClip(
        Project(root),
        'app_reels/clips/sheet.mp4',
        stopped: 6,
      );
      // Then the clip runs from just before the movement to just after it
      // settles, at 30 frames a second, with its frames and record
      final m = result.manifest;
      expect(m.source, 'file');
      expect(m.trim.from, closeTo(1.2, 0.1));
      expect(m.trim.to, closeTo(3.5, 0.1));
      expect(m.fps, clipFps);
      expect(m.frames, closeTo((m.trim.to - m.trim.from) * 30, 2));
      expect(m.size, [120, 260]);
      final out = '${root.path}/app_reels/out';
      final clip = findClip(
        root: root.path,
        out: out,
        settings: {'file': 'app_reels/clips/sheet.mp4'},
      );
      expect(clip.frames, m.frames);
      expect(File('${clip.dir}/${clipFrameName(0)}').existsSync(), isTrue);
      expect(File(clipVideo(out, 'sheet')).existsSync(), isTrue);
      // And its list says so
      final list = clipList(Project(root));
      expect(list.single['name'], 'sheet');
      expect(list.single['source'], 'file');
      expect(list.single['recorded'], isTrue);
    },
    skip: skip,
  );

  test('a still end is held to when the recording stopped', () async {
    final dir = Directory.systemTemp.createTempSync('blaq_clip_pad');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = '${dir.path}/raw.mp4';
    await _video(path);
    final still = await detectStills('ffmpeg', path, 8, pad: 3);
    expect(still.last.e, 8);
    expect(steadyFilter(0), 'fps=30');
    expect(
      steadyFilter(3),
      contains('tpad=stop_mode=clone:stop_duration=3.000'),
    );
  }, skip: skip);

  group('Given a recording with the device\'s own status bar', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('blaq_band'));
    tearDown(() => dir.deleteSync(recursive: true));

    Future<String> frame(String name, String draw) async {
      final path = '${dir.path}/$name.mp4';
      final r = await Process.run('ffmpeg', [
        '-hide_banner',
        '-y',
        '-f',
        'lavfi',
        '-i',
        'color=c=0xF3EFE8:s=400x900:r=30:d=0.2,$draw',
        '-c:v',
        'libx264',
        '-pix_fmt',
        'yuv420p',
        path,
      ]);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      return path;
    }

    test('when it is measured, then the band ends between the bar and the '
        'app', () async {
      // Given an island at the top (rows 14 to 48) and the app's title at 120
      final video = await frame(
        'bar',
        'drawbox=x=140:y=14:w=120:h=34:color=black:t=fill,'
            'drawbox=x=24:y=120:w=200:h=40:color=0x1E2B24:t=fill',
      );
      final band = await statusBand('ffmpeg', video);
      expect(band, greaterThan(48));
      expect(band, lessThan(120));
    }, skip: _has('ffmpeg') ? false : 'FFmpeg is not installed');

    test('when the screen has no bar, only a header lower down, then nothing '
        'is masked', () async {
      final video = await frame(
        'header',
        'drawbox=x=24:y=60:w=200:h=40:color=0x1E2B24:t=fill',
      );
      expect(await statusBand('ffmpeg', video), 0);
    }, skip: _has('ffmpeg') ? false : 'FFmpeg is not installed');
  });
}
