/// Kokoro: a small open voice model (Apache-2.0) that runs on the machine,
/// for free, in a Python environment that `voice setup` builds.
library;

import 'dart:convert';
import 'dart:io';

import '../project.dart';
import 'home.dart';
import 'providers.dart';

/// The voice used when none is named: warm, American.
const kokoroDefaultVoice = 'af_heart';

/// Words a minute Kokoro reads at when its speed is 1 (measured on af_heart
/// over a walkthrough script, pauses at punctuation included).
const kokoroNaturalPace = 200.0;

/// The script setup writes to `~/.blaqreel/kokoro/synth.py`: it reads a job
/// file (the model, the voice, and one `{text, out}` per line), loads Kokoro
/// once, and writes each line as a mono 16-bit WAV, printing a JSON line per
/// line done. Kept here, not in a file of its own, so an installed package
/// carries it.
const kokoroScript = r'''
"""BlaqReel's Kokoro synthesis. Run by `blaq_reel voice`; do not edit."""
import json
import sys


def main(job_path):
    with open(job_path, encoding='utf-8') as f:
        job = json.load(f)
    import espeakng_loader
    import soundfile as sf
    from kokoro_onnx import EspeakConfig, Kokoro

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
    for line in job['lines']:
        samples, rate = kokoro.create(
            line['text'], voice=job['voice'], speed=job['speed'],
            lang=job['lang'])
        sf.write(line['out'], samples, rate, subtype='PCM_16')
        print(json.dumps({'out': line['out'], 'seconds': len(samples) / rate}),
              flush=True)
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
      final out = p.stdout.drain<void>();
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
        await onDone(j);
      }
    } finally {
      work.deleteSync(recursive: true);
    }
  }
}

String _tail(String s) {
  final lines = s.trim().split('\n');
  return lines.skip(lines.length > 12 ? lines.length - 12 : 0).join('\n');
}
