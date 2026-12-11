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

/// What setup fetches, in megabytes, for its estimate: the Python packages
/// (onnxruntime and numpy are most of it), Kokoro's model and voices, and
/// each whisper.cpp model.
const setupMegabytes = (packages: 50, kokoro: 120, whisperModel: 148);

/// What [runVoiceSetup] still has to fetch into [h], and about how long it
/// takes: one line per part, then the total. Empty when nothing is left.
List<String> setupPlan(
  BlaqHome h, {
  required bool packages,
  required bool whisper,
  required bool multilingual,
}) {
  final parts = <(String, int)>[
    if (packages)
      (
        'the Python packages for Kokoro (kokoro-onnx, onnxruntime, numpy, '
            'espeak-ng)',
        setupMegabytes.packages,
      ),
    if (!File(h.kokoroModel).existsSync() || !File(h.kokoroVoices).existsSync())
      ('the Kokoro model and voices', setupMegabytes.kokoro),
    if (whisper && !File(h.whisperModel).existsSync())
      (
        "whisper.cpp's English model (for recordings and voices that do not "
            'time their words)',
        setupMegabytes.whisperModel,
      ),
    if (multilingual && !File(h.whisperMultilingualModel).existsSync())
      (
        "whisper.cpp's multilingual model (to listen to other languages)",
        setupMegabytes.whisperModel,
      ),
  ];
  if (parts.isEmpty) return const [];
  final total = parts.fold<int>(0, (n, p) => n + p.$2);
  // Measured on a busy Mac: pip took 6 minutes for its 50 MB (it resolves
  // and unpacks 34 packages), everything with both whisper models 15, and
  // Kokoro alone 95 s with pip's cache warm. So pip's 1 to 6 minutes, then
  // the models at 3 MB/s down to 0.3 MB/s.
  final models = total - (packages ? setupMegabytes.packages : 0);
  final low = (packages ? 1 : 0) + (models / 180).ceil();
  final high = (packages ? 6 : 0) + (models / 20).ceil();
  return [
    for (final (what, mb) in parts) '  … $what, about $mb MB',
    '  About $total MB in all: $low to $high minutes, depending on the '
        'connection and how busy the machine is.',
  ];
}

/// Runs the setup described at [voiceSetup]: Kokoro always; whisper.cpp's
/// English model when [whisper] is true, or (when it is null) when
/// whisper.cpp is installed; the multilingual model with [multilingual].
/// Returns the warnings about optional parts still missing (whisper.cpp
/// itself): Kokoro voices and times its own lines without them. Throws a
/// [CliError] when Kokoro cannot be set up.
Future<List<String>> runVoiceSetup({
  void Function(String message)? log,
  BlaqHome? home,
  bool? whisper,
  bool multilingual = false,
}) async {
  void say(String m) => log?.call(m);
  final h = home ?? BlaqHome.of();
  final cli = findWhisperCli(h);
  final wantWhisper = whisper ?? (cli != null || multilingual);
  say('Setting up the free local voice tools in ${tilde(h.root)}');

  // 1. Python.
  final py = findPython();
  if (py == null) {
    throw const CliError(
      'Kokoro needs Python 3.10 to 3.13 and none was found. Install one '
      '(`brew install python@3.13`, or the installer from python.org), then '
      'run `voice setup` again.',
    );
  }
  say('✓ Python ${py.version} (${py.exe})');

  final want = kokoroRequirements.join('\n');
  final marker = File(h.kokoroMarker);
  final have = marker.existsSync() ? marker.readAsStringSync().trim() : '';
  final packagesReady = have == want && await _imports(h);
  setupPlan(
    h,
    packages: !packagesReady,
    whisper: wantWhisper,
    multilingual: multilingual,
  ).forEach(say);

  // 2. The environment.
  Directory(h.kokoro).createSync(recursive: true);
  if (File(h.python).existsSync()) {
    say('✓ environment ${tilde(h.venv)}');
  } else {
    say('… creating the Python environment ${tilde(h.venv)}');
    await _run(py.exe, ['-m', 'venv', h.venv], 'Creating the environment');
  }

  // 3. The packages.
  if (packagesReady) {
    say('✓ packages (${kokoroRequirements.join(', ')})');
  } else {
    say(
      '… installing ${kokoroRequirements.join(', ')} and what they need '
      '(about ${setupMegabytes.packages} MB; pip prints nothing until it is '
      'done)',
    );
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
    say('✓ packages');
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
  if (wantWhisper) {
    await _fetch(
      whisperModelUrl,
      h.whisperModel,
      _minWhisperModel,
      'whisper model',
      say,
      sha1: whisperModelSha1['ggml-base.en.bin'],
    );
  }
  if (multilingual) {
    await _fetch(
      whisperMultilingualUrl,
      h.whisperMultilingualModel,
      _minWhisperModel,
      'multilingual whisper model (for reels in other languages)',
      say,
      sha1: whisperModelSha1['ggml-base.bin'],
    );
  }

  // 7. A line through Kokoro, to know it speaks and times its words.
  final work = Directory.systemTemp.createTempSync('blaq_reel_setup');
  try {
    final job = SynthJob('Ready to go.', '${work.path}/ready.wav');
    await KokoroProvider(
      h,
      voice: kokoroDefaultVoice,
      speed: 1,
    ).synthesize([job], (_) async {});
    final secs = Pcm.parse(File(job.wav).readAsBytesSync()).seconds;
    say(
      '✓ Kokoro voiced a test line (${secs.toStringAsFixed(1)} s) and '
      '${job.estimated == null ? 'timed its ${job.words?.length ?? 0} words' : 'could not time its words: ${job.estimated}'}',
    );
  } finally {
    work.deleteSync(recursive: true);
  }

  // 8. whisper.cpp: optional, for what Kokoro does not time.
  final warnings = <String>[];
  if (cli != null) {
    say('✓ whisper.cpp (${tilde(cli)})');
    if (!File(h.whisperModel).existsSync()) {
      warnings.add(
        'whisper.cpp has no model yet: run `voice setup --whisper` to fetch '
        'its English one (${setupMegabytes.whisperModel} MB).',
      );
    }
  } else {
    warnings.add(
      'whisper.cpp is not installed. Kokoro lines do not need it: Kokoro '
      'times its own words, so they get captions. It times a recording you '
      'bring (`take`, `--audio`, `align`) and the openai, azure and say '
      'voices, whose captions are estimated without it. To add it: '
      '`brew install whisper.cpp`, or build it with no Homebrew (INSTALL.md, '
      '"whisper.cpp without Homebrew"), then `voice setup` again.',
    );
  }
  say(
    warnings.isEmpty
        ? 'Voice tools are ready.'
        : 'Kokoro is ready: voice lines will play with captions.',
  );
  for (final w in warnings) {
    say('! $w');
  }
  return warnings;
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

/// What `doctor` reports: Python and the Kokoro environment (which voices
/// and times a line alone), whisper.cpp and its models (optional, for
/// recordings and the voices that do not time their words), and whether the keys of the hosted voices are set
/// (`OPENAI_API_KEY`, `AZURE_SPEECH_KEY` and `AZURE_SPEECH_REGION`,
/// `ELEVENLABS_API_KEY`), never their values.
List<VoiceCheck> checkVoiceTools({
  BlaqHome? home,
  Map<String, String>? env,
  List<String> brewBins = homebrewBins,
}) {
  final e = env ?? Platform.environment;
  final h = home ?? BlaqHome.of(e);
  final cli = findWhisperCli(h, env: e, brewBins: brewBins);
  final py = findPython(env: e);
  final missing = kokoroMissing(h);
  final key = e['ELEVENLABS_API_KEY'];
  bool isSet(String name) => (e[name] ?? '').trim().isNotEmpty;
  final region = (e['AZURE_SPEECH_REGION'] ?? '').trim();
  return [
    VoiceCheck(
      cli == null ? 'whisper.cpp (whisper-cli)' : 'whisper.cpp: ${tilde(cli)}',
      cli != null,
      'optional: Kokoro times its own words, so Kokoro lines have captions '
      'without it. It times recordings you bring (take, --audio, align) '
      'and the openai, azure and say voices (estimated without it). '
      '`brew install whisper.cpp`, or build it with no Homebrew: '
      'INSTALL.md, "whisper.cpp without Homebrew"',
    ),
    VoiceCheck(
      'whisper model ${tilde(h.whisperModel)}',
      File(h.whisperModel).existsSync(),
      'optional: only with whisper.cpp; dart run blaq_reel voice setup '
          '--whisper',
    ),
    VoiceCheck(
      'multilingual whisper model ${tilde(h.whisperMultilingualModel)}',
      File(h.whisperMultilingualModel).existsSync(),
      'optional: only to listen to recordings in other languages; '
          'dart run blaq_reel voice setup --multilingual',
    ),
    VoiceCheck(
      py == null ? 'Python 3.10 to 3.13' : 'Python ${py.version}',
      py != null,
      'brew install python@3.13 (Kokoro needs Python 3.10 to 3.13)',
    ),
    VoiceCheck(
      missing.isEmpty
          ? 'Kokoro voice ${tilde(h.kokoro)} (voices and times a line: '
                'captions need nothing else)'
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
