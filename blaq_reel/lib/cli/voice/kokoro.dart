/// Kokoro: a small open voice model (Apache-2.0) that runs on the machine,
/// for free, in a Python environment that `voice setup` builds.
library;

import 'dart:convert';
import 'dart:io';

import '../../src/narration/model.dart';
import '../project.dart';
import 'home.dart';
import 'providers.dart';
import 'wav.dart';
import 'word_times.dart';

/// The voice used when none is named: warm, American.
const kokoroDefaultVoice = 'af_heart';

/// Words a minute Kokoro reads at when its speed is 1 (measured on af_heart
/// over a walkthrough script, pauses at punctuation included).
const kokoroNaturalPace = 200.0;

/// The script setup writes to `~/.blaqreel/kokoro/synth.py` (and Kokoro
/// writes again whenever it differs): it reads a job file (the model, the
/// voice, and one `{text, out}` per line), loads Kokoro once, and writes
/// each line as a mono 16-bit WAV, printing a JSON line per line done.
///
/// It says each line as `Kokoro.create` does, but asks the model for one
/// more of its tensors, the frames each phoneme lasts, and prints them with
/// the line's phonemes and each word spelled alone: [kokoroWordTimes] turns
/// them into the words' times, so a Kokoro line needs no listening. Kept
/// here, not in a file of its own, so an installed package carries it.
const kokoroScript = r'''
"""BlaqReel's Kokoro synthesis. Run by `blaq_reel voice`; do not edit."""
import json
import os
import sys

# The tensor Kokoro's duration predictor writes: how many frames of sound
# each phoneme gets. Kokoro makes the sound from exactly those frames, so
# they are when each word is said.
DURATIONS = '/encoder/Clip_output_0'


def _varint(n):
    out = bytearray()
    while True:
        b = n & 0x7F
        n >>= 7
        if n:
            out.append(b | 0x80)
        else:
            out.append(b)
            return bytes(out)


def _field(number, payload):
    return _varint(number << 3 | 2) + _varint(len(payload)) + payload


def _with_durations(model):
    """The model with its durations as a second output.

    A protobuf message followed by another of its type reads as the two
    merged, so a ModelProto that holds only graph (7) > output (12) > a
    float tensor named DURATIONS, appended, adds that output.
    """
    tensor = _varint(1 << 3) + _varint(1)  # elem_type FLOAT
    value_info = _field(1, DURATIONS.encode()) + _field(2, _field(1, tensor))
    return model + _field(7, _field(12, value_info))


def _session(rt, path):
    """An ONNX session that also gives the durations, or None."""
    providers = [os.getenv('ONNX_PROVIDER') or 'CPUExecutionProvider']
    try:
        with open(path, 'rb') as f:
            sess = rt.InferenceSession(_with_durations(f.read()),
                                       providers=providers)
    except Exception as e:  # noqa: BLE001 - an older model: no times
        sys.stderr.write('No word times from this Kokoro model: %s\n' % e)
        return None
    if len(sess.get_outputs()) < 2:
        return None
    return sess


def _run(kokoro, sess, phonemes, style, speed, np):
    tokens = kokoro.tokenizer.tokenize(phonemes)
    style = style[len(tokens)]
    ids = [[0, *tokens, 0]]
    if 'input_ids' in [i.name for i in sess.get_inputs()]:
        inputs = {'input_ids': ids,
                  'style': np.array(style, dtype=np.float32),
                  'speed': np.array([speed], dtype=np.int32)}
    else:
        inputs = {'tokens': ids, 'style': style,
                  'speed': np.ones(1, dtype=np.float32) * speed}
    audio, frames = sess.run(None, inputs)[:2]
    return audio, [int(round(float(f))) for f in frames.reshape(-1)]


def _timed(kokoro, sess, text, voice, speed, lang, np, trim, max_len):
    """Says [text] as `Kokoro.create` would, keeping each piece's phonemes
    and frames, so the words can be timed."""
    style = kokoro.get_voice_style(voice)
    phonemes = kokoro.tokenizer.phonemize(text, lang)
    parts, pieces = [], []
    for ph in kokoro._split_phonemes(phonemes):
        ph = ''.join(c for c in ph[:max_len] if c in kokoro.tokenizer.vocab)
        if not ph:
            continue
        audio, frames = _run(kokoro, sess, ph, style, speed, np)
        trimmed, index = trim(audio)
        parts.append(trimmed)
        if len(frames) != len(ph) + 2:
            pieces = None
        if pieces is not None:
            pieces.append({'phonemes': ph, 'frames': frames,
                           'trimStart': int(index[0]),
                           'samples': int(len(trimmed))})
    samples = np.concatenate(parts) if parts else np.zeros(0, np.float32)
    return samples, pieces


def main(job_path):
    with open(job_path, encoding='utf-8') as f:
        job = json.load(f)
    import espeakng_loader
    import numpy as np
    import onnxruntime as rt
    import phonemizer
    import soundfile as sf
    from kokoro_onnx import EspeakConfig, Kokoro
    from kokoro_onnx.config import MAX_PHONEME_LENGTH
    from kokoro_onnx.trim import trim

    kokoro = Kokoro(
        job['model'],
        job['voices'],
        espeak_config=EspeakConfig(
            lib_path=espeakng_loader.get_library_path(),
            # espeak-ng ignores a data path over 160 characters.
            data_path=job['espeak_data'],
        ),
    )
    voices = sorted(kokoro.get_voices())
    if job['voice'] not in voices:
        sys.stderr.write('Unknown Kokoro voice "%s". Voices: %s\n'
                         % (job['voice'], ', '.join(voices)))
        return 2
    sess = _session(rt, job['model']) if job.get('times', True) else None
    vocab = kokoro.tokenizer.vocab
    for line in job['lines']:
        pieces = None
        if sess is not None:
            try:
                samples, pieces = _timed(
                    kokoro, sess, line['text'], job['voice'], job['speed'],
                    job['lang'], np, trim, MAX_PHONEME_LENGTH)
                rate = 24000
            except Exception as e:  # noqa: BLE001 - say it, untimed
                sys.stderr.write('No word times for "%s": %s\n'
                                 % (line['text'], e))
                pieces = None
        if pieces is None:
            samples, rate = kokoro.create(
                line['text'], voice=job['voice'], speed=job['speed'],
                lang=job['lang'])
        sf.write(line['out'], samples, rate, subtype='PCM_16')
        done = {'out': line['out'], 'seconds': len(samples) / rate,
                'rate': rate}
        if pieces:
            try:
                words = line['text'].split()
                spelled = phonemizer.phonemize(
                    words, job['lang'], preserve_punctuation=True,
                    with_stress=True)
                done['pieces'] = pieces
                done['words'] = words
                done['spelled'] = [
                    ''.join(c for c in s if c in vocab).strip()
                    for s in spelled]
            except Exception as e:  # noqa: BLE001 - the sound is still good
                sys.stderr.write('No word times for "%s": %s\n'
                                 % (line['text'], e))
                done.pop('pieces', None)
        print(json.dumps(done, ensure_ascii=False), flush=True)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1]))
''';

/// The language Kokoro should phonemise [voice] in, from the first letter of
/// its name: `a` American English, `b` British, `e` Spanish, `f` French,
/// `h` Hindi, `i` Italian, `j` Japanese, `p` Brazilian Portuguese, `z`
/// Mandarin; anything else American English.
String kokoroLang(String voice) => switch (voice.isEmpty ? '' : voice[0]) {
  'b' => 'en-gb',
  'e' => 'es',
  'f' => 'fr-fr',
  'h' => 'hi',
  'i' => 'it',
  'j' => 'ja',
  'p' => 'pt-br',
  'z' => 'cmn',
  _ => 'en-us',
};

/// The job file for `synth.py`.
Map<String, Object?> kokoroJob(
  BlaqHome home, {
  required String voice,
  required double speed,
  required List<SynthJob> jobs,
}) => {
  'model': home.kokoroModel,
  'voices': home.kokoroVoices,
  'espeak_data': home.espeakData,
  'voice': voice,
  'speed': speed,
  'lang': kokoroLang(voice),
  'lines': [
    for (final j in jobs) {'text': j.text, 'out': j.wav},
  ],
};

/// What `voice setup` still has to do for Kokoro: empty when it is ready.
List<String> kokoroMissing(BlaqHome home) => [
  if (!File(home.python).existsSync()) 'the Python environment',
  if (!File(home.kokoroScript).existsSync()) 'the synthesis script',
  if (!File(home.kokoroModel).existsSync()) 'the Kokoro model',
  if (!File(home.kokoroVoices).existsSync()) 'the Kokoro voices',
  if (!Directory(home.espeakData).existsSync()) 'the espeak-ng data',
];

/// Kokoro, run through its Python environment.
class KokoroProvider extends SpeechProvider {
  /// Where the environment lives.
  final BlaqHome home;

  @override
  final String voice;

  @override
  final double speed;

  /// Kokoro reading [voice] at [speed] (1 is its own pace).
  KokoroProvider(this.home, {required this.voice, required this.speed});

  @override
  String get id => 'kokoro';

  /// Kokoro reports when each word is said: see [kokoroWordTimes].
  @override
  bool get timesWords => true;

  @override
  void check() {
    final missing = kokoroMissing(home);
    if (missing.isNotEmpty) {
      throw CliError(
        'Kokoro is not set up (missing ${missing.join(', ')}). '
        'Run `dart run blaq_reel voice setup` once on this machine.',
      );
    }
  }

  @override
  Future<void> synthesize(
    List<SynthJob> jobs,
    Future<void> Function(SynthJob job) onDone,
  ) async {
    if (jobs.isEmpty) return;
    // The script belongs to this version of BlaqReel: an older one, from
    // a setup run before, reports no word times.
    final script = File(home.kokoroScript);
    if (!script.existsSync() || script.readAsStringSync() != kokoroScript) {
      script.writeAsStringSync(kokoroScript);
    }
    final work = Directory.systemTemp.createTempSync('blaq_reel_kokoro');
    try {
      final file = File('${work.path}/job.json')
        ..writeAsStringSync(
          jsonEncode(kokoroJob(home, voice: voice, speed: speed, jobs: jobs)),
        );
      // -I: ignore the environment and the working directory's modules.
      final p = await Process.start(home.python, [
        '-I',
        home.kokoroScript,
        file.path,
      ]);
      final err = StringBuffer();
      final done = <String, Map<String, Object?>>{};
      final out = p.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .forEach((l) {
            try {
              final j = jsonDecode(l);
              if (j is Map && j['out'] is String) {
                done[j['out'] as String] = j.cast<String, Object?>();
              }
            } on FormatException {
              // Not ours: a library printing.
            }
          });
      final errs = p.stderr.transform(utf8.decoder).forEach(err.write);
      final code = await p.exitCode;
      await Future.wait([out, errs]);
      if (code != 0) {
        throw CliError('Kokoro failed: ${_tail(err.toString())}');
      }
      for (final j in jobs) {
        if (!File(j.wav).existsSync()) {
          throw CliError('Kokoro wrote nothing for "${j.text}".');
        }
        final words = kokoroLineWords(done[j.wav]);
        if (words != null) {
          j.words = words;
        } else {
          j.estimated =
              'Kokoro gave no word times'
              '${err.isEmpty ? '' : ' (${_tail(err.toString())})'}';
          j.words = estimateWordTimes(
            j.text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList(),
            Pcm.parse(File(j.wav).readAsBytesSync()),
          );
        }
        await onDone(j);
      }
    } finally {
      work.deleteSync(recursive: true);
    }
  }
}

/// The words of one line `synth.py` reported ([report] is its JSON line),
/// timed by [kokoroWordTimes]; null when it reported no times.
List<HeardWord>? kokoroLineWords(Map<String, Object?>? report) {
  if (report == null) return null;
  final words = report['words'];
  final spelled = report['spelled'];
  final pieces = report['pieces'];
  if (words is! List || spelled is! List || pieces is! List) return null;
  final read = [for (final p in pieces) KokoroPiece.fromJson(p)];
  if (read.any((p) => p == null)) return null;
  return kokoroWordTimes(
    words: [for (final w in words) '$w'],
    spelled: [for (final s in spelled) '$s'],
    pieces: read.cast<KokoroPiece>(),
    rate: (report['rate'] as num?)?.round() ?? 24000,
  );
}

String _tail(String s) {
  final lines = s.trim().split('\n');
  return lines.skip(lines.length > 12 ? lines.length - 12 : 0).join('\n');
}
