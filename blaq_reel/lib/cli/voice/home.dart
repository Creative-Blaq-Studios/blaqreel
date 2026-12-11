/// Where the free local voice tools live on a machine, and how to find the
/// programs they need. Nothing here touches an app.
library;

import 'dart:io';

import '../project.dart';

/// `~/.blaqreel`: one folder per machine for what voicing needs and an app
/// should not carry (a Python environment, a few hundred megabytes of
/// models).
///
/// Set `BLAQREEL_HOME` to keep it elsewhere.
class BlaqHome {
  /// The folder itself, without a trailing slash.
  final String root;

  /// A home at [root].
  const BlaqHome(this.root);

  /// The home [env] asks for: `BLAQREEL_HOME`, else `~/.blaqreel`.
  factory BlaqHome.of([Map<String, String>? env]) {
    final e = env ?? Platform.environment;
    final set = e['BLAQREEL_HOME'];
    if (set != null && set.isNotEmpty) return BlaqHome(_trim(set));
    final home = e['HOME'] ?? e['USERPROFILE'];
    if (home == null || home.isEmpty) {
      throw const CliError(
        'No home folder: set HOME (or BLAQREEL_HOME) so the voice tools have '
        'somewhere to live.',
      );
    }
    return BlaqHome('${_trim(home)}/.blaqreel');
  }

  static String _trim(String p) =>
      p.length > 1 && p.endsWith('/') ? p.substring(0, p.length - 1) : p;

  /// The Kokoro environment's folder.
  String get kokoro => '$root/kokoro';

  /// The Python environment Kokoro runs in.
  String get venv => '$kokoro/venv';

  /// The environment's interpreter.
  String get python =>
      '$venv/${Platform.isWindows ? 'Scripts/python.exe' : 'bin/python'}';

  /// The synthesis script that setup writes.
  String get kokoroScript => '$kokoro/synth.py';

  /// Kokoro's model.
  String get kokoroModel => '$kokoro/kokoro-v1.0.int8.onnx';

  /// Kokoro's voices.
  String get kokoroVoices => '$kokoro/voices-v1.0.bin';

  /// espeak-ng's data, copied to a short real path: espeak-ng ignores a data
  /// path over 160 characters and quietly uses its built-in one, and the
  /// phonemizer resolves symbolic links, so a link would not help.
  String get espeakData => '$kokoro/esd';

  /// What setup installed, so a later setup can tell when it is out of date.
  String get kokoroMarker => '$kokoro/installed.txt';

  /// Where speech-to-text models go.
  String get models => '$root/models';

  /// The whisper.cpp model BlaqReel listens to English with.
  String get whisperModel => '$models/ggml-base.en.bin';

  /// The multilingual whisper.cpp model, for every other language.
  String get whisperMultilingualModel => '$models/ggml-base.bin';

  /// The model to listen to [lang] with (`en`, `fr`, `pt-br`): the English
  /// one for English, the multilingual one for the rest.
  String whisperModelFor(String lang) =>
      lang.split('-').first == 'en' ? whisperModel : whisperMultilingualModel;

  /// Programs placed here are found before those on the `PATH`.
  String get bin => '$root/bin';
}

/// The program [name] as a path, or null. Looks in [extra] folders first,
/// then in every folder of `PATH`.
String? findProgram(
  String name, {
  List<String> extra = const [],
  Map<String, String>? env,
}) {
  final e = env ?? Platform.environment;
  final sep = Platform.isWindows ? ';' : ':';
  final dirs = [...extra, ...(e['PATH'] ?? '').split(sep)];
  for (final dir in dirs) {
    if (dir.isEmpty) continue;
    final f = File('$dir/$name');
    if (f.existsSync()) return f.path;
  }
  return null;
}

/// Where Homebrew puts programs: Apple silicon's folder, then Intel's.
const homebrewBins = ['/opt/homebrew/bin', '/usr/local/bin'];

/// whisper.cpp's command-line program: `WHISPER_CLI`, else `whisper-cli` in
/// `~/.blaqreel/bin`, on the `PATH`, or in [brewBins] (where Homebrew puts
/// it; a test passes none, so a machine's own install is not found).
String? findWhisperCli(
  BlaqHome home, {
  Map<String, String>? env,
  List<String> brewBins = homebrewBins,
}) {
  final e = env ?? Platform.environment;
  final set = e['WHISPER_CLI'];
  if (set != null && set.isNotEmpty) {
    return File(set).existsSync() ? set : findProgram(set, env: e);
  }
  return findProgram('whisper-cli', extra: [home.bin, ...brewBins], env: e);
}

/// A Python Kokoro runs on (3.10 to 3.13): `python3` when it is one, else the
/// first of `python3.13` … `python3.10` that is. Returns the program and its
/// version, or null.
({String exe, String version})? findPython({Map<String, String>? env}) {
  for (final name in [
    'python3',
    'python3.13',
    'python3.12',
    'python3.11',
    'python3.10',
  ]) {
    final exe = findProgram(name, extra: homebrewBins, env: env);
    if (exe == null) continue;
    try {
      final r = Process.runSync(exe, ['--version']);
      final v = pythonVersion('${r.stdout}${r.stderr}');
      if (v != null && pythonIsSupported(v)) return (exe: exe, version: v);
    } on ProcessException {
      continue;
    }
  }
  return null;
}

/// The version in `Python 3.13.7`, or null.
String? pythonVersion(String output) =>
    RegExp(r'Python (\d+\.\d+(?:\.\d+)?)').firstMatch(output)?.group(1);

/// Whether Kokoro's packages run on [version] (`3.13.7`): Python 3.10 to 3.13
/// (kokoro-onnx declares `>=3.10,<3.14`).
bool pythonIsSupported(String version) {
  final parts = version.split('.');
  final major = int.tryParse(parts[0]) ?? 0;
  final minor = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
  return major == 3 && minor >= 10 && minor <= 13;
}
