import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:blaq_reel/cli/hero.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/src/hero/clip.dart';
import 'package:flutter_test/flutter_test.dart';

/// A plain PNG of [w]×[h] in one colour, written by hand (no image
/// library): the picture a tiny real render puts on its card.
Uint8List _png(int w, int h, List<int> rgb) {
  final crcTable = List<int>.generate(256, (n) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = c & 1 != 0 ? 0xedb88320 ^ (c >> 1) : c >> 1;
    }
    return c;
  });
  int crc(List<int> bytes) {
    var c = 0xffffffff;
    for (final b in bytes) {
      c = crcTable[(c ^ b) & 0xff] ^ (c >> 8);
    }
    return c ^ 0xffffffff;
  }

  List<int> u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
  List<int> chunk(String type, List<int> data) {
    final body = [...ascii.encode(type), ...data];
    return [...u32(data.length), ...body, ...u32(crc(body))];
  }

  final raw = <int>[];
  for (var y = 0; y < h; y++) {
    raw.add(0);
    for (var x = 0; x < w; x++) {
      raw.addAll(rgb);
    }
  }
  return Uint8List.fromList([
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, //
    ...chunk('IHDR', [...u32(w), ...u32(h), 8, 2, 0, 0, 0]),
    ...chunk('IDAT', zlib.encode(raw)),
    ...chunk('IEND', []),
  ]);
}

final _chrome = findChrome();

void main() {
  group('the renderer\'s server', () {
    late Directory dir;
    late HeroServer server;
    late HttpClient client;
    final got = <int, int>{};
    setUp(() async {
      dir = Directory.systemTemp.createTempSync('hero_srv');
      File('${dir.path}/index.html').writeAsStringSync('<p>page</p>');
      File('${dir.path}/pic.png').writeAsBytesSync(_png(2, 2, [255, 0, 0]));
      got.clear();
      server = HeroServer(
        rendererDir: dir.path,
        job: {'name': 'test', 'frames': 2},
        textures: ['${dir.path}/pic.png'],
        frames: [0, 1],
        onFrame: (i, png, ms) => got[i] = png.length,
      );
      await server.start();
      client = HttpClient();
    });
    tearDown(() async {
      client.close(force: true);
      await server.close();
      dir.deleteSync(recursive: true);
    });

    Future<(int, List<int>)> get(String path) async {
      final req = await client.get('127.0.0.1', server.port, path);
      final res = await req.close();
      final body = await res.fold<List<int>>([], (a, b) => a..addAll(b));
      return (res.statusCode, body);
    }

    Future<int> post(String path, List<int> body, {String? ms}) async {
      final req = await client.post('127.0.0.1', server.port, path);
      if (ms != null) req.headers.set('X-Render-Ms', ms);
      req.add(body);
      final res = await req.close();
      await res.drain<void>();
      return res.statusCode;
    }

    test(
      'hands a page its job, pictures and frames, and takes them back',
      () async {
        // Given a fake page that does what hero.js does
        final (pageCode, page) = await get('/index.html');
        expect(pageCode, 200);
        expect(utf8.decode(page), '<p>page</p>');
        final (_, job) = await get('/job');
        expect(jsonDecode(utf8.decode(job)), {'name': 'test', 'frames': 2});
        final (texCode, tex) = await get('/tex/0');
        expect(texCode, 200);
        expect(tex.sublist(1, 4), ascii.encode('PNG'));
        await post(
          '/ready',
          utf8.encode(jsonEncode({'gpu': 'Fake GPU', 'software': false})),
        );
        expect((await server.ready.future)['gpu'], 'Fake GPU');
        // When it asks for frames until told it is done, sending each back
        final frames = <int>[];
        while (true) {
          final (_, next) = await get('/next');
          final m = jsonDecode(utf8.decode(next)) as Map;
          if (m['done'] == true) break;
          final i = m['frame'] as int;
          frames.add(i);
          expect(await post('/frame/$i', [1, 2, 3, i], ms: '12.5'), 200);
        }
        // Then every frame arrived, in order, and the render is done
        expect(frames, [0, 1]);
        expect(got, {0: 4, 1: 4});
        await server.done.future;
      },
    );

    test(
      'serves nothing outside the renderer and no unknown picture',
      () async {
        expect((await get('/../secret')).$1, 404);
        expect((await get('/tex/5')).$1, 404);
        expect(await post('/frame/9', [1]), 404);
      },
    );

    test('fails the render when the page reports an error', () async {
      final failed = expectLater(
        server.done.future,
        throwsA(isA<HeroRenderError>()),
      );
      await post('/error', utf8.encode(jsonEncode({'message': 'no WebGL'})));
      await failed;
    });
  });

  group('the studio\'s hero endpoints', () {
    test('list the scenes and start a draft in the background', () async {
      // Given an app with one hero scene, and a stand-in for the render
      final root = Directory.systemTemp.createTempSync('hero_studio');
      addTearDown(() => root.deleteSync(recursive: true));
      File('${root.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
      Directory('${root.path}/app_reels/hero').createSync(recursive: true);
      File('${root.path}/app_reels/reel.yaml').writeAsStringSync('out: out\n');
      File(
        '${root.path}/app_reels/hero/orbit.json',
      ).writeAsStringSync(jsonEncode({'mood': 'orbit', 'length': 3}));
      final asked = <String>[];
      final hero = HeroStudio(
        Project(root),
        render:
            (
              project,
              name, {
              String? format,
              bool draft = false,
              void Function(String line)? log,
              void Function(int done, int total)? progress,
            }) async {
              asked.add('$name $format $draft');
              progress?.call(1, 2);
              return const HeroResult(
                dir: 'd',
                video: null,
                cached: false,
                drawn: 1,
                gpu: 'test',
              );
            },
      );
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        if (!await hero.handle(req)) {
          req.response.statusCode = 404;
          await req.response.close();
        }
      });
      final client = HttpClient();
      addTearDown(() => client.close(force: true));
      Future<Map<String, Object?>> call(
        String method,
        String path, [
        Object? body,
      ]) async {
        final req = await client.open(method, '127.0.0.1', server.port, path);
        if (body != null) req.write(jsonEncode(body));
        final res = await req.close();
        return (jsonDecode(await utf8.decodeStream(res)) as Map).cast();
      }

      // When the editor lists them
      final list = await call('GET', '/api/hero?format=vertical');
      // Then the scene is there, not yet rendered
      final scenes = (list['scenes']! as List).cast<Map<String, Object?>>();
      expect(scenes.single['name'], 'orbit');
      expect(scenes.single['format'], 'vertical');
      expect(scenes.single['status'], 'it has not been rendered');
      // And asking for a draft starts one, which finishes
      expect(
        await call('POST', '/api/hero/render', {
          'name': 'orbit',
          'format': 'vertical',
        }),
        {'ok': true},
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(asked, ['orbit vertical true']);
      final jobs = (await call('GET', '/api/hero'))['jobs']! as Map;
      expect((jobs['orbit'] as Map)['state'], 'done');
    });
  });

  group('a real render', () {
    test(
      'draws a tiny scene in Chrome, then keeps it',
      () async {
        // Given an app with a brand, a one-screen catalogue and a scene of
        // three frames at 96×54 and 4 samples
        final root = Directory.systemTemp.createTempSync('hero_real');
        addTearDown(() => root.deleteSync(recursive: true));
        File('${root.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
        Directory('${root.path}/app_reels/hero').createSync(recursive: true);
        File('${root.path}/app_reels/reel.yaml').writeAsStringSync(
          'out: out\nbrand:\n  ink: "#17181A"\n  accent: "#FFD97A"\n  paper: "#F1F1F3"\n',
        );
        final cat = Directory('${root.path}/cat')..createSync();
        File(
          '${cat.path}/screen-0-0.png',
        ).writeAsBytesSync(_png(40, 80, [240, 240, 243]));
        File('${cat.path}/map.json').writeAsStringSync(
          jsonEncode({
            'screens': [
              {
                'id': 'home',
                'image': 'screen-0-0.png',
                'width': 20.0,
                'height': 40.0,
                'parts': [
                  {
                    'name': 'Card',
                    'rect': [2.0, 4.0, 16.0, 10.0],
                  },
                ],
              },
            ],
          }),
        );
        File('${root.path}/app_reels/hero/tiny.json').writeAsStringSync(
          jsonEncode({
            'mood': 'orbit',
            'length': 0.1,
            'size': [96, 54],
            'quality': {'spp': 4},
            'objects': [
              {'id': 'phone', 'face': 'home'},
              {'id': 'card', 'face': 'home/Card'},
              {'id': 'card2', 'off': true},
              {'id': 'card3', 'off': true},
            ],
          }),
        );
        final project = Project(root);
        final lines = <String>[];
        // When it renders
        final r = await renderHero(
          project,
          'tiny',
          catalogue: cat.path,
          video: false,
          log: lines.add,
        );
        // Then three frames are there and the record is complete
        expect(r.cached, isFalse);
        expect(r.drawn, 3);
        final dir = heroFramesDir(project.out, 'tiny', '96x54');
        for (var i = 0; i < 3; i++) {
          final f = File('$dir/${heroFrameName(i)}');
          expect(f.existsSync(), isTrue);
          final b = f.readAsBytesSync();
          // A 96×54 PNG.
          expect(b.sublist(16, 24), [0, 0, 0, 96, 0, 0, 0, 54]);
        }
        expect(HeroManifest.read(dir)!.complete, isTrue);
        // And rendering it again draws nothing
        final again = await renderHero(
          project,
          'tiny',
          catalogue: cat.path,
          video: false,
          log: lines.add,
        );
        expect(again.cached, isTrue);
        expect(again.drawn, 0);
      },
      skip: _chrome == null ? 'Chrome is not installed' : null,
      timeout: const Timeout(Duration(minutes: 3)),
    );
  });
}
