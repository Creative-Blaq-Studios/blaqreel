import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/voice/elevenlabs.dart';
import 'package:blaq_reel/cli/voice/home.dart';
import 'package:blaq_reel/cli/voice/kokoro.dart';
import 'package:blaq_reel/cli/voice/providers.dart';
import 'package:blaq_reel/cli/voice/say.dart';
import 'package:blaq_reel/cli/voice/setup.dart';
import 'package:blaq_reel/cli/voice/take.dart';
import 'package:blaq_reel/cli/voice/voice.dart';
import 'package:blaq_reel/cli/voice/wav.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

bool get _hasFfmpeg {
  try {
    return Process.runSync('ffmpeg', ['-version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('blaq_reel_voice_t'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Project app() {
    File('${tmp.path}/pubspec.yaml').writeAsStringSync('name: tiny\n');
    Directory('${tmp.path}/app_reels/specs').createSync(recursive: true);
    File('${tmp.path}/app_reels/reel.yaml').writeAsStringSync('format: wide\n');
    return Project(tmp);
  }

  group('what a line is called in the cache', () {
    String key({
      String text = 'Tap the mic,',
      String provider = 'kokoro',
      String voice = 'af_heart',
      double speed = 1,
    }) => lineKey(text: text, provider: provider, voice: voice, speed: speed);

    test('Given the same line twice, then the key is the same and tidy', () {
      expect(key(), key());
      expect(key(), matches(RegExp(r'^[0-9a-f]{16}$')));
    });

    test(
      'Given any of text, provider, voice or speed changed, then the key changes',
      () {
        final base = key();
        expect(key(text: 'Tap the mic'), isNot(base));
        expect(key(provider: 'say'), isNot(base));
        expect(key(voice: 'af_nova'), isNot(base));
        expect(key(speed: 0.9), isNot(base));
      },
    );

    test('Given a known string, then the hash is the FNV-1a we expect', () {
      // FNV-1a 64 of "a" is af63dc4c8601ec8c.
      expect(fnv64('a'), 'af63dc4c8601ec8c');
      expect(fnv64(''), 'cbf29ce484222325');
    });

    test('Given a line, when cached, then it is read back with its words', () {
      final cache = LineCache('${tmp.path}/lines');
      final pcm = Pcm(24000, Int16List.fromList([1, 2, 3]));
      cache.write(
        'abc',
        pcm,
        note: {'text': 'x'},
        words: const [HeardWord('x', 0.1, 0.2)],
      );
      final hit = cache.read('abc')!;
      expect(hit.pcm.samples, [1, 2, 3]);
      expect(hit.words!.single.w, 'x');
      expect(hit.words!.single.s, 0.1);
      cache.evict('abc');
      expect(cache.read('abc'), isNull);
    });

    test(
      'Given words, when shifted, then they move and never go below zero',
      () {
        final moved = shiftWords(const [HeardWord('a', 0.5, 1.0)], -0.7);
        expect(moved.single.s, 0);
        expect(moved.single.e, closeTo(0.3, 1e-9));
      },
    );
  });

  group('options', () {
    test('Given a spec voice, then its provider, voice and speed are read', () {
      final o = VoiceOptions.fromSpec({
        'provider': 'elevenlabs',
        'voice': 'abc',
        'speed': 1.1,
      });
      expect((o.provider, o.voice, o.speed), ('elevenlabs', 'abc', 1.1));
    });

    test('Given a recording in the spec, then the provider is file', () {
      expect(VoiceOptions.fromSpec({'audio': 'a.wav'}).provider, 'file');
    });

    test(
      'Given Kokoro and a pace but no speed, then speed follows the pace',
      () {
        final o = VoiceOptions.fromSpec({'pace': 150});
        expect(o.provider, 'kokoro');
        expect(o.speed, closeTo(150 / kokoroNaturalPace, 1e-9));
      },
    );

    test('Given a speed as well as a pace, then the speed wins', () {
      expect(VoiceOptions.fromSpec({'pace': 150, 'speed': 0.9}).speed, 0.9);
    });

    test('Given another provider and a pace, then speed stays at 1', () {
      expect(VoiceOptions.fromSpec({'provider': 'say', 'pace': 150}).speed, 1);
    });

    test('Given options, when one value is replaced, then the rest stay', () {
      const o = VoiceOptions(provider: 'say', voice: 'Tessa', speed: 0.8);
      final c = o.copyWith(speed: 1.2);
      expect((c.provider, c.voice, c.speed), ('say', 'Tessa', 1.2));
    });
  });

  group('providers', () {
    test('Given each provider name, then its defaults are filled in', () {
      final p = app();
      final k = speechProvider(
        const VoiceOptions(),
        p,
        home: BlaqHome(tmp.path),
      );
      expect(
        (k.id, k.voice, k.source),
        ('kokoro', 'af_heart', 'kokoro:af_heart'),
      );
      // Kokoro reports its own word times: no listening.
      expect(k.timesWords, isTrue);
      final e = speechProvider(
        const VoiceOptions(provider: 'elevenlabs'),
        p,
        env: {'ELEVENLABS_API_KEY': 'k'},
      );
      expect(e.id, 'elevenlabs');
      expect(e.voice, elevenLabsDefaultVoice);
      expect(e.timesWords, isTrue);
      final s = speechProvider(const VoiceOptions(provider: 'say'), p);
      expect(s.source, 'say:Tessa');
      expect(s.notice, contains('drafts'));
    });

    test('Given an unknown provider, then the error names the choices', () {
      expect(
        () => speechProvider(const VoiceOptions(provider: 'nope'), app()),
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            contains('kokoro'),
          ),
        ),
      );
    });

    test(
      'Given a Kokoro job, then it names the model, voice, speed and lines',
      () {
        final home = BlaqHome('/h/.blaqreel');
        final job = kokoroJob(
          home,
          voice: 'bf_emma',
          speed: 0.8,
          jobs: [SynthJob('Hello.', '/t/a.wav')],
        );
        expect(job['model'], '/h/.blaqreel/kokoro/kokoro-v1.0.int8.onnx');
        expect(job['voices'], '/h/.blaqreel/kokoro/voices-v1.0.bin');
        expect(job['espeak_data'], '/h/.blaqreel/kokoro/esd');
        expect(job['speed'], 0.8);
        expect(job['lang'], 'en-gb');
        expect(job['lines'], [
          {'text': 'Hello.', 'out': '/t/a.wav'},
        ]);
        expect(kokoroLang('af_heart'), 'en-us');
      },
    );

    test(
      'Given no environment, then Kokoro says what is missing and what to run',
      () {
        final k = speechProvider(
          const VoiceOptions(),
          app(),
          home: BlaqHome('${tmp.path}/nowhere'),
        );
        expect(
          k.check,
          throwsA(
            isA<CliError>().having(
              (e) => e.message,
              'message',
              allOf(contains('voice setup'), contains('Python environment')),
            ),
          ),
        );
      },
    );

    test('Given a speed, then say gets a rate in steps of words a minute', () {
      expect(sayRate(1), sayBaseRate);
      expect(sayRate(0.5), 86);
      expect(sayRate(10), 400);
    });
  });

  group('ElevenLabs', () {
    test('Given character times, then words are runs between spaces', () {
      // "Hi you." with a space between.
      final words = wordsFromAlignment({
        'characters': ['H', 'i', ' ', 'y', 'o', 'u', '.'],
        'character_start_times_seconds': [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6],
        'character_end_times_seconds': [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7],
      });
      expect(words.map((w) => w.w), ['Hi', 'you.']);
      expect((words[0].s, words[0].e), (0.0, 0.2));
      expect((words[1].s, words[1].e), (0.3, 0.7));
    });

    test(
      'Given leading, doubled and trailing spaces, then no empty words appear',
      () {
        final words = wordsFromAlignment({
          'characters': [' ', 'a', ' ', ' ', 'b', ' '],
          'character_start_times_seconds': [0, 0.1, 0.2, 0.3, 0.4, 0.5],
          'character_end_times_seconds': [0.1, 0.2, 0.3, 0.4, 0.5, 0.6],
        });
        expect(words.map((w) => w.w), ['a', 'b']);
        expect(words[1].s, 0.4);
      },
    );

    test('Given no alignment, then no words', () {
      expect(wordsFromAlignment({}), isEmpty);
    });

    test(
      'Given a speed other than 1, then it goes in the voice settings, clamped',
      () {
        final plain = elevenLabsBody('Hi', model: 'm', speed: 1);
        expect(plain.containsKey('voice_settings'), isFalse);
        expect(plain['model_id'], 'm');
        final fast = elevenLabsBody('Hi', model: 'm', speed: 2);
        expect((fast['voice_settings']! as Map)['speed'], 1.2);
      },
    );

    test('Given error bodies, then a reason is found', () {
      expect(
        elevenLabsReason('{"detail": {"status": "x", "message": "Bad voice"}}'),
        'Bad voice',
      );
      expect(elevenLabsReason('{"detail": "Nope"}'), 'Nope');
      expect(elevenLabsReason('not json'), isNull);
    });

    test(
      'Given no key, then the error says how to set it, and shows no value',
      () {
        final p = ElevenLabsProvider(
          voice: 'v',
          speed: 1,
          ffmpeg: 'ffmpeg',
          env: {},
        );
        expect(
          p.check,
          throwsA(
            isA<CliError>().having(
              (e) => e.message,
              'message',
              contains('ELEVENLABS_API_KEY is not set'),
            ),
          ),
        );
      },
    );

    test(
      'Given a service answering, then the line is voiced with its word times',
      () async {
        // A stand-in for the service, on this machine.
        final seen = <Map<String, Object?>>[];
        final server = await HttpServer.bind('127.0.0.1', 0);
        addTearDown(() => server.close(force: true));
        final audio = Pcm(
          24000,
          Int16List.fromList(List.generate(2400, (i) => (i % 50) * 200)),
        ).toWav();
        server.listen((req) async {
          final body = await utf8.decoder.bind(req).join();
          seen.add({
            'path': req.uri.path,
            'key': req.headers.value('xi-api-key'),
            'body': jsonDecode(body),
            'format': req.uri.queryParameters['output_format'],
          });
          req.response.headers.contentType = ContentType.json;
          req.response.write(
            jsonEncode({
              'audio_base64': base64Encode(audio),
              'alignment': {
                'characters': ['H', 'i'],
                'character_start_times_seconds': [0.0, 0.05],
                'character_end_times_seconds': [0.05, 0.1],
              },
            }),
          );
          await req.response.close();
        });
        final p = ElevenLabsProvider(
          voice: 'voice123',
          speed: 1,
          ffmpeg: 'ffmpeg',
          env: {'ELEVENLABS_API_KEY': 'secret-key'},
          base: Uri.parse('http://127.0.0.1:${server.port}'),
        );
        final job = SynthJob('Hi', '${tmp.path}/hi.wav');
        final done = <String>[];
        await p.synthesize([job], (j) async => done.add(j.text));

        expect(done, ['Hi']);
        expect(
          seen.single['path'],
          '/v1/text-to-speech/voice123/with-timestamps',
        );
        expect(seen.single['key'], 'secret-key');
        expect((seen.single['body']! as Map)['text'], 'Hi');
        expect(job.words!.single.w, 'Hi');
        final wav = Pcm.parse(File(job.wav).readAsBytesSync());
        expect(wav.rate, lineRate);
        expect(wav.seconds, closeTo(0.1, 0.02));
      },
      skip: _hasFfmpeg ? false : 'FFmpeg is not installed',
    );

    test(
      'Given a refused key, then the error does not repeat the key',
      () async {
        final server = await HttpServer.bind('127.0.0.1', 0);
        addTearDown(() => server.close(force: true));
        server.listen((req) async {
          req.response.statusCode = 401;
          req.response.write('{"detail": {"message": "Invalid API key"}}');
          await req.response.close();
        });
        final p = ElevenLabsProvider(
          voice: 'v',
          speed: 1,
          ffmpeg: 'ffmpeg',
          env: {'ELEVENLABS_API_KEY': 'sk-very-secret'},
          base: Uri.parse('http://127.0.0.1:${server.port}'),
        );
        await expectLater(
          p.synthesize([SynthJob('Hi', '${tmp.path}/x.wav')], (_) async {}),
          throwsA(
            isA<CliError>().having(
              (e) => e.message,
              'message',
              allOf(contains('401'), isNot(contains('sk-very-secret'))),
            ),
          ),
        );
      },
    );
  });

  group('where the tools live', () {
    test(
      'Given an environment, then the home is BLAQREEL_HOME or ~/.blaqreel',
      () {
        expect(BlaqHome.of({'HOME': '/u/me'}).root, '/u/me/.blaqreel');
        expect(BlaqHome.of({'HOME': '/u/me/'}).root, '/u/me/.blaqreel');
        expect(
          BlaqHome.of({'HOME': '/u/me', 'BLAQREEL_HOME': '/x/b'}).root,
          '/x/b',
        );
        expect(() => BlaqHome.of({}), throwsA(isA<CliError>()));
      },
    );

    test('Given the home, then every path sits under it', () {
      const h = BlaqHome('/h/.blaqreel');
      expect(h.whisperModel, '/h/.blaqreel/models/ggml-base.en.bin');
      expect(h.espeakData.length, lessThan(160));
      expect(h.kokoroScript, '/h/.blaqreel/kokoro/synth.py');
    });

    test('Given Python versions, then only 3.10 to 3.13 are taken', () {
      expect(pythonVersion('Python 3.13.7\n'), '3.13.7');
      expect(pythonVersion('nothing'), isNull);
      expect(pythonIsSupported('3.9.6'), isFalse);
      expect(pythonIsSupported('3.10.0'), isTrue);
      expect(pythonIsSupported('3.13.7'), isTrue);
      expect(pythonIsSupported('3.14.0'), isFalse);
      expect(pythonIsSupported('2.7.18'), isFalse);
    });

    test(
      'Given whisper-cli in several places, then the home\'s comes first',
      () {
        final bin = Directory('${tmp.path}/bin')..createSync();
        File('${bin.path}/whisper-cli').writeAsStringSync('#!/bin/sh\n');
        // On the PATH alone, it is found there.
        expect(
          findProgram('whisper-cli', env: {'PATH': bin.path}),
          '${bin.path}/whisper-cli',
        );
        expect(
          findProgram('whisper-cli', env: {'PATH': '/nonexistent'}),
          isNull,
        );
        // WHISPER_CLI names it outright.
        final home = BlaqHome('${tmp.path}/home');
        expect(
          findWhisperCli(home, env: {'WHISPER_CLI': '${bin.path}/whisper-cli'}),
          '${bin.path}/whisper-cli',
        );
        // One in ~/.blaqreel/bin wins over the PATH.
        Directory('${tmp.path}/home/bin').createSync(recursive: true);
        File(
          '${tmp.path}/home/bin/whisper-cli',
        ).writeAsStringSync('#!/bin/sh\n');
        expect(
          findWhisperCli(home, env: {'PATH': bin.path}),
          '${tmp.path}/home/bin/whisper-cli',
        );
      },
    );

    test('Given nothing set up, then doctor lists what to do, never a key', () {
      final checks = checkVoiceTools(
        home: BlaqHome('${tmp.path}/none'),
        env: {'PATH': '/nonexistent', 'ELEVENLABS_API_KEY': 'sk-secret-value'},
      );
      expect(checks.where((c) => !c.ok).length, greaterThanOrEqualTo(2));
      final text = checks.map((c) => '${c.name} ${c.fix}').join('\n');
      expect(text, contains('brew install whisper.cpp'));
      expect(text, contains('voice setup'));
      expect(text, isNot(contains('sk-secret-value')));
      final eleven = checks.firstWhere((c) => c.name.contains('ELEVENLABS'));
      expect(eleven.ok, isTrue);
      expect(eleven.name, contains('is set'));
    });
  });

  group('a reel\'s files', () {
    test('Given no spec, then the error says which file is missing', () {
      expect(
        () => VoiceFiles(app(), 'nope').readScript(),
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            contains('app_reels/specs/nope.json'),
          ),
        ),
      );
    });

    test('Given a spec without lines, then it is not voiced', () {
      final p = app();
      File(
        '${tmp.path}/app_reels/specs/old.json',
      ).writeAsStringSync('{"scenes": []}');
      expect(
        () => VoiceFiles(p, 'old').readScript(),
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            contains('"lines"'),
          ),
        ),
      );
    });

    test('Given a line that cannot be read, then the error says so', () {
      final p = app();
      File('${tmp.path}/app_reels/specs/bad.json').writeAsStringSync(
        jsonEncode({
          'lines': [
            {
              'say': 'Hello [there]',
              'do': {
                'there': {
                  'into': [0, 0, 1, 1],
                },
              },
            },
          ],
        }),
      );
      expect(() => VoiceFiles(p, 'bad').readScript(), throwsA(isA<CliError>()));
    });

    test('Given a timing, when written, then it reads back', () {
      final f = VoiceFiles(app(), 'r');
      expect(f.readTiming(), isNull);
      f.writeTiming(
        const Timing(
          source: 'kokoro:af_heart',
          length: 2,
          words: [WordTime('Hi', 0.5, 0.8, 0, 0)],
          matched: 1,
        ),
      );
      final t = f.readTiming()!;
      expect(t.source, 'kokoro:af_heart');
      expect(t.words.single.w, 'Hi');
      expect(f.relative(f.take), 'app_reels/voice/r/take.wav');
    });
  });
}
