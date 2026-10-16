/// OpenAI: a hosted voice service. Its speech endpoint sends sound and no word
/// times, so a take made with it is listened to, as one made with Kokoro is.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../project.dart';
import 'http.dart';
import 'providers.dart';
import 'take.dart';
import 'wav.dart';

/// The voice used when none is named.
const openAiDefaultVoice = 'alloy';

/// The model used when the spec's `voice.model` is not set. It reads a
/// `tone` as instructions; `tts-1-hd` is the other to choose.
const openAiDefaultModel = 'gpt-4o-mini-tts';

/// The most characters OpenAI reads in one request.
const openAiMaxInput = 4096;

/// OpenAI's built-in voices. `tts-1` and `tts-1-hd` have only the first nine.
const openAiVoices = [
  'alloy',
  'ash',
  'coral',
  'echo',
  'fable',
  'nova',
  'onyx',
  'sage',
  'shimmer',
  'ballad',
  'verse',
  'marin',
  'cedar',
];

/// Whether [model] has a speed control. The `gpt-` voice models do not: they
/// are told how to read in words (the `tone`), the `tts-1` ones take a
/// number from 0.25 to 4.
bool openAiTakesSpeed(String model) => !model.startsWith('gpt-');

/// Whether [model] reads instructions (the spec's `tone`). `tts-1` and
/// `tts-1-hd` refuse them.
bool openAiTakesTone(String model) => model.startsWith('gpt-');

/// The JSON body of a speech request. The sound is asked for as raw 24 kHz
/// 16-bit mono samples, which is what a line is. [speed] goes only to a model
/// that has one and [tone] only to a model that reads instructions; at speed
/// 1 it is left out.
Map<String, Object?> openAiBody(
  String text, {
  required String model,
  required String voice,
  required double speed,
  String? tone,
}) {
  final pace = openAiTakesSpeed(model) ? speed.clamp(0.25, 4.0) : 1.0;
  final style = openAiTakesTone(model) ? tone?.trim() : null;
  return {
    'model': model,
    'input': text,
    'voice': voice,
    'response_format': 'pcm',
    if (pace != 1) 'speed': pace,
    if (style != null && style.isNotEmpty) 'instructions': style,
  };
}

/// What an OpenAI error body says: `error.message`, `.param` and `.code`.
({String? message, String? param, String? code}) openAiFault(String body) {
  try {
    final j = jsonDecode(body);
    if (j is Map && j['error'] is Map) {
      final e = j['error'] as Map;
      return (
        message: e['message'] is String ? e['message'] as String : null,
        param: e['param'] is String ? e['param'] as String : null,
        code: e['code'] is String ? e['code'] as String : null,
      );
    }
  } on FormatException {
    // Not JSON: nothing to read from it.
  }
  return (message: null, param: null, code: null);
}

/// Plain words for an OpenAI error [status] and [body], with what to do. The
/// service's own wording is added only where it cannot hold the key: its 401
/// message quotes part of it, so that one is never repeated.
String openAiErrorMessage(
  int status,
  String body, {
  required String voice,
  required String model,
  String? key,
}) {
  final fault = openAiFault(body);
  final reason = briefReason(fault.message, secret: key);
  final why = reason == null ? '' : ': $reason';
  final text = switch (status) {
    401 =>
      'OpenAI refused the API key (401). Check OPENAI_API_KEY; keys are made '
          'at platform.openai.com/api-keys.',
    403 =>
      'OpenAI refused the request (403)$why. The key or its project may not '
          'be allowed to use "$model".',
    404 =>
      'OpenAI has no model "$model" for this key (404). Set voice.model to '
          'gpt-4o-mini-tts or tts-1-hd.',
    400 when fault.param == 'voice' || (reason ?? '').contains('voice') =>
      'OpenAI has no voice "$voice" (400). Its voices are '
          '${openAiVoices.join(', ')} (tts-1 has only the first nine).',
    400 => 'OpenAI rejected the request (400)$why.',
    429 when fault.code == 'insufficient_quota' =>
      'OpenAI says this account is out of credit or over its spending limit '
          '(429). Add credit at platform.openai.com/settings/organization/billing.',
    429 =>
      'OpenAI is rate-limiting this key (429). Wait a moment and run the '
          'command again; the lines already voiced are kept.',
    >= 500 =>
      'OpenAI had a problem on its side ($status)$why. Run the command again '
          'in a minute; the lines already voiced are kept.',
    _ => 'OpenAI answered $status$why.',
  };
  return redact(text, key);
}

/// OpenAI over HTTPS, with the key from `OPENAI_API_KEY`.
///
/// Its terms apply to what it makes; they allow publishing, with a clear
/// sign that the voice is AI-generated. The key is read from the environment
/// only, sent as a bearer token to `api.openai.com`, and never written to a
/// log, a file, a cache key or an error message.
class OpenAiProvider extends SpeechProvider {
  @override
  final String voice;

  /// The model.
  final String model;

  /// How the voice should sound, in words (the spec's `voice.tone`); read by
  /// the `gpt-` models only.
  final String? tone;

  /// How long a request may take.
  final Duration timeout;

  /// How long to wait before the one retry.
  final Duration retryDelay;

  /// The service's address. Only a test or a proxy changes it.
  final Uri base;

  final double _asked;

  final String? _key;

  /// OpenAI reading [voice] with [model] (default [openAiDefaultModel]) at
  /// [speed], in the manner [tone] describes.
  OpenAiProvider({
    required this.voice,
    required double speed,
    String? model,
    this.tone,
    Map<String, String>? env,
    Uri? base,
    this.timeout = voiceRequestTimeout,
    this.retryDelay = voiceRetryDelay,
  }) : model = model == null || model.trim().isEmpty
           ? openAiDefaultModel
           : model.trim(),
       base = base ?? Uri.https('api.openai.com'),
       _asked = speed,
       _key = (env ?? Platform.environment)['OPENAI_API_KEY']?.trim();

  @override
  String get id => 'openai';

  /// The speed that reaches the sound: the one asked for where the model has
  /// a speed control, else 1, so a change that does nothing does not voice
  /// the lines again.
  @override
  double get speed =>
      openAiTakesSpeed(model) ? _asked.clamp(0.25, 4.0).toDouble() : 1;

  String? get _instructions {
    final t = tone?.trim();
    return openAiTakesTone(model) && t != null && t.isNotEmpty ? t : null;
  }

  @override
  String get cacheVoice {
    final style = _instructions;
    return '$voice@$model${style == null ? '' : '+${fnv64(style).substring(0, 8)}'}';
  }

  @override
  String? get notice {
    final said = <String>[
      if (!openAiTakesSpeed(model) && _asked != 1)
        '$model has no speed control, so the speed is ignored; say how fast '
            'in voice.tone ("unhurried") or use tts-1-hd.',
      if (!openAiTakesTone(model) && (tone ?? '').trim().isNotEmpty)
        '$model does not read a tone; use gpt-4o-mini-tts for that.',
    ];
    return said.isEmpty ? null : said.join(' ');
  }

  @override
  void check() {
    final key = _key;
    if (key == null || key.isEmpty) {
      throw const CliError(
        'OPENAI_API_KEY is not set. Create a key at platform.openai.com/'
        'api-keys and export it in this shell (`export OPENAI_API_KEY=…`). '
        'BlaqReel reads it from the environment only and never writes it '
        'down. For a free voice use `--provider kokoro`.',
      );
    }
    if (!isHeaderSafe(key)) {
      throw const CliError(
        'OPENAI_API_KEY has a space or a line break in it. Export only the '
        'key itself.',
      );
    }
  }

  @override
  Future<void> synthesize(
    List<SynthJob> jobs,
    Future<void> Function(SynthJob job) onDone,
  ) async {
    check();
    final client = newVoiceClient();
    try {
      for (final job in jobs) {
        if (job.text.length > openAiMaxInput) {
          throw CliError(
            'OpenAI reads at most $openAiMaxInput characters at a time, and '
            'this line has ${job.text.length}: "${job.text.substring(0, 40)}…". '
            'Split it into two lines.',
          );
        }
        final reply = await postVoice(
          client,
          base.replace(path: '/v1/audio/speech'),
          service: 'OpenAI',
          headers: {
            'authorization': 'Bearer $_key',
            'content-type': 'application/json',
          },
          body: utf8.encode(
            jsonEncode(
              openAiBody(
                job.text,
                model: model,
                voice: voice,
                speed: _asked,
                tone: tone,
              ),
            ),
          ),
          timeout: timeout,
          retryDelay: retryDelay,
          retryable: (r) =>
              retryableStatus(r) &&
              !(r.status == 429 &&
                  openAiFault(r.text).code == 'insufficient_quota'),
        );
        if (reply.status != 200) {
          throw CliError(
            openAiErrorMessage(
              reply.status,
              reply.text,
              voice: voice,
              model: model,
              key: _key,
            ),
          );
        }
        final pcm = Pcm.fromRaw(lineRate, reply.body);
        if (pcm.samples.isEmpty) throw const CliError('OpenAI sent no audio.');
        File(job.wav).writeAsBytesSync(pcm.toWav());
        await onDone(job);
      }
    } finally {
      client.close(force: true);
    }
  }
}
