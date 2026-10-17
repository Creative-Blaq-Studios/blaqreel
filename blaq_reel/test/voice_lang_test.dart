import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/voice/home.dart';
import 'package:blaq_reel/cli/voice/kokoro.dart';
import 'package:blaq_reel/cli/voice/numbers.dart';
import 'package:blaq_reel/cli/voice/setup.dart';
import 'package:blaq_reel/cli/voice/sha1.dart';
import 'package:blaq_reel/cli/voice/take.dart';
import 'package:blaq_reel/cli/voice/whisper.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// Voicing and timing a reel in another language: which listening model,
/// whisper's `-l`, Kokoro's language from its voice, numbers heard as digits
/// in French and Portuguese, the checksum of a downloaded model, and a
/// language's voice files.
void main() {
  group('listening to another language', () {
    test(
      'Given a language, then whisper is told it, by its language alone',
      () {
        List<String> args(String? lang) => whisperArgs(
          model: '/m/ggml-base.bin',
          input: 'in.wav',
          outBase: 'out',
          language: lang ?? 'en',
        );
        String l(List<String> a) => a[a.indexOf('-l') + 1];
        expect(l(args(null)), 'en');
        expect(l(args('fr')), 'fr');
        expect(l(args('pt-br')), 'pt');
        expect(args('fr'), containsAllInOrder(['-dtw', 'base', '-nfa']));
      },
    );

    test('Given English, then the English model listens; any other language, '
        'the multilingual one', () {
      const home = BlaqHome('/h');
      expect(home.whisperModelFor('en'), '/h/models/ggml-base.en.bin');
      expect(home.whisperModelFor('en-gb'), '/h/models/ggml-base.en.bin');
      expect(home.whisperModelFor('fr'), '/h/models/ggml-base.bin');
      expect(home.whisperModelFor('pt-br'), '/h/models/ggml-base.bin');
    });

    test('Given only the English model, then French listening says to run '
        'setup for the multilingual one; with it, that is the model used', () {
      final dir = Directory.systemTemp.createTempSync('blaq_reel_home');
      addTearDown(() => dir.deleteSync(recursive: true));
      final home = BlaqHome(dir.path);
      Directory(home.bin).createSync(recursive: true);
      File('${home.bin}/whisper-cli').writeAsStringSync('');
      Directory(home.models).createSync(recursive: true);
      File(home.whisperModel).writeAsStringSync('');
      final env = {'PATH': ''};
      expect(Whisper.missing(home, env: env), isEmpty);
      expect(
        Whisper.missing(home, env: env, language: 'fr').single,
        contains('multilingual whisper model'),
      );
      File(home.whisperMultilingualModel).writeAsStringSync('');
      expect(Whisper.missing(home, env: env, language: 'fr'), isEmpty);
      final w = Whisper.locate(home, 'ffmpeg', language: 'fr');
      expect(w.model, home.whisperMultilingualModel);
      expect(w.language, 'fr');
      expect(dtwPreset(w.model), 'base');
    });

    test('Given a Kokoro voice, then it is phonemised in its own language', () {
      expect(kokoroLang('af_heart'), 'en-us');
      expect(kokoroLang('bf_emma'), 'en-gb');
      expect(kokoroLang('ff_siwis'), 'fr-fr');
      expect(kokoroLang('pf_dora'), 'pt-br');
      expect(kokoroLang('ef_dora'), 'es');
      expect(kokoroLang('if_sara'), 'it');
      expect(kokoroLang('hf_alpha'), 'hi');
      expect(kokoroLang('jf_alpha'), 'ja');
      expect(kokoroLang('zf_xiaobei'), 'cmn');
      expect(
        kokoroJob(
          const BlaqHome('/h'),
          voice: 'ff_siwis',
          speed: 1,
          jobs: const [],
        )['lang'],
        'fr-fr',
      );
    });
  });

  group('numbers heard as digits', () {
    test('French', () {
      expect(numberWordsIn('fr', 7), ['sept']);
      expect(numberWordsIn('fr', 17), ['dix-sept']);
      expect(numberWordsIn('fr', 21), ['vingt', 'et', 'un']);
      expect(numberWordsIn('fr', 42), ['quarante-deux']);
      expect(numberWordsIn('fr', 71), ['soixante', 'et', 'onze']);
      expect(numberWordsIn('fr', 77), ['soixante-dix-sept']);
      expect(numberWordsIn('fr', 80), ['quatre-vingts']);
      expect(numberWordsIn('fr', 81), ['quatre-vingt-un']);
      expect(numberWordsIn('fr', 99), ['quatre-vingt-dix-neuf']);
      expect(numberWordsIn('fr', 100), ['cent']);
      expect(numberWordsIn('fr', 200), ['deux', 'cents']);
      expect(numberWordsIn('fr', 760), ['sept', 'cent', 'soixante']);
      expect(numberWordsIn('fr', 1000), ['mille']);
      expect(numberWordsIn('fr', 80000), ['quatre-vingt', 'mille']);
      expect(numberWordsIn('fr', 2000000), ['deux', 'millions']);
    });

    test('Portuguese', () {
      expect(numberWordsIn('pt', 16), ['dezesseis']);
      expect(numberWordsIn('pt', 21), ['vinte', 'e', 'um']);
      expect(numberWordsIn('pt', 100), ['cem']);
      expect(numberWordsIn('pt', 101), ['cento', 'e', 'um']);
      expect(numberWordsIn('pt', 760), ['setecentos', 'e', 'sessenta']);
      expect(numberWordsIn('pt-br', 1500), ['mil', 'e', 'quinhentos']);
      expect(numberWordsIn('pt', 2340), [
        'dois',
        'mil',
        'trezentos',
        'e',
        'quarenta',
      ]);
    });

    test('Spanish, German, Italian, and a language with none', () {
      expect(numberWordsIn('es', 21), ['veintiuno']);
      expect(numberWordsIn('es', 31), ['treinta', 'y', 'uno']);
      expect(numberWordsIn('es', 100), ['cien']);
      expect(numberWordsIn('es', 760), ['setecientos', 'sesenta']);
      expect(numberWordsIn('de', 21), ['einundzwanzig']);
      expect(numberWordsIn('de', 760), ['siebenhundertsechzig']);
      expect(numberWordsIn('de', 1001), ['eintausendeins']);
      expect(numberWordsIn('it', 21), ['ventuno']);
      expect(numberWordsIn('it', 23), ['ventitré']);
      expect(numberWordsIn('it', 28), ['ventotto']);
      expect(numberWordsIn('it', 760), ['settecentosessanta']);
      expect(numberWordsIn('it', 2000), ['duemila']);
      expect(numberWordsIn('nl', 21), isNull);
    });

    test('Given French heard as digits, then the words take its time; a '
        'language with no words keeps the digits', () {
      final heard = spellOutNumbers(const [
        HeardWord('Ajoutez', 0, 0.5),
        HeardWord('12', 0.5, 1.0),
        HeardWord('480,', 1.0, 1.4),
        HeardWord('1 250', 1.4, 2.0),
      ], language: 'fr');
      expect(heard.map((w) => w.w), [
        'Ajoutez',
        'douze',
        'quatre',
        'cent',
        'quatre-vingts',
        'mille',
        'deux',
        'cent',
        'cinquante',
      ]);
      expect(heard[1].s, 0.5);
      expect(heard[1].e, 1.0);
      expect(heard.last.e, closeTo(2.0, 1e-9));
      expect(
        spellOutNumbers(const [HeardWord('21', 0, 1)], language: 'nl').single.w,
        '21',
      );
      // English is as it was.
      expect(spellOutNumbers(const [HeardWord('760', 0, 1)]).map((w) => w.w), [
        'seven',
        'hundred',
        'and',
        'sixty',
      ]);
    });
  });

  group('the multilingual model', () {
    test('Given known inputs, then SHA-1 is right', () {
      expect(
        sha1Hex(utf8.encode('')),
        'da39a3ee5e6b4b0d3255bfef95601890afd80709',
      );
      expect(
        sha1Hex(utf8.encode('abc')),
        'a9993e364706816aba3e25717850c26c9cd0d89d',
      );
      expect(
        sha1Hex(
          utf8.encode(
            'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
          ),
        ),
        '84983e441c3bd26ebaae4aa1f95129e5e54670f1',
      );
      expect(whisperModelSha1.keys, ['ggml-base.en.bin', 'ggml-base.bin']);
      expect(whisperMultilingualUrl, endsWith('/ggml-base.bin'));
    });

    test('Given a download whose checksum is wrong, then it is not kept; '
        'with the right one it is', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final body = utf8.encode('a model, in a manner of speaking');
      server.listen((req) {
        req.response
          ..contentLength = body.length
          ..add(body);
        req.response.close();
      });
      final dir = Directory.systemTemp.createTempSync('blaq_reel_dl');
      addTearDown(() => dir.deleteSync(recursive: true));
      final url = 'http://127.0.0.1:${server.port}/ggml-base.bin';
      await expectLater(
        downloadFile(url, '${dir.path}/m.bin', minBytes: 1, sha1: 'beef'),
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            contains('broken'),
          ),
        ),
      );
      expect(File('${dir.path}/m.bin').existsSync(), isFalse);
      expect(File('${dir.path}/m.bin.part').existsSync(), isFalse);
      await downloadFile(
        url,
        '${dir.path}/m.bin',
        minBytes: 1,
        sha1: sha1Hex(body),
      );
      expect(File('${dir.path}/m.bin').readAsBytesSync(), body);
    });
  });

  group('a language\'s voice files', () {
    late Directory app;
    late Project project;
    setUp(() {
      app = Directory.systemTemp.createTempSync('blaq_reel_lang_files');
      File('${app.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
      Directory('${app.path}/app_reels/specs').createSync(recursive: true);
      File('${app.path}/app_reels/specs/promo.json').writeAsStringSync(
        jsonEncode({
          'voice': {'provider': 'kokoro', 'voice': 'af_heart'},
          'lines': [
            {'screen': 'home', 'say': 'Slow?'},
            {'screen': 'home', 'say': 'Tap [add].'},
          ],
          'hooks': [
            {'say': 'Quick.'},
          ],
        }),
      );
      File('${app.path}/app_reels/specs/promo.fr.json').writeAsStringSync(
        jsonEncode({
          'language': 'fr',
          'voice': {'voice': 'ff_siwis'},
          'lines': [
            {'screen': 'home', 'say': 'Touchez [ajouter].'},
          ],
        }),
      );
      project = Project(app);
    });
    tearDown(() => app.deleteSync(recursive: true));

    test('Given a language or a hook, then it has its own take and timing, '
        'reads its own script, and shares the reel\'s line cache', () {
      final fr = VoiceFiles(project, 'promo.fr');
      expect(fr.dir, endsWith('app_reels/voice/promo.fr'));
      expect(fr.timing, endsWith('app_reels/voice/promo.fr/timing.json'));
      expect(fr.lines, endsWith('app_reels/voice/promo/lines'));
      expect(fr.language, 'fr');
      expect(fr.readScript().lines.single.words, ['Touchez', 'ajouter.']);
      expect(fr.readScript().voice['voice'], 'ff_siwis');
      final hook = VoiceFiles(project, 'promo.hook1');
      expect(hook.lines, endsWith('app_reels/voice/promo/lines'));
      expect(hook.language, 'en');
      expect(hook.readScript().lines.first.say, 'Quick.');
      expect(
        () => VoiceFiles(project, 'promo.de').readSpec(),
        throwsA(isA<CliError>()),
      );
    });
  });
}
