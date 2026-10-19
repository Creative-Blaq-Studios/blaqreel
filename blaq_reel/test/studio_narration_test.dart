import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:blaq_reel/cli/claude_run.dart';
import 'package:blaq_reel/cli/editor_page.dart';
import 'package:blaq_reel/cli/narration_check.dart';
import 'package:blaq_reel/cli/narration_draft.dart';
import 'package:blaq_reel/cli/narration_inventory.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/studio.dart';
import 'package:blaq_reel/cli/voice/voice.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 16-bit PCM WAV: [seconds] at [rate], silent for the first half and at
/// [level] for the second, in [channels] channels.
Uint8List wav({
  double seconds = 0.5,
  int rate = 8000,
  int channels = 1,
  double level = 0.5,
}) {
  final frames = (seconds * rate).round(), size = frames * channels * 2;
  final b = ByteData(44 + size);
  void tag(int at, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(at + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, 36 + size, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, channels, Endian.little);
  b.setUint32(24, rate, Endian.little);
  b.setUint32(28, rate * channels * 2, Endian.little);
  b.setUint16(32, channels * 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  b.setUint32(40, size, Endian.little);
  for (var f = 0; f < frames; f++) {
    final v = f < frames ~/ 2 ? 0 : (level * 32767 * (f.isEven ? 1 : -1));
    for (var c = 0; c < channels; c++) {
      b.setInt16(44 + (f * channels + c) * 2, v.round(), Endian.little);
    }
  }
  return b.buffer.asUint8List();
}

const _spec = {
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
};

void main() {
  late Directory app;
  late Studio studio;
  late Uri base;
  final client = HttpClient();

  Future<(int, String, HttpHeaders)> call(
    String method,
    String path, {
    Object? body,
    Map<String, String> headers = const {},
  }) async {
    final req = await client.openUrl(method, base.resolve(path));
    headers.forEach(req.headers.set);
    if (body != null) req.write(jsonEncode(body));
    final res = await req.close();
    return (res.statusCode, await utf8.decodeStream(res), res.headers);
  }

  Future<(int, List<int>, HttpHeaders)> raw(
    String path, {
    Map<String, String> headers = const {},
  }) async {
    final req = await client.getUrl(base.resolve(path));
    headers.forEach(req.headers.set);
    final res = await req.close();
    final bytes = await res.fold<List<int>>([], (a, b) => a..addAll(b));
    return (res.statusCode, bytes, res.headers);
  }

  Future<(int, Map<String, Object?>)> json(
    String method,
    String path, {
    Object? body,
  }) async {
    final (code, text, _) = await call(method, path, body: body);
    return (code, (jsonDecode(text) as Map).cast<String, Object?>());
  }

  Future<void> start({
    Map<String, Object?> Function(
      Map<String, Object?>,
      Timing, {
      String format,
    })?
    planner,
    Future<VoiceResult> Function(
      Project,
      String, {
      int? line,
      VoiceOptions? options,
      void Function(String)? log,
    })?
    voicer,
    Future<NarrationDraft> Function(
      Project,
      NarrationBrief, {
      void Function(ClaudeRun)? onUpdate,
      void Function(String)? log,
    })?
    scripter,
    bool oldEditor = false,
  }) async {
    studio = Studio(
      Project(app),
      reel: 'say-it',
      format: 'wide',
      port: 0,
      watch: false,
      render: false,
      planner: planner ?? narrationPlan,
      voicer: voicer ?? voiceReel,
      scripter: scripter ?? draftNarration,
      oldEditor: oldEditor,
    );
    base = await studio.serve();
  }

  setUp(() {
    app = Directory.systemTemp.createTempSync('blaq_reel_studio');
    File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
    final reels = '${app.path}/app_reels';
    Directory('$reels/specs').createSync(recursive: true);
    File('$reels/reel.yaml').writeAsStringSync('format: wide\n');
    File('$reels/specs/say-it.json').writeAsStringSync(jsonEncode(_spec));
    File('$reels/specs/old.json').writeAsStringSync(
      jsonEncode({
        'pack': 'glass',
        'beats': [
          {'screen': 'home'},
        ],
      }),
    );
    final script = NarrationScript.fromSpec(_spec)!;
    Directory('$reels/voice/say-it').createSync(recursive: true);
    final timing = Timing(
      source: 'kokoro:af_heart',
      audio: 'app_reels/voice/say-it/take.wav',
      length: 0.5,
      words: estimateTiming(script).words,
      matched: 7,
    );
    File(
      '$reels/voice/say-it/timing.json',
    ).writeAsStringSync(jsonEncode(timing.toJson()));
    File('$reels/voice/say-it/take.wav').writeAsBytesSync(wav());
  });

  tearDown(() async {
    await studio.close();
    app.deleteSync(recursive: true);
  });

  test('Given the studio, when / is asked for, then the built editor is '
      'served with its assets, the hand-written page is at /old, and there is '
      'no classic studio', () async {
    await start();
    final (code, body, headers) = await call('GET', '/');
    expect(code, 200);
    expect(headers.contentType?.mimeType, 'text/html');
    expect(body, contains('<div id="root">'));
    final script = RegExp(r'src="/(assets/[^"]+\.js)"').firstMatch(body)![1]!;
    final (codeJs, _, jsHeaders) = await call('GET', '/$script');
    expect(codeJs, 200);
    expect(jsHeaders.contentType?.mimeType, 'text/javascript');
    final (codeOld, old, _) = await call('GET', '/old');
    expect(codeOld, 200);
    expect(old, editorPage);
    expect(old, contains('id="lanes"'));
    expect(old, isNot(contains('/classic')));
    final (code2, _, _) = await call('GET', '/classic');
    expect(code2, 404);
    final (code3, _, _) = await call('GET', '/assets/../pubspec.yaml');
    expect(code3, 404);
  });

  test('Given the studio started with --old-editor, when / is asked for, '
      'then the hand-written page is served', () async {
    await start(oldEditor: true);
    final (code, body, _) = await call('GET', '/');
    expect(code, 200);
    expect(body, editorPage);
  });

  test('Given an inventory and a kit staging one of its screens, when the '
      'inventory is asked for, then every place is listed and the staged one '
      'is marked', () async {
    final reels = '${app.path}/app_reels';
    File('$reels/kit.dart').writeAsStringSync(
      "final kit = ReelKit(screens: {'home': ReelScreen(HomeScreen())});\n",
    );
    File('$reels/inventory.json').writeAsStringSync(
      jsonEncode({
        'taken': '2026-10-18T12:00:00.000',
        'items': [
          {'name': 'HomeScreen', 'kind': 'screen'},
          {'name': 'ConfirmSheet', 'kind': 'sheet'},
          {'name': 'DeleteDialog', 'kind': 'dialog'},
          {'name': 'AppBtn', 'kind': 'component'},
        ],
      }),
    );
    await start();
    final (code, body, _) = await call('GET', '/api/inventory');
    expect(code, 200);
    final items = ((jsonDecode(body) as Map)['items'] as List)
        .cast<Map<String, Object?>>();
    expect(
      {for (final i in items) i['name']: i['staged']},
      {
        'HomeScreen': true,
        'ConfirmSheet': false,
        'DeleteDialog': false,
        'AppBtn': false,
      },
    );
    expect(
      editorPage,
      allOf(contains('id="invKinds"'), contains("['sheet', 'Sheets']")),
    );
  });

  test(
    'Given a request for a real frame or a rendered stretch without '
    'its time, then the studio says what it needs before rendering',
    () async {
      await start();
      final (c1, b1, _) = await call(
        'POST',
        '/api/n/frame',
        body: {'reel': 'say-it', 'format': 'wide'},
      );
      expect(c1, 400);
      expect(b1, contains('a time'));
      final (c2, _, _) = await call(
        'POST',
        '/api/n/frame',
        body: {'reel': 'say-it', 'format': 'cinema', 't': 2},
      );
      expect(c2, 400);
      final (c4, b4, _) = await call(
        'POST',
        '/api/n/lookframe',
        body: {'reel': 'say-it', 'format': 'wide', 't': 2, 'look': 'nope'},
      );
      expect(c4, 400);
      expect(b4, contains('No look'));
      final (c3, b3, _) = await call(
        'POST',
        '/api/n/range',
        body: {'reel': 'say-it', 'format': 'wide', 'from': 3, 'to': 2},
      );
      expect(c3, 400);
      expect(b3, contains('from and to'));
    },
  );

  test('Given the editor, then its preview is Live first, Render as a '
      'check, with the Parts view, a line render and the timeline pickers', () {
    expect(
      editorPage,
      allOf([
        contains('data-m="live"'),
        contains('>Live</button>'),
        contains('id="pvLive"'),
        contains('function liveLoad('),
        contains('data-m="render"'),
        contains('>Render</button>'),
        contains('id="partsT"'),
        contains('id="renderLineB"'),
        contains("'/api/n/frame'"),
        contains("'/api/n/range'"),
        contains('function pickLook('),
        contains('function startHoldDrag('),
        contains('function editWordsInPlace('),
      ]),
    );
  });

  test('Given the editor, then motion has its own track: a row for the '
      'camera, the lens and each part moved, with keyframes, and an '
      'inspector for its values, ease and timing', () {
    expect(
      editorPage,
      allOf([
        contains("{ k: 'motion', n: 'Motion', g: 'Layers'"),
        contains("camera: ['Camera move'"),
        contains("lens: ['Lens'"),
        contains("move: ['Move a part'"),
        contains('function motionRow('),
        contains('class="kf"'),
        contains('function motionFields('),
        contains("optsRow('mvEase', EASES"),
        contains("'Move it in 3D'"),
        contains('data-scenetrim='),
        contains('function startSceneTrim('),
        contains('function sceneEnder('),
        contains('function scrubify('),
        contains('class="rng mvR"'),
      ]),
    );
  });

  test('Given the editor, then its timeline is grouped, with transition '
      'chips, action bars, a Media track and the media bin', () {
    expect(
      editorPage,
      allOf([
        contains("g: 'Video'"),
        contains("g: 'Layers'"),
        contains("g: 'Audio'"),
        contains('function openTxPop('),
        contains('function setVia('),
        contains('function startActTrim('),
        contains("k: 'media', n: 'Media'"),
        contains('function addMediaAt('),
        contains("'/api/media'"),
        contains('function drawLiveParts('),
      ]),
    );
  });

  test('Given the live preview, when it reads files through the studio, '
      'then the app\'s own come and anything outside it is refused', () async {
    await start();
    final root = app.resolveSymbolicLinksSync();
    String fs(String p, [String more = '']) =>
        '/api/fs?p=${Uri.encodeQueryComponent(p)}$more';
    var (code, body, _) = await call(
      'GET',
      fs('$root/app_reels/specs/say-it.json'),
    );
    expect(code, 200);
    expect(jsonDecode(body), containsPair('lines', isA<List<Object?>>()));
    (code, body, _) = await call('GET', fs('$root/app_reels/specs', '&list=1'));
    expect(code, 200);
    expect([
      for (final e in jsonDecode(body) as List) (e as Map)['name'],
    ], containsAll(['say-it.json', 'old.json']));
    (code, body, _) = await call('GET', fs('$root/app_reels', '&type=1'));
    expect(body, 'directory');
    // Not there: an answer, not an error.
    (code, _, _) = await call('GET', fs('$root/app_reels/nope.json'));
    expect(code, 204);
    (code, _, _) = await call('GET', fs('/etc/hosts'));
    expect(code, 403);
    (code, _, _) = await call('GET', fs('$root/..'));
    expect(code, 403);
  });

  test('Given a picture added to the media bin, then it is kept under a safe '
      'name in app_reels/media and listed with its size', () async {
    await start();
    final req = await client.openUrl(
      'POST',
      base.resolve(
        '/api/media?name=${Uri.encodeQueryComponent('My Logo!.PNG')}',
      ),
    );
    req.add(base64Decode(_onePixelPng));
    final res = await req.close();
    final kept = jsonDecode(await utf8.decodeStream(res)) as Map;
    expect(res.statusCode, 200);
    expect(kept['path'], 'app_reels/media/my-logo-.png');
    expect(
      File('${app.path}/app_reels/media/my-logo-.png').existsSync(),
      isTrue,
    );
    final (code, body, _) = await call('GET', '/api/media');
    expect(code, 200);
    final file = ((jsonDecode(body) as Map)['files'] as List).single as Map;
    expect(file['name'], 'my-logo-.png');
    expect((file['w'], file['h']), (1, 1));
  });

  test('Given a finished video, when the library is asked for, then it is '
      'listed with its reel and format', () async {
    final out = Directory('${app.path}/app_reels/out')
      ..createSync(recursive: true);
    File('${out.path}/say-it-wide.mp4').writeAsBytesSync([0, 0, 0]);
    await start();
    final (code, body, _) = await call('GET', '/api/library');
    expect(code, 200);
    final videos = ((jsonDecode(body) as Map)['videos'] as List)
        .cast<Map<String, Object?>>();
    expect(videos.single['file'], 'say-it-wide.mp4');
    expect(videos.single['reel'], 'say-it');
    expect(videos.single['format'], 'wide');
  });

  test('Given narrationPlan is not built, when the plan is asked for, then '
      'it answers 501 with the timing to draw a rough timeline from', () async {
    await start(
      planner: (spec, timing, {format = 'vertical'}) =>
          throw UnimplementedError('not yet'),
    );
    final (code, body) = await json('GET', '/api/n/plan?reel=say-it');
    expect(code, 501);
    expect(body['unimplemented'], true);
    expect('${body['error']}', contains('not built yet'));
    final timing = (body['timing']! as Map).cast<String, Object?>();
    expect((timing['words']! as List).length, 7);
    final take = ((body['studio']! as Map)['take'] as Map)
        .cast<String, Object?>();
    expect(take['exists'], true);
    expect(take['stale'], false);
  });

  test('Given a planner, when the plan is asked for, then it answers the plan '
      'with where the take sits and the preview', () async {
    Timing? seen;
    String? asked;
    await start(
      planner: (spec, timing, {format = 'vertical'}) {
        seen = timing;
        asked = format;
        return {
          'length': 3.0,
          'lines': [
            {
              'words': [
                {'w': 'Tap', 's': timing.words.first.s + 1.5},
              ],
            },
          ],
        };
      },
    );
    final (code, body) = await json(
      'GET',
      '/api/n/plan?reel=say-it&format=vertical',
    );
    expect(code, 200);
    expect(body['length'], 3.0);
    expect(seen!.source, 'kokoro:af_heart');
    expect(asked, 'vertical');
    final st = (body['studio']! as Map).cast<String, Object?>();
    expect(st['voiceAt'], closeTo(1.5, 1e-9));
    expect((st['preview']! as Map)['exists'], false);
  });

  test('Given the looks, when the editor asks for them, then every look in '
      'the catalogue comes with its slots, parts and moves', () async {
    await start();
    final (code, body) = await json('GET', '/api/n/looks');
    expect(code, 200);
    expect(body['default'], 'clean');
    expect(
      [for (final l in body['looks']! as List) (l as Map)['id']],
      [for (final l in lookCatalogue) l.id],
    );
    expect(body['slots'], lookSlots);
    expect(body['parts'], arcParts);
    expect((body['moves']! as Map)['transition'], contains('zoomThrough'));
    // And the page is served with the same list, for before it loads
    expect(editorPage, contains('"id":"kinetic"'));
  });

  test('Given a spec that names a look there is not, when the plan is asked '
      'for, then the studio says which and where', () async {
    File('${app.path}/app_reels/specs/say-it.json').writeAsStringSync(
      jsonEncode({
        ..._spec,
        'end': {'look': 'nowhere'},
      }),
    );
    await start(
      planner: (spec, timing, {format = 'vertical'}) => {'lines': []},
    );
    final (code, body) = await json('GET', '/api/n/plan?reel=say-it');
    expect(code, 200);
    expect((body['studio']! as Map)['unknownLooks'], ['"nowhere" (end.look)']);
  });

  test(
    "Given the app's host, when the plan is asked for, then the studio "
    'carries the cues a hear can feed, or null when the host cannot tell',
    () async {
      await start(
        planner: (spec, timing, {format = 'vertical'}) => {'lines': []},
      );
      var (_, body) = await json('GET', '/api/n/plan?reel=say-it');
      expect((body['studio']! as Map).containsKey('cues'), isTrue);
      expect((body['studio']! as Map)['cues'], isNull);
      File('${app.path}/app_reels/host.dart').writeAsStringSync(
        "final host = ReelHost(wrap: w, cues: {'speech': s.hear, 'search': f});\n",
      );
      (_, body) = await json('GET', '/api/n/plan?reel=say-it');
      expect((body['studio']! as Map)['cues'], ['search', 'speech']);
      File(
        '${app.path}/app_reels/host.dart',
      ).writeAsStringSync('final host = ReelHost(wrap: w);\n');
      (_, body) = await json('GET', '/api/n/plan?reel=say-it');
      expect((body['studio']! as Map)['cues'], isEmpty);
    },
  );

  test("Given the editor's page, then hear is an action it adds, edits and "
      'draws, and a box on a named part becomes the part', () {
    expect(editorPage, contains("hear: ['Hear'"));
    expect(editorPage, contains("a.kind === 'hear'"));
    expect(editorPage, contains('id="heard"'));
    expect(editorPage, contains("textF('hearI'"));
    expect(editorPage, contains('id="cueI"'));
    expect(editorPage, contains('function partUnder('));
    expect(editorPage, contains('id="usePartB"'));
  });

  test('Given a take whose words no longer fit the script, when the plan is '
      'asked for, then it is built on the estimate and marked stale', () async {
    final spec = {
      ..._spec,
      'lines': [
        {'screen': 'home', 'say': 'Different words now.'},
      ],
    };
    File(
      '${app.path}/app_reels/specs/say-it.json',
    ).writeAsStringSync(jsonEncode(spec));
    Timing? seen;
    await start(
      planner: (spec, timing, {format = 'vertical'}) {
        seen = timing;
        return {'lines': []};
      },
    );
    final (code, body) = await json('GET', '/api/n/plan?reel=say-it');
    expect(code, 200);
    expect(seen!.source, 'estimate');
    expect((body['timing']! as Map)['stale'], true);
    expect(((body['studio']! as Map)['take'] as Map)['stale'], true);
  });

  test('Given reels that are not narrated, missing or badly named, when their '
      'plan is asked for, then the studio says why', () async {
    await start();
    expect((await json('GET', '/api/n/plan?reel=old')).$1, 400);
    expect((await json('GET', '/api/n/plan?reel=nope')).$1, 404);
    expect((await json('GET', '/api/n/plan?reel=Bad%20Name')).$1, 422);
    expect((await json('GET', '/api/n/what')).$1, 404);
  });

  test('Given a take, when its peaks are asked for, then 480 values from 0 to '
      '1 follow the sound', () async {
    await start();
    final (code, body) = await json('GET', '/api/n/peaks?reel=say-it');
    expect(code, 200);
    expect(body['length'], closeTo(0.5, 1e-3));
    expect(body['sampleRate'], 8000);
    final peaks = (body['peaks']! as List).cast<num>();
    expect(peaks, hasLength(480));
    expect(peaks.every((p) => p >= 0 && p <= 1), isTrue);
    expect(peaks.take(230).every((p) => p == 0), isTrue);
    expect(peaks.skip(250).every((p) => p > 0.45 && p < 0.55), isTrue);
  });

  test('Given WAV files of several kinds, when their peaks are read, then the '
      'loudest channel counts and other files are refused', () {
    final stereo = wav(channels: 2, level: 0.8);
    final p = wavPeaks(stereo, count: 10);
    expect(p.peaks.first, 0);
    expect(p.peaks.last, closeTo(0.8, 1e-3));
    expect(p.length, closeTo(0.5, 1e-3));
    // 32-bit float, as some tools write.
    final b = ByteData(44 + 8);
    final w = wav(seconds: 0.001, rate: 1000);
    for (var i = 0; i < 44; i++) {
      b.setUint8(i, w[i]);
    }
    b.setUint16(20, 3, Endian.little);
    b.setUint16(34, 32, Endian.little);
    b.setUint16(32, 4, Endian.little);
    b.setUint32(40, 8, Endian.little);
    b.setFloat32(44, 0.25, Endian.little);
    b.setFloat32(48, -0.75, Endian.little);
    expect(
      wavPeaks(b.buffer.asUint8List(), count: 1).peaks.single,
      closeTo(0.75, 1e-6),
    );
    expect(
      () => wavPeaks(utf8.encode('not a wav at all')),
      throwsFormatException,
    );
  });

  test('Given a take, when the audio is asked for, then it is served as WAV, '
      'in ranges for seeking', () async {
    await start();
    final (code, body, headers) = await raw('/api/n/audio?reel=say-it');
    expect(code, 200);
    expect(headers.contentType?.mimeType, 'audio/wav');
    expect(body.length, wav().length);
    final (code2, part, _) = await raw(
      '/api/n/audio?reel=say-it',
      headers: {'range': 'bytes=0-9'},
    );
    expect(code2, 206);
    expect(part.length, 10);
    File('${app.path}/app_reels/voice/say-it/take.wav').deleteSync();
    expect((await json('GET', '/api/n/audio?reel=say-it')).$1, 404);
  });

  test('Given voicing is not built, when a line is voiced, then it answers '
      '501 and the job says why', () async {
    await start(
      voicer: (project, reel, {line, options, log}) =>
          throw UnimplementedError('later'),
    );
    final (code, body) = await json(
      'POST',
      '/api/n/voice',
      body: {'reel': 'say-it', 'line': 1},
    );
    expect(code, 501);
    expect(body['unimplemented'], true);
    final (code2, job) = await json('GET', '/api/n/job?id=${body['id']}');
    expect(code2, 200);
    expect(job['state'], 'failed');
    expect(job['line'], 1);
  });

  test('Given a voice, when the reel is voiced, then the job runs, logs and '
      'reports what it made', () async {
    VoiceOptions? asked;
    await start(
      voicer: (project, reel, {line, options, log}) async {
        asked = options;
        log!('Voicing line 1');
        await Future<void>(() {});
        final script = NarrationScript.fromSpec(_spec)!;
        return VoiceResult(
          'app_reels/voice/$reel/take.wav',
          estimateTiming(script),
        );
      },
    );
    final (code, body) = await json(
      'POST',
      '/api/n/voice',
      body: {'reel': 'say-it', 'provider': 'say', 'voice': 'Tessa'},
    );
    expect(code, 200);
    final id = body['id'];
    Map<String, Object?> job = {};
    for (var i = 0; i < 50; i++) {
      job = (await json('GET', '/api/n/job?id=$id')).$2;
      if (job['state'] == 'done' || job['state'] == 'failed') break;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(job['state'], 'done');
    expect(job['log'], ['Voicing line 1']);
    expect((job['result']! as Map)['total'], 7);
    expect(asked!.provider, 'say');
    expect(asked!.voice, 'Tessa');
    expect((await json('GET', '/api/n/job?id=nope')).$1, 404);
  });

  test('Given a rendered preview, when the spec changes after it, then the '
      'preview is reported stale', () async {
    await start();
    var (_, pv) = await json('GET', '/api/n/preview?reel=say-it&format=wide');
    expect(pv['exists'], false);
    final video = File('${app.path}/app_reels/out/studio/say-it-wide.mp4')
      ..createSync(recursive: true)
      ..writeAsStringSync('mp4');
    final spec = File('${app.path}/app_reels/specs/say-it.json');
    final then = DateTime.now();
    spec.setLastModifiedSync(then.subtract(const Duration(minutes: 2)));
    File(
      '${app.path}/app_reels/voice/say-it/timing.json',
    ).setLastModifiedSync(then.subtract(const Duration(minutes: 2)));
    File(
      '${app.path}/app_reels/voice/say-it/take.wav',
    ).setLastModifiedSync(then.subtract(const Duration(minutes: 2)));
    video.setLastModifiedSync(then.subtract(const Duration(minutes: 1)));
    (_, pv) = await json('GET', '/api/n/preview?reel=say-it&format=wide');
    expect(pv['exists'], true);
    expect(pv['stale'], false);
    expect('${pv['url']}', startsWith('/files/say-it-wide.mp4'));
    spec.setLastModifiedSync(then);
    (_, pv) = await json('GET', '/api/n/preview?reel=say-it&format=wide');
    expect(pv['stale'], true);
  });

  test('Given renders in out/, when the outputs are asked for, then the '
      "reel's videos and captions are listed", () async {
    await start();
    final out = Directory('${app.path}/app_reels/out')..createSync();
    for (final f in [
      'say-it-wide.mp4',
      'say-it-wide.srt',
      'say-it-wide.vtt',
      'other-wide.mp4',
    ]) {
      File('${out.path}/$f').writeAsStringSync('x');
    }
    final (code, text, _) = await call('GET', '/api/n/outputs?reel=say-it');
    expect(code, 200);
    final files = [
      for (final o in jsonDecode(text) as List) (o as Map)['file'],
    ];
    expect(files, ['say-it-wide.mp4', 'say-it-wide.srt', 'say-it-wide.vtt']);
  });

  /// Waits for the job [id] to end and returns it.
  Future<Map<String, Object?>> finished(Object? id) async {
    Map<String, Object?> job = {};
    for (var i = 0; i < 100; i++) {
      job = (await json('GET', '/api/n/job?id=$id')).$2;
      if (job['state'] == 'done' || job['state'] == 'failed') break;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return job;
  }

  NarrationDraft drafted(NarrationBrief b, {List<DraftProblem>? problems}) =>
      NarrationDraft(
        spec: {..._spec, 'arc': b.arc, 'format': b.format},
        target: b.target,
        problems:
            problems ??
            const [DraftProblem(1, 'chapter', 'Give it a chapter.')],
        note: 'A canned draft.',
      );

  test(
    'Given a brief, when a script is drafted, then the drafter is given '
    "the reel's settings and the job reports the draft with its problems",
    () async {
      NarrationBrief? asked;
      await start(
        scripter: (project, brief, {onUpdate, log}) async {
          asked = brief;
          log!('Drafting from 3 screens');
          onUpdate!(ClaudeRun('Drafting the script', project.root.path));
          return drafted(brief);
        },
      );
      final (code, body) = await json(
        'POST',
        '/api/n/draft',
        body: {
          'reel': 'say-it',
          'brief': 'Show saying a purchase.',
          'arc': 'explainer',
          'seconds': 40,
          'pace': 140,
          'tone': 'dry',
          'format': 'vertical',
          'revise': true,
        },
      );
      expect(code, 200);
      final job = await finished(body['id']);
      expect(job['kind'], 'draft');
      expect(job['state'], 'done');
      expect(job['log'], ['Drafting from 3 screens']);
      final result = (job['result']! as Map).cast<String, Object?>();
      expect((result['spec']! as Map)['arc'], 'explainer');
      expect(result['problems'], [
        {'line': 1, 'rule': 'chapter', 'message': 'Give it a chapter.'},
      ]);
      expect(result['words'], 7);
      expect(result['note'], 'A canned draft.');
      expect((result['target']! as Map)['seconds'], 40);
      expect(asked!.brief, 'Show saying a purchase.');
      expect(
        [asked!.arc, asked!.seconds, asked!.pace, asked!.tone],
        ['explainer', 40, 140, 'dry'],
      );
      expect(asked!.format, 'vertical');
      expect(asked!.revise, isTrue);
      expect((asked!.start!['voice']! as Map)['voice'], 'af_heart');
      // The Claude panel followed the run.
      final (_, state) = await json('GET', '/api/state');
      expect((state['agent']! as Map)['task'], 'Drafting the script');
    },
  );

  test('Given a name with no reel yet, when a script is drafted, then it '
      'starts from nothing', () async {
    NarrationBrief? asked;
    await start(
      scripter: (project, brief, {onUpdate, log}) async {
        asked = brief;
        return drafted(brief, problems: const []);
      },
    );
    final (code, body) = await json(
      'POST',
      '/api/n/draft',
      body: {'reel': 'fresh-one', 'brief': 'Show it.'},
    );
    expect(code, 200);
    final job = await finished(body['id']);
    expect(job['state'], 'done');
    expect(asked!.start, isNull);
    expect(asked!.arc, 'walkthrough');
    expect(asked!.seconds, 30);
    expect(asked!.pace, 150);
    expect(asked!.tone, NarrationBrief.defaultTone);
    // Drafting writes nothing: the editor saves what it loads.
    expect(
      File('${app.path}/app_reels/specs/fresh-one.json').existsSync(),
      isFalse,
    );
  });

  test('Given a request that cannot be drafted, then the studio says why '
      'before anything runs', () async {
    var calls = 0;
    await start(
      scripter: (project, brief, {onUpdate, log}) async {
        calls++;
        return drafted(brief);
      },
    );
    Future<(int, Map<String, Object?>)> draft(Map<String, Object?> body) =>
        json('POST', '/api/n/draft', body: {'reel': 'say-it', ...body});
    var r = await draft({'brief': '  '});
    expect(r.$1, 422);
    expect('${r.$2['error']}', contains('Say what the reel shows'));
    r = await draft({'brief': 'x', 'arc': 'film'});
    expect(r.$1, 422);
    r = await draft({'brief': 'x', 'seconds': 3});
    expect(r.$1, 422);
    r = await draft({'brief': 'x', 'format': 'tall'});
    expect(r.$1, 422);
    r = await json(
      'POST',
      '/api/n/draft',
      body: {'reel': 'fresh-one', 'brief': 'x', 'revise': true},
    );
    expect(r.$1, 422);
    expect('${r.$2['error']}', contains('no script to revise'));
    r = await json('POST', '/api/n/draft', body: {'reel': 'old', 'brief': 'x'});
    expect(r.$1, 400);
    r = await json(
      'POST',
      '/api/n/draft',
      body: {'reel': 'Bad Name', 'brief': 'x'},
    );
    expect(r.$1, 422);
    expect(calls, 0);
  });

  test('Given a draft under way, when another is asked for, then it is '
      'refused until the first ends', () async {
    final release = Completer<void>();
    await start(
      scripter: (project, brief, {onUpdate, log}) async {
        await release.future;
        return drafted(brief);
      },
    );
    final body = {'reel': 'say-it', 'brief': 'Show it.'};
    final (code, first) = await json('POST', '/api/n/draft', body: body);
    expect(code, 200);
    final (code2, second) = await json('POST', '/api/n/draft', body: body);
    expect(code2, 409);
    expect('${second['error']}', contains('already drafting'));
    release.complete();
    expect((await finished(first['id']))['state'], 'done');
    expect((await json('POST', '/api/n/draft', body: body)).$1, 200);
  });

  test('Given Claude failing, when a script is drafted, then the job fails '
      'with what Claude said', () async {
    await start(
      scripter: (project, brief, {onUpdate, log}) =>
          throw const CliError('Claude did not answer: timed out'),
    );
    final (_, body) = await json(
      'POST',
      '/api/n/draft',
      body: {'reel': 'say-it', 'brief': 'Show it.'},
    );
    final job = await finished(body['id']);
    expect(job['state'], 'failed');
    expect(job['error'], 'Claude did not answer: timed out');
  });

  test('Given a saved script, when it is checked, then the drafter\'s rules '
      'are applied to it, with the length when one is given', () async {
    File('${app.path}/app_reels/kit.dart').writeAsStringSync("""
  screens: {
    'home': const ReelScreen(homeScreen, label: 'Home'),
    'say': ReelScreen(sayScreen, label: 'Say it'),
  },
""");
    await start();
    var (code, body) = await json(
      'POST',
      '/api/n/check',
      body: {'reel': 'say-it'},
    );
    expect(code, 200);
    expect(body['problems'], isEmpty);
    (_, body) = await json(
      'POST',
      '/api/n/check',
      body: {'reel': 'say-it', 'seconds': 60, 'pace': 150},
    );
    expect([
      for (final p in body['problems']! as List) (p as Map)['rule'],
    ], containsAll(['budget']));
    final bad = {
      ..._spec,
      'lines': [
        {'screen': 'nowhere', 'say': 'Hello there.'},
      ],
    };
    File(
      '${app.path}/app_reels/specs/say-it.json',
    ).writeAsStringSync(jsonEncode(bad));
    (_, body) = await json('POST', '/api/n/check', body: {'reel': 'say-it'});
    final first = ((body['problems']! as List).first as Map)
        .cast<String, Object?>();
    expect(first['rule'], 'screen');
    expect(first['message'], contains('"nowhere" is not a screen'));
    expect(((body['problems']! as List).first as Map)['line'], 0);
    expect((await json('POST', '/api/n/check', body: {'reel': 'old'})).$1, 400);
    expect(
      (await json('POST', '/api/n/check', body: {'reel': 'nope'})).$1,
      404,
    );
  });

  test("Given the editor's fixture draft, then its spec reads and its "
      "problems are the ones the drafter's rules find", () {
    final fixture = jsonDecode(editorFixtureDraft) as Map<String, Object?>;
    final spec = (fixture['spec']! as Map).cast<String, Object?>();
    expect(NarrationScript.fromSpec(spec)!.lines, hasLength(7));
    // Screens as the fixture world has them, each one big part.
    const body = InventoryPart('ScreenBody', null, [0, 0, 1, 1]);
    final inventory = NarrationInventory([
      for (final id in ['home', 'say', 'draft', 'wallet'])
        InventoryScreen(
          id: id,
          label: id,
          picture: 'x.png',
          parts: const [body],
        ),
    ]);
    final target = fixture['target']! as Map;
    final found = checkNarration(
      spec,
      inventory,
      target: LengthTarget(
        (target['seconds']! as num).toDouble(),
        (target['pace']! as num).toDouble(),
      ),
    );
    expect(fixture['problems'], [for (final p in found) p.toJson()]);
    expect(found, isNotEmpty);
    expect(fixture['words'], NarrationScript.fromSpec(spec)!.words.length);
    expect(editorPage, contains('"draft":{"spec":'));
  });

  test("Given the editor's fixture, when compared with the contract's "
      'examples, then they are the same', () {
    final docs = '${Directory.current.parent.path}/docs';
    expect(
      jsonDecode(editorFixturePlan),
      jsonDecode(File('$docs/narration-plan.example.json').readAsStringSync()),
    );
    expect(
      jsonDecode(editorFixtureSpec),
      jsonDecode(File('$docs/narration-spec.example.json').readAsStringSync()),
    );
  });
}

/// A one-pixel PNG.
const _onePixelPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
