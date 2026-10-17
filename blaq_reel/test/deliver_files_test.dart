import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/cli.dart';
import 'package:blaq_reel/cli/editor_page.dart';
import 'package:blaq_reel/cli/files.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/studio.dart';
import 'package:flutter_test/flutter_test.dart';

/// The files a render leaves beside a final (chapters, the poster image,
/// loops): how they are told apart from finals, listed, and cleaned up with
/// their video; and how the render command and the studio take the choices.
void main() {
  late Directory app;
  late Project project;

  setUp(() {
    app = Directory.systemTemp.createTempSync('blaq_reel_deliver_app');
    File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
    Directory('${app.path}/app_reels').createSync();
    File('${app.path}/app_reels/reel.yaml').writeAsStringSync('format: wide\n');
    project = Project(app);
  });
  tearDown(() => app.deleteSync(recursive: true));

  group('telling the files apart', () {
    const exts = [...renderExts, ...deliverExts];

    test('Given the files of a render, then each belongs to its reel', () {
      for (final n in [
        'promo-wide.mp4',
        'promo-wide.srt',
        'promo-wide.chapters.txt',
        'promo-wide.jpg',
        'promo-wide-4k.jpg',
        'promo-wide-loop.gif',
        'promo-wide-loop.webp',
        'promo-wide-loop.mp4',
        'promo-loop.gif',
        'promo.jpg',
      ]) {
        expect(
          isRenderOf(n, 'promo', exts: exts, loops: true),
          isTrue,
          reason: n,
        );
      }
    });

    test('Given another reel, a scratch file or a final alone, then they are '
        'not matched', () {
      expect(
        isRenderOf('promo-wide-loop.gif', 'promo', exts: exts),
        isFalse,
        reason: 'loops are only asked for by name',
      );
      for (final n in [
        'promo-wide.silent.mp4',
        'promos-wide.jpg',
        'promo-wide.chapters.txt.bak',
        'say-it-walkthrough-wide.jpg',
        'promo-wide-loop.png',
      ]) {
        expect(
          isRenderOf(n, 'promo', exts: exts, loops: true),
          isFalse,
          reason: n,
        );
      }
      // A loop's silent clip is not a final of the reel.
      expect(isRenderOf('promo-wide-loop.mp4', 'promo'), isFalse);
    });

    test('Given a reel\'s files, then they list each final with what sits '
        'beside it, loops last', () {
      final names = [
        'say-it-wide-loop.mp4',
        'say-it-wide.jpg',
        'say-it-wide.vtt',
        'say-it-wide-4k.mp4',
        'say-it-wide.chapters.txt',
        'say-it-wide-loop.gif',
        'say-it-wide.mp4',
        'say-it-wide.srt',
      ]..sort(compareOutputs);
      expect(names, [
        'say-it-wide.mp4',
        'say-it-wide.srt',
        'say-it-wide.vtt',
        'say-it-wide.chapters.txt',
        'say-it-wide.jpg',
        'say-it-wide-loop.gif',
        'say-it-wide-loop.mp4',
        'say-it-wide-4k.mp4',
      ]);
    });
  });

  group('cleaning up', () {
    late Directory out;

    void write(String name, int ageMinutes) {
      File('${out.path}/$name')
        ..writeAsStringSync(name)
        ..setLastModifiedSync(
          DateTime.now().subtract(Duration(minutes: ageMinutes)),
        );
    }

    List<String> names(Iterable<CleanItem> items) =>
        [for (final i in items) i.path.split('/').last]..sort();

    setUp(() => out = Directory(project.out)..createSync(recursive: true));

    test('Given files beside finals, when cleaned lightly, then they stay '
        'with their video', () {
      for (final n in [
        'new-wide.mp4',
        'new-wide.chapters.txt',
        'new-wide.jpg',
        'new-wide-loop.gif',
        'new-wide-loop.webp',
        'new-wide-loop.mp4',
      ]) {
        write(n, 1);
      }
      expect(cleanPlan(project), isEmpty);
    });

    test('Given older finals, when cleaned, then what sits beside each goes '
        'with it', () {
      for (final n in ['new-wide.mp4', 'new-wide.jpg', 'new-wide-loop.gif']) {
        write(n, 1);
      }
      for (final n in [
        'old-wide.mp4',
        'old-wide.srt',
        'old-wide.chapters.txt',
        'old-wide.jpg',
        'old-wide-loop.gif',
        'old-wide-loop.webp',
        'old-wide-loop.mp4',
      ]) {
        write(n, 60);
      }
      expect(names(cleanPlan(project, finals: true)), [
        'old-wide-loop.gif',
        'old-wide-loop.mp4',
        'old-wide-loop.webp',
        'old-wide.chapters.txt',
        'old-wide.jpg',
        'old-wide.mp4',
        'old-wide.srt',
      ]);
    });

    test('Given a 4K final beside an HD one, when only one is older, then the '
        'loop they share stays', () {
      write('a-wide.mp4', 60);
      write('a-wide-4k.mp4', 1);
      write('a-wide-loop.gif', 1);
      write('a-wide-4k.jpg', 1);
      write('a-wide.jpg', 60);
      expect(names(cleanPlan(project, finals: true)), [
        'a-wide.jpg',
        'a-wide.mp4',
      ]);
    });

    test('Given files whose video is gone, then they are cleaned, a poster '
        'image and loop with the rest', () {
      write('gone-wide.jpg', 5);
      write('gone-wide.chapters.txt', 5);
      write('gone-wide-loop.gif', 5);
      write('gone-wide-loop.webp', 5);
      expect(names(cleanPlan(project)), [
        'gone-wide-loop.gif',
        'gone-wide-loop.webp',
        'gone-wide.chapters.txt',
        'gone-wide.jpg',
      ]);
    });

    test(
      'Given a loop\'s clip, then it is not a final; a reel named so is',
      () {
        write('a-wide.mp4', 1);
        write('a-wide-loop.mp4', 1);
        write('b-wide-4k.mp4', 1);
        write('b-wide-loop.mp4', 1);
        write('spin-loop.mp4', 1);
        expect(isLoopClip(out.path, 'a-wide-loop.mp4'), isTrue);
        expect(isLoopClip(out.path, 'b-wide-loop.mp4'), isTrue);
        expect(isLoopClip(out.path, 'spin-loop.mp4'), isFalse);
        expect(isLoopClip(out.path, 'a-wide.mp4'), isFalse);
      },
    );

    test(
      'Given a reel whose own name ends in -loop, then its final is kept',
      () {
        write('spin-loop.mp4', 5);
        expect(cleanPlan(project), isEmpty);
        // Even as the only final left to be the "older" one it is a video.
        write('other.mp4', 1);
        expect(names(cleanPlan(project, finals: true)), ['spin-loop.mp4']);
      },
    );
  });

  group('the render command', () {
    Future<String> help() async {
      final out = StringBuffer();
      await runZoned(
        () => runCli(['render', '--help']),
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) => out.writeln(line),
        ),
      );
      return '$out';
    }

    test('Given --help, then chapters, the poster image and the loop are '
        'there', () async {
      final text = await help();
      for (final flag in [
        '--[no-]chapters',
        '--[no-]thumbnail',
        '--loop',
        '--loop-width',
        '--loop-fps',
      ]) {
        expect(text, contains(flag));
      }
    });

    test('Given a loop that cannot be, or a width or rate out of range, then '
        'it is a usage error', () async {
      expect(await runCli(['render', 'promo', '--loop', '9-4']), 64);
      expect(await runCli(['render', 'promo', '--loop', 'soon']), 64);
      expect(await runCli(['render', 'promo', '--loop', '4-4.5']), 64);
      expect(
        await runCli(['render', 'promo', '--loop', '2-6', '--loop-width', '5']),
        64,
      );
      expect(await runCli(['render', 'promo', '--loop-fps', '999']), 64);
      expect(await runCli(['render', 'promo', '--loop-width', 'wide']), 64);
    });
  });

  group('the editor\'s render dialog', () {
    test('Given the page, then it has a box for each and sends what they '
        'say with the render', () {
      for (final id in ['dChap', 'dThumb', 'dLoop', 'dFrom', 'dTo']) {
        expect(editorPage, contains('id="$id"'), reason: id);
      }
      expect(editorPage, contains('&chapters=\${'));
      expect(editorPage, contains('&thumbnail=\${'));
      expect(editorPage, contains("'off'"));
      expect(editorPage, contains('/api/final?reel='));
    });
  });

  group('the studio', () {
    late Studio studio;
    late Uri base;
    final client = HttpClient();

    setUp(() async {
      studio = Studio(
        project,
        reel: 'say-it',
        format: 'wide',
        port: 0,
        watch: false,
        render: false,
      );
      base = await studio.serve();
    });
    tearDown(() async => studio.close());

    Future<(int, String)> call(String method, String path) async {
      final req = await client.openUrl(method, base.resolve(path));
      final res = await req.close();
      return (res.statusCode, await utf8.decodeStream(res));
    }

    test('Given a render\'s files, when the outputs are asked for, then they '
        'are listed with the videos, the loops after', () async {
      final out = Directory(project.out)..createSync(recursive: true);
      for (final f in [
        'say-it-wide.mp4',
        'say-it-wide.srt',
        'say-it-wide.vtt',
        'say-it-wide.chapters.txt',
        'say-it-wide.jpg',
        'say-it-wide-loop.webp',
        'say-it-wide-loop.gif',
        'say-it-wide-loop.mp4',
        'other-wide.mp4',
        'other-wide.jpg',
        'say-it-wide.silent.mp4',
      ]) {
        File('${out.path}/$f').writeAsStringSync('x');
      }
      final (code, text) = await call('GET', '/api/n/outputs?reel=say-it');
      expect(code, 200);
      final list = (jsonDecode(text) as List).cast<Map<String, Object?>>();
      expect(
        [for (final o in list) o['file']],
        [
          'say-it-wide.mp4',
          'say-it-wide.srt',
          'say-it-wide.vtt',
          'say-it-wide.chapters.txt',
          'say-it-wide.jpg',
          'say-it-wide-loop.gif',
          'say-it-wide-loop.mp4',
          'say-it-wide-loop.webp',
        ],
      );
      expect(list.first['url'], '/out/say-it-wide.mp4');
    });

    test('Given the poster image and a loop, when fetched, then they are '
        'served as images', () async {
      final out = Directory(project.out)..createSync(recursive: true);
      for (final f in ['a.jpg', 'a-loop.gif', 'a-loop.webp']) {
        File('${out.path}/$f').writeAsStringSync('x');
      }
      for (final (name, type) in [
        ('a.jpg', 'image/jpeg'),
        ('a-loop.gif', 'image/gif'),
        ('a-loop.webp', 'image/webp'),
      ]) {
        final req = await client.getUrl(base.resolve('/out/$name'));
        final res = await req.close();
        await res.drain<void>();
        expect(res.headers.contentType?.mimeType, type, reason: name);
      }
    });

    test('Given a final render with a loop that cannot be, then it is '
        'refused, naming why', () async {
      for (final query in [
        'loop=9-4',
        'loop=soon',
        'loop=2-6&loopWidth=10',
        'loop=2-6&loopFps=500',
      ]) {
        final (code, text) = await call(
          'POST',
          '/api/final?reel=say-it&formats=wide&$query',
        );
        expect(code, 400, reason: query);
        final body = jsonDecode(text) as Map;
        expect(body['ok'], false);
        expect('${body['error']}', startsWith('loop'));
      }
    });
  });
}
