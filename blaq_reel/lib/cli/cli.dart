import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';
import 'package:yaml/yaml.dart';

import '../src/check.dart';
import '../src/looks/catalogue.dart';
import '../src/loudness.dart';
import '../src/narration/deliver.dart';
import '../src/narration/model.dart';
import '../src/narration/outputs.dart';
import '../src/narration/variants.dart';
import '../src/sfx.dart';
import 'ai.dart';
import 'beats_command.dart';
import 'board_command.dart';
import 'review_command.dart';
import 'review_serve.dart' show reviewPort;
import 'brief.dart';
import 'categories.dart';
import 'claude_run.dart';
import 'clips.dart';
import 'cutout_swift.dart';
import 'browser_host.dart';
import 'doctor.dart';
import 'setup_check.dart';
import 'app_fakes.dart';
import 'build_command.dart';
import 'screens_command.dart';
import 'edit_command.dart';
import 'files.dart';
import 'hero.dart';
import 'init.dart';
import 'lsp_command.dart';
import 'lane_choice.dart' show autoLane;
import 'mac_render.dart';
import 'mac_setup.dart';
import 'narration_draft.dart';
import 'pages.dart';
import 'parallel.dart';
import 'project.dart';
import 'export_command.dart';
import 'fakes.dart';
import 'remove_command.dart';
import 'repeat.dart';
import 'studio.dart';
import 'variants_cli.dart';
import 'web_check_command.dart';
import 'voice/hooks.dart';
import 'voice/take.dart';
import 'voice/voice.dart';

/// Runs the `blaq_reel` command line with [args]. Returns the exit code.
Future<int> runCli(List<String> args) async {
  final runner =
      CommandRunner<int>(
          'blaq_reel',
          'Promo videos from your Flutter app\'s real screens.',
        )
        ..addCommand(_Init())
        ..addCommand(SetupCommand())
        ..addCommand(DoctorCommand())
        ..addCommand(WebCheckCommand())
        ..addCommand(FakesCommand())
        ..addCommand(BriefCommand())
        ..addCommand(_List())
        ..addCommand(_Render())
        ..addCommand(RepeatCommand())
        ..addCommand(ExportCommand())
        ..addCommand(EditCommand())
        ..addCommand(BuildCommand())
        ..addCommand(ScreensCommand())
        ..addCommand(_Stills())
        ..addCommand(_Check())
        ..addCommand(_Studio())
        ..addCommand(_Sfx())
        ..addCommand(_Voice())
        ..addCommand(_Script())
        ..addCommand(_Draft())
        ..addCommand(TranslateCommand())
        ..addCommand(_Align())
        ..addCommand(BeatsCommand())
        ..addCommand(_Map())
        ..addCommand(_Looks())
        ..addCommand(_Review())
        ..addCommand(_Storyboard())
        ..addCommand(_Inventory())
        ..addCommand(_Clean())
        ..addCommand(RemoveCommand())
        ..addCommand(_Media())
        ..addCommand(HeroCommand())
        ..addCommand(ClipCommand())
        ..addCommand(LspCommand())
        ..addCommand(BrowserHostCommand());
  try {
    return await runner.run(args) ?? 0;
  } on UsageException catch (e) {
    stderr.writeln(e);
    return 64;
  } on CliError catch (e) {
    stderr.writeln(e.message);
    return 1;
  }
}

String _formats(ArgResults r) => r['format'] as String? ?? '';

Future<void> _open(String path) => openFile(path);

class _Init extends Command<int> {
  @override
  String get category => setUpCategory;

  _Init() {
    argParser
      ..addFlag(
        'force',
        negatable: false,
        help: 'Overwrite files that are already there.',
      )
      ..addOption(
        'lane',
        allowed: [headlessLane, appLane, browserLane, autoLane],
        help:
            'Write `lane:` in app_reels/reel.yaml, so every film command '
            'takes that lane, the `build` after init included: the starter '
            'build is then the one the film renders in.',
      )
      // Was meant to take the inventory with Claude Code, and never did:
      // kept so a script that passes it still runs, and says so.
      ..addFlag('ai', hide: true)
      ..addFlag(
        'mac',
        defaultsTo: Platform.isMacOS || Platform.isLinux,
        help:
            'Set up the film package the 3D renderer and the Mac editor are '
            'built from: app_reels/editor/ (a package of its own, with a '
            'macOS target and Flutter GPU on), the launcher and a starter '
            'scene. On by default on a Mac and on Linux.',
      )
      ..addFlag(
        'pub',
        defaultsTo: true,
        help: "Resolve the editor package's packages afterwards.",
      );
  }

  @override
  String get name => 'init';

  @override
  String get description =>
      'Set up app_reels/: reel.yaml, the host adapter, the kit, the guide, '
      'and on a Mac the editor package, its launcher and a starter scene.';

  @override
  Future<int> run() async {
    final project = Project.find();
    final survey = AppSurvey.of(project);
    if (argResults!.wasParsed('ai')) {
      stdout.writeln(
        '  (--ai/--no-ai does nothing: `dart run blaq_reel inventory` lists '
        "the app's screens with Claude Code.)",
      );
    }
    final written = initReels(project, force: argResults!['force'] as bool);
    stdout.writeln('BlaqReel for ${survey.name}');
    for (final f in written) {
      stdout.writeln('  ✓ $f');
    }
    if (argResults!['lane'] case final String lane) {
      final yaml = File('${project.reels}/reel.yaml');
      final text = yaml.existsSync() ? yaml.readAsStringSync() : '';
      if (withReelLane(text, lane) case final updated?) {
        yaml.writeAsStringSync(updated);
        stdout.writeln('  ✓ reel.yaml: lane: $lane');
      }
    }
    if (written.isEmpty) stdout.writeln('  app_reels/ is already set up.');
    String how(String role) => survey.isNamed(role) ? '' : ' (guessed)';
    stdout
      ..writeln('  state management: ${survey.state}')
      ..writeln(
        '  draws with: ${survey.materialUi ? 'package:material_ui' : 'package:flutter/material.dart'}'
        '${survey.theme == null ? '' : ', theme ${survey.theme!.expression}'}',
      )
      ..writeln('  screens found: ${survey.screens.length}')
      ..writeln(
        '  colours: ink ${survey.ink}${how('ink')}, accent '
        '${survey.accent}${how('accent')}, paper ${survey.paper}'
        '${how('paper')} (reel.yaml)',
      );
    // Where the app's tests already draw its screens with fakes: what the
    // host is written from.
    final fakes = appFakes(project.root.path);
    if (fakes.isNotEmpty) {
      stdout.writeln(
        '  ! the app\'s tests already draw screens with fakes and demo data: '
        'write the host from these first',
      );
      for (final f in fakes) {
        stdout.writeln('      $f');
      }
    }
    // The app's plugins BlaqReel has stand-ins for: a film has no phone
    // behind it.
    if (!File('${project.root.path}/$fakesFile').existsSync()) {
      final standIns = [
        for (final l
            in appPlugins(project.root.path)?.$2 ?? const <PluginLine>[])
          if (l.fake != null) l.plugin,
      ];
      if (standIns.isNotEmpty) {
        stdout.writeln(
          '  ! the app uses plugins a film has ready-made stand-ins for '
          '(${standIns.join(', ')}): `dart run blaq_reel fakes` writes '
          '$fakesFile, which the host calls in `prepare`',
        );
      }
    }
    final ignore = File('${project.root.path}/.gitignore');
    if (ignore.existsSync() &&
        !ignore.readAsStringSync().contains('app_reels/out')) {
      ignore.writeAsStringSync(
        '\n# BlaqReel output\napp_reels/out/\napp_reels/sound/\n',
        mode: FileMode.append,
      );
      stdout.writeln('  ✓ .gitignore: app_reels/out/, app_reels/sound/');
    }
    final films = Platform.isMacOS || Platform.isLinux;
    final mac = films && argResults!['mac'] as bool;
    if (!films) {
      stdout.writeln(
        'Films render on a Mac or on Linux: run init there to set up the '
        'film package.',
      );
    } else if (mac) {
      final setup = await setUpMac(project, pub: argResults!['pub'] as bool);
      stdout.writeln('The film package ($editorPackage/):');
      for (final f in setup.done) {
        stdout.writeln('  ✓ $f');
      }
      if (setup.done.isEmpty) stdout.writeln('  already set up.');
      for (final n in setup.notes) {
        stdout.writeln('  ! $n');
      }
    }
    // What init wrote, laid out as dart format lays it out.
    final dart = [
      for (final f in [...written, editorLauncher])
        if (f.endsWith('.dart') && File('${project.root.path}/$f').existsSync())
          '${project.root.path}/$f',
    ];
    if (dart.isNotEmpty && written.isNotEmpty) {
      try {
        await Process.run('dart', ['format', ...dart]);
      } on ProcessException {
        // No dart on the PATH: the files are as written, which is fine.
      }
    }
    nextSteps(
      survey,
      mac: mac,
      editor: Platform.isMacOS,
      staged: kitScreens(project).isNotEmpty,
    ).forEach(stdout.writeln);
    return 0;
  }
}

class _List extends Command<int> {
  @override
  String get category => jsonCategory;

  @override
  String get name => 'list';

  @override
  String get description => 'The reels, their scenes and lengths.';

  @override
  Future<int> run() async {
    final project = Project.find();
    final dir = Directory('${project.out}/studio/describe');
    final before = DateTime.now();
    final code = await project.renderTest({
      'BLAQ_REEL_TASK': 'describe',
    }, quiet: true);
    if (code != 0) {
      throw CliError('Could not read the reels: ${project.out}/last.log');
    }
    final files = dir.listSync().whereType<File>().where(
      (f) => f.path.endsWith('.json') && f.lastModifiedSync().isAfter(before),
    );
    for (final f in files.toList()..sort((a, b) => a.path.compareTo(b.path))) {
      final r = jsonDecode(f.readAsStringSync()) as Map<String, Object?>;
      if (r['error'] case final String error) {
        stdout.writeln('${r['name']}  ${r['format']}  not playable yet');
        stdout.writeln('  $error');
        continue;
      }
      final scenes = (r['scenes']! as List).cast<Map<String, Object?>>();
      stdout.writeln(
        '${r['name']}  ${r['format']}  ${(r['length']! as num).toStringAsFixed(1)}s  '
        '${scenes.length} scenes',
      );
      for (final s in scenes) {
        stdout.writeln(
          '  ${(s['start']! as num).toStringAsFixed(2).padLeft(6)}s  ${s['name']}',
        );
      }
    }
    return 0;
  }
}

/// What a render made beside the video at [video] since [since], as lines
/// to print: `chapters: promo-wide.chapters.txt (1 KB)`.
List<String> deliveredLines(String video, {required DateTime since}) {
  String name(String path) =>
      '${path.split('/').last} (${readableSize(File(path).lengthSync())})';
  bool fresh(String path) =>
      File(path).existsSync() && !File(path).lastModifiedSync().isBefore(since);
  return [
    for (final (label, files) in [
      ('chapters', [chaptersPath(video)]),
      ('poster image', [thumbnailPath(video)]),
      (
        'loop',
        [
          for (final e in ['webp', 'gif', 'mp4']) loopPath(video, e),
        ],
      ),
    ])
      if (files.where(fresh).isNotEmpty)
        '$label: ${files.where(fresh).map(name).join(', ')}',
  ];
}

abstract class _ReelCommand extends Command<int> {
  _ReelCommand() {
    argParser
      ..addOption(
        'format',
        abbr: 'f',
        help: 'vertical, wide, square, portrait, a comma list, or all.',
      )
      ..addOption('fps', help: 'Frames per second, overriding the reel.')
      ..addFlag('open', negatable: false, help: 'Open the result.');
  }

  String reelName() {
    final rest = argResults!.rest;
    if (rest.isEmpty) throw UsageException('Name a reel.', usage);
    return rest.first;
  }
}

class _Render extends _ReelCommand {
  @override
  String get category => filmCategory;

  _Render() {
    argParser
      ..addFlag('audio', defaultsTo: true, help: 'Mix the soundtrack.')
      ..addFlag(
        '4k',
        negatable: false,
        help:
            'Render at 2160p: twice the format\'s size each way (3840x2160 '
            'wide, 2160x3840 vertical). Sharper; slower, and about four '
            'times the file size.',
      )
      ..addOption(
        'loudness',
        valueHelp: 'LUFS|social',
        help:
            'The master loudness: a number of LUFS, or "social" (-14). '
            'Default -16, or loudness in reel.yaml.',
      )
      ..addFlag(
        'quick',
        negatable: false,
        help:
            'A fast look: a quick encode at preview quality, not the final '
            'one.',
      )
      ..addFlag(
        'half',
        negatable: false,
        help:
            'Half size (a quarter of the pixels): the quickest look, but '
            'soft. Implies --quick.',
      )
      ..addFlag(
        'draft',
        negatable: false,
        help:
            'A draft to find faults with: half size, 15 frames a second, no '
            'motion blur, the Mac\'s hardware encoder when FFmpeg has it '
            '(else libx264 ultrafast). A .reel\'s draft goes into '
            'app_reels/out/drafts/<film>/ (--out names another folder); a '
            'JSON reel\'s into <out>/drafts/. Never a final: run `check` '
            'first, then this, then the real render once.',
      )
      ..addFlag(
        'stills',
        negatable: false,
        help:
            'For a .reel: draw the film\'s stills sheet first, in the same '
            'launch (the moments `stills --also actions` draws, into '
            'app_reels/out/stills/<film>/, unchanged ones kept), then render '
            'the film. The sheet is ready a few seconds in: look at it while '
            'the film renders, and `--cancel` on a fault.',
      )
      ..addFlag(
        'cancel',
        negatable: false,
        help:
            'Stop the render of this film that is running now (a .reel, its '
            'film or its draft): its app is stopped and the render lock let '
            'go, so the next stills or render starts at once.',
      )
      ..addOption(
        'jobs',
        abbr: 'j',
        valueHelp: 'N',
        help:
            'Several formats: how many renders run at once, one process '
            'each. Default: from the core count, at most 3.',
      )
      ..addFlag(
        'reveal',
        negatable: false,
        help: 'Show the video in Finder (or Explorer) when it is done.',
      )
      ..addFlag(
        'chapters',
        defaultsTo: true,
        help:
            'A narrated reel: write <video>.chapters.txt for YouTube (when '
            'it would show them) and put the chapters in the MP4.',
      )
      ..addFlag(
        'thumbnail',
        defaultsTo: true,
        help:
            'Write <video>.jpg, a sharp poster image (the spec\'s thumbnail).',
      )
      ..addOption(
        'loop',
        valueHelp: 'FROM-TO|off',
        help:
            'Cut seconds FROM to TO of the video as a silent, seamless loop: '
            '<reel>-loop.webp, .gif and .mp4. The spec\'s "loop" is made '
            'without this; "off" makes none.',
      )
      ..addOption(
        'loop-width',
        valueHelp: 'PIXELS',
        defaultsTo: '${DeliverOptions.defaultLoopWidth}',
        help: 'A loop\'s size on the long side.',
      )
      ..addOption(
        'loop-fps',
        valueHelp: 'N',
        defaultsTo: '${DeliverOptions.defaultLoopFps}',
        help: 'A loop\'s frames a second.',
      )
      ..addOption(
        'lang',
        valueHelp: 'fr|fr,pt|all',
        help:
            'Render the reel in these languages (translated with '
            '`translate`), or all of them and the reel\'s own: '
            '<reel>[-<format>].fr.mp4.',
      )
      ..addFlag(
        'hooks',
        negatable: false,
        help:
            'One video per hook (the spec\'s "hooks"), named -hook1, -hook2…; '
            'only the hooks\' own lines are voiced.',
      );
    addMacOptions(argParser);
  }

  @override
  String get name => 'render';

  @override
  String get description =>
      'Render a film (.reel) to MP4 in the app\'s own build: headless by '
      'default, the Mac app or a browser with --lane. A JSON reel by name '
      'takes the older flutter test path.';

  @override
  String get invocation =>
      'blaq_reel render <reel> [--format all] | <film.reel> [--draft] [--lane browser]';

  @override
  Future<int> run() async {
    if (isSceneScript(reelName())) return renderSceneScript(argResults!, usage);
    final reel = reelName();
    final r = argResults!;
    final fourK = r['4k'] as bool, half = r['half'] as bool;
    final draft = r['draft'] as bool;
    if (fourK && (half || r['quick'] as bool)) {
      throw UsageException(
        'A quick render is not a 4K one: use --4k alone, or --quick/--half.',
        usage,
      );
    }
    if (draft && (fourK || half || r['quick'] as bool)) {
      throw UsageException(
        '--draft is its own quick look: use it without --4k, --quick or '
        '--half.',
        usage,
      );
    }
    final List<String> formats;
    try {
      formats = splitFormats(_formats(r));
    } on FormatException catch (e) {
      throw UsageException(e.message, usage);
    }
    final jobs = r['jobs'] == null
        ? defaultJobs(Platform.numberOfProcessors)
        : int.tryParse(r['jobs'] as String) ??
              (throw UsageException('--jobs takes a whole number.', usage));
    double? loudness;
    if (r['loudness'] != null) {
      try {
        loudness = parseLoudness(r['loudness']);
      } on FormatException catch (e) {
        throw UsageException('--loudness: ${e.message}', usage);
      }
    }
    int number(String flag) =>
        int.tryParse(r[flag] as String) ??
        (throw UsageException('--$flag takes a whole number.', usage));
    final deliver = DeliverOptions(
      chapters: r['chapters'] as bool,
      thumbnail: r['thumbnail'] as bool,
      loop: r['loop'] as String?,
      loopWidth: number('loop-width'),
      loopFps: number('loop-fps'),
    );
    try {
      deliver.validate();
    } on FormatException catch (e) {
      throw UsageException(e.message, usage);
    }
    final project = Project.find();
    // A reel's languages and hooks are reels of their own to the renderer.
    final hooks = r['hooks'] as bool;
    final names = variantNames(
      project,
      reel,
      lang: r['lang'] as String?,
      hooks: hooks,
    );
    if (hooks) {
      for (final base in {
        for (final n in names) ReelVariant.parse(n).withoutHook.id,
      }) {
        await voiceHooks(project, base, log: (m) => stdout.writeln('  $m'));
      }
    }
    stdout.writeln(
      'Rendering ${names.join(', ')}${fourK ? ' in 4K' : ''}'
      '${draft ? ' as a draft' : ''}…',
    );
    final started = DateTime.now();
    Map<String, String> defines(String formats) => {
      'BLAQ_REEL_TASK': 'video',
      'BLAQ_REEL_NAME': names.join(','),
      if (formats.isNotEmpty) 'BLAQ_REEL_FORMATS': formats,
      if (r['fps'] != null) 'BLAQ_REEL_FPS': r['fps'] as String,
      if (!(r['audio'] as bool)) 'BLAQ_REEL_AUDIO': 'off',
      if (fourK) 'BLAQ_REEL_4K': 'true',
      if (half) 'BLAQ_REEL_HALF': 'true',
      if (draft) 'BLAQ_REEL_DRAFT': 'true',
      if (r['quick'] as bool) 'BLAQ_REEL_QUICK': 'true',
      if (loudness != null) 'BLAQ_REEL_LOUDNESS': '$loudness',
      ...deliver.toDefines(),
    };
    // Several formats and room to run them at once: a process each (or a
    // share of them), each with its own log and its lines tagged. They
    // write different files, so they do not meet; the sounds they share are
    // written whole, then put in place, by whichever needs them first.
    final groups = formats.length > 1 && jobs > 1
        ? partitionFormats(formats, jobs)
        : [formats];
    var code = 0;
    if (groups.length == 1) {
      code = await project.renderTest(defines(groups.first.join(',')));
    } else {
      stdout.writeln(
        '  ${groups.length} processes at once: '
        '${groups.map((g) => g.join('+')).join(', ')}',
      );
      await project.resolvePackages();
      // Each is started once the one before it is past its build and
      // drawing: two builds of the app at once write over each other.
      final runs = <Future<int>>[];
      for (final g in groups) {
        final running = Completer<void>();
        runs.add(
          project.renderTest(
            defines(g.join(',')),
            tag: g.join('+'),
            running: running,
          ),
        );
        await running.future;
      }
      code = (await Future.wait(
        runs,
      )).firstWhere((c) => c != 0, orElse: () => 0);
    }
    if (code != 0) return code;
    final took = DateTime.now().difference(started);
    stdout.writeln('  done in ${readableDuration(took)}');
    // Where each video landed: its path, and a link most terminals open.
    final madeIn = Directory(draft ? '${project.out}/drafts' : project.out);
    final made = [
      for (final f
          in madeIn.existsSync()
              ? madeIn.listSync().whereType<File>()
              : const <File>[])
        if (names.any((n) => isRenderOf(f.uri.pathSegments.last, n)) &&
            !f.lastModifiedSync().isBefore(started))
          f,
    ]..sort((a, b) => a.path.compareTo(b.path));
    for (final f in made) {
      stdout
        ..writeln('  ✓ ${f.absolute.path}  (${readableSize(f.lengthSync())})')
        ..writeln('    ${fileLink(f.path)}');
      // A narrated reel's captions, written beside the video.
      final stem = f.path.substring(0, f.path.length - '.mp4'.length);
      final captions = [
        for (final ext in ['srt', 'vtt'])
          if (File('$stem.$ext').existsSync() &&
              !File('$stem.$ext').lastModifiedSync().isBefore(started))
            '$stem.$ext'.split('/').last,
      ];
      if (captions.isNotEmpty) {
        stdout.writeln('    captions: ${captions.join(', ')}');
      }
      for (final line in deliveredLines(f.path, since: started)) {
        stdout.writeln('    $line');
      }
    }
    if (made.isNotEmpty) {
      if (r['open'] as bool) await _open(made.first.path);
      if (r['reveal'] as bool) await revealFile(made.first.path);
    }
    return code;
  }
}

class _Stills extends _ReelCommand {
  @override
  String get category => filmCategory;

  _Stills() {
    argParser
      ..addOption(
        'at',
        help:
            'When: a JSON reel takes seconds, comma between (default 0.5); '
            'a .reel takes 2s, 4.5s, 45f (default four a scene and the '
            'middle of each join).',
      )
      ..addOption(
        'lang',
        valueHelp: 'fr|fr,pt|all',
        help: 'Stills of the reel in these languages.',
      )
      ..addFlag(
        'hooks',
        negatable: false,
        help: 'Stills of the reel opened with each of its hooks.',
      )
      ..addOption(
        'every',
        help: 'A .reel: a still every this long (1s, 15f), not --at.',
      )
      ..addOption(
        'also',
        valueHelp: '4.3s,17.4s,45f',
        help:
            'A .reel: these moments as well as the default sheet, in the '
            'same run and on the same sheet (the action moments with one '
            'warm-up). Not with --at or --every.',
      )
      ..addFlag(
        'changed',
        negatable: false,
        help:
            'A .reel: keep each still of the last sheet whose scene, joins '
            'and film level are unchanged (and the build the same), and '
            'draw only the rest.',
      )
      ..addOption(
        'warm',
        valueHelp: 'MINUTES|off',
        defaultsTo: '10',
        help:
            'A .reel: keep the render app up, out of sight, for this long '
            'after the stills, so the next call skips its start ("off" '
            'launches it for this call alone and ends a warm one).',
      );
    addMacOptions(argParser);
  }

  @override
  String get name => 'stills';

  @override
  String get description =>
      'PNG stills and a contact sheet of a film (.reel); a JSON reel by '
      'name takes the older path.';

  @override
  String get invocation =>
      'blaq_reel stills <reel> --at 1,3.5 | <film.reel> [--at 2s,45f | --every 1s]';

  @override
  Future<int> run() async {
    if (isSceneScript(reelName())) return stillsSceneScript(argResults!, usage);
    final project = Project.find();
    final reel = reelName();
    final r = argResults!;
    final code = await project.renderTest({
      'BLAQ_REEL_TASK': 'stills',
      'BLAQ_REEL_NAME': variantNames(
        project,
        reel,
        lang: r['lang'] as String?,
        hooks: r['hooks'] as bool,
      ).join(','),
      'BLAQ_REEL_AT': r['at'] as String? ?? '0.5',
      if (_formats(r).isNotEmpty) 'BLAQ_REEL_FORMATS': _formats(r),
    });
    if (code == 0) {
      stdout.writeln('Stills in ${project.out}/stills/');
      if (r['open'] as bool) await _open('${project.out}/stills');
    }
    return code;
  }
}

class _Check extends _ReelCommand {
  @override
  String get category => jsonCategory;

  @override
  String get name => 'check';

  @override
  String get description =>
      'Stills of a reel at every action, and what the engine finds wrong in '
      'them (a tap that misses, a focus off screen, the app on its splash), '
      'in seconds: run it before any render.';

  @override
  String get invocation => 'blaq_reel check <reel> [--format wide]';

  @override
  Future<int> run() async {
    final project = Project.find();
    final reel = reelName();
    final r = argResults!;
    stdout.writeln('Checking $reel…');
    final started = DateTime.now().subtract(const Duration(seconds: 1));
    final code = await project.renderTest({
      'BLAQ_REEL_TASK': 'check',
      'BLAQ_REEL_NAME': reel,
      if (_formats(r).isNotEmpty) 'BLAQ_REEL_FORMATS': _formats(r),
      if (r['fps'] != null) 'BLAQ_REEL_FPS': r['fps'] as String,
    });
    if (code != 0) return code;
    final dirs = Directory('${project.out}/check');
    var problems = 0;
    String? first;
    for (final d
        in dirs.existsSync()
            ? dirs.listSync().whereType<Directory>().toList()
            : const <Directory>[]) {
      final file = File('${d.path}/report.json');
      if (!file.existsSync() || file.lastModifiedSync().isBefore(started)) {
        continue;
      }
      final report = CheckReport.parse(file.readAsStringSync());
      if (report.reel != reel) continue;
      final page = File('${d.path}/index.html')
        ..writeAsStringSync(checkIndexHtml(report));
      first ??= page.path;
      problems += report.problems.length;
      checkSummary(report, page: fileLink(page.path)).forEach(stdout.writeln);
    }
    if (first == null) {
      stderr.writeln('The check wrote no report: see ${project.out}/last.log');
      return 1;
    }
    if (r['open'] as bool) await _open(first);
    return problems == 0 ? 0 : 1;
  }
}

class _Studio extends Command<int> {
  @override
  String get category => jsonCategory;

  _Studio() {
    argParser
      ..addOption('format', abbr: 'f', help: 'The format to preview.')
      ..addOption('port', defaultsTo: '4455')
      ..addFlag('watch', defaultsTo: true, help: 'Re-render on changes.')
      ..addFlag('open', defaultsTo: true, help: 'Open the browser.')
      ..addFlag(
        'old-editor',
        negatable: false,
        help:
            'Serve the hand-written editor at / (it is always at /old) '
            'instead of the React one.',
      );
  }

  @override
  String get name => 'studio';

  @override
  String get description =>
      'The editor in the browser: every screen, sheet, dialog and '
      'component of the app to stage, the reel as a timeline, a live '
      'preview (re-rendered on save), stills, renders and finals.';

  @override
  String get invocation => 'blaq_reel studio [<reel>]';

  @override
  Future<int> run() async {
    final project = Project.find();
    final r = argResults!;
    var reel = r.rest.isEmpty ? null : r.rest.first;
    if (reel == null) {
      // No reel named: read them all and open on the first.
      stdout.writeln('Reading the reels…');
      await project.renderTest({'BLAQ_REEL_TASK': 'describe'}, quiet: true);
      final dir = Directory('${project.out}/studio/describe');
      final names = dir.existsSync()
          ? (dir
                .listSync()
                .whereType<File>()
                .where((f) => f.path.endsWith('.json'))
                .map(
                  (f) => '${(jsonDecode(f.readAsStringSync()) as Map)['name']}',
                )
                .toSet()
                .toList()
              ..sort())
          : <String>[];
      // A new project has none yet: the studio opens anyway, to start one.
      if (names.isEmpty) {
        stdout.writeln('No reels yet: start one in the studio.');
      }
      reel = names.isEmpty ? '' : names.first;
    }
    final studio = Studio(
      project,
      reel: reel,
      format: r['format'] as String? ?? project.format,
      port: int.parse(r['port'] as String),
      watch: r['watch'] as bool,
      oldEditor: r['old-editor'] as bool,
    );
    await studio.serve(
      onReady: (uri) {
        stdout.writeln('Studio at $uri  (Ctrl-C to stop)');
        if (r['open'] as bool) unawaited(_open('$uri'));
      },
    );
    // Ctrl-C, or a kill: either way the renderer stops with the studio.
    await Future.any([
      ProcessSignal.sigint.watch().first,
      if (!Platform.isWindows) ProcessSignal.sigterm.watch().first,
    ]);
    await studio.close();
    return 0;
  }
}

/// Where `sfx --pad` writes a [seconds]-long pad: `app_reels/music/`, which
/// a clone has (`app_reels/sound/`, the built-in sounds' folder, is
/// ignored by git, so a film's music there would be missing from a clone).
String padPath(Project project, int seconds) =>
    '${project.reels}/music/pad-${seconds}s.m4a';

class _Sfx extends Command<int> {
  @override
  String get category => soundCategory;

  _Sfx() {
    argParser
      ..addOption(
        'pad',
        help:
            'Also write a placeholder pad this many seconds long, into '
            'app_reels/music/ (kept in git, so a clone renders with it).',
      )
      ..addOption(
        'out',
        help: 'Where to write the pad (default app_reels/music/pad-<n>s.m4a).',
      );
  }

  @override
  String get name => 'sfx';

  @override
  String get description =>
      'Write the built-in sounds (${Sfx.sources.keys.join(', ')}) to '
      'reel.yaml\'s sound folder.';

  @override
  Future<int> run() async {
    final project = Project.find();
    for (final name in Sfx.sources.keys) {
      stdout.writeln('  ✓ ${Sfx.resolve(name, project.sound, project.ffmpeg)}');
    }
    final pad = argResults!['pad'] as String?;
    if (pad != null) {
      final seconds = int.parse(pad);
      final out = argResults!['out'] as String?;
      final path = out == null
          ? padPath(project, seconds)
          : out.startsWith('/')
          ? out
          : '${project.root.path}/$out';
      Directory(File(path).parent.path).createSync(recursive: true);
      Sfx.pad(path, Duration(seconds: seconds), project.ffmpeg);
      final shown = path.startsWith('${project.root.path}/')
          ? path.substring(project.root.path.length + 1)
          : path;
      stdout.writeln('  ✓ $shown  (music "$shown")');
    }
    return 0;
  }
}

class _Voice extends Command<int> {
  @override
  String get category => soundCategory;

  _Voice() {
    argParser
      ..addOption(
        'provider',
        allowed: ['kokoro', 'openai', 'azure', 'elevenlabs', 'say', 'file'],
        allowedHelp: {
          'kokoro': 'Free, local, publishable (Apache-2.0). The default.',
          'openai':
              'Needs OPENAI_API_KEY; billed to your OpenAI account, fine to '
              'publish under its terms.',
          'azure':
              'Needs AZURE_SPEECH_KEY and AZURE_SPEECH_REGION; billed to '
              'your Azure account, fine to publish under its terms.',
          'elevenlabs':
              'Needs ELEVENLABS_API_KEY; the free plan is not for '
              'commercial use.',
          'say': 'macOS voices: drafts only (Apple\'s licence).',
          'file': 'A recording (--audio); same as `align`.',
        },
        help:
            'Who reads the script (default: the spec\'s voice.provider, '
            'else kokoro).',
      )
      ..addOption(
        'voice',
        help:
            'The provider\'s voice: af_heart (Kokoro), alloy (OpenAI), '
            'en-US-AvaMultilingualNeural (Azure), a voice id (ElevenLabs), '
            'Tessa (say). Defaults to the spec\'s voice.voice.',
      )
      ..addOption(
        'model',
        help:
            'For OpenAI: gpt-4o-mini-tts (default; reads voice.tone) or '
            'tts-1-hd. Defaults to the spec\'s voice.model.',
      )
      ..addOption(
        'speed',
        help:
            'How fast it reads, 1 being its own pace (Kokoro 0.5-2, '
            'OpenAI tts-1 0.25-4, Azure 0.5-2, ElevenLabs 0.7-1.2).',
      )
      ..addOption(
        'line',
        valueHelp: 'N',
        help: 'Voice line N (counted from 1) again and rebuild the take.',
      )
      ..addOption('audio', help: 'For --provider file: the recording.')
      ..addOption(
        'lang',
        valueHelp: 'fr|fr,pt|all',
        help:
            'Voice the reel in these languages (translated with '
            '`translate`), or all of them and the reel\'s own.',
      )
      ..addFlag(
        'hooks',
        negatable: false,
        help:
            'Voice the spec\'s hooks too: only their own lines, the rest of '
            'the reel kept as it was heard.',
      )
      ..addOption(
        'text',
        help: 'Placeholder use: one line to speak with a macOS voice.',
      )
      ..addOption('out', help: 'Placeholder use: where to write it (.m4a).')
      ..addOption(
        'script',
        help:
            'Placeholder use: a YAML map of name: line; writes '
            '<name>.m4a beside it.',
      )
      ..addOption(
        'rate',
        defaultsTo: '172',
        help: 'Placeholder use: words per minute.',
      )
      ..addFlag(
        'whisper',
        help:
            'With `setup`: fetch whisper.cpp\'s English model (148 MB). By '
            'default it is fetched only when whisper.cpp is installed; Kokoro '
            'times its own words without it.',
      )
      ..addFlag(
        'multilingual',
        negatable: false,
        help:
            'With `setup`: also fetch whisper.cpp\'s multilingual model '
            '(148 MB), to listen to recordings in languages other than '
            'English.',
      );
  }

  @override
  String get name => 'voice';

  @override
  String get description =>
      'Voice a narrated reel and time every word (`voice <reel>`), set up the '
      'free local tools (`voice setup`), or make a placeholder with the macOS '
      'voices (`--text`, `--script`).';

  @override
  String get invocation =>
      'blaq_reel voice <reel> [--provider kokoro|openai|azure|elevenlabs|say] '
      '[--line N]\n'
      '       blaq_reel voice setup [--whisper|--no-whisper] [--multilingual]\n'
      '       blaq_reel voice --text "…" --out line.m4a';

  @override
  Future<int> run() async {
    final r = argResults!;
    final rest = r.rest;
    if (rest.isNotEmpty && rest.first == 'setup') {
      // Missing optional parts are warnings, printed by setup: exit 0.
      await voiceSetup(
        log: stdout.writeln,
        whisper: r.wasParsed('whisper') ? r['whisper'] as bool : null,
        multilingual: r['multilingual'] as bool,
      );
      return 0;
    }
    if (r['text'] != null || r['script'] != null) return _placeholder(r);
    if (rest.isEmpty) {
      throw UsageException(
        'Name a reel (`voice <reel>`), run `voice setup`, or give --text or '
        '--script for a placeholder.',
        usage,
      );
    }
    final project = Project.find();
    final names = variantNames(project, rest.first, lang: r['lang'] as String?);
    for (final reel in names) {
      await _voiceOne(project, reel, r);
      if (r['hooks'] as bool) {
        await voiceHooks(project, reel, log: stdout.writeln);
      }
    }
    return 0;
  }

  Future<void> _voiceOne(Project project, String reel, ArgResults r) async {
    final spec = specVoiceOptions(project, reel);
    final speed = r['speed'] as String?;
    if (speed != null && double.tryParse(speed) == null) {
      throw UsageException(
        '--speed is a number like 0.9, not "$speed".',
        usage,
      );
    }
    final lineArg = r['line'] as String?;
    final line = lineArg == null ? null : int.tryParse(lineArg);
    if (lineArg != null && (line == null || line < 1)) {
      throw UsageException('--line counts from 1, not "$lineArg".', usage);
    }
    // Another provider does not read the spec's voice or speed, which were
    // chosen for the first.
    final provider = r['provider'] as String?;
    final base = provider != null && provider != spec.provider
        ? VoiceOptions(provider: provider)
        : spec;
    final options = base.copyWith(
      voice: r['voice'] as String?,
      speed: speed == null ? null : double.parse(speed),
      audio: r['audio'] as String?,
      model: r['model'] as String?,
    );
    final result = await voiceReel(
      project,
      reel,
      line: line == null ? null : line - 1,
      options: options,
      log: stdout.writeln,
    );
    final t = result.timing;
    stdout.writeln(
      '${result.audio}  ${t.length.toStringAsFixed(1)} s  '
      '${t.matched} of ${t.words.length} words matched  (${t.source})',
    );
    stdout.writeln('Times: app_reels/voice/$reel/timing.json');
  }

  Future<int> _placeholder(ArgResults r) async {
    final project = Project.find();
    final jobs = <(String, String)>[];
    final script = r['script'] as String?;
    if (script != null) {
      final file = File(script);
      final doc = loadYaml(file.readAsStringSync());
      if (doc is! YamlMap) throw CliError('$script is not a YAML map');
      for (final MapEntry(:key, :value) in doc.entries) {
        jobs.add(('${file.parent.path}/$key.m4a', '$value'));
      }
    } else {
      final text = r['text'] as String?;
      final out = r['out'] as String?;
      if (text == null || out == null) {
        throw UsageException('Give --text and --out, or --script.', usage);
      }
      jobs.add((out, text));
    }
    for (final (out, text) in jobs) {
      final aiff = '$out.aiff';
      File(out).parent.createSync(recursive: true);
      final said = await Process.run('say', [
        '-v',
        (r['voice'] as String?) ?? 'Tessa',
        '-r',
        r['rate'] as String,
        '-o',
        aiff,
        text,
      ]);
      if (said.exitCode != 0) throw CliError('say failed: ${said.stderr}');
      final enc = await Process.run(project.ffmpeg, [
        '-y',
        '-loglevel',
        'error',
        '-i',
        aiff,
        '-af',
        'highpass=f=80,acompressor=threshold=-18dB:ratio=3,loudnorm=I=-16',
        '-ar',
        '48000',
        '-c:a',
        'aac',
        '-b:a',
        '160k',
        out,
      ]);
      File(aiff).deleteSync();
      if (enc.exitCode != 0) throw CliError('ffmpeg failed: ${enc.stderr}');
      stdout.writeln('  ✓ $out  "$text"');
    }
    return 0;
  }
}

class _Script extends Command<int> {
  @override
  String get category => jsonCategory;

  _Script() {
    argParser
      ..addOption(
        'pace',
        help:
            'Words a minute for the target times (default: the spec\'s '
            'voice.pace, else 150).',
      )
      ..addFlag(
        'tags',
        negatable: false,
        help:
            'In tts.txt, pauses as [short pause] tags (ElevenLabs v3) '
            'instead of <break> (v2).',
      )
      ..addOption(
        'lang',
        valueHelp: 'fr',
        help: 'The script of the reel in this language.',
      );
  }

  @override
  String get name => 'script';

  @override
  String get description =>
      'Write the voice script and TTS text for a narrated reel, with '
      'estimated times.';

  @override
  String get invocation => 'blaq_reel script <reel> [--pace 150]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name a reel.', usage);
    final project = Project.find();
    final reel = variantNames(
      project,
      r.rest.first,
      lang: r['lang'] as String?,
    ).first;
    final files = VoiceFiles(project, reel);
    final script = files.readScript();
    final pace = r['pace'] == null
        ? null
        : double.tryParse(r['pace'] as String);
    if (r['pace'] != null && (pace == null || pace <= 0)) {
      throw UsageException('--pace is words a minute, like 150.', usage);
    }
    final estimate = script.timing == 'read'
        ? readingTiming(script)
        : estimateTiming(script, wpm: pace);
    Directory(files.dir).createSync(recursive: true);
    File(
      files.voiceScript,
    ).writeAsStringSync(voiceScript(script, estimate, title: reel));
    File(files.tts).writeAsStringSync(
      ttsText(script, provider: 'elevenlabs', tags: r['tags'] as bool),
    );
    stdout.writeln('  ✓ ${files.relative(files.voiceScript)}');
    stdout.writeln('  ✓ ${files.relative(files.tts)}');
    // An estimate stands in until a voice exists: it never replaces times
    // that were heard, or a timing for the same words.
    final old = files.readTiming();
    if (old == null ||
        !old.fits(script) ||
        old.source == 'estimate' ||
        old.source == 'read') {
      files.writeTiming(estimate);
      stdout.writeln(
        '  ✓ ${files.relative(files.timing)}  (${estimate.source}, '
        '${estimate.length.toStringAsFixed(1)} s)',
      );
    } else {
      stdout.writeln(
        '  - ${files.relative(files.timing)} kept: ${old.source} times for '
        'these words already exist',
      );
    }
    return 0;
  }
}

class _Draft extends Command<int> {
  @override
  String get category => jsonCategory;

  _Draft() {
    argParser
      ..addOption(
        'brief',
        help:
            'What the reel shows, who it is for, the one thing to remember '
            '(or give it after the reel\'s name).',
      )
      ..addOption(
        'arc',
        allowed: NarrationBrief.arcs,
        allowedHelp: {
          'walkthrough': 'One task, step by step. The default.',
          'explainer': 'One idea: the problem, how the app solves it.',
        },
        defaultsTo: 'walkthrough',
        help: 'What kind of script.',
      )
      ..addOption(
        'length',
        valueHelp: 'seconds',
        help: 'How long the reel should run (default 30).',
      )
      ..addOption(
        'pace',
        valueHelp: 'words a minute',
        help:
            'With the length, how many words (default: the spec\'s, else 150).',
      )
      ..addOption('tone', help: 'How the voice sounds.')
      ..addOption(
        'format',
        allowed: NarrationBrief.formats,
        help: 'The format it is for (default: the spec\'s, else wide).',
      )
      ..addOption(
        'from',
        valueHelp: 'reel',
        help:
            'Revise this reel\'s script (keeping its voice, look and end '
            'card) instead of writing a new one.',
      )
      ..addFlag(
        'force',
        negatable: false,
        help: 'Replace the reel if it is already there.',
      )
      ..addOption(
        'hooks',
        valueHelp: 'N',
        help:
            'Also draft N alternative openings to test (1 to 5), written as '
            'the spec\'s "hooks".',
      );
  }

  @override
  String get name => 'draft';

  @override
  String get description =>
      'Draft a narrated reel from a brief with Claude Code: the lines, their '
      'screens, and the actions on their words.';

  @override
  String get invocation =>
      'blaq_reel draft <reel> "what it shows…" [--length 30] [--arc explainer]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name a reel.', usage);
    final text = (r['brief'] as String? ?? r.rest.skip(1).join(' ')).trim();
    if (text.isEmpty) {
      throw UsageException(
        'Say what the reel shows: `draft ${r.rest.first} "…"`.',
        usage,
      );
    }
    num? number(String key) {
      final v = r[key] as String?;
      if (v == null) return null;
      return num.tryParse(v) ??
          (throw UsageException('--$key is a number, not "$v".', usage));
    }

    final project = Project.find();
    final reel = r.rest.first;
    final from = r['from'] as String?;
    final start = from == null ? null : VoiceFiles(project, from).readSpec();
    final voice = start?['voice'];
    final brief = NarrationBrief(
      brief: text,
      arc: r['arc'] as String,
      seconds: number('length')?.toDouble() ?? 30,
      pace:
          number('pace')?.toDouble() ??
          (voice is Map ? (voice['pace'] as num?)?.toDouble() : null) ??
          150,
      tone:
          r['tone'] as String? ??
          (voice is Map ? voice['tone'] as String? : null) ??
          NarrationBrief.defaultTone,
      format:
          r['format'] as String? ??
          (start?['format'] is String ? start!['format']! as String : 'wide'),
      start: start,
      revise: start != null,
      hooks: number('hooks')?.toInt() ?? 0,
    );
    try {
      brief.validate();
    } on FormatException catch (e) {
      throw UsageException(e.message, usage);
    }
    stdout.writeln(
      'Drafting $reel for ${project.name}: ${brief.arc}, about '
      '${brief.seconds.round()} s, ${brief.format}'
      '${from == null ? '' : ', revising $from'}',
    );
    final draft = await draftReel(
      project,
      reel,
      brief,
      force: r['force'] as bool,
      drafter: NarrationDrafter(project, onUpdate: _printSteps()),
      log: (m) => stdout.writeln('  $m'),
    );
    final script = draft.script;
    stdout.writeln(
      '  ✓ app_reels/specs/$reel.json  (${script.lines.length} lines, '
      '${draft.words} words, about ${draft.seconds.round()} s of '
      '${brief.seconds.round()})',
    );
    if (draft.note != null) stdout.writeln('  ${draft.note}');
    stdout
      ..writeln()
      ..writeln(
        voiceScript(
          script,
          estimateTiming(script, wpm: brief.pace),
          title: reel,
        ),
      );
    if (draft.problems.isNotEmpty) {
      stdout.writeln(
        'Still to put right (${draft.problems.length}), in '
        'app_reels/specs/$reel.json or in the studio:',
      );
      for (final p in draft.problems) {
        stdout.writeln('  - $p');
      }
    }
    stdout.writeln(
      'Next: `dart run blaq_reel studio` to see and edit it, then '
      '`dart run blaq_reel voice $reel`.',
    );
    return 0;
  }
}

class _Align extends Command<int> {
  @override
  String get category => jsonCategory;

  _Align() {
    argParser
      ..addOption(
        'audio',
        help:
            'A recording to time, relative to the app\'s folder. Without it: '
            'the spec\'s voice.audio, else the take already made.',
      )
      ..addOption(
        'lang',
        valueHelp: 'fr',
        help:
            'Time the reel in this language (its script, and the '
            'multilingual listening model).',
      );
  }

  @override
  String get name => 'align';

  @override
  String get description =>
      'Listen to a recording and time every word of a narrated reel\'s '
      'script in it.';

  @override
  String get invocation => 'blaq_reel align <reel> [--audio file]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name a reel.', usage);
    final project = Project.find();
    final reel = variantNames(
      project,
      r.rest.first,
      lang: r['lang'] as String?,
    ).first;
    final t = await alignReel(
      project,
      reel,
      audio: r['audio'] as String?,
      log: stdout.writeln,
    );
    stdout.writeln(
      '${t.audio}  ${t.length.toStringAsFixed(1)} s  '
      '${t.matched} of ${t.words.length} words matched  (${t.source})',
    );
    stdout.writeln('Times: app_reels/voice/$reel/timing.json');
    return 0;
  }
}

String _stem(Project p, String reel, String format) =>
    format == p.format ? reel : '$reel-$format';

class _Map extends _ReelCommand {
  @override
  String get category => jsonCategory;

  @override
  String get name => 'map';

  @override
  String get description =>
      'Show every screen in a reel with each part that could be featured '
      'numbered; choose them on the page.';

  @override
  String get invocation => 'blaq_reel map <reel>';

  @override
  Future<int> run() async {
    final project = Project.find();
    final reel = reelName();
    final r = argResults!;
    stdout.writeln('Mapping the screens in $reel…');
    final code = await project.renderTest({
      'BLAQ_REEL_TASK': 'map',
      'BLAQ_REEL_NAME': reel,
      if (_formats(r).isNotEmpty) 'BLAQ_REEL_FORMATS': _formats(r),
    });
    if (code != 0) return code;
    final dir = '${project.out}/map/$reel';
    final map =
        jsonDecode(File('$dir/map.json').readAsStringSync())
            as Map<String, Object?>;
    File('$dir/index.html').writeAsStringSync(mapPage(map, app: project.name));
    stdout.writeln('Map: $dir/index.html');
    await _open('$dir/index.html');
    return 0;
  }
}

/// Glass Layers' grounds, with a line on each for the page.
const _lookBlurbs = {
  'ink': 'The brand ink with the accent glowing.',
  'mesh': 'Light: soft drifting fields of the accent and its neighbours.',
  'butter': 'The accent, whole, as the ground.',
  'studio': "A photo studio's pale sweep, wall into floor.",
  'grid': 'Dark, with a floor of lines in 3D under the phone.',
  'echo': 'Dark, with the screen itself huge and blurred behind.',
};

class _Looks extends _ReelCommand {
  @override
  String get category => jsonCategory;

  _Looks() {
    argParser
      ..addOption(
        'at',
        defaultsTo: '4.2',
        help: 'Seconds to compare at, comma-separated.',
      )
      ..addOption(
        'looks',
        help:
            'Which to compare, comma-separated: Glass Layers grounds '
            '(${_lookBlurbs.keys.join(', ')}), or with --narrated the looks '
            'of a narrated reel. Every one by default.',
      )
      ..addFlag(
        'narrated',
        negatable: false,
        help:
            "A narrated reel's looks (clean, glass, kinetic, …) rather than "
            'Glass Layers grounds. With no reel, lists them.',
      )
      ..addFlag(
        'json',
        negatable: false,
        help: 'With --narrated and no reel: the list as JSON.',
      );
  }

  @override
  String get name => 'looks';

  @override
  String get description =>
      "Render a reel's moments on each Glass Layers ground (or, with "
      "--narrated, in each of a narrated reel's looks), side by side, to "
      'choose one. `looks --narrated` alone lists the narrated looks.';

  @override
  String get invocation => 'blaq_reel looks <reel> --at 4.2 [--narrated]';

  @override
  Future<int> run() async {
    final r = argResults!;
    final narrated = r['narrated'] == true;
    if (narrated && r.rest.isEmpty) {
      if (r['json'] == true) {
        stdout.writeln(
          const JsonEncoder.withIndent(
            '  ',
          ).convert([for (final l in lookCatalogue) l.toJson()]),
        );
        return 0;
      }
      for (final l in lookCatalogue) {
        stdout
          ..writeln('${l.id.padRight(10)}${l.name}  (${l.suits.join(', ')})')
          ..writeln('${' ' * 10}${l.about}');
      }
      return 0;
    }
    final project = Project.find();
    final reel = reelName();
    final format = _formats(r).isEmpty ? project.format : _formats(r);
    final blurbs = narrated
        ? {for (final l in lookCatalogue) l.id: '${l.name}: ${l.about}'}
        : _lookBlurbs;
    final looks = r['looks'] == null
        ? blurbs.keys.toList()
        : (r['looks'] as String).split(',');
    final times = [
      for (final t in (r['at'] as String).split(',')) double.parse(t.trim()),
    ];
    final dir = Directory('${project.out}/looks/$reel')
      ..createSync(recursive: true);
    for (final look in looks) {
      stdout.writeln('  $look…');
      final code = await project.renderTest({
        'BLAQ_REEL_TASK': 'stills',
        'BLAQ_REEL_NAME': reel,
        'BLAQ_REEL_FORMATS': format,
        'BLAQ_REEL_AT': r['at'] as String? ?? '0.5',
        // A narrated look has a define of its own: packs read
        // BLAQ_REEL_LOOK as one of Glass Layers' grounds.
        narrated ? 'BLAQ_REEL_NARRATED_LOOK' : 'BLAQ_REEL_LOOK': look,
      }, quiet: true);
      if (code != 0) {
        stderr.writeln('$look failed: ${project.out}/last.log');
        return code;
      }
      for (final t in times) {
        File(
          '${project.out}/stills/${_stem(project, reel, format)}-${t}s.png',
        ).renameSync('${dir.path}/$look-${t}s.png');
      }
    }
    final page = File('${dir.path}/index.html')
      ..writeAsStringSync(
        looksPage(
          reel: reel,
          app: project.name,
          looks: looks,
          times: times,
          blurbs: blurbs,
        ),
      );
    stdout.writeln('Looks: ${page.path}');
    await _open(page.path);
    return 0;
  }
}

class _Review extends Command<int> {
  _Review() {
    argParser
      ..addOption(
        'out',
        valueHelp: 'file',
        help:
            'Write the page here (app_reels/out/review/<film>.html when left '
            'out).',
      )
      ..addOption(
        'notes',
        valueHelp: 'file',
        help:
            'Draw the moment of each note copied from the page (a file of '
            'them, or - to read them in) with its spot or box marked, into '
            'app_reels/out/review/<film>-notes/, instead of writing the page.',
      )
      ..addFlag('open', negatable: false, help: 'Open the page.')
      ..addFlag(
        'serve',
        negatable: false,
        help:
            'Serve the page to another device (an iPad or a phone on the same '
            'Wi-Fi or Tailscale network) until stopped, and print its links: '
            'app_reels/ only, read-only, with the byte ranges Safari needs to '
            'play the draft.',
      )
      ..addOption(
        'port',
        valueHelp: 'n',
        defaultsTo: '$reviewPort',
        help: 'The port --serve tries first (the next 20 after it if taken).',
      );
  }

  @override
  String get category => filmCategory;

  @override
  String get name => 'review';

  @override
  String get description =>
      'The page a person watches a film (.reel) on: its newest render '
      '(draft or film) over a timeline of its scenes and sound, with notes '
      'pinned to moments and copied to the agent in one go. Checks the '
      'script too (exit 1 while something is left to fix). `render` writes '
      'it again by itself.';

  @override
  String get invocation =>
      'blaq_reel review <film.reel> [--open] [--serve [--port <n>]] '
      '[--notes <file>]';

  @override
  Future<int> run() => reviewSceneScript(argResults!, usage);
}

class _Storyboard extends _ReelCommand {
  _Storyboard() {
    argParser.addOption(
      'out',
      valueHelp: 'file',
      help:
          'A .reel: write the page here (app_reels/out/board/<film>.html '
          'when left out).',
    );
  }

  @override
  String get category => filmCategory;

  @override
  String get name => 'storyboard';

  @override
  String get description =>
      'The plan of a film (.reel), from its script alone in a moment: a '
      'panel a shot with a sketch of its framing, what happens, the camera, '
      'the words, the voice, and room for notes: a sketch before anything '
      'is built, when one is asked for (`review` shows the film itself). A '
      'JSON reel by name gets a rendered frame a scene.';

  @override
  String get invocation => 'blaq_reel storyboard <film.reel> [--open] | <reel>';

  @override
  Future<int> run() async {
    if (isSceneScript(reelName())) {
      return storyboardSceneScript(argResults!, usage);
    }
    final project = Project.find();
    final reel = reelName();
    final r = argResults!;
    final format = _formats(r).isEmpty ? project.format : _formats(r);
    stdout.writeln('Reading $reel…');
    var code = await project.renderTest({
      'BLAQ_REEL_TASK': 'describe',
      'BLAQ_REEL_NAME': reel,
      'BLAQ_REEL_FORMATS': format,
    }, quiet: true);
    if (code != 0) return code;
    final meta =
        jsonDecode(
              File(
                '${project.out}/studio/describe/$reel-$format.json',
              ).readAsStringSync(),
            )
            as Map<String, Object?>;
    final scenes = (meta['scenes']! as List).cast<Map<String, Object?>>();
    // Each scene's telling moment: just after its words land, or its middle.
    final times = <double>[];
    for (final s in scenes) {
      final start = (s['start']! as num).toDouble();
      final end = (s['end']! as num).toDouble();
      final words = (s['words']! as List).cast<Map<String, Object?>>();
      final t = words.isEmpty
          ? (start + end) / 2
          : ((words.first['at']! as num).toDouble() + 1.0).clamp(
              start + 0.3,
              end - 0.4,
            );
      times.add(double.parse(t.toStringAsFixed(2)));
    }
    stdout.writeln('Rendering ${times.length} frames…');
    code = await project.renderTest({
      'BLAQ_REEL_TASK': 'stills',
      'BLAQ_REEL_NAME': reel,
      'BLAQ_REEL_FORMATS': format,
      'BLAQ_REEL_AT': times.join(','),
    });
    if (code != 0) return code;
    final dir = Directory('${project.out}/storyboard/$reel')
      ..createSync(recursive: true);
    final frames = <Map<String, Object?>>[];
    for (final (i, t) in times.indexed) {
      final name = 'scene-$i.png';
      File(
        '${project.out}/stills/${_stem(project, reel, format)}-${t}s.png',
      ).copySync('${dir.path}/$name');
      frames.add({'at': t, 'image': name});
    }
    final page = File('${dir.path}/index.html')
      ..writeAsStringSync(
        storyboardPage(reel: meta, app: project.name, frames: frames),
      );
    stdout.writeln('Storyboard: ${page.path}');
    await _open(page.path);
    return 0;
  }
}

/// Prints each step of a Claude run as it happens, once.
void Function(ClaudeRun run) _printSteps() {
  var shown = 0;
  return (run) {
    for (final step in run.steps.skip(shown)) {
      stdout.writeln('  · ${step.text}');
    }
    shown = run.steps.length;
  };
}

class _Inventory extends Command<int> {
  @override
  String get category => setUpCategory;

  _Inventory() {
    argParser.addOption(
      'find',
      help: 'Look for one place, described in words, and add it.',
    );
  }

  @override
  String get name => 'inventory';

  @override
  String get description =>
      "List the app's screens, sheets and dialogs worth showing, with "
      'Claude Code, into app_reels/inventory.json.';

  @override
  Future<int> run() async {
    final project = Project.find();
    final find = argResults!['find'] as String?;
    stdout.writeln(find == null ? 'Reading the app…' : 'Looking for "$find"…');
    final found = await Drafter(
      project,
      onUpdate: _printSteps(),
    ).inventory(lookFor: find);
    mergeInventory(project, found, replace: find == null);
    for (final i in found) {
      stdout.writeln(
        '  ${'${i['kind']}'.padRight(7)} ${i['name']}  ${i['description'] ?? ''}',
      );
    }
    stdout.writeln('${found.length} places → app_reels/inventory.json');
    return 0;
  }
}

class _Clean extends Command<int> {
  @override
  String get category => tidyCategory;

  _Clean() {
    argParser
      ..addFlag(
        'finals',
        negatable: false,
        help: 'Also remove finished videos, all but the newest (see --keep).',
      )
      ..addOption(
        'keep',
        defaultsTo: '1',
        help: 'With --finals, how many of the newest finals to keep.',
      )
      ..addFlag(
        'dry-run',
        negatable: false,
        help: 'List what would go; remove nothing.',
      );
  }

  @override
  String get name => 'clean';

  @override
  String get description =>
      'Clear out app_reels/out/: previews of scratch reels, stills, pages, '
      'thumbnails and stray files; with --finals, old finished videos too.';

  @override
  Future<int> run() async {
    final project = Project.find();
    final r = argResults!;
    final keep = int.tryParse(r['keep'] as String) ?? 1;
    final items = cleanPlan(project, finals: r['finals'] as bool, keep: keep);
    if (items.isEmpty) {
      stdout.writeln('Nothing to clean in ${project.out}.');
      return 0;
    }
    final total = items.fold(0, (n, i) => n + i.bytes);
    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    final root = '${project.root.path}/';
    for (final i in items) {
      stdout.writeln(
        '  ${readableSize(i.bytes).padLeft(9)}  '
        '${i.path.replaceFirst(root, '')}  · ${i.why}',
      );
    }
    if (r['dry-run'] as bool) {
      stdout.writeln('Would free ${readableSize(total)} (nothing removed).');
      return 0;
    }
    final freed = cleanUp(items);
    stdout.writeln('Freed ${readableSize(freed)}.');
    return 0;
  }
}

class _Media extends Command<int> {
  @override
  String get category => jsonCategory;

  _Media() {
    addSubcommand(_MediaFrames());
    addSubcommand(_MediaCutout());
  }

  @override
  String get name => 'media';

  @override
  String get description =>
      'Prepare pictures and clips for reels, in app_reels/media/.';
}

class _MediaFrames extends Command<int> {
  _MediaFrames() {
    argParser
      ..addOption(
        'name',
        help:
            'The folder under app_reels/media/; the video\'s name by default.',
      )
      ..addOption('fps', defaultsTo: '30', help: 'Frames per second to keep.')
      ..addOption(
        'width',
        defaultsTo: '720',
        help: 'Width in pixels; the height follows.',
      );
  }

  @override
  String get name => 'frames';

  @override
  String get description =>
      'Turn a video (generated or filmed) into frames a reel can play: '
      '"media": [{"frames": "app_reels/media/<name>", "fps": 30}].';

  @override
  String get invocation => 'blaq_reel media frames <video> [--name waves]';

  @override
  Future<int> run() async {
    final project = Project.find();
    final rest = argResults!.rest;
    if (rest.isEmpty) throw UsageException('Which video?', usage);
    final video = File(rest.first);
    if (!video.existsSync()) throw CliError('No video at ${video.path}.');
    final r = argResults!;
    final stem = video.uri.pathSegments.last.split('.').first;
    final name = (r['name'] as String?) ?? stem;
    final dir = Directory('${project.reels}/media/$name')
      ..createSync(recursive: true);
    for (final f in dir.listSync().whereType<File>()) {
      f.deleteSync();
    }
    final ffmpeg = project.ffmpeg;
    final run = await Process.run(ffmpeg, [
      '-y', '-loglevel', 'error', '-i', video.path, //
      '-vf', 'fps=${r['fps']},scale=${r['width']}:-2',
      '${dir.path}/frame-%04d.png',
    ]);
    if (run.exitCode != 0) throw CliError('FFmpeg failed: ${run.stderr}');
    final n = dir.listSync().whereType<File>().length;
    final rel = 'app_reels/media/$name';
    stdout
      ..writeln('  ✓ $n frames in $rel')
      ..writeln('  Use it: "media": [{"frames": "$rel", "fps": ${r['fps']}}]');
    return 0;
  }
}

class _MediaCutout extends Command<int> {
  _MediaCutout() {
    argParser
      ..addOption(
        'name',
        help:
            'The file under app_reels/media/ (no extension); the photo\'s name by default.',
      )
      ..addOption(
        'subject',
        allowed: ['person', 'object'],
        defaultsTo: 'person',
        help: 'person: people and hands; object: anything in front.',
      )
      ..addOption(
        'region',
        help:
            'Keep only this area: a polygon in fractions of the photo, "x,y x,y x,y …".',
      )
      ..addFlag(
        'solid',
        defaultsTo: true,
        help: 'Make the inside solid, so nothing shows through it.',
      )
      ..addOption(
        'fade',
        help:
            'Edges where the photo cuts the subject off, faded: any of l r t b.',
      )
      ..addFlag(
        'drop-dark',
        negatable: false,
        help: 'Drop near-black, colourless pixels (a phone\'s frame).',
      )
      ..addOption(
        'tip',
        help: 'Find the fingertip in this direction: up, up-left, left, down…',
      )
      ..addOption(
        'credit',
        help: 'Where the photo came from; added to app_reels/media/CREDITS.md.',
      );
  }

  @override
  String get name => 'cutout';

  @override
  String get description =>
      'Cut a subject (a hand, a person, an object) out of a photo into a '
      'transparent PNG in app_reels/media/, for a reel\'s "hand" or "media".';

  @override
  String get invocation =>
      'blaq_reel media cutout <photo> --name hand --region "0.5,0.3 1,0.3 1,1 0.6,1" --fade rb --tip up-left';

  @override
  Future<int> run() async {
    final project = Project.find();
    final rest = argResults!.rest;
    if (rest.isEmpty) throw UsageException('Which photo?', usage);
    final photo = File(rest.first);
    if (!photo.existsSync()) throw CliError('No photo at ${photo.path}.');
    final r = argResults!;
    final stem = photo.uri.pathSegments.last.split('.').first;
    final name = (r['name'] as String?) ?? stem;
    final media = Directory('${project.reels}/media')
      ..createSync(recursive: true);
    final out = '${media.path}/$name.png';
    final rel = 'app_reels/media/$name.png';

    if (Platform.isMacOS) {
      // Apple's Vision, through a small Swift tool compiled once.
      final tools = Directory('${project.out}/studio/tools')
        ..createSync(recursive: true);
      final key = cutoutSwift.hashCode.toUnsigned(32).toRadixString(16);
      final bin = File('${tools.path}/cutout-$key');
      if (!bin.existsSync()) {
        stdout.writeln('Building the cut-out tool (once)…');
        final src = File('${tools.path}/cutout.swift')
          ..writeAsStringSync(cutoutSwift);
        final b = await Process.run('swiftc', ['-O', '-o', bin.path, src.path]);
        if (b.exitCode != 0) {
          throw CliError(
            'Could not build it (needs Xcode\'s command-line tools): ${b.stderr}',
          );
        }
      }
      final run = await Process.run(bin.path, [
        photo.path,
        out,
        r['subject'] as String,
        (r['region'] as String?) ?? '-',
        r['solid'] as bool ? '1' : '0',
        (r['fade'] as String?) ?? '-',
        r['drop-dark'] as bool ? '1' : '0',
        (r['tip'] as String?) ?? '-',
      ]);
      if (run.exitCode != 0) {
        throw CliError('The cut-out failed: ${run.stdout}${run.stderr}');
      }
      final info =
          jsonDecode('${run.stdout}'.trim().split('\n').last)
              as Map<String, Object?>;
      stdout.writeln('  ✓ $rel  (${info['width']}×${info['height']})');
      final tip = info['tip'];
      if (tip is List) {
        stdout.writeln(
          '  Use it: "hand": {"image": "$rel", "tip": $tip, "width": 400}',
        );
      } else {
        stdout.writeln(
          '  Use it: "media": [{"image": "$rel", "box": [10, 10, 30, 20]}]',
        );
      }
    } else {
      // Elsewhere: rembg, if it is installed.
      final run = await Process.run('rembg', ['i', photo.path, out]);
      if (run.exitCode != 0) {
        throw CliError(
          'Needs macOS, or rembg elsewhere: pip install "rembg[cli]".',
        );
      }
      stdout.writeln('  ✓ $rel (rembg: --region, --fade and --tip need macOS)');
    }
    final credit = r['credit'] as String?;
    if (credit != null && credit.isNotEmpty) {
      File(
        '${media.path}/CREDITS.md',
      ).writeAsStringSync('- `$name.png`: $credit\n', mode: FileMode.append);
    }
    return 0;
  }
}
