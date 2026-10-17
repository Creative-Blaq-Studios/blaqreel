// The hosted voices, OpenAI and Azure, against a stand-in service on this
// machine: the request each sends, the sound it gets back, every way it can
// fail, and that the key never leaves in a message, a log or a file.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:blaq_reel/cli/project.dart';
import 'package:blaq_reel/cli/voice/azure.dart';
import 'package:blaq_reel/cli/voice/home.dart';
import 'package:blaq_reel/cli/voice/lines.dart';
import 'package:blaq_reel/cli/voice/openai.dart';
import 'package:blaq_reel/cli/voice/providers.dart';
import 'package:blaq_reel/cli/voice/setup.dart';
import 'package:blaq_reel/cli/voice/take.dart';
import 'package:blaq_reel/cli/voice/voice.dart';
import 'package:blaq_reel/cli/voice/wav.dart';
import 'package:flutter_test/flutter_test.dart';

const _openAiKey = 'sk-test-secret-123';
const _azureKey = 'azure-test-secret-456';

/// One request the stand-in service saw.
class _Seen {
  final String method;
  final String path;
  final Map<String, String> headers;
  final Uint8List body;

  _Seen(this.method, this.path, this.headers, this.body);

  String get text => utf8.decode(body);

  Object? get json => jsonDecode(text);
}

/// What the stand-in service says to a request.
class _Answer {
  final int status;
  final List<int> body;
  final Map<String, String> headers;
  final bool hang;

  _Answer(
    this.status, [
    Object body = '',
    this.headers = const {},
    this.hang = false,
  ]) : body = body is List<int> ? body : utf8.encode('$body');
}

/// A service on this machine that answers each request with the next of its
/// answers (the last one repeats) and remembers what it was sent.
class _Service {
  final HttpServer server;
  final List<_Answer> answers;
  final List<_Seen> seen = [];

  _Service._(this.server, this.answers);

  static Future<_Service> start(List<_Answer> answers) async {
    final server = await HttpServer.bind('127.0.0.1', 0);
    final s = _Service._(server, answers);
    server.listen((req) async {
      final body = await req.fold<BytesBuilder>(
        BytesBuilder(),
        (all, chunk) => all..add(chunk),
      );
      final headers = <String, String>{};
      req.headers.forEach((n, v) => headers[n] = v.join(','));
      s.seen.add(_Seen(req.method, req.uri.path, headers, body.takeBytes()));
      final a = answers[(s.seen.length - 1).clamp(0, answers.length - 1)];
      if (a.hang) return;
      req.response.statusCode = a.status;
      a.headers.forEach(req.response.headers.set);
      req.response.add(a.body);
      await req.response.close();
    });
    return s;
  }

  Uri get base => Uri.parse('http://127.0.0.1:${server.port}');
}

void main() {
  late Directory tmp;
  final services = <_Service>[];
  setUp(() => tmp = Directory.systemTemp.createTempSync('blaq_reel_hosted'));
  tearDown(() async {
    for (final s in services) {
      await s.server.close(force: true);
    }
    services.clear();
    tmp.deleteSync(recursive: true);
  });

  Future<_Service> serve(List<_Answer> answers) async {
    final s = await _Service.start(answers);
    services.add(s);
    return s;
  }

  // 0.1 s of a rising saw: a stand-in for a voice.
  final sound = Pcm(
    lineRate,
    Int16List.fromList(List.generate(2400, (i) => (i % 50) * 200)),
  );

  OpenAiProvider openai(
    _Service? f, {
    String voice = 'alloy',
    double speed = 1,
    String? model,
    String? tone,
    String key = _openAiKey,
  }) => OpenAiProvider(
    voice: voice,
    speed: speed,
    model: model,
    tone: tone,
    env: {'OPENAI_API_KEY': key},
    base: f?.base,
    timeout: const Duration(milliseconds: 400),
    retryDelay: Duration.zero,
  );

  AzureProvider azure(
    _Service? f, {
    String voice = azureDefaultVoice,
    double speed = 1,
  }) => AzureProvider(
    voice: voice,
    speed: speed,
    env: {'AZURE_SPEECH_KEY': _azureKey, 'AZURE_SPEECH_REGION': 'eastus'},
    base: f?.base,
    timeout: const Duration(milliseconds: 400),
    retryDelay: Duration.zero,
  );

  Future<SynthJob> speak(SpeechProvider p, String text) async {
    final job = SynthJob(text, '${tmp.path}/line.wav');
    await p.synthesize([job], (_) async {});
    return job;
  }

  Future<String> failure(Future<Object?> run) async {
    try {
      await run;
    } on CliError catch (e) {
      return e.message;
    }
    fail('Expected a CliError.');
  }

  String lineKeyOf(SpeechProvider p, [String text = 'Tap the mic.']) =>
      lineKey(text: text, provider: p.id, voice: p.cacheVoice, speed: p.speed);

  group('raw sound', () {
    test('Given headerless samples, then they become a mono 24 kHz line', () {
      final raw = Uint8List.fromList(sound.toWav().sublist(44));
      final pcm = Pcm.fromRaw(lineRate, raw);
      expect(pcm.rate, lineRate);
      expect(pcm.samples, sound.samples);
    });

    test('Given half a sample at the end, then it is dropped', () {
      final raw = Uint8List.fromList([...sound.toWav().sublist(44), 7]);
      expect(Pcm.fromRaw(lineRate, raw).samples.length, sound.samples.length);
    });
  });

  group('OpenAI: the request', () {
    test('Given a line, then the speech endpoint gets the key, model, voice, '
        'text, raw sound and the tone as instructions', () async {
      final f = await serve([_Answer(200, sound.toWav().sublist(44))]);
      final p = openai(f, tone: 'warm, unhurried');
      await speak(p, 'Tap the "mic" & say it.');

      final r = f.seen.single;
      expect((r.method, r.path), ('POST', '/v1/audio/speech'));
      expect(r.headers['authorization'], 'Bearer $_openAiKey');
      expect(r.headers['content-type'], 'application/json');
      expect(r.json, {
        'model': 'gpt-4o-mini-tts',
        'input': 'Tap the "mic" & say it.',
        'voice': 'alloy',
        'response_format': 'pcm',
        'instructions': 'warm, unhurried',
      });
    });

    test('Given a tts-1 model, then speed goes and instructions do not', () {
      final hd = openAiBody(
        'Hi',
        model: 'tts-1-hd',
        voice: 'nova',
        speed: 1.3,
        tone: 'warm',
      );
      expect(hd, {
        'model': 'tts-1-hd',
        'input': 'Hi',
        'voice': 'nova',
        'response_format': 'pcm',
        'speed': 1.3,
      });
      expect(
        openAiBody('Hi', model: 'tts-1', voice: 'nova', speed: 10)['speed'],
        4.0,
      );
      expect(
        openAiBody('Hi', model: 'tts-1', voice: 'nova', speed: 1),
        isNot(contains('speed')),
      );
    });

    test('Given a gpt model, then speed is not sent and a blank tone is '
        'left out', () {
      final b = openAiBody(
        'Hi',
        model: 'gpt-4o-mini-tts',
        voice: 'alloy',
        speed: 1.5,
        tone: '  ',
      );
      expect(b.keys, ['model', 'input', 'voice', 'response_format']);
    });

    test('Given the sound OpenAI sends, then the line is that sound', () async {
      final raw = [...sound.toWav().sublist(44), 9];
      final f = await serve([_Answer(200, raw)]);
      final job = await speak(openai(f), 'Hi');
      final line = Pcm.parse(File(job.wav).readAsBytesSync());
      expect(line.rate, lineRate);
      expect(line.samples, sound.samples);
    });

    test('Given an empty answer, then it says no audio came', () async {
      final f = await serve([_Answer(200)]);
      expect(await failure(speak(openai(f), 'Hi')), contains('no audio'));
    });

    test('Given a line over 4096 characters, then nothing is sent', () async {
      final f = await serve([_Answer(200)]);
      final msg = await failure(speak(openai(f), 'x' * 5000));
      expect(msg, allOf(contains('4096'), contains('5000')));
      expect(f.seen, isEmpty);
    });
  });

  group('OpenAI: what it means for the take', () {
    test('Given the defaults, then it is alloy on gpt-4o-mini-tts', () {
      final p = speechProvider(
        const VoiceOptions(provider: 'openai'),
        Project(tmp),
        env: {'OPENAI_API_KEY': _openAiKey},
      );
      expect(p.id, 'openai');
      expect(p.voice, 'alloy');
      expect(p.source, 'openai:alloy');
      expect(p.timesWords, isFalse);
      expect(p.notice, isNull);
      expect((p as OpenAiProvider).model, 'gpt-4o-mini-tts');
    });

    test('Given a model and a tone in the options, then the provider has '
        'them', () {
      final p =
          speechProvider(
                const VoiceOptions(
                  provider: 'openai',
                  voice: 'marin',
                  model: 'tts-1-hd',
                  tone: 'calm',
                  speed: 1.2,
                ),
                Project(tmp),
                env: {'OPENAI_API_KEY': _openAiKey},
              )
              as OpenAiProvider;
      expect(
        (p.model, p.voice, p.tone, p.speed),
        ('tts-1-hd', 'marin', 'calm', 1.2),
      );
    });

    test('Given speed on a model without one, then it counts as 1 and the '
        'person is told', () {
      final p = openai(null, speed: 1.3);
      expect(p.speed, 1);
      expect(p.notice, allOf(contains('speed'), contains('tts-1-hd')));
      expect(lineKeyOf(p), lineKeyOf(openai(null, speed: 0.8)));
    });

    test('Given a tone on a tts-1 model, then the person is told', () {
      final p = openai(null, model: 'tts-1-hd', tone: 'warm');
      expect(p.notice, contains('tone'));
      expect(lineKeyOf(p), lineKeyOf(openai(null, model: 'tts-1-hd')));
    });

    test('Given any of provider, model, voice, speed, tone or text changed, '
        'then the cached line is another', () {
      final base = lineKeyOf(openai(null, tone: 'warm'));
      expect(lineKeyOf(openai(null, tone: 'warm')), base);
      expect(lineKeyOf(openai(null, tone: 'warm'), 'Other.'), isNot(base));
      expect(lineKeyOf(openai(null, tone: 'brisk')), isNot(base));
      expect(lineKeyOf(openai(null)), isNot(base));
      expect(lineKeyOf(openai(null, tone: 'warm', voice: 'nova')), isNot(base));
      expect(
        lineKeyOf(openai(null, tone: 'warm', model: 'gpt-4o-mini-tts-2025')),
        isNot(base),
      );
      final hd = lineKeyOf(openai(null, model: 'tts-1-hd'));
      expect(lineKeyOf(openai(null, model: 'tts-1-hd', speed: 1.2)), isNot(hd));
      expect(lineKeyOf(azure(null)), isNot(lineKeyOf(openai(null))));
    });
  });

  group('OpenAI: errors', () {
    String message(int status, [String body = '']) => openAiErrorMessage(
      status,
      body,
      voice: 'nope',
      model: 'tts-1-hd',
      key: _openAiKey,
    );

    test('Given each status, then the words say what to do', () {
      expect(
        message(401),
        allOf(
          contains('401'),
          contains('OPENAI_API_KEY'),
          contains('api-keys'),
        ),
      );
      expect(
        message(403, '{"error":{"message":"No access"}}'),
        allOf(contains('403'), contains('No access'), contains('tts-1-hd')),
      );
      expect(message(404), allOf(contains('404'), contains('"tts-1-hd"')));
      expect(
        message(400, '{"error":{"message":"bad","param":"voice"}}'),
        allOf(contains('400'), contains('"nope"'), contains('alloy')),
      );
      expect(
        message(400, '{"error":{"message":"input is too long"}}'),
        allOf(contains('400'), contains('input is too long')),
      );
      expect(
        message(429, '{"error":{"code":"insufficient_quota","message":"x"}}'),
        allOf(contains('429'), contains('credit')),
      );
      expect(message(429), allOf(contains('429'), contains('rate-limiting')));
      expect(message(503), allOf(contains('503'), contains('its side')));
      expect(message(418), contains('418'));
    });

    test('Given a 401 that quotes part of the key, then it is not repeated', () {
      final m = message(
        401,
        '{"error":{"message":"Incorrect API key provided: sk-test-****123."}}',
      );
      expect(m, isNot(contains('Incorrect')));
      expect(m, isNot(contains('sk-test')));
    });

    test(
      'Given a service that repeats the whole key, then it is taken out',
      () async {
        final f = await serve([
          _Answer(500, '{"error":{"message":"broke on $_openAiKey twice"}}'),
        ]);
        final m = await failure(speak(openai(f), 'Hi'));
        expect(m, allOf(contains('500'), isNot(contains(_openAiKey))));
      },
    );

    test(
      'Given a bad key, then it fails at once with 401 and no retry',
      () async {
        final f = await serve([_Answer(401, '{"error":{"message":"no"}}')]);
        final m = await failure(speak(openai(f), 'Hi'));
        expect(m, contains('401'));
        expect(f.seen, hasLength(1));
      },
    );

    test('Given no credit left, then it is not asked again', () async {
      final f = await serve([
        _Answer(429, '{"error":{"code":"insufficient_quota","message":"x"}}'),
      ]);
      final m = await failure(speak(openai(f), 'Hi'));
      expect(m, contains('credit'));
      expect(f.seen, hasLength(1));
    });

    test('Given a rate limit, then it waits and asks once more', () async {
      final f = await serve([
        _Answer(429, '{"error":{"message":"slow down"}}', {'retry-after': '0'}),
        _Answer(200, sound.toWav().sublist(44)),
      ]);
      final job = await speak(openai(f), 'Hi');
      expect(f.seen, hasLength(2));
      expect(File(job.wav).existsSync(), isTrue);
    });

    test('Given a fault on the far side that stays, then it asks twice and '
        'stops', () async {
      final f = await serve([_Answer(500, '{"error":{"message":"down"}}')]);
      final m = await failure(speak(openai(f), 'Hi'));
      expect(m, allOf(contains('500'), contains('kept')));
      expect(f.seen, hasLength(2));
    });

    test(
      'Given no answer in time, then it says so and does not retry',
      () async {
        final f = await serve([_Answer(200, '', {}, true)]);
        final m = await failure(speak(openai(f), 'Hi'));
        expect(m, contains('did not answer'));
        expect(f.seen, hasLength(1));
      },
    );

    test(
      'Given nothing listening, then it says it could not reach OpenAI',
      () async {
        final f = await serve([_Answer(200)]);
        final p = openai(f);
        await f.server.close(force: true);
        final m = await failure(speak(p, 'Hi'));
        expect(
          m,
          allOf(
            contains('Could not reach OpenAI'),
            isNot(contains(_openAiKey)),
          ),
        );
      },
    );

    test('Given a redirect, then it is not followed and the key goes nowhere '
        'else', () async {
      final elsewhere = await serve([_Answer(200)]);
      final f = await serve([
        _Answer(307, '', {'location': '${elsewhere.base}steal'}),
      ]);
      final m = await failure(speak(openai(f), 'Hi'));
      expect(m, contains('307'));
      expect(elsewhere.seen, isEmpty);
    });
  });

  group('OpenAI: the key', () {
    test('Given no key, then the error names the variable and where to get '
        'one', () {
      final p = OpenAiProvider(voice: 'alloy', speed: 1, env: {});
      expect(
        p.check,
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            allOf(
              contains('OPENAI_API_KEY is not set'),
              contains('platform.openai.com/api-keys'),
              contains('kokoro'),
            ),
          ),
        ),
      );
      final blank = OpenAiProvider(
        voice: 'alloy',
        speed: 1,
        env: {'OPENAI_API_KEY': '  \n'},
      );
      expect(blank.check, throwsA(isA<CliError>()));
    });

    test('Given a key with a line break in it, then the error does not show '
        'any of it', () {
      final p = openai(null, key: 'sk-visible\nrest');
      expect(
        p.check,
        throwsA(
          isA<CliError>().having(
            (e) => e.message,
            'message',
            allOf(contains('OPENAI_API_KEY'), isNot(contains('sk-visible'))),
          ),
        ),
      );
    });

    test('Given a key with trailing whitespace, then the header is the bare '
        'key', () async {
      final f = await serve([_Answer(200, sound.toWav().sublist(44))]);
      await speak(openai(f, key: '$_openAiKey\n'), 'Hi');
      expect(f.seen.single.headers['authorization'], 'Bearer $_openAiKey');
    });

    test(
      'Given a voicing, then the key is in no log, file, name or note',
      () async {
        final f = await serve([_Answer(200, sound.toWav().sublist(44))]);
        final p = openai(f, tone: 'warm');
        final logs = <String>[];
        final cache = LineCache('${tmp.path}/lines');
        await voiceLines(
          provider: p,
          texts: const ['Tap the mic.', 'Say it.'],
          cache: cache,
          say: logs.add,
        );
        expect(logs, isNotEmpty);
        final everything = [
          ...logs,
          p.source,
          p.cacheVoice,
          p.notice ?? '',
          for (final e in Directory(tmp.path).listSync(recursive: true))
            if (e is File)
              '${e.path} ${utf8.decode(e.readAsBytesSync(), allowMalformed: true)}',
        ].join('\n');
        expect(everything, isNot(contains(_openAiKey)));
        // The second voicing comes from the cache: one request per new line.
        expect(f.seen, hasLength(2));
        await voiceLines(
          provider: p,
          texts: const ['Tap the mic.', 'Say it.'],
          cache: cache,
          say: logs.add,
        );
        expect(f.seen, hasLength(2));
      },
    );
  });

  group('Azure: the request', () {
    test('Given a line, then the regional endpoint gets the key, the SSML and '
        'the sound format asked for', () async {
      final f = await serve([_Answer(200, sound.toWav())]);
      await speak(azure(f), 'Tap the mic.');

      final r = f.seen.single;
      expect((r.method, r.path), ('POST', '/cognitiveservices/v1'));
      expect(r.headers['ocp-apim-subscription-key'], _azureKey);
      expect(r.headers['content-type'], 'application/ssml+xml');
      expect(
        r.headers['x-microsoft-outputformat'],
        'riff-24khz-16bit-mono-pcm',
      );
      expect(r.headers['user-agent'], 'blaq_reel');
      expect(
        r.text,
        "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' "
        "xml:lang='en-US'><voice name='en-US-AvaMultilingualNeural'>"
        'Tap the mic.</voice></speak>',
      );
    });

    test('Given a speed, then the text sits in a prosody rate', () {
      expect(azureRate(1.25), '+25%');
      expect(azureRate(0.8), '-20%');
      expect(azureRate(1), '+0%');
      expect(azureRate(9), '+100%');
      expect(azureRate(0.1), '-50%');
      expect(
        azureSsml('Hi', voice: 'en-GB-SoniaNeural', speed: 1.25),
        "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' "
        "xml:lang='en-GB'><voice name='en-GB-SoniaNeural'>"
        "<prosody rate='+25%'>Hi</prosody></voice></speak>",
      );
    });

    test('Given text with markup characters, then they are escaped', () {
      final ssml = azureSsml(
        'Tom & Jerry <b>"said"</b> it\'s > 1\u0001',
        voice: azureDefaultVoice,
        speed: 1,
      );
      expect(
        ssml,
        contains(
          'Tom &amp; Jerry &lt;b&gt;"said"&lt;/b&gt; it\'s &gt; 1</voice>',
        ),
      );
      expect(ssml, isNot(contains('\u0001')));
    });

    test('Given a voice name with quotes, then it cannot break out of its '
        'attribute', () {
      final ssml = azureSsml('Hi', voice: "x'><speak/>\"", speed: 1);
      expect(ssml, contains("name='x&apos;&gt;&lt;speak/&gt;&quot;'"));
      expect(ssml, contains("xml:lang='en-US'"));
    });

    test('Given a voice name, then its language comes from it', () {
      expect(azureLang('en-US-AvaMultilingualNeural'), 'en-US');
      expect(azureLang('en-ZA-LeahNeural'), 'en-ZA');
      expect(azureLang('zh-CN-XiaoxiaoNeural'), 'zh-CN');
      expect(azureLang('whatever'), 'en-US');
    });

    test('Given a region, then the host is that region\'s, and nothing '
        'else gets through', () {
      expect(
        azureEndpoint('eastus').toString(),
        'https://eastus.tts.speech.microsoft.com/cognitiveservices/v1',
      );
      for (final bad in ['East US', 'evil.com/x#', 'a@evil.com', '', 'a.b']) {
        expect(() => azureEndpoint(bad), throwsA(isA<CliError>()), reason: bad);
      }
    });

    test('Given the sound Azure sends, then the line is that sound', () async {
      final f = await serve([_Answer(200, sound.toWav())]);
      final job = await speak(azure(f), 'Hi');
      final line = Pcm.parse(File(job.wav).readAsBytesSync());
      expect(line.rate, lineRate);
      expect(line.samples, sound.samples);
    });

    test(
      'Given sound at another rate, or not a WAV, then it says so',
      () async {
        var f = await serve([_Answer(200, Pcm(48000, sound.samples).toWav())]);
        expect(await failure(speak(azure(f), 'Hi')), contains('48000'));
        f = await serve([_Answer(200, 'not a wav file at all')]);
        expect(await failure(speak(azure(f), 'Hi')), contains('not a WAV'));
      },
    );
  });

  group('Azure: what it means for the take', () {
    test('Given the defaults, then it is Ava in the region from the '
        'environment', () {
      final p = speechProvider(
        const VoiceOptions(provider: 'azure'),
        Project(tmp),
        env: {'AZURE_SPEECH_KEY': _azureKey, 'AZURE_SPEECH_REGION': 'eastus'},
      );
      expect(p.id, 'azure');
      expect(p.voice, 'en-US-AvaMultilingualNeural');
      expect(p.source, 'azure:en-US-AvaMultilingualNeural');
      expect(p.timesWords, isFalse);
      expect(p.notice, isNull);
    });

    test('Given any of voice, speed or text changed, then the cached line is '
        'another', () {
      final base = lineKeyOf(azure(null));
      expect(lineKeyOf(azure(null)), base);
      expect(lineKeyOf(azure(null, voice: 'en-GB-SoniaNeural')), isNot(base));
      expect(lineKeyOf(azure(null, speed: 1.1)), isNot(base));
      expect(lineKeyOf(azure(null), 'Other.'), isNot(base));
    });
  });

  group('Azure: errors', () {
    String message(int status, [String body = '']) => azureErrorMessage(
      status,
      body,
      voice: 'en-US-Nobody',
      region: 'eastus',
      key: _azureKey,
    );

    test('Given each status, then the words say what to do', () {
      expect(
        message(400, 'Unsupported voice'),
        allOf(
          contains('400'),
          contains('Unsupported voice'),
          contains('en-US-Nobody'),
          contains('eastus'),
        ),
      );
      expect(
        message(401),
        allOf(
          contains('401'),
          contains('AZURE_SPEECH_KEY'),
          contains('eastus'),
        ),
      );
      expect(message(403), allOf(contains('403'), contains('0.5 million')));
      expect(
        message(404),
        allOf(contains('404'), contains('AZURE_SPEECH_REGION')),
      );
      expect(message(429), allOf(contains('429'), contains('quota')));
      expect(message(502), allOf(contains('502'), contains('its side')));
      expect(message(415), contains('415'));
    });

    test('Given a body that repeats the key, then it is taken out', () async {
      final f = await serve([_Answer(400, 'bad header $_azureKey here')]);
      final m = await failure(speak(azure(f), 'Hi'));
      expect(m, allOf(contains('400'), isNot(contains(_azureKey))));
      expect(f.seen, hasLength(1));
    });

    test(
      'Given a service that is briefly down, then it asks once more',
      () async {
        final f = await serve([_Answer(503), _Answer(200, sound.toWav())]);
        await speak(azure(f), 'Hi');
        expect(f.seen, hasLength(2));
      },
    );

    test(
      'Given a rate limit that stays, then it asks twice and stops',
      () async {
        final f = await serve([_Answer(429, 'too many')]);
        final m = await failure(speak(azure(f), 'Hi'));
        expect(m, allOf(contains('429'), contains('kept')));
        expect(f.seen, hasLength(2));
      },
    );

    test('Given a bad key, then it is not asked again', () async {
      final f = await serve([_Answer(401, 'Access denied')]);
      expect(await failure(speak(azure(f), 'Hi')), contains('401'));
      expect(f.seen, hasLength(1));
    });

    test('Given no answer in time, then it says so', () async {
      final f = await serve([_Answer(200, '', {}, true)]);
      expect(await failure(speak(azure(f), 'Hi')), contains('did not answer'));
    });
  });

  group('Azure: the key and region', () {
    String check(Map<String, String> env) {
      try {
        AzureProvider(voice: azureDefaultVoice, speed: 1, env: env).check();
      } on CliError catch (e) {
        return e.message;
      }
      fail('Expected a CliError.');
    }

    test('Given neither, then both variables are named, and where to get '
        'them', () {
      final m = check({});
      expect(
        m,
        allOf(
          contains('AZURE_SPEECH_KEY and AZURE_SPEECH_REGION are not set'),
          contains('portal.azure.com'),
          contains('Keys and Endpoint'),
        ),
      );
    });

    test('Given only the key, then only the region is asked for', () {
      final m = check({'AZURE_SPEECH_KEY': _azureKey});
      expect(m, contains('AZURE_SPEECH_REGION is not set'));
      expect(m, isNot(contains('AZURE_SPEECH_KEY is not')));
      expect(m, isNot(contains(_azureKey)));
    });

    test('Given only the region, then only the key is asked for', () {
      expect(
        check({'AZURE_SPEECH_REGION': 'eastus'}),
        contains('AZURE_SPEECH_KEY is not set'),
      );
    });

    test('Given a region written as a name, then the error says what a '
        'region id is, and the key stays out', () {
      final m = check({
        'AZURE_SPEECH_KEY': _azureKey,
        'AZURE_SPEECH_REGION': 'East US',
      });
      expect(m, allOf(contains('region id'), isNot(contains(_azureKey))));
    });

    test('Given a region in capitals, then it is read as lowercase', () async {
      final f = await serve([_Answer(200, sound.toWav())]);
      final p = AzureProvider(
        voice: azureDefaultVoice,
        speed: 1,
        env: {'AZURE_SPEECH_KEY': _azureKey, 'AZURE_SPEECH_REGION': 'EastUS'},
        base: f.base,
      );
      await speak(p, 'Hi');
      expect(f.seen, hasLength(1));
    });

    test('Given a key with a space in it, then the error shows none of it', () {
      final m = check({
        'AZURE_SPEECH_KEY': 'abc def',
        'AZURE_SPEECH_REGION': 'eastus',
      });
      expect(m, allOf(contains('AZURE_SPEECH_KEY'), isNot(contains('abc'))));
    });

    test(
      'Given a voicing, then the key is in no log, file, name or note',
      () async {
        final f = await serve([_Answer(200, sound.toWav())]);
        final p = azure(f);
        final logs = <String>[];
        await voiceLines(
          provider: p,
          texts: const ['Tap the mic.'],
          cache: LineCache('${tmp.path}/lines'),
          say: logs.add,
        );
        final everything = [
          ...logs,
          p.source,
          p.cacheVoice,
          p.notice ?? '',
          for (final e in Directory(tmp.path).listSync(recursive: true))
            if (e is File)
              '${e.path} ${utf8.decode(e.readAsBytesSync(), allowMalformed: true)}',
        ].join('\n');
        expect(everything, isNot(contains(_azureKey)));
      },
    );
  });

  group('options and doctor', () {
    test('Given a spec voice with a tone and a model, then both are read', () {
      final o = VoiceOptions.fromSpec({
        'provider': 'openai',
        'voice': 'sage',
        'tone': ' calm ',
        'model': 'tts-1-hd',
        'speed': 1.1,
      });
      expect(
        (o.provider, o.voice, o.tone, o.model, o.speed),
        ('openai', 'sage', 'calm', 'tts-1-hd', 1.1),
      );
      expect(VoiceOptions.fromSpec({'tone': ' '}).tone, isNull);
    });

    test('Given options that name only a provider, then the spec\'s tone is '
        'kept, and its model only for its own provider', () {
      const spec = {'provider': 'openai', 'tone': 'warm', 'model': 'tts-1-hd'};
      final same = const VoiceOptions(
        provider: 'openai',
        voice: 'nova',
      ).withStyleFrom(spec);
      expect((same.tone, same.model, same.voice), ('warm', 'tts-1-hd', 'nova'));
      final other = const VoiceOptions(provider: 'azure').withStyleFrom(spec);
      expect((other.tone, other.model), ('warm', null));
      final given = const VoiceOptions(
        provider: 'openai',
        tone: 'brisk',
        model: 'gpt-4o-mini-tts',
      ).withStyleFrom(spec);
      expect((given.tone, given.model), ('brisk', 'gpt-4o-mini-tts'));
    });

    test('Given the keys set, then doctor says so and shows none of them', () {
      final checks = checkVoiceTools(
        home: BlaqHome('${tmp.path}/none'),
        env: {
          'PATH': '/nonexistent',
          'OPENAI_API_KEY': _openAiKey,
          'AZURE_SPEECH_KEY': _azureKey,
          'AZURE_SPEECH_REGION': 'eastus',
        },
      );
      final names = checks.map((c) => c.name).toList();
      expect(names, contains('OPENAI_API_KEY is set'));
      expect(names, contains('AZURE_SPEECH_KEY is set'));
      expect(names, contains('AZURE_SPEECH_REGION is set'));
      final text = checks.map((c) => '${c.name} ${c.fix}').join('\n');
      expect(text, isNot(contains(_openAiKey)));
      expect(text, isNot(contains(_azureKey)));
    });

    test('Given nothing set, then doctor says what to export, and does not '
        'fail', () {
      final checks = checkVoiceTools(
        home: BlaqHome('${tmp.path}/none'),
        env: {'PATH': '/nonexistent', 'AZURE_SPEECH_REGION': 'East US'},
      );
      final by = {for (final c in checks) c.name: c};
      expect(by['OPENAI_API_KEY not set']!.ok, isFalse);
      expect(
        by['OPENAI_API_KEY not set']!.fix,
        contains('platform.openai.com'),
      );
      expect(by['AZURE_SPEECH_KEY not set']!.ok, isFalse);
      expect(by['AZURE_SPEECH_REGION is not a region id']!.ok, isFalse);
    });
  });
}
