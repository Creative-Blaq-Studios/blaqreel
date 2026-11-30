import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import '../src/ffmpeg_path.dart';
import '../src/palette/derive.dart';

/// The app the CLI is run in: its root, its `app_reels/`, and what
/// reel.yaml says about rendering.
class Project {
  /// The app's root: where its pubspec.yaml is.
  final Directory root;

  /// A project at [root].
  Project(this.root);

  /// The project the working directory is in, looking up from it for a
  /// pubspec.yaml.
  static Project find() {
    var dir = Directory.current.absolute;
    while (true) {
      if (File('${dir.path}/pubspec.yaml').existsSync()) return Project(dir);
      final parent = dir.parent;
      if (parent.path == dir.path) {
        throw const CliError(
          'No pubspec.yaml here or above. Run from the app.',
        );
      }
      dir = parent;
    }
  }

  /// `app_reels/`.
  String get reels => '${root.path}/app_reels';

  /// Whether `app_reels/` has been set up.
  bool get initialized => File('$reels/reel.yaml').existsSync();

  YamlMap get _yaml {
    final file = File('$reels/reel.yaml');
    if (!file.existsSync()) {
      throw const CliError('No app_reels/reel.yaml. Run `blaq_reel init`.');
    }
    final doc = loadYaml(file.readAsStringSync());
    return doc is YamlMap ? doc : YamlMap();
  }

  /// Where output goes, absolute.
  String get out => _abs('${_yaml['out'] ?? 'app_reels/out'}');

  /// The FFmpeg binary: `BLAQ_REEL_FFMPEG`, else reel.yaml's `ffmpeg`
  /// when that file is there, else Homebrew's, else `ffmpeg` on the PATH
  /// (see [reelFfmpeg]). A path written on one machine (a Mac's Homebrew)
  /// is passed over on another (Linux, a CI runner) where it is not.
  String get ffmpeg => reelFfmpeg(root: root.path);

  /// Where synthesized sounds go, absolute.
  String get sound => _abs('${_yaml['sound'] ?? 'app_reels/sound'}');

  /// The default format.
  String get format => '${_yaml['format'] ?? 'vertical'}';

  /// The brand as reel.yaml gives it: colours by name, and each font's
  /// family (`packages/my_ui/Gabarito` is `Gabarito`), for pages
  /// that draw in the brand's look.
  ///
  /// With it, the app's ground palette (`palette`: the roles in each mood,
  /// and `grounds`: the named palettes the ground editor offers), from the
  /// kit's own theme when the catalogue has written it
  /// (`out/studio/catalogue/palette.json`), else from reel.yaml's colours.
  Map<String, Object?> get brand {
    final b = _yaml['brand'];
    if (b is! YamlMap) return const {};
    final fonts = b['fonts'];
    final source = paletteSource;
    return {
      for (final k in ['ink', 'accent', 'paper'])
        if (b[k] != null) k: '${b[k]}',
      if (fonts is YamlMap)
        'fonts': {
          for (final e in fonts.entries)
            '${e.key}': '${e.value}'.split('/').last,
        },
      if (source != null) 'palette': paletteJson(source),
      if (source != null) 'grounds': groundPalettes(source),
    };
  }

  /// The app's theme tokens grounds are derived from: the kit's, as the
  /// catalogue wrote them, else reel.yaml's brand colours; null without
  /// them.
  PaletteSource? get paletteSource {
    final kit = File('$out/studio/catalogue/palette.json');
    if (kit.existsSync()) {
      try {
        final j = jsonDecode(kit.readAsStringSync());
        final s = PaletteSource.fromJson(j is Map ? j['source'] : null);
        if (s != null) return s;
      } on FormatException {
        // A half-written file: reel.yaml's colours instead.
      }
    }
    final b = _yaml['brand'];
    if (b is! YamlMap) return null;
    int? c(String k) => parseHex(b[k] == null ? null : '${b[k]}');
    final ink = c('ink'), accent = c('accent'), paper = c('paper');
    if (ink == null || accent == null || paper == null) return null;
    return PaletteSource.fromBrand(
      ink: ink,
      accent: accent,
      paper: paper,
      page: c('page'),
      card: c('card'),
      inkSoft: c('inkSoft'),
      onAccent: c('onAccent'),
    );
  }

  /// The app's name, from pubspec.yaml.
  String get name {
    final doc = loadYaml(File('${root.path}/pubspec.yaml').readAsStringSync());
    return doc is YamlMap ? '${doc['name']}' : 'app';
  }

  /// Whether the packages were resolved after every pubspec above [root]
  /// last changed (a workspace keeps them at its own root).
  bool get _resolved {
    for (
      Directory? d = root;
      d != null;
      d = d.parent.path == d.path ? null : d.parent
    ) {
      final config = File('${d.path}/.dart_tool/package_config.json');
      if (!config.existsSync()) continue;
      final at = config.lastModifiedSync();
      for (
        Directory? e = root;
        e != null;
        e = e.path == d.path ? null : e.parent
      ) {
        for (final name in ['pubspec.yaml', 'pubspec.lock']) {
          final f = File('${e.path}/$name');
          if (f.existsSync() && f.lastModifiedSync().isAfter(at)) return false;
        }
      }
      return true;
    }
    return false;
  }

  String _abs(String path) =>
      path.startsWith('/') ? path : '${root.path}/$path';

  /// Resolves the packages if they have not been since a pubspec changed.
  /// Run it once before starting several tests at once, which would
  /// otherwise each resolve them over the others.
  Future<void> resolvePackages() async {
    if (_resolved) return;
    final flutter = Platform.environment['FLUTTER'] ?? 'flutter';
    final r = await Process.run(flutter, [
      'pub',
      'get',
    ], workingDirectory: root.path);
    if (r.exitCode != 0) throw CliError('flutter pub get failed:\n${r.stderr}');
  }

  /// Runs `flutter test app_reels/render_test.dart` with [defines], echoing
  /// BlaqReel's progress lines and any error, and keeping the whole log in
  /// `<out>/last.log`. Returns the exit code.
  ///
  /// With a [tag] (several of these running at once), every line echoed
  /// carries it (`[wide]`) and the log is `<out>/last-<tag>.log`, so
  /// the runs neither interleave nor overwrite each other. [running]
  /// completes once the test is past its build and has begun (or when it
  /// ends): two builds of one app at once write over each other's native
  /// assets, so the next one waits for it.
  Future<int> renderTest(
    Map<String, String> defines, {
    void Function(String line)? onLine,
    bool quiet = false,
    String? tag,
    Completer<void>? running,
  }) async {
    final mark = tag == null ? '' : '[$tag] ';
    final logName = tag == null ? 'last' : 'last-${tag.replaceAll('+', '-')}';
    final flutter = Platform.environment['FLUTTER'] ?? 'flutter';
    final args = [
      'test',
      'app_reels/render_test.dart',
      // Resolving packages is a third of a short render; skipped while
      // nothing has changed since they were last resolved.
      if (_resolved) '--no-pub',
      '--timeout',
      'none',
      '--reporter',
      'expanded',
      for (final MapEntry(:key, :value) in defines.entries)
        '--dart-define=$key=$value',
    ];
    Directory(out).createSync(recursive: true);
    final log = File('$out/$logName.log').openWrite();
    final process = await Process.start(
      flutter,
      args,
      workingDirectory: root.path,
    );
    var failing = false;
    void handle(String line) {
      log.writeln(line);
      onLine?.call(line);
      if (line.contains('blaq_reel:') && !(running?.isCompleted ?? true)) {
        running!.complete();
      }
      if (quiet) return;
      if (line.contains('blaq_reel:')) {
        stdout.writeln(
          '  $mark${line.substring(line.indexOf('blaq_reel:') + 11)}',
        );
      } else if (line.contains('EXCEPTION CAUGHT') ||
          line.contains('[E]') ||
          line.contains('Error:')) {
        failing = true;
        stderr.writeln('$mark$line');
      } else if (failing && line.trim().isNotEmpty && !line.startsWith('  ')) {
        stderr.writeln('$mark$line');
      }
    }

    final done = [
      process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .forEach(handle),
      process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .forEach(handle),
    ];
    final code = await process.exitCode;
    await Future.wait(done);
    await log.close();
    if (!(running?.isCompleted ?? true)) running!.complete();
    if (code != 0 && !quiet) {
      stderr.writeln('${mark}Render failed. Full log: $out/$logName.log');
    }
    return code;
  }

  /// Starts `render_test.dart` with [defines] and leaves it running: the
  /// studio's render worker.
  Future<Process> startRenderTest(Map<String, String> defines) {
    Directory(out).createSync(recursive: true);
    return Process.start(Platform.environment['FLUTTER'] ?? 'flutter', [
      'test',
      'app_reels/render_test.dart',
      if (_resolved) '--no-pub',
      '--timeout',
      'none',
      '--reporter',
      'expanded',
      for (final MapEntry(:key, :value) in defines.entries)
        '--dart-define=$key=$value',
    ], workingDirectory: root.path);
  }
}

/// A failure to report without a stack trace.
class CliError implements Exception {
  /// What went wrong, and what to do.
  final String message;

  /// An error.
  const CliError(this.message);

  @override
  String toString() => message;
}
