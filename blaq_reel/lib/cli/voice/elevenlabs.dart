/// ElevenLabs: a hosted voice service. Its text-to-speech endpoint reports
/// when each character is spoken, so a take needs no listening pass.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import '../../src/narration/model.dart';
import '../project.dart';
import 'ffmpeg.dart';
import 'providers.dart';

/// The voice used when none is named: "Rachel", one of ElevenLabs' premade
/// voices. Name your own with the spec's `voice.voice` (a voice id).
const elevenLabsDefaultVoice = '21m00Tcm4TlvDq8ikWAM';

/// The model used when `ELEVENLABS_MODEL` is not set.
const elevenLabsDefaultModel = 'eleven_multilingual_v2';

/// The words in an ElevenLabs `alignment` (`characters`,
/// `character_start_times_seconds`, `character_end_times_seconds`): runs of
/// characters between spaces, from the first character's start to the last
/// one's end.
List<HeardWord> wordsFromAlignment(Map<String, Object?> alignment) {
  final chars = (alignment['characters'] as List?) ?? const [];
  final starts = (alignment['character_start_times_seconds'] as List?) ?? [];
  final ends = (alignment['character_end_times_seconds'] as List?) ?? [];
  final n = [chars.length, starts.length, ends.length].reduce(math.min);
  final words = <HeardWord>[];
  final buf = StringBuffer();
  double? from, to;
  void flush() {
    if (buf.isNotEmpty) words.add(HeardWord(buf.toString(), from!, to!));
    buf.clear();
    from = to = null;
  }

  for (var i = 0; i < n; i++) {
    final c = '${chars[i]}';
    if (c.trim().isEmpty) {
      flush();
      continue;
    }
    from ??= (starts[i] as num).toDouble();
    to = (ends[i] as num).toDouble();
    buf.write(c);
  }
  flush();
  return words;
}

/// The JSON body of a text-to-speech request. ElevenLabs reads `speed` in
/// `voice_settings` between 0.7 and 1.2; at 1 it is left out.
Map<String, Object?> elevenLabsBody(
  String text, {
  required String model,
  required double speed,
}) => {
  'text': text,
  'model_id': model,
  if (speed != 1) 'voice_settings': {'speed': speed.clamp(0.7, 1.2)},
};

/// A short reason from an ElevenLabs error response body, or null.
String? elevenLabsReason(String body) {
  try {
    final j = jsonDecode(body);
    if (j is Map) {
      final d = j['detail'];
      if (d is Map && d['message'] != null) return '${d['message']}';
      if (d is String) return d;
      if (d is List && d.isNotEmpty && d.first is Map) {
        return '${(d.first as Map)['msg']}';
      }
    }
  } on FormatException {
    // Not JSON: no reason to give.
  }
  return null;
}

/// ElevenLabs over HTTPS, with the key from `ELEVENLABS_API_KEY`.
///
/// The free plan is not for commercial use; a paid plan is. The key is read
/// from the environment only, sent as the `xi-api-key` header, and never
/// written to a log, a file or an error message.
class ElevenLabsProvider extends SpeechProvider {
  @override
  final String voice;

  @override
  final double speed;

  /// FFmpeg, to decode the MP3 the service sends.
  final String ffmpeg;

  /// The model.
  final String model;

  final String? _key;

  /// The service's address. Only a test or a proxy changes it.
  final Uri base;

  /// ElevenLabs reading [voice] (a voice id) at [speed].
  ElevenLabsProvider({
    required this.voice,
    required this.speed,
    required this.ffmpeg,
    Map<String, String>? env,
    Uri? base,
  }) : base = base ?? Uri.https('api.elevenlabs.io'),
       model = _model(env),
       _key = _env(env)['ELEVENLABS_API_KEY'];

  static Map<String, String> _env(Map<String, String>? e) =>
      e ?? Platform.environment;

  static String _model(Map<String, String>? e) {
    final m = _env(e)['ELEVENLABS_MODEL'];
    return m == null || m.isEmpty ? elevenLabsDefaultModel : m;
  }

  @override
  String get id => 'elevenlabs';

  @override
  String get cacheVoice => '$voice@$model';

  @override
  bool get timesWords => true;

  @override
  String? get notice =>
      'ElevenLabs bills characters to your account; its free plan is not for '
      'commercial use.';

  @override
  void check() {
    final key = _key;
    if (key == null || key.isEmpty) {
      throw const CliError(
        'ELEVENLABS_API_KEY is not set. Create a key at elevenlabs.io and '
        'export it in this shell (`export ELEVENLABS_API_KEY=…`). BlaqReel '
        'reads it from the environment only and never writes it down. For '
        'a free voice use `--provider kokoro`.',
      );
    }
  }

  @override
  Future<void> synthesize(
    List<SynthJob> jobs,
    Future<void> Function(SynthJob job) onDone,
  ) async {
    check();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      for (final job in jobs) {
        final reply = await _speak(client, job.text);
        final mp3 = File('${job.wav}.mp3')
          ..writeAsBytesSync(base64Decode(reply['audio_base64']! as String));
        await convertToWav(ffmpeg, mp3.path, job.wav, rate: lineRate);
        mp3.deleteSync();
        final alignment = reply['alignment'];
        if (alignment is Map) {
          job.words = wordsFromAlignment(alignment.cast<String, Object?>());
        }
        await onDone(job);
      }
    } finally {
      client.close();
    }
  }

  Future<Map<String, Object?>> _speak(HttpClient client, String text) async {
    final uri = base.replace(
      path: '/v1/text-to-speech/$voice/with-timestamps',
      queryParameters: {'output_format': 'mp3_44100_128'},
    );
    final String body;
    final int status;
    try {
      final req = await client.postUrl(uri);
      req.headers
        ..set('xi-api-key', _key!)
        ..contentType = ContentType.json;
      req.write(jsonEncode(elevenLabsBody(text, model: model, speed: speed)));
      final res = await req.close().timeout(const Duration(seconds: 120));
      status = res.statusCode;
      body = await res.transform(utf8.decoder).join();
    } on SocketException catch (e) {
      throw CliError('Could not reach ElevenLabs: ${e.message}');
    } on HandshakeException {
      throw const CliError('Could not reach ElevenLabs: TLS handshake failed.');
    } on HttpException catch (e) {
      throw CliError('Could not reach ElevenLabs: ${e.message}');
    } on TimeoutException {
      throw const CliError('ElevenLabs did not answer within two minutes.');
    }
    if (status == 200) {
      final j = jsonDecode(body);
      if (j is Map && j['audio_base64'] is String) {
        return j.cast<String, Object?>();
      }
      throw const CliError('ElevenLabs sent no audio.');
    }
    final why = elevenLabsReason(body);
    throw CliError(switch (status) {
      401 => 'ElevenLabs refused the API key (401). Check ELEVENLABS_API_KEY.',
      404 =>
        'ElevenLabs has no voice "$voice" (404). Set voice.voice in the '
            'spec to a voice id from your account.',
      422 =>
        'ElevenLabs rejected the request (422)${why == null ? '' : ': $why'}.',
      429 =>
        'ElevenLabs is rate-limiting this key (429). Wait a moment and run '
            'the command again; the lines already voiced are kept.',
      _ => 'ElevenLabs answered $status${why == null ? '' : ': $why'}.',
    });
  }
}
