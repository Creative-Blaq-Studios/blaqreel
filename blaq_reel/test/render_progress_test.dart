import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/render_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late StringBuffer said;
  late Directory dir;

  setUp(() {
    now = DateTime(2026, 10, 25, 16);
    said = StringBuffer();
    dir = Directory.systemTemp.createTempSync('progress_');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  RenderProgress progress() => RenderProgress(
    'promo',
    file: '${dir.path}/progress.json',
    live: false,
    out: said.write,
    clock: () => now,
  );

  test('given the app\'s lines, then each stage is said as it starts, the '
      'other lines as they are, and drawing every 15 s with its speed and '
      'time left', () {
    final p = progress();
    expect(
      p.feed('rendering promo: 1080x1920 at 30 fps, 900 frames, 4 scenes'),
      isFalse,
    );
    expect(p.feed('warming up: 1/900'), isTrue);
    now = now.add(const Duration(seconds: 10));
    p.feed('warm-up pass: 10000 ms');
    for (var n = 1; n <= 300; n += 30) {
      now = now.add(const Duration(seconds: 2));
      p.feed('frame $n of 900');
    }
    final lines = '$said'.trimRight().split('\n');
    expect(
      lines.first,
      '  rendering promo: 1080x1920 at 30 fps, 900 frames, 4 scenes',
    );
    expect(lines[1], startsWith('  warming up  1/900 frames  0%'));
    expect(lines[2], startsWith('  drawing  0/900 frames  0%'));
    // Drawing again 16 s on (the first line due after 15 s), at 13 frames a
    // second over the 16 s, with the time left.
    expect(lines[3], contains('drawing  211/900 frames  23%'));
    expect(lines[3], contains('13 frames/s'));
    expect(lines[3], contains('0:52 left'));
    expect(lines.length, 4);
  });

  test('given progress, then progress.json says the stage, frames, share, '
      'speed and time', () {
    final p = progress()..feed('rendering x: 900 frames');
    p.feed('warm-up pass: 1 ms');
    now = now.add(const Duration(seconds: 1));
    p.feed('frame 30 of 900');
    now = now.add(const Duration(seconds: 2));
    p.feed('frame 90 of 900');
    p.feed('closing the clip');
    final json =
        jsonDecode(File('${dir.path}/progress.json').readAsStringSync()) as Map;
    expect(json['what'], 'promo');
    expect(json['stage'], 'finishing');
    expect(json['done'], 900);
    expect(json['percent'], 100);
    p.finish();
    final end =
        jsonDecode(File('${dir.path}/progress.json').readAsStringSync()) as Map;
    expect(end['stage'], 'done');
  });

  test('given a terminal, then one line is kept up to date in place and '
      'other lines go above it', () {
    final p = RenderProgress(
      'promo',
      live: true,
      out: said.write,
      clock: () => now,
    )..feed('frame 1 of 10');
    p.say('motion blur: at most 9 drawings in a frame');
    p.feed('frame 2 of 10');
    p.finish();
    expect('$said', startsWith('\r\x1b[K  drawing  1/10 frames'));
    expect(
      '$said',
      contains('\r\x1b[K  motion blur: at most 9 drawings in a frame\n'),
    );
    expect('$said', endsWith('\n'));
  });

  test('given seconds, then they read as a clock', () {
    expect(clock(44), '0:44');
    expect(clock(615), '10:15');
    expect(clock(3725), '1:02:05');
  });
}
