/// `voice setup` and `doctor`'s voice lines: the free local tools, once per
/// machine, kept in `~/.blaqreel`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../project.dart';
import 'azure.dart';
import 'home.dart';
import 'kokoro.dart';
import 'providers.dart';
import 'sha1.dart';
import 'voice.dart';
import 'wav.dart';

/// The Python packages setup installs, at the versions it was checked with.
/// `phonemizer-fork`, not `phonemizer`: the original does not work with the
/// espeak-ng that `espeakng-loader` ships. (kokoro-onnx 0.5.0 asks for the
/// fork itself; 0.6 asks for `phonemizer` 3.4, which also worked, but
/// installing both next to each other would overlap their files.)
const kokoroRequirements = [
  'kokoro-onnx==0.5.0',
  'soundfile==0.14.0',
  'phonemizer-fork==3.3.2',
  'espeakng-loader==0.2.4',
];

/// Where Kokoro's model files are released.
const kokoroRelease =
    'https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0';

/// Where whisper.cpp's English base model is published.
const whisperModelUrl =
    'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.en.bin';

/// Where its multilingual base model is published, beside it: the one that
/// listens to a reel in French, Portuguese or any language but English.
const whisperMultilingualUrl =
    'https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-base.bin';

/// The SHA-1 of each whisper.cpp model, as whisper.cpp lists them
/// (`models/README.md`), so a download that arrived broken is not kept.
const whisperModelSha1 = {
  'ggml-base.en.bin': '137c40403d78fd54d454da0f9bd998f78703390c',
  'ggml-base.bin': '465707469ff3a37a2b9b8d8f89f2f99de7299dac',
};

/// Smallest believable sizes, to catch a download that stopped early or an
/// error page saved as a model.
const _minKokoroModel = 50 * 1024 * 1024;
const _minKokoroVoices = 10 * 1024 * 1024;
const _minWhisperModel = 100 * 1024 * 1024;

/// `~/…` for [path] under [home]'s user folder, for messages.
String tilde(String path) {
  final h = Platform.environment['HOME'];
  return h != null && path.startsWith('$h/')
      ? '~${path.substring(h.length)}'
      : path;
}

/// Runs the setup described at [voiceSetup].
Future<void> runVoiceSetup({
  void Function(String message)? log,
  BlaqHome? home,
}) async {
  void say(String m) => log?.call(m);
  final h = home ?? BlaqHome.of();
  say('Setting up the free local voice tools in ${tilde(h.root)}');

  // 1. Python.
  final py = findPython();
  if (py == null) {
    throw const CliError(
      'Kokoro needs Python 3.10 to 3.13 and none was found. Install one '
      '(`brew install python@3.13` on macOS), then run `voice setup` again.',
    );
  }
  say('✓ Python ${py.version} (${py.exe})');

  // 2. The environment.
  Directory(h.kokoro).createSync(recursive: true);
  if (File(h.python).existsSync()) {
    say('✓ environment ${tilde(h.venv)}');
  } else {
    say('… creating the Python environment ${tilde(h.venv)}');
    await _run(py.exe, ['-m', 'venv', h.venv], 'Creating the environment');
  }

  // 3. The packages.
  final want = kokoroRequirements.join('\n');
  final marker = File(h.kokoroMarker);
  final have = marker.existsSync() ? marker.readAsStringSync().trim() : '';
  if (have == want && await _imports(h)) {
    say('✓ packages (${kokoroRequirements.join(', ')})');
  } else {
    say('… installing ${kokoroRequirements.join(', ')} (a minute or two)');
    await _run(
      h.python,
      [
        '-m',
        'pip',
        'install',
        '--disable-pip-version-check',
        '--quiet',
        ...kokoroRequirements,
      ],
      'Installing the Kokoro packages',
      onLine: (l) => say('    $l'),
    );
    marker.writeAsStringSync('$want\n');
  }

  // 4. The synthesis script (always rewritten: it belongs to this version).
  File(h.kokoroScript).writeAsStringSync(kokoroScript);

  // 5. espeak-ng's data, at a path short enough for espeak-ng to use.
  if (Directory(h.espeakData).existsSync()) {
    say('✓ espeak-ng data ${tilde(h.espeakData)}');
  } else {
    final r = await Process.run(h.python, [
      '-I',
      '-c',
      'import espeakng_loader; print(espeakng_loader.get_data_path())',
    ]);
    final from = '${r.stdout}'.trim();
    if (r.exitCode != 0 || !Directory(from).existsSync()) {
      throw CliError('Could not find espeak-ng\'s data: ${r.stderr}'.trim());
    }
    _copyDir(Directory(from), Directory(h.espeakData));
    say('✓ copied espeak-ng data to ${tilde(h.espeakData)}');
  }
  if (h.espeakData.length > 160) {
    say(
      '! ${h.espeakData} is over 160 characters, which espeak-ng ignores; '
      'set BLAQREEL_HOME to a shorter folder and run `voice setup` again.',
    );
  }

  // 6. The models.
  await _fetch(
    '$kokoroRelease/kokoro-v1.0.int8.onnx',
    h.kokoroModel,
    _minKokoroModel,
    'Kokoro model',
    say,
  );
  await _fetch(
    '$kokoroRelease/voices-v1.0.bin',
    h.kokoroVoices,
    _minKokoroVoices,
    'Kokoro voices',
    say,
  );
  await _fetch(
    whisperModelUrl,
    h.whisperModel,
    _minWhisperModel,
    'whisper model',
    say,
    sha1: whisperModelSha1['ggml-base.en.bin'],
  );
  await _fetch(
    whisperMultilingualUrl,
    h.whisperMultilingualModel,
    _minWhisperModel,
    'multilingual whisper model (for reels in other languages)',
    say,
    sha1: whisperModelSha1['ggml-base.bin'],
  );

  // 7. A word through Kokoro, to know it works.
  final work = Directory.systemTemp.createTempSync('blaq_reel_setup');
  try {
    final job = SynthJob('Ready.', '${work.path}/ready.wav');
    await KokoroProvider(
      h,
      voice: kokoroDefaultVoice,
      speed: 1,
    ).synthesize([job], (_) async {});
    final secs = Pcm.parse(File(job.wav).readAsBytesSync()).seconds;
    say('✓ Kokoro voiced a test word (${secs.toStringAsFixed(1)} s)');
  } finally {
    work.deleteSync(recursive: true);
  }

  // 8. whisper.cpp, which only Homebrew (or a build) can provide.
  final cli = findWhisperCli(h);
  if (cli == null) {
    throw const CliError(
      'Everything is ready except whisper.cpp, which times the voice. '
      'Install it with `brew install whisper-cpp` (or build it and put '
      '`whisper-cli` on your PATH), then run `voice setup` again.',
    );
  }
  say('✓ whisper.cpp (${tilde(cli)})');
  say('Voice tools are ready.');
}

Future<bool> _imports(BlaqHome h) async {
  if (!File(h.python).existsSync()) return false;
  final r = await Process.run(h.python, [
    '-I',
    '-c',
    'import kokoro_onnx, soundfile, phonemizer, espeakng_loader',
  ]);
  return r.exitCode == 0;
}

Future<void> _run(
  String exe,
  List<String> args,
  String what, {
  void Function(String line)? onLine,
}) async {
  final p = await Process.start(exe, args);
  final tail = <String>[];
  void keep(String l) {
    if (l.trim().isEmpty) return;
    tail.add(l);
    if (tail.length > 12) tail.removeAt(0);
    onLine?.call(l);
  }

  final done = [
    p.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach(keep),
    p.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach(keep),
  ];
  final code = await p.exitCode;
  await Future.wait(done);
  if (code != 0) throw CliError('$what failed:\n${tail.join('\n')}');
}

void _copyDir(Directory from, Directory to) {
  to.createSync(recursive: true);
  for (final e in from.listSync(followLinks: false)) {
    final name = e.path.substring(from.path.length + 1);
    if (e is Directory) {
      _copyDir(e, Directory('${to.path}/$name'));
    } else if (e is File) {
      e.copySync('${to.path}/$name');
    } else if (e is Link) {
      // A link in the data: copy what it points at.
      final target = e.resolveSymbolicLinksSync();
      if (FileSystemEntity.isDirectorySync(target)) {
        _copyDir(Directory(target), Directory('${to.path}/$name'));
      } else {
        File(target).copySync('${to.path}/$name');
      }
    }
  }
}

Future<void> _fetch(
  String url,
  String dest,
  int minBytes,
  String what,
  void Function(String) say, {
  String? sha1,
}) async {
  final file = File(dest);
  if (file.existsSync() && file.lengthSync() >= minBytes) {
    say('✓ $what ${tilde(dest)}');
    return;
  }
  say('… downloading the $what (${url.split('/').last})');
  await downloadFile(
    url,
    dest,
    minBytes: minBytes,
    sha1: sha1,
    onPercent: (p) {
      say('    $p%');
    },
  );
  say('✓ $what ${tilde(dest)}${sha1 == null ? '' : ' (checksum matches)'}');
}

/// Downloads [url] to [dest] (through redirects), via a `.part` file so a
/// stopped download is never taken for a model. Throws a [CliError] when the
/// server refuses, the connection drops, the file is smaller than
/// [minBytes] or than the server said, or its SHA-1 is not [sha1] (when
/// given). [onPercent] hears every 25 percent.
Future<void> downloadFile(
  String url,
  String dest, {
  required int minBytes,
  String? sha1,
  void Function(int percent)? onPercent,
}) async {
  Directory(File(dest).parent.path).createSync(recursive: true);
  final part = File('$dest.part');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  try {
    final req = await client.getUrl(Uri.parse(url));
    req.headers.set('User-Agent', 'blaq_reel');
    final res = await req.close();
    if (res.statusCode != 200) {
      await res.drain<void>();
      throw CliError('Download of $url failed: HTTP ${res.statusCode}.');
    }
    final total = res.contentLength;
    final sink = part.openWrite();
    var got = 0, shown = 0;
    await for (final chunk in res) {
      sink.add(chunk);
      got += chunk.length;
      if (total > 0 && onPercent != null) {
        final p = got * 100 ~/ total ~/ 25 * 25;
        if (p > shown) {
          shown = p;
          onPercent(p);
        }
      }
    }
    await sink.close();
    if ((total > 0 && got != total) || got < minBytes) {
      part.deleteSync();
      throw CliError(
        'Download of $url stopped early ($got bytes). Run `voice setup` '
        'again.',
      );
    }
    if (sha1 != null) {
      final got = await sha1OfFile(part.path);
      if (got != sha1.toLowerCase()) {
        part.deleteSync();
        throw CliError(
          'Download of $url arrived broken: its SHA-1 is $got, not $sha1. '
          'Run `voice setup` again.',
        );
      }
    }
    part.renameSync(dest);
  } on SocketException catch (e) {
    if (part.existsSync()) part.deleteSync();
    throw CliError('Could not download $url: ${e.message}');
  } on HandshakeException {
    throw CliError('Could not download $url: TLS handshake failed.');
  } finally {
    client.close();
  }
}

/// What `doctor` reports: whisper.cpp and its model, Python, the Kokoro
/// environment, and whether the keys of the hosted voices are set
/// (`OPENAI_API_KEY`, `AZURE_SPEECH_KEY` and `AZURE_SPEECH_REGION`,
/// `ELEVENLABS_API_KEY`), never their values.
List<VoiceCheck> checkVoiceTools({BlaqHome? home, Map<String, String>? env}) {
  final e = env ?? Platform.environment;
  final h = home ?? BlaqHome.of(e);
  final cli = findWhisperCli(h, env: e);
  final py = findPython(env: e);
  final missing = kokoroMissing(h);
  final key = e['ELEVENLABS_API_KEY'];
  bool isSet(String name) => (e[name] ?? '').trim().isNotEmpty;
  final region = (e['AZURE_SPEECH_REGION'] ?? '').trim();
  return [
    VoiceCheck(
      cli == null ? 'whisper.cpp (whisper-cli)' : 'whisper.cpp: ${tilde(cli)}',
      cli != null,
      'brew install whisper-cpp',
    ),
    VoiceCheck(
      'whisper model ${tilde(h.whisperModel)}',
      File(h.whisperModel).existsSync(),
      'dart run blaq_reel voice setup',
    ),
    VoiceCheck(
      'multilingual whisper model ${tilde(h.whisperMultilingualModel)}',
      File(h.whisperMultilingualModel).existsSync(),
      'optional: only for reels in other languages; '
          'dart run blaq_reel voice setup',
    ),
    VoiceCheck(
      py == null ? 'Python 3.10 to 3.13' : 'Python ${py.version}',
      py != null,
      'brew install python@3.13 (Kokoro needs Python 3.10 to 3.13)',
    ),
    VoiceCheck(
      missing.isEmpty
          ? 'Kokoro voice ${tilde(h.kokoro)}'
          : 'Kokoro voice (missing ${missing.join(', ')})',
      missing.isEmpty,
      'dart run blaq_reel voice setup',
    ),
    VoiceCheck(
      key == null || key.isEmpty
          ? 'ELEVENLABS_API_KEY not set'
          : 'ELEVENLABS_API_KEY is set',
      key != null && key.isNotEmpty,
      'optional: only for --provider elevenlabs; '
      'export ELEVENLABS_API_KEY=… (the free plan is not for commercial use)',
    ),
    VoiceCheck(
      isSet('OPENAI_API_KEY')
          ? 'OPENAI_API_KEY is set'
          : 'OPENAI_API_KEY not set',
      isSet('OPENAI_API_KEY'),
      'optional: only for --provider openai; export OPENAI_API_KEY=… '
      '(create one at platform.openai.com/api-keys)',
    ),
    VoiceCheck(
      isSet('AZURE_SPEECH_KEY')
          ? 'AZURE_SPEECH_KEY is set'
          : 'AZURE_SPEECH_KEY not set',
      isSet('AZURE_SPEECH_KEY'),
      'optional: only for --provider azure; export AZURE_SPEECH_KEY=… '
      '(a key of a Speech resource, from the Azure portal)',
    ),
    VoiceCheck(
      region.isEmpty
          ? 'AZURE_SPEECH_REGION not set'
          : azureRegionIsValid(region.toLowerCase())
          ? 'AZURE_SPEECH_REGION is set'
          : 'AZURE_SPEECH_REGION is not a region id',
      region.isNotEmpty && azureRegionIsValid(region.toLowerCase()),
      'optional: only for --provider azure; export AZURE_SPEECH_REGION=… '
      '(the Speech resource\'s region id, like eastus or westeurope)',
    ),
  ];
}
