import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:blaq_reel/beats.dart';
import 'package:blaq_reel/cli/beats_command.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:flutter_test/flutter_test.dart';

import 'beats_synth.dart';

void main() {
  late Directory app;
  late Directory before;
  late StringBuffer out;

  Future<int?> run(List<String> args) => (CommandRunner<int>(
    'blaq_reel',
    '',
  )..addCommand(BeatsCommand(out: out))).run(args);

  void writeSpec(String name, Map<String, Object?> spec) =>
      File('${app.path}/app_reels/specs/$name.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(spec));

  setUp(() {
    before = Directory.current;
    out = StringBuffer();
    app = Directory.systemTemp.createTempSync('blaq_reel_beats_cli');
    File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
    File('${app.path}/app_reels/reel.yaml').createSync(recursive: true);
    File(
      '${app.path}/app_reels/reel.yaml',
    ).writeAsStringSync('name: tiny\nmusic: app_reels/music/bed.wav\n');
    final track = File('${app.path}/app_reels/music/bed.wav')
      ..createSync(recursive: true)
      ..writeAsBytesSync(wavBytes(kitTrack(120, 20, accent: true).samples));
    // The track was heard before: no FFmpeg is needed
    loadBeatsSync(
      track.path,
      cacheDir: '${app.path}/app_reels/out/beats',
      decode: (t) => kitTrack(120, 20, accent: true).samples,
    );
    Directory.current = app;
  });

  tearDown(() {
    Directory.current = before;
    app.deleteSync(recursive: true);
  });

  test('Given a track, when asked for its beats, then it prints the tempo, '
      'the first beats and bars, and where the cache is', () async {
    // Given the app's track
    final track = '${app.path}/app_reels/music/bed.wav';
    // When asked
    expect(await run(['beats', track]), 0);
    // Then the summary is there, from the cache
    final text = '$out';
    expect(text, contains('bed.wav  0:20'));
    expect(text, contains('120.0 BPM'));
    expect(text, contains('beats   0.30  0.80  1.30'));
    expect(text, contains('bars    4/4 · 0.30  2.30'));
    expect(text, contains('app_reels/out/beats/bed.wav.beats.json'));
    expect(text, isNot(contains('Listening')));
  });

  test('Given a reel, when asked for its beats, then it reads the music it '
      'plays and says what the reel asks of the beats', () async {
    // Given a narrated reel that syncs, with the app's music
    writeSpec('say-it', {
      'beats': true,
      'lines': [
        {'screen': 'home', 'say': 'Hello.'},
      ],
    });
    // When asked by its name
    expect(await run(['beats', 'say-it']), 0);
    // Then the music of reel.yaml is the one heard
    expect('$out', contains('bed.wav'));
    expect('$out', contains('the reel: snaps to the beat within 0.12 s'));
  });

  test('Given a reel with its own music, when asked, then that is the '
      'track', () async {
    File('${app.path}/app_reels/music/other.wav')
      ..createSync(recursive: true)
      ..writeAsBytesSync(wavBytes(kitTrack(100, 20).samples));
    writeSpec('promo', {
      'music': {'file': 'app_reels/music/other.wav', 'offset': 'auto'},
    });
    // The cache for it is made now, from the injected decoder's stand-in
    loadBeatsSync(
      '${app.path}/app_reels/music/other.wav',
      cacheDir: '${app.path}/app_reels/out/beats',
      decode: (t) => kitTrack(100, 20).samples,
    );
    expect(await run(['beats', 'promo']), 0);
    expect('$out', contains('other.wav'));
    expect('$out', contains('100.0 BPM'));
    expect('$out', contains('starts the music on a bar'));
  });

  test('Given --json, when asked, then the whole result is JSON', () async {
    expect(
      await run(['beats', '${app.path}/app_reels/music/bed.wav', '--json']),
      0,
    );
    final json = jsonDecode('$out') as Map<String, Object?>;
    expect(json['bpm'], 120);
    expect(json['file'], 'bed.wav');
    expect((json['beats']! as List).first, 0.3);
  });

  test('Given a track with no beat, when asked, then it says so', () async {
    final silent = File('${app.path}/app_reels/music/silent.wav')
      ..createSync(recursive: true)
      ..writeAsBytesSync(wavBytes(silence(10)));
    loadBeatsSync(
      silent.path,
      cacheDir: '${app.path}/app_reels/out/beats',
      decode: (t) => silence(10),
    );
    expect(await run(['beats', silent.path]), 0);
    expect('$out', contains('The track is silent'));
  });

  test('Given a name that is neither, when asked, then it says so', () {
    expect(
      run(['beats', 'nothing']),
      throwsA(
        isA<CliError>().having(
          (e) => e.message,
          'message',
          contains('No track or reel called "nothing"'),
        ),
      ),
    );
  });

  test('Given a reel whose music is the placeholder pad, when asked, then it '
      'says it has no beat', () {
    File('${app.path}/app_reels/reel.yaml').writeAsStringSync('music: pad\n');
    writeSpec('promo', {});
    expect(
      run(['beats', 'promo']),
      throwsA(
        isA<CliError>().having(
          (e) => e.message,
          'message',
          contains('placeholder pad'),
        ),
      ),
    );
  });

  test('Given nothing named, when run, then it asks for a track or a '
      'reel', () {
    expect(run(['beats']), throwsA(isA<UsageException>()));
  });
}
