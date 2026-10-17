import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/clips.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/clips.dart';
import 'package:blaq_reel/hero.dart' show hashFile;
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// A narrated spec whose second line plays a device clip on its word.
Map<String, Object?> _spec({Object? clip}) => {
  'lines': [
    {
      'screen': 'home',
      'say': 'Your whole trip, kept in [one place].',
      'do': {
        'one place': {
          'focus': {'type': 'TripCard'},
        },
      },
    },
    {
      'screen': 'home',
      'say': 'Open the [menu], tap [Share], and send it [anywhere] you like.',
      'do': {
        'menu': {
          'tap': {'type': 'MenuButton'},
        },
        'Share': {
          'tap': {'type': 'ShareButton', 'text': 'Share'},
          'clip': clip ?? {'flow': 'share', 'speed': 'fit'},
        },
        'anywhere': {
          'type': 'Hello',
          'tap': [0.5, 0.92],
        },
      },
    },
    {
      'screen': 'home',
      'say': 'That is [it].',
      'do': {
        'it': {'go': 'end'},
      },
    },
  ],
  'end': {'logo': 'wordmark'},
};

List<Map<String, Object?>> _clips(Map<String, Object?> plan) => [
  for (final a in (plan['actions']! as List).cast<Map<String, Object?>>())
    if (a['kind'] == 'clip') a,
];

/// Writes a recorded clip of [frames] frames into [out] for [name], as
/// `clip record` leaves one, its flow (or file) beside it under [root].
void _recorded(
  Directory root,
  String name, {
  int frames = 3,
  String flow = 'appId: app.example\n---\n- launchApp\n',
  String? app,
}) {
  final f = File('${root.path}/app_reels/clips/$name.yaml')
    ..createSync(recursive: true)
    ..writeAsStringSync(flow);
  final out = '${root.path}/app_reels/out';
  const key = 'abcdef0123456789';
  final dir = Directory(clipFramesDir(out, name, key))
    ..createSync(recursive: true);
  for (var i = 0; i < frames; i++) {
    File('${dir.path}/${clipFrameName(i)}').writeAsBytesSync([0]);
  }
  ClipManifest(
    key: key,
    source: 'flow',
    input: hashFile(f),
    app: app,
    platform: 'ios',
    device: 'iPhone 17 Pro',
    fps: 30,
    frames: frames,
    size: const [1206, 2622],
    trim: (from: 1.0, to: 1.1),
    recorded: '2026-10-17T00:00:00Z',
  ).write(clipDir(out, name));
}

void main() {
  group('the clip action', () {
    test('reads from a line, short or long, and writes back', () {
      // Given the two forms
      final short = NarrationAction.fromJson('clip', 'share');
      final long = NarrationAction.fromJson('clip', {
        'flow': 'share',
        'fit': 'frame',
        'speed': 'fit',
        'from': 0.5,
        'to': 2,
      });
      final file = NarrationAction.fromJson('clip', {
        'file': 'app_reels/clips/map.mp4',
      });
      // Then each keeps what it names, and writes as it was read
      expect(short.kind, ActionKind.clip);
      expect(short.options, {'flow': 'share'});
      expect(short.toJson(), 'share');
      expect(long.toJson(), {
        'flow': 'share',
        'fit': 'frame',
        'speed': 'fit',
        'from': 0.5,
        'to': 2,
      });
      expect(file.options['file'], 'app_reels/clips/map.mp4');
    });

    test('plans from its word, fitted to the rest of its line', () {
      // Given the spec with its clip found (2 s at 30 fps)
      final spec = resolveClips(
        _spec(),
        clip: (s) => DeviceClip('out/clips/${s['flow']}/frames-x', 30, 60),
      );
      final plan = narrationPlan(spec, null, format: 'vertical');
      final a = _clips(plan).single;
      final line = (plan['lines']! as List)[1] as Map;
      final t = (a['t']! as num).toDouble(), e = (a['e']! as num).toDouble();
      // Then it carries its frames, and plays to the end of its line
      expect(a['flow'], 'share');
      expect(a['fit'], 'screen');
      expect(a['frames'], 'out/clips/share/frames-x');
      expect(a['fps'], 30);
      expect(a['from'], 0);
      expect(a['to'], 2);
      final span = (line['e']! as num).toDouble() - t;
      final speed = (a['speed']! as num).toDouble();
      expect(speed, inInclusiveRange(clipSpeedMin, clipSpeedMax));
      expect(e - t, closeTo(2 / speed, 0.01));
      if (2 / span >= clipSpeedMin && 2 / span <= clipSpeedMax) {
        expect(e - t, closeTo(span, 0.01));
        expect(a.containsKey('note'), isFalse);
      }
    });

    test('before it is recorded, it is timed as clipLength', () {
      final plan = narrationPlan(_spec(clip: 'share'), null, format: 'wide');
      final a = _clips(plan).single;
      final t = (a['t']! as num).toDouble();
      // (No further than the next screen: here the end card.)
      final next = (plan['scenes']! as List)
          .cast<Map<String, Object?>>()
          .map((s) => (s['s']! as num).toDouble())
          .firstWhere((s) => s > t);
      expect(a['speed'], 1);
      expect(
        (a['e']! as num).toDouble(),
        closeTo(next < t + clipLength ? next : t + clipLength, 0.002),
      );
      expect(a.containsKey('frames'), isFalse);
    });

    test('from and to cut it; hold keeps its last frame to the next screen; '
        'nothing plays past a screen change', () {
      final spec = resolveClips(
        _spec(
          clip: {
            'flow': 'share',
            'from': 1,
            'to': 2.5,
            'speed': 1.5,
            'hold': true,
          },
        ),
        clip: (_) => const DeviceClip('d', 30, 120),
      );
      final plan = narrationPlan(spec, null);
      final a = _clips(plan).single;
      final end = ((plan['scenes']! as List).cast<Map<String, Object?>>())
          .firstWhere((s) => s['screen'] == 'end');
      expect(a['from'], 1);
      expect(a['to'], 2.5);
      expect(a['speed'], 1.5);
      expect(a['hold'], true);
      expect(a['e'], end['s']);
      // Without hold, a long clip stops as the end card comes.
      final long = narrationPlan(
        resolveClips(
          _spec(clip: 'share'),
          clip: (_) => const DeviceClip('d', 30, 3000),
        ),
        null,
      );
      final b = _clips(long).single;
      expect(
        (b['e']! as num).toDouble(),
        lessThanOrEqualTo(((long['scenes']! as List).last as Map)['s']! as num),
      );
    });
  });

  group('fitting a clip to its line', () {
    test('fit stretches or squeezes it within 0.75–1.5×', () {
      expect(clipSpeed('fit', length: 3, span: 2.5).speed, 1.2);
      expect(clipSpeed('fit', length: 2, span: 2.5).speed, 0.8);
      expect(clipSpeed('fit', length: 3, span: 2.5).note, isNull);
    });

    test('beyond that it is held at the limit and says so', () {
      final slow = clipSpeed('fit', length: 1.7, span: 3.6);
      expect(slow.speed, clipSpeedMin);
      expect(slow.note, contains('needs 0.47×'));
      expect(slow.note, contains('ending'));
      final fast = clipSpeed('fit', length: 6, span: 2);
      expect(fast.speed, clipSpeedMax);
      expect(fast.note, contains('needs 3.00×'));
      expect(fast.note, contains('running 2.0 s past the line'));
    });

    test('a rate plays as given; no speed is 1', () {
      expect(clipSpeed(1.25, length: 3, span: 1).speed, 1.25);
      expect(clipSpeed(null, length: 3, span: 1).speed, 1);
      expect(clipSpeed(9, length: 3, span: 1).speed, 4);
    });
  });

  group('trimming a recording', () {
    test('reads FFmpeg\'s freezes, one running to the end', () {
      const log = '''
[freezedetect] lavfi.freezedetect.freeze_start: 0
[freezedetect] lavfi.freezedetect.freeze_duration: 3.2
[freezedetect] lavfi.freezedetect.freeze_end: 3.2
[freezedetect] lavfi.freezedetect.freeze_start: 4.5
''';
      expect(parseFreezes(log, 7), [(s: 0.0, e: 3.2), (s: 4.5, e: 7.0)]);
    });

    test('a flow\'s clip starts as the screen first moves after its step, '
        'past the launch, and ends as it settles', () {
      // Given a launch moving at the step's time, then a still app, the
      // step's movement (stamped a second late), and a still sheet
      const still = [
        (s: 0.0, e: 30.0),
        (s: 31.0, e: 34.5),
        (s: 35.2, e: 40.0),
        (s: 41.4, e: 45.0),
      ];
      final cut = clipTrim(
        length: 45,
        flowStart: 39.2,
        flowEnd: 42.5,
        still: still,
      );
      expect(cut.from, closeTo(39.7, 1e-9));
      expect(cut.to, closeTo(41.9, 1e-9));
    });

    test('a recording by hand starts where it first moves', () {
      final cut = clipTrim(
        length: 10,
        still: const [(s: 0.0, e: 2.0), (s: 4.0, e: 5.0), (s: 8.0, e: 10.0)],
      );
      expect(cut, (from: 1.7, to: 8.5));
      // One that moves from the start keeps its start; one that never
      // settles keeps its end.
      expect(clipTrim(length: 6, still: const [(s: 2.0, e: 3.0)]), (
        from: 0.0,
        to: 6.0,
      ));
    });

    test('with nothing still, the flow\'s clock decides', () {
      expect(clipTrim(length: 30, flowStart: 10, flowEnd: 14), (
        from: 9.7,
        to: 15.5,
      ));
    });
  });

  group('reading a flow\'s run', () {
    test('the clip starts when its labelled step acted, by Maestro\'s log, '
        'and ends with the last step', () {
      // Given Maestro's debug output: a launch, a tap that waited 9 s for
      // its element before tapping, and a wait
      final dir = Directory.systemTemp.createTempSync('blaq_clip_flow');
      addTearDown(() => dir.deleteSync(recursive: true));
      final launch = DateTime(2026, 10, 17, 4, 35, 58, 271);
      int ms(DateTime t) => t.millisecondsSinceEpoch;
      final tap = launch.add(const Duration(milliseconds: 1396));
      File('${dir.path}/commands-(share.yaml).json').writeAsStringSync(
        jsonEncode([
          {
            'command': {
              'launchAppCommand': {'appId': 'a'},
            },
            'metadata': {'timestamp': ms(launch), 'duration': 1395},
          },
          {
            'command': {
              'tapOnElement': {'label': clipStartLabel},
            },
            'metadata': {'timestamp': ms(tap), 'duration': 11539},
          },
          {
            'command': {'waitForAnimationToEndCommand': <String, Object?>{}},
            'metadata': {'timestamp': ms(tap) + 11540, 'duration': 1532},
          },
        ]),
      );
      File('${dir.path}/maestro.log').writeAsStringSync(
        '04:35:59.029 [ INFO] maestro.Maestro.launchApp\$lambda\$2: Launching\n'
        '04:36:09.628 [ INFO] maestro.cli.runner.X: clip starts metadata\n'
        '04:36:09.640 [ INFO] maestro.Maestro.tap-HgV9Ck0: Tapping on element\n',
      );
      // When it is read
      final span = flowSpan(dir.path)!;
      // Then the clip starts as the tap was made, not as its step began
      expect(span.start, DateTime(2026, 10, 17, 4, 36, 9, 640));
      expect(
        span.end,
        DateTime.fromMillisecondsSinceEpoch(ms(tap) + 11540 + 1532),
      );
      // And with no log, as the step began
      File('${dir.path}/maestro.log').deleteSync();
      expect(flowSpan(dir.path)!.start, tap);
    });
  });

  group('starting a flow from the script', () {
    test('taps on text, points and typing become steps, from the clip\'s '
        'anchor; what can\'t be inferred is a TODO', () {
      final flow = clipFlow(
        _spec(),
        1,
        name: 'share',
        appId: 'app.example.trail',
        reel: 'trail',
      );
      expect(flow, contains('appId: app.example.trail\n---\n- launchApp:'));
      expect(flow, contains('TODO: start on the screen "home"'));
      expect(flow, contains('# - openLink: "yourapp://home"'));
      expect(flow, contains('permissions'));
      // The anchor before the clip is the reel's; it is listed, not done.
      expect(flow, contains('#   "menu": tap MenuButton'));
      expect(flow, isNot(contains('MenuButton"')));
      // The clip's anchor starts the cut.
      expect(
        flow,
        contains('- tapOn:\n    text: "Share"\n    label: "clip starts"'),
      );
      expect(flow, contains('# This clip plays from here.'));
      expect(flow, contains('- inputText: "Hello"'));
      expect(flow, contains('- tapOn:\n    point: "50%,92%"'));
      expect(flow, endsWith('- waitForAnimationToEnd\n'));
    });

    test('with no app id, a placeholder and a TODO; with no clip on the '
        'line, every anchor', () {
      final flow = clipFlow(_spec(), 0, name: 'card');
      expect(flow, contains('appId: com.example.app  # TODO'));
      expect(flow, contains('The reel draws a focus here.'));
      expect(flow, contains('TODO: what the app does on screen'));
      expect(() => clipFlow(_spec(), 3, name: 'x'), throwsRangeError);
    });

    test('the appId is read back for recording', () {
      expect(
        flowAppId('# x\nappId: app.example.trail\n---\n'),
        'app.example.trail',
      );
      expect(flowAppId('appId: "a.b"\n'), 'a.b');
      expect(flowAppId('- launchApp\n'), isNull);
    });
  });

  group('finding a clip for a reel', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('blaq_clips'));
    tearDown(() => root.deleteSync(recursive: true));
    String out() => '${root.path}/app_reels/out';
    DeviceClip find(Map<String, Object?> s) =>
        findClip(root: root.path, out: out(), settings: s);

    test('a recorded clip is found, with its frames, rate and length', () {
      _recorded(root, 'share');
      final c = find({'flow': 'share'});
      expect(c.dir, endsWith('app_reels/out/clips/share/frames-abcdef0123'));
      expect(c.fps, 30);
      expect(c.length, closeTo(0.1, 1e-9));
      expect(usesClips(_spec()), isTrue);
      expect(usesClips({'lines': const []}), isFalse);
    });

    test('a missing clip stops with the exact command', () {
      File('${root.path}/app_reels/clips/share.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('appId: a\n');
      expect(
        () => find({'flow': 'share'}),
        throwsA(
          isA<ClipError>().having(
            (e) => e.message,
            'message',
            'The device clip "share" cannot play: it has not been recorded. '
                'Record it first: `dart run blaq_reel clip record share '
                '--device ios`',
          ),
        ),
      );
    });

    test('a missing flow says how to start one', () {
      expect(
        () => find({'flow': 'share'}),
        throwsA(
          isA<ClipError>().having(
            (e) => e.message,
            'message',
            contains('clip new share --from <reel> --line <n>'),
          ),
        ),
      );
    });

    test('a changed flow or a rebuilt app makes it stale; the key follows '
        'flow, build, platform and device', () {
      // Given a clip recorded from a build reel.yaml names
      final build = File('${root.path}/build/app.apk')
        ..createSync(recursive: true)
        ..writeAsStringSync('one');
      File('${root.path}/app_reels/reel.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('clips:\n  android:\n    app: build/app.apk\n');
      final before = appBuildKey(build.path);
      _recorded(root, 'share', app: before);
      final m = ClipManifest.read(clipDir(out(), 'share'))!;
      File('${clipDir(out(), 'share')}/clip.json').writeAsStringSync(
        jsonEncode({
          ...jsonDecode(
                File('${clipDir(out(), 'share')}/clip.json').readAsStringSync(),
              )
              as Map,
          'platform': 'android',
        }),
      );
      expect(m.app, before);
      expect(find({'flow': 'share'}).frames, 3);
      // When the app is built again
      build.writeAsStringSync('two, longer');
      expect(appBuildKey(build.path), isNot(before));
      expect(
        () => find({'flow': 'share'}),
        throwsA(
          isA<ClipError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('built again'),
              contains('clip record share --device android'),
            ),
          ),
        ),
      );
      // And a changed flow is stale too
      final dir = clipDir(out(), 'share');
      expect(
        clipStale(dir, input: 'other'),
        'the flow changed since it was recorded',
      );
      final k = clipKey(source: 'a', app: 'b', platform: 'ios', device: 'X');
      expect(k, clipKey(source: 'a', app: 'b', platform: 'ios', device: 'X'));
      for (final other in [
        clipKey(source: 'z', app: 'b', platform: 'ios', device: 'X'),
        clipKey(source: 'a', app: null, platform: 'ios', device: 'X'),
        clipKey(source: 'a', app: 'b', platform: 'android', device: 'X'),
        clipKey(source: 'a', app: 'b', platform: 'ios', device: 'Y'),
      ]) {
        expect(other, isNot(k));
      }
    });

    test('a recording by hand is named by its file and imported', () {
      expect(clipNameOfFile('app_reels/clips/map.mp4'), 'map');
      File('${root.path}/app_reels/clips/map.mp4')
        ..createSync(recursive: true)
        ..writeAsStringSync('video');
      expect(
        () => find({'file': 'app_reels/clips/map.mp4'}),
        throwsA(
          isA<ClipError>().having(
            (e) => e.message,
            'message',
            contains(
              'Import it first: `dart run blaq_reel clip import '
              'app_reels/clips/map.mp4`',
            ),
          ),
        ),
      );
    });

    test('the studio lists clips and runs a recording as a job', () async {
      // Given a project with a recorded clip and an unrecorded one
      File('${root.path}/pubspec.yaml').writeAsStringSync('name: x\n');
      File('${root.path}/app_reels/reel.yaml')
        ..createSync(recursive: true)
        ..writeAsStringSync('out: app_reels/out\n');
      _recorded(root, 'share');
      File('${root.path}/app_reels/clips/map.yaml').writeAsStringSync('a');
      final recorded = <String>[];
      final studio = ClipStudio(
        Project(root),
        record: (project, name, {platform, log}) async {
          recorded.add(name);
          log?.call('done');
          return (
            dir: '',
            manifest: ClipManifest.read(clipDir(out(), 'share'))!,
            cached: false,
          );
        },
      );
      final server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((req) async {
        if (!await studio.handle(req)) {
          req.response.statusCode = 404;
          await req.response.close();
        }
      });
      final client = HttpClient();
      Future<Map<String, Object?>> call(String path, [Object? body]) async {
        final req = body == null
            ? await client.get('127.0.0.1', server.port, path)
            : await client.post('127.0.0.1', server.port, path);
        if (body != null) req.write(jsonEncode(body));
        final res = await req.close();
        return (jsonDecode(await utf8.decodeStream(res)) as Map)
            .cast<String, Object?>();
      }

      // When the editor asks for them, and records one
      final list = (await call('/api/clips'))['clips']! as List;
      final ok = await call('/api/clips/record', {'name': 'map'});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final after = await call('/api/clips');
      client.close();
      await server.close();
      // Then each has its state and command, and the job ran
      final byName = {
        for (final c in list.cast<Map<String, Object?>>()) c['name']: c,
      };
      expect(byName['share']!['state'], 'recorded');
      expect(byName['share']!['length'], 0.1);
      expect(byName['map']!['state'], 'it has not been recorded');
      expect(
        byName['map']!['command'],
        'dart run blaq_reel clip record map --device ios',
      );
      expect(ok['ok'], true);
      expect(recorded, ['map']);
      expect(((after['jobs']! as Map)['map'] as Map)['state'], 'done');
    });
  });
}
