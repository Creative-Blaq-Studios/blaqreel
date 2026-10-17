import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/beats.dart';
import 'package:blaq_reel/cli/editor_page.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/studio.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

import 'beats_synth.dart';

/// A two-line narrated spec: a tap that goes to the next screen, then an end
/// card after the voice.
Map<String, Object?> _spec([Map<String, Object?> extra = const {}]) => {
  'arc': 'walkthrough',
  'format': 'wide',
  'voice': {'provider': 'kokoro', 'voice': 'af_heart'},
  'lines': [
    {
      'screen': 'home',
      'say': 'Tap the [mic],',
      'do': {
        'mic': {
          'tap': [0.6, 0.9],
          'go': 'say',
        },
      },
    },
    {'screen': 'say', 'say': 'and just say it.', 'hold': 0.3},
  ],
  'end': {'line': 'Done.'},
  ...extra,
};

void main() {
  late Directory app;
  late Studio studio;
  late Uri base;
  final client = HttpClient();

  Future<(int, Map<String, Object?>)> get(String path) async {
    final res = await (await client.getUrl(base.resolve(path))).close();
    final text = await utf8.decodeStream(res);
    return (res.statusCode, (jsonDecode(text) as Map).cast<String, Object?>());
  }

  void writeSpec(Map<String, Object?> spec) => File(
    '${app.path}/app_reels/specs/say-it.json',
  ).writeAsStringSync(jsonEncode(spec));

  Future<void> start() async {
    studio = Studio(
      Project(app),
      reel: 'say-it',
      format: 'wide',
      port: 0,
      watch: false,
      render: false,
    );
    base = await studio.serve();
  }

  setUp(() {
    app = Directory.systemTemp.createTempSync('blaq_reel_studio_beats');
    File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
    final reels = '${app.path}/app_reels';
    Directory('$reels/specs').createSync(recursive: true);
    File('$reels/reel.yaml').writeAsStringSync(
      'format: wide\nmusic: app_reels/music/bed.wav\nffmpeg: no-such-ffmpeg\n',
    );
    // A track the studio has heard before: its beats are in <out>/beats
    final track = File('$reels/music/bed.wav')
      ..createSync(recursive: true)
      ..writeAsBytesSync(
        wavBytes(kitTrack(120, 40, start: 0.1, accent: true).samples),
      );
    loadBeatsSync(
      track.path,
      cacheDir: '$reels/out/beats',
      decode: (t) => kitTrack(120, 40, start: 0.1, accent: true).samples,
    );
    writeSpec(_spec());
    // A take: the words' times from the estimate
    final script = NarrationScript.fromSpec(_spec())!;
    Directory('$reels/voice/say-it').createSync(recursive: true);
    final words = estimateTiming(script).words;
    File('$reels/voice/say-it/timing.json').writeAsStringSync(
      jsonEncode(
        Timing(
          source: 'kokoro:af_heart',
          audio: 'app_reels/voice/say-it/take.wav',
          length: words.last.e,
          words: words,
          matched: words.length,
        ).toJson(),
      ),
    );
  });

  tearDown(() async {
    await studio.close();
    app.deleteSync(recursive: true);
  });

  test('Given the reel\'s music, when its beats are asked for, then the grid '
      'comes with what the spec asks', () async {
    writeSpec(_spec({'beats': true}));
    await start();
    final (code, body) = await get('/api/n/beats?reel=say-it');
    expect(code, 200);
    expect(body['available'], true);
    expect(body['bpm'], closeTo(120, 1));
    expect(body['file'], 'bed.wav');
    expect((body['beats']! as List).first, closeTo(0.1, 0.01));
    expect((body['downbeats']! as List), isNotEmpty);
    expect(body['snap'], 'beat');
    expect(body['within'], narratedWithin);
  });

  test('Given a spec with its own track, when its beats are asked for, then '
      'it is that track\'s', () async {
    final other = File('${app.path}/app_reels/music/other.wav')
      ..writeAsBytesSync(wavBytes(kitTrack(100, 30).samples));
    loadBeatsSync(
      other.path,
      cacheDir: '${app.path}/app_reels/out/beats',
      decode: (t) => kitTrack(100, 30).samples,
    );
    writeSpec(
      _spec({
        'music': {'file': 'app_reels/music/other.wav'},
      }),
    );
    await start();
    final (_, body) = await get('/api/n/beats?reel=say-it');
    expect(body['file'], 'other.wav');
    expect(body['bpm'], closeTo(100, 1));
  });

  test('Given no music or the pad, when beats are asked for, then it says '
      'why not', () async {
    writeSpec(_spec({'music': 'none'}));
    await start();
    final (code, none) = await get('/api/n/beats?reel=say-it');
    expect(code, 200);
    expect(none['available'], false);
    expect(none['reason'], contains('no music'));

    writeSpec(_spec({'music': 'pad'}));
    final (_, pad) = await get('/api/n/beats?reel=say-it');
    expect(pad['available'], false);
    expect(pad['reason'], contains('placeholder pad'));

    writeSpec(_spec({'sound': 'effects'}));
    final (_, effects) = await get('/api/n/beats?reel=say-it');
    expect(effects['available'], false);
  });

  test('Given a track not heard yet and no FFmpeg, when beats are asked for, '
      'then it says what is missing', () async {
    File(
      '${app.path}/app_reels/music/new.wav',
    ).writeAsBytesSync(wavBytes(kitTrack(120, 10).samples));
    writeSpec(_spec({'music': 'app_reels/music/new.wav'}));
    await start();
    final (code, body) = await get('/api/n/beats?reel=say-it');
    expect(code, 200);
    expect(body['available'], false);
    expect(body['reason'], contains('FFmpeg not found'));
  });

  test('Given a spec that snaps, when the plan is asked for, then it carries '
      'the beats and what moved', () async {
    writeSpec(_spec({'beats': true}));
    await start();
    final (code, plan) = await get('/api/n/plan?reel=say-it&format=wide');
    expect(code, 200);
    final beats = (plan['beats']! as Map).cast<String, Object?>();
    expect(beats['snap'], 'beat');
    expect(beats['bpm'], closeTo(120, 1));
    expect(beats['offset'], 0);
    // And every screen change it moved is on a beat of the music
    final grid = loadBeatsSync(
      '${app.path}/app_reels/music/bed.wav',
      cacheDir: '${app.path}/app_reels/out/beats',
    );
    for (final a in (plan['actions']! as List).cast<Map<String, Object?>>()) {
      if (a['kind'] == 'go' && a.containsKey('beat')) {
        expect(
          grid.beats.any((b) => (b - (a['t']! as num)).abs() < 2e-3),
          isTrue,
        );
      }
    }
  });

  test('Given a spec that does not sync, when the plan is asked for, then it '
      'has no beats', () async {
    await start();
    final (_, plan) = await get('/api/n/plan?reel=say-it&format=wide');
    expect(plan.containsKey('beats'), isFalse);
  });

  test('Given endOnBeat, when the plan is asked for, then it says where the '
      'music starts', () async {
    writeSpec(
      _spec({
        'music': {'endOnBeat': true},
      }),
    );
    await start();
    final (_, plan) = await get('/api/n/plan?reel=say-it&format=wide');
    final beats = (plan['beats']! as Map).cast<String, Object?>();
    expect(beats['endOnBeat'], true);
    expect(beats['offset'], inInclusiveRange(0, 2));
  });

  test('Given the editor, then it draws beats on the music and offers the '
      'snap', () {
    expect(editorPage, contains('/api/n/beats'));
    expect(editorPage, contains('function beatTicks'));
    expect(editorPage, contains('id="snapT"'));
    expect(editorPage, contains('endOnBeat'));
  });
}
