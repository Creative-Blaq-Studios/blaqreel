import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/cli.dart';
import 'package:blaq_reel/cli/claude_run.dart';
import 'package:blaq_reel/cli/editor_page.dart';
import 'package:blaq_reel/cli/files.dart';
import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/studio.dart';
import 'package:blaq_reel/cli/translate.dart';
import 'package:blaq_reel/cli/variants_cli.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// The files of a reel's languages and hooks: their names, how renders,
/// the library and clean tell them apart, which ones a command is asked
/// for, and the studio's switcher.
void main() {
  late Directory app;
  late Project project;

  Map<String, Object?> spec() => {
    'format': 'wide',
    'voice': {'provider': 'kokoro', 'voice': 'af_heart'},
    'lines': [
      {'screen': 'home', 'say': 'Lost a receipt?'},
      {'screen': 'home', 'say': 'Tap [add].'},
    ],
    'hooks': [
      {'say': 'One tap.'},
      {'say': 'Two taps.'},
    ],
  };

  setUp(() {
    app = Directory.systemTemp.createTempSync('blaq_reel_variant_files');
    File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
    Directory('${app.path}/app_reels/specs').createSync(recursive: true);
    File('${app.path}/app_reels/reel.yaml').writeAsStringSync('format: wide\n');
    File(
      '${app.path}/app_reels/specs/promo.json',
    ).writeAsStringSync(jsonEncode(spec()));
    File('${app.path}/app_reels/specs/promo.fr.json').writeAsStringSync(
      jsonEncode({
        'variantOf': 'promo',
        'language': 'fr',
        'source': translationSource(spec()),
        'voice': {'voice': 'ff_siwis'},
        'lines': [
          {'screen': 'home', 'say': 'Un reçu perdu ?'},
          {'screen': 'home', 'say': 'Touchez [ajouter].'},
        ],
        'hooks': [
          {'say': 'Un geste.'},
        ],
      }),
    );
    project = Project(app);
  });
  tearDown(() => app.deleteSync(recursive: true));

  group('telling the files apart', () {
    const exts = [...renderExts, ...deliverExts];
    bool of(String name, String reel, {bool variants = false}) =>
        isRenderOf(name, reel, exts: exts, loops: true, variants: variants);

    test('Given a language\'s files, then they belong to the language and '
        'not to the reel', () {
      for (final n in [
        'promo-wide.fr.mp4',
        'promo-wide-4k.fr.mp4',
        'promo.fr.mp4',
        'promo-wide.fr.srt',
        'promo-wide.fr.vtt',
        'promo-wide.fr.chapters.txt',
        'promo-wide.fr.jpg',
        'promo-wide-loop.fr.gif',
        'promo-wide-loop.fr.mp4',
      ]) {
        expect(of(n, 'promo.fr'), isTrue, reason: n);
        expect(of(n, 'promo'), isFalse, reason: n);
        expect(of(n, 'promo.pt'), isFalse, reason: n);
        expect(of(n, 'promo', variants: true), isTrue, reason: n);
      }
      expect(of('promo-wide.mp4', 'promo.fr'), isFalse);
    });

    test('Given hooks, then each file is its hook\'s, in any language', () {
      expect(of('promo-wide-hook2.mp4', 'promo.hook2'), isTrue);
      expect(of('promo-wide-hook2-4k.mp4', 'promo.hook2'), isTrue);
      expect(of('promo-wide-hook2.jpg', 'promo.hook2'), isTrue);
      expect(of('promo-wide-hook2-loop.gif', 'promo.hook2'), isTrue);
      expect(of('promo-wide-hook2.mp4', 'promo.hook1'), isFalse);
      expect(of('promo-wide-hook2.mp4', 'promo'), isFalse);
      expect(of('promo-wide-hook1.fr.mp4', 'promo.fr.hook1'), isTrue);
      expect(of('promo-wide-hook1.fr.mp4', 'promo.hook1'), isFalse);
      expect(of('promo-wide-hook1.fr.mp4', 'promo', variants: true), isTrue);
      expect(of('promo-hook1-wide.mp4', 'promo.hook1'), isFalse);
    });

    test('Given a reel\'s files in two languages, then each final comes with '
        'what sits beside it', () {
      final names = [
        'promo-wide-loop.fr.gif',
        'promo-wide.fr.jpg',
        'promo-wide.jpg',
        'promo-wide.fr.mp4',
        'promo-wide.srt',
        'promo-wide.fr.chapters.txt',
        'promo-wide.mp4',
        'promo-wide.fr.srt',
        'promo-wide-loop.gif',
      ]..sort(compareOutputs);
      expect(names, [
        'promo-wide.mp4',
        'promo-wide.srt',
        'promo-wide.jpg',
        'promo-wide-loop.gif',
        'promo-wide.fr.mp4',
        'promo-wide.fr.srt',
        'promo-wide.fr.chapters.txt',
        'promo-wide.fr.jpg',
        'promo-wide-loop.fr.gif',
      ]);
    });
  });

  group('cleaning up', () {
    late Directory out;
    void write(String name, int ageMinutes) => File('${out.path}/$name')
      ..writeAsStringSync(name)
      ..setLastModifiedSync(
        DateTime.now().subtract(Duration(minutes: ageMinutes)),
      );
    List<String> names(Iterable<CleanItem> items) =>
        [for (final i in items) i.path.split('/').last]..sort();

    setUp(() => out = Directory(project.out)..createSync(recursive: true));

    test('Given a language\'s and a hook\'s files beside their finals, then '
        'a light clean keeps them all', () {
      for (final n in [
        'promo-wide.fr.mp4',
        'promo-wide.fr.srt',
        'promo-wide.fr.jpg',
        'promo-wide.fr.chapters.txt',
        'promo-wide-loop.fr.gif',
        'promo-wide-loop.fr.mp4',
        'promo-wide-hook1.mp4',
        'promo-wide-hook1.jpg',
        'promo-wide-hook1-loop.gif',
      ]) {
        write(n, 1);
      }
      expect(cleanPlan(project), isEmpty);
    });

    test('Given a language\'s 4K final only, then its loop stays with it; '
        'with the video gone, its files go', () {
      write('promo-wide-4k.fr.mp4', 1);
      write('promo-wide-loop.fr.gif', 1);
      write('promo-wide.pt.jpg', 1);
      write('promo-wide-loop.pt.webp', 1);
      expect(names(cleanPlan(project)), [
        'promo-wide-loop.pt.webp',
        'promo-wide.pt.jpg',
      ]);
    });

    test('Given an older language final, when finals are cleaned, then what '
        'sits beside it goes with it', () {
      write('promo-wide.fr.mp4', 30);
      write('promo-wide.fr.srt', 30);
      write('promo-wide-loop.fr.gif', 30);
      write('promo-wide-hook1.mp4', 1);
      expect(names(cleanPlan(project, finals: true)), [
        'promo-wide-loop.fr.gif',
        'promo-wide.fr.mp4',
        'promo-wide.fr.srt',
      ]);
    });
  });

  group('which variants a command is asked for', () {
    test('Given --lang and --hooks, then the names are the reel\'s '
        'languages and hooks', () {
      expect(variantNames(project, 'promo'), ['promo']);
      expect(variantNames(project, 'promo', lang: 'fr'), ['promo.fr']);
      expect(variantNames(project, 'promo.fr'), ['promo.fr']);
      expect(variantNames(project, 'promo', lang: 'all'), [
        'promo',
        'promo.fr',
      ]);
      expect(variantNames(project, 'promo', lang: 'en'), ['promo']);
      expect(variantNames(project, 'promo', hooks: true), [
        'promo.hook1',
        'promo.hook2',
      ]);
      expect(variantNames(project, 'promo', lang: 'all', hooks: true), [
        'promo.hook1',
        'promo.hook2',
        'promo.fr.hook1',
      ]);
    });

    test('Given a language not translated, or no hooks, then it says what '
        'to do', () {
      expect(
        () => variantNames(project, 'promo', lang: 'de'),
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            contains('translate promo --to de'),
          ),
        ),
      );
      File(
        '${app.path}/app_reels/specs/plain.json',
      ).writeAsStringSync(jsonEncode({...spec()}..remove('hooks')));
      expect(
        () => variantNames(project, 'plain', hooks: true),
        throwsA(isA<CliError>()),
      );
      expect(
        () => variantNames(project, 'promo', lang: 'not a tag'),
        throwsA(isA<CliError>()),
      );
    });

    test('Given --help, then render, voice, align and stills take --lang, '
        'render and voice --hooks, draft --hooks N', () async {
      Future<String> help(List<String> args) async {
        final out = StringBuffer();
        await runZoned(
          () => runCli([...args, '--help']),
          zoneSpecification: ZoneSpecification(
            print: (self, parent, zone, line) => out.writeln(line),
          ),
        );
        return '$out';
      }

      for (final c in ['render', 'voice', 'align', 'stills', 'script']) {
        expect(await help([c]), contains('--lang'), reason: c);
      }
      expect(await help(['render']), contains('--hooks'));
      expect(await help(['voice']), contains('--hooks'));
      expect(await help(['draft']), contains('--hooks'));
      expect(await help(['translate']), contains('--to'));
    });
  });

  group('the studio', () {
    late Studio studio;
    late Uri base;
    final client = HttpClient();
    final asked = <List<String>>[];

    setUp(() async {
      asked.clear();
      studio = Studio(
        project,
        reel: 'promo',
        format: 'wide',
        port: 0,
        watch: false,
        render: false,
        translator:
            (
              project,
              reel,
              langs, {
              bool force = false,
              void Function(ClaudeRun run)? onUpdate,
              void Function(String message)? log,
            }) async {
              asked.add(langs);
              log?.call('Translating $reel');
              return [
                for (final l in langs)
                  TranslateOutcome(
                    l,
                    'app_reels/specs/$reel.$l.json',
                    translation: Translation(l, const {}),
                  ),
              ];
            },
      );
      base = await studio.serve();
    });
    tearDown(() async => studio.close());

    Future<(int, String)> call(
      String method,
      String path, [
      Object? body,
    ]) async {
      final req = await client.openUrl(method, base.resolve(path));
      if (body != null) req.add(utf8.encode(jsonEncode(body)));
      final res = await req.close();
      return (res.statusCode, await utf8.decodeStream(res));
    }

    test('Given a reel with a language and hooks, then the switcher lists '
        'them, and the reel list leaves the language out', () async {
      final (code, text) = await call('GET', '/api/n/variants?reel=promo');
      expect(code, 200);
      final v = jsonDecode(text) as Map<String, Object?>;
      expect(v['own'], 'en');
      final langs = (v['languages']! as List).cast<Map<String, Object?>>();
      expect(langs.single['id'], 'promo.fr');
      expect(langs.single['current'], isTrue);
      expect(langs.single['take'], isFalse);
      expect(
        [
          for (final h in (v['hooks']! as List).cast<Map<String, Object?>>())
            h['id'],
        ],
        ['promo.hook1', 'promo.hook2'],
      );
      final (_, fr) = await call('GET', '/api/n/variants?reel=promo.fr');
      expect(
        [
          for (final h
              in ((jsonDecode(fr) as Map)['hooks']! as List)
                  .cast<Map<String, Object?>>())
            h['id'],
        ],
        ['promo.fr.hook1'],
      );
      final (_, specs) = await call('GET', '/api/specs');
      expect(
        [
          for (final s
              in (jsonDecode(specs) as List).cast<Map<String, Object?>>())
            s['name'],
        ],
        ['promo'],
      );
    });

    test('Given a language, then its spec reads laid over the reel and its '
        'plan is in its words', () async {
      final (code, text) = await call('GET', '/api/spec?name=promo.fr');
      expect(code, 200);
      final s = jsonDecode(text) as Map<String, Object?>;
      expect(s['format'], 'wide');
      expect(((s['lines']! as List)[1] as Map)['say'], 'Touchez [ajouter].');
      final (pc, plan) = await call(
        'GET',
        '/api/n/plan?reel=promo.fr&format=wide',
      );
      expect(pc, 200);
      expect(
        (((jsonDecode(plan) as Map)['lines']! as List).first as Map)['text'],
        'Un reçu perdu ?',
      );
      final (hc, hook) = await call(
        'GET',
        '/api/n/plan?reel=promo.hook2&format=wide',
      );
      expect(hc, 200);
      expect(
        (((jsonDecode(hook) as Map)['lines']! as List).first as Map)['text'],
        'Two taps.',
      );
    });

    test('Given a language edited in the studio, then only what changed is '
        'saved beside the reel, and a hook is not saved', () async {
      final (_, text) = await call('GET', '/api/spec?name=promo.fr');
      final s = jsonDecode(text) as Map<String, Object?>;
      s['look'] = 'glass';
      final (code, _) = await call('PUT', '/api/spec?name=promo.fr', s);
      expect(code, 200);
      final file =
          jsonDecode(
                File(
                  '${app.path}/app_reels/specs/promo.fr.json',
                ).readAsStringSync(),
              )
              as Map<String, Object?>;
      expect(file['look'], 'glass');
      expect(file['variantOf'], 'promo');
      expect(file['source'], translationSource(spec()));
      expect(file.containsKey('format'), isFalse);
      final english =
          jsonDecode(
                File(
                  '${app.path}/app_reels/specs/promo.json',
                ).readAsStringSync(),
              )
              as Map<String, Object?>;
      expect(english.containsKey('look'), isFalse);
      final (hc, why) = await call('PUT', '/api/spec?name=promo.hook1', s);
      expect(hc, 409);
      expect(why, contains('hook'));
    });

    test('Given Translate, then a job asks for the languages and reports '
        'what it made', () async {
      final (code, text) = await call('POST', '/api/n/translate', {
        'reel': 'promo',
        'to': ['pt', 'es'],
      });
      expect(code, 200);
      final id = (jsonDecode(text) as Map)['id'];
      Map<String, Object?> job = {};
      for (var i = 0; i < 50 && job['state'] != 'done'; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        job =
            jsonDecode((await call('GET', '/api/n/job?id=$id')).$2)
                as Map<String, Object?>;
      }
      expect(job['state'], 'done');
      expect(job['kind'], 'translate');
      expect(asked.single, ['pt', 'es']);
      final made = ((job['result']! as Map)['translations']! as List)
          .cast<Map<String, Object?>>();
      expect([for (final m in made) m['lang']], ['pt', 'es']);
      final (bad, _) = await call('POST', '/api/n/translate', {
        'reel': 'promo',
        'to': 'not a tag',
      });
      expect(bad, 422);
    });

    test('Given the editor page, then it has the switcher and the Translate '
        'action', () {
      expect(editorPage, contains('id="varBtn"'));
      expect(editorPage, contains('/api/n/variants?reel='));
      expect(editorPage, contains('/api/n/translate'));
      expect(editorPage, contains('Translate…'));
    });
  });
}
