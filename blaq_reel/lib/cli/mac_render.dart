// `blaq_reel render <film.reel>` and `blaq_reel stills <film.reel>`: a
// scene script rendered from the terminal, never opening the editor. The
// app's build (found, or built when stale) is launched in render mode,
// under the machine's render lock and a watchdog; the MP4 (with the film's
// mixed sound) or the stills and their contact sheet land at a path
// printed at the end. The build is one of two lanes: the headless bundle
// in Flutter's own runner (no Xcode build, no window), or the Mac app (its
// window kept out of sight).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/args.dart';
import 'package:args/command_runner.dart';

import '../src/export/launch.dart';
import '../src/export/stills.dart';
import '../src/export/timings.dart';
import '../src/export/warm.dart';
import '../src/board/board.dart' show actionMoments;
import '../src/ffmpeg_path.dart';
import 'board_command.dart' show refreshBoard;
import 'review_command.dart' show refreshReview;
import 'browser_app.dart';
import 'browser_host.dart' show browserHostLaunch;
import 'build_watch.dart';
import 'fakes.dart' show pluginHint;
import 'files.dart' show openFile, revealFile;
import 'headless_app.dart';
import 'lane_choice.dart';
import 'mac_app.dart';
import 'project.dart' show CliError;
import 'render_progress.dart';
import 'machine_load.dart';

/// Whether [path] names a scene script, which renders through the Mac app
/// (a reel's JSON spec keeps the `flutter test` path).
bool isSceneScript(String path) => path.endsWith('.reel');

/// The lane that draws a `.reel` in the app's headless bundle, started in
/// Flutter's own runner: no Xcode build and no window.
const headlessLane = 'headless';

/// The lane that draws a `.reel` in the app's Mac build.
const appLane = 'app';

/// The lane that draws a `.reel` in the app's web build, opened in
/// headless Chrome: on the machine's GPU where Chrome reaches one, which
/// Flutter's own runner does not off a Mac. A film and its draft only.
const browserLane = 'browser';

/// The lane a command takes when nothing names one.
const defaultLane = headlessLane;

/// Which build a command launches, added to [p]: `--lane`, `--app`,
/// `--mode` and `--[no-]build` (`render`, `stills`, `export`, `repeat`,
/// `build`). With [lanes] false there is no `--lane` and the build is the
/// Mac app's (`edit`, whose editor needs a window).
void addBuildOptions(ArgParser p, {String prefix = '', bool lanes = true}) {
  if (lanes) {
    p.addOption(
      'lane',
      allowed: [headlessLane, appLane, browserLane, autoLane],
      allowedHelp: {
        autoLane:
            'the fastest lane that works here, found by looking: '
            'Flutter\'s runner on a Mac; off a Mac a browser when Chrome '
            'draws on a GPU and the app compiles for the web, else the '
            'runner, with the reason said',
        headlessLane:
            'the app\'s Dart and assets in Flutter\'s own runner: no Xcode '
            'build, no window',
        appLane: 'the app\'s Mac build, made with Xcode',
        browserLane:
            'the app\'s web build in headless Chrome, on the GPU where '
            'Chrome reaches one (render and render --draft only; the app '
            'must compile for the web)',
      },
      help:
          '${prefix}what draws the film. Default: \$BLAQ_REEL_LANE, else '
          '`lane:` in app_reels/reel.yaml, else $defaultLane; --mode alone '
          'means $appLane.',
    );
  }
  p
    ..addOption(
      'app',
      help:
          '${prefix}the build to launch, used as it is: a built Mac app (a '
          '.app or its executable) or a headless build\'s launcher. '
          'Default: the app\'s own build, made first when it is missing or '
          'older than its sources.',
    )
    ..addOption(
      'mode',
      allowed: ['debug', 'profile', 'release'],
      defaultsTo: defaultBuildMode,
      help:
          '${prefix}which Mac build to find or make (the headless lane has '
          'one build).',
    )
    ..addFlag(
      'build',
      defaultsTo: true,
      help:
          '${prefix}make the build when it is missing or stale. '
          '--no-build uses whatever build is there.',
    )
    ..addOption(
      'build-stall',
      valueHelp: 'SECONDS|off',
      help:
          '${prefix}stop a build that does nothing (no CPU, no output) for '
          'this long and build once more; stuck twice, give up. Default '
          '${BuildWatch.defaultStall.inSeconds}.',
    );
}

/// The lane a command draws in, for the app in [root]: what [laneWordOf]
/// says, or, when that is `auto`, what [autoChoiceOf] picks for this
/// machine and this kind of command.
String laneOf(
  ArgResults r,
  String usage, {
  required String root,
  Map<String, String>? environment,
  bool film = false,
  bool draft = false,
  String? script,
}) =>
    autoChoiceOf(
      r,
      usage,
      root: root,
      environment: environment,
      film: film,
      draft: draft,
      script: script,
    )?.lane ??
    laneWordOf(r, usage, root: root, environment: environment);

final _laneFacts = <String, LaneFacts>{};
final _laneChoices = <String, LaneChoice>{};

/// What `--lane auto` picks here, and why; null when the lane was named.
/// [film] is whether the command can draw in a browser (a film or its
/// draft), [draft] whether it is a draft, and [script] the film's script,
/// read for whether it asks for motion blur. The machine is looked at
/// once for each app in a run.
LaneChoice? autoChoiceOf(
  ArgResults r,
  String usage, {
  required String root,
  Map<String, String>? environment,
  bool film = false,
  bool draft = false,
  String? script,
}) {
  if (laneWordOf(r, usage, root: root, environment: environment) != autoLane) {
    return null;
  }
  final blur =
      script != null &&
      File(script).existsSync() &&
      asksForMotionBlur(File(script).readAsStringSync());
  return _laneChoices['$root $film $draft $blur'] ??= chooseLane(
    _laneFacts[root] ??= laneFactsHere(root, environment: environment),
    film: film,
    draft: draft,
    motionBlur: blur,
  );
}

/// The lane [r] asks for, for the app in [root], as a word: `--lane`;
/// else the Mac app when `--mode` names one of its builds; else
/// `BLAQ_REEL_LANE` from [environment]; else `lane:` in
/// `app_reels/reel.yaml`; else [defaultLane]. A command with no `--lane`
/// takes the Mac app. The word may be `auto`: [laneOf] settles it.
String laneWordOf(
  ArgResults r,
  String usage, {
  required String root,
  Map<String, String>? environment,
}) {
  final String? asked;
  try {
    asked = r['lane'] as String?;
  } on ArgumentError {
    // The command has no --lane (`options` would not say: it leaves out
    // an option that was not given and has no default).
    return appLane;
  }
  final modeGiven = r.options.contains('mode') && r.wasParsed('mode');
  if (asked case final given?) {
    if (given != appLane && modeGiven) {
      throw UsageException(
        '--mode names a Mac build, and the $given lane has one build: '
        'leave out --mode, or pass --lane $appLane.',
        usage,
      );
    }
    return given;
  }
  if (modeGiven) return appLane;
  String? known(Object? word, String where) {
    if (word == null) return null;
    final w = '$word'.trim();
    if (w.isEmpty) return null;
    if (w == headlessLane ||
        w == appLane ||
        w == browserLane ||
        w == autoLane) {
      return w;
    }
    throw UsageException(
      '$where names the lane "$w": it is $headlessLane, $appLane, '
      '$browserLane or $autoLane.',
      usage,
    );
  }

  final named = namedLaneOf(root, environment: environment);
  if (named != null) return known(named.word, named.where)!;
  return defaultLane;
}

/// The executable a command launches for the app in [root]: `--app` as it
/// is, else the app's build in its lane ([laneOf]), made first when it is
/// missing or stale (unless `--no-build`). [log] hears what the build
/// does. In the browser lane it is the web build's folder, which only a
/// command that says [browser] can draw with (a film, its draft, stills).
Future<String> renderAppOf(
  ArgResults r,
  String usage, {
  required String root,
  bool browser = false,
  String? lane,
  void Function(String message)? log,
}) async {
  final given = r['app'] as String?;
  try {
    if (given != null) {
      if (given.endsWith('.app') ||
          (Directory(given).existsSync() && !File(given).existsSync())) {
        return executableOf(Directory(given).absolute);
      }
      if (!File(given).existsSync()) {
        throw UsageException('No app at $given.', usage);
      }
      return File(given).absolute.path;
    }
    lane ??= laneOf(r, usage, root: root, film: browser);
    if (lane == browserLane) {
      if (!browser) {
        throw UsageException(
          'The $browserLane lane draws a film, its draft and its stills '
          '(`render`, `render --draft`, `stills`): this command draws in '
          '--lane $headlessLane or --lane $appLane.',
          usage,
        );
      }
      return await ensureBrowserApp(
        root: root,
        build: r['build'] as bool,
        stall: buildStallOf(r, usage),
        log: log,
      );
    }
    if (lane == headlessLane) {
      return await ensureHeadlessApp(
        root: root,
        build: r['build'] as bool,
        stall: buildStallOf(r, usage),
        log: log,
      );
    }
    return await ensureMacApp(
      root: root,
      mode: r['mode'] as String,
      build: r['build'] as bool,
      stall: buildStallOf(r, usage),
      log: log,
    );
  } on StateError catch (e) {
    // A build that failed, or an app that cannot be built for this lane:
    // what it says is the whole message, not a reason to print the usage.
    throw CliError(e.message);
  }
}

/// The environment every Mac-path launch for the app in [root] starts
/// from: what [passedOn] names that is set here, and the FFmpeg reel.yaml
/// keeps (a Mac app has no shell PATH to find one on).
Map<String, String> launchEnvironment(String root) => {
  for (final k in passedOn)
    if (Platform.environment[k] != null) k: Platform.environment[k]!,
  'BLAQ_REEL_FFMPEG': reelFfmpeg(root: root),
};

/// The options a Mac-path launch takes, added to [p] (`render`, `stills`).
void addMacOptions(ArgParser p) {
  addBuildOptions(p, prefix: 'A .reel: ');
  p.addOption(
    'out',
    help:
        'A .reel: the folder written to. Default: '
        'app_reels/out/render/<film> (stills: app_reels/out/stills/<film>).',
  );
  addWatchOptions(p, prefix: 'A .reel: ');
}

/// The lock, watchdog and window options of a launch, added to [p]: also
/// `repeat`'s and `export`'s. With [lockByDefault] the machine's lock is
/// taken unless `--lock none`; without, only a `--lock` given is.
void addWatchOptions(
  ArgParser p, {
  String prefix = '',
  bool lockByDefault = true,
}) {
  p
    ..addOption(
      'lock',
      help:
          '${prefix}the render lock, a folder made while the app renders so '
          'renders on this machine take turns'
          '${lockByDefault ? ' ("none" takes none). Default: '
                    r'$BLAQ_REEL_RENDER_LOCK, else the folder named in '
                    '~/.blaqreel/render-lock, else ~/.blaqreel/rendering.' : ' ("machine": the machine\'s default lock, as render takes).'}',
    )
    ..addOption(
      'start-timeout',
      valueHelp: 'SECONDS|off',
      help:
          '${prefix}kill a launch that draws no first frame in this long, '
          'and try once more. Default ${Watchdog.defaultStart.inSeconds}.',
    )
    ..addOption(
      'stall-timeout',
      valueHelp: 'SECONDS|off',
      help:
          '${prefix}kill a launch that prints no progress for this long. '
          'Default ${Watchdog.defaultStall.inSeconds}.',
    )
    ..addFlag(
      'visible',
      negatable: false,
      help:
          '${prefix}show the render\'s window (it is kept out of sight and '
          'never takes the focus otherwise).',
    )
    ..addOption(
      'busy',
      allowed: ['stop', 'go'],
      defaultsTo: 'stop',
      help:
          '${prefix}when other programs keep this Mac busy (half its '
          'cores, or three), say what they are and stop before anything is '
          'drawn (stop), or go on anyway (go).',
    );
}

/// Whether the command should stop because this Mac is busy: the check
/// (`machine_load.dart`) prints what is using it, unless `--busy go`.
Future<bool> stopsWhenBusy(ArgResults r, {bool short = false}) async {
  // Short of memory slows everything, and the CPU check cannot see it:
  // said always, never a stop.
  if (memoryNote(memoryPressure()) case final note?) stderr.writeln(note);
  if (!r.options.contains('busy') || r['busy'] == 'go') return false;
  final load = await checkMachine();
  if (load == null || !load.busy) return false;
  if (short) {
    // Stills and drafts take seconds: a busy Mac slows them a little, and
    // stopping one mid-flow (the person reading the board) costs more.
    stderr.writeln(
      'note: this Mac is busy (about ${load.others.toStringAsFixed(1)} of '
      'its ${load.cores} cores in use by other programs); going on, as '
      'stills and drafts are short',
    );
    return false;
  }
  stderr.writeln(load.report);
  return true;
}

/// The lock [r]'s `--lock` names: with [byDefault] the machine's unless
/// `none`; without, none unless one is given (`machine` for the
/// machine's).
String? lockOf(ArgResults r, {bool byDefault = true}) {
  final o = r['lock'] as String?;
  if (byDefault) return RenderLock.fromOption(o);
  if (o == null) return null;
  return o.trim() == 'machine'
      ? RenderLock.machineDefault()
      : RenderLock.fromOption(o);
}

/// How long [r]'s `--build-stall` lets a build do nothing (null: off).
Duration? buildStallOf(ArgResults r, String usage) {
  final o = r.options.contains('build-stall')
      ? r['build-stall'] as String?
      : null;
  if (o == null) return BuildWatch.defaultStall;
  if (o.trim() == 'off') return null;
  final s = int.tryParse(o.trim());
  if (s == null || s < 30) {
    throw UsageException(
      '--build-stall takes seconds (30 or more) or off, not "$o".',
      usage,
    );
  }
  return Duration(seconds: s);
}

/// The watchdog [r]'s `--start-timeout` and `--stall-timeout` ask for.
Watchdog watchdogOf(ArgResults r, String usage) {
  try {
    return Watchdog(
      start: Watchdog.parseSeconds(
        r.options.contains('start-timeout')
            ? r['start-timeout'] as String?
            : null,
        Watchdog.defaultStart,
      ),
      stall: Watchdog.parseSeconds(
        r.options.contains('stall-timeout')
            ? r['stall-timeout'] as String?
            : null,
        Watchdog.defaultStall,
      ),
    );
  } on FormatException catch (e) {
    throw UsageException(e.message, usage);
  }
}

/// The film's name as its script's first line gives it (`film "promo"`,
/// `scene "say-it" 5s`); else the file's name.
String filmNameOf(String script) {
  final file = File(script);
  final m = RegExp(
    r'^(?:film|scene)\s+"([^"]+)"',
    multiLine: true,
  ).firstMatch(file.existsSync() ? file.readAsStringSync() : '');
  return m?.group(1) ?? file.uri.pathSegments.last.split('.').first;
}

/// Environment variables a render launch is handed when they are set.
const passedOn = [
  'BLAQ_REEL_FFMPEG',
  'BLAQ_REEL_GROUNDS',
  'BLAQ_REEL_SCREEN',
  'BLAQ_REEL_SOUND',
  'BLAQ_REEL_PRESET',
  'BLAQ_REEL_HASH',
  'BLAQ_REEL_FRAMES',
  'BLAQ_REEL_WARMUP',
  'BLAQ_REEL_VISIBLE',
  'BLAQ_REEL_METRICS_AT',
  'BLAQ_REEL_ENCODER',
  'BLAQ_REEL_BITRATE',
  'BLAQ_REEL_BLUR_BLEND',
  'BLAQ_REEL_BLUR_CHECK',
];

/// A launch of a `.reel` through the Mac app: what `render` and `stills`
/// share (the app found or built, the lock, the watchdog, the summary).
class MacReelRun {
  /// A run of the script [r] names.
  MacReelRun(this.r, this.usage, {this.browser = false}) {
    if (r.rest.isEmpty) throw UsageException('Name a .reel.', usage);
    final s = File(r.rest.first).absolute;
    if (!s.existsSync()) throw UsageException('No script at ${s.path}.', usage);
    script = s.path;
    root = appRootOf(script, Directory.current.path);
    film = filmNameOf(script);
  }

  /// The command's options.
  final ArgResults r;

  /// Whether the command can draw in the browser lane (a film, a draft,
  /// stills).
  final bool browser;

  /// The command's usage, for errors.
  final String usage;

  /// The script's absolute path.
  late final String script;

  /// The app's folder.
  late final String root;

  /// The film's name.
  late final String film;

  void _say(String s) => stdout.writeln(s);

  final _hinted = <String>{};

  /// Says, once for each plugin, what to do when a line of the launch's
  /// log shows a screen called a plugin with nothing behind it.
  void _hintAt(String line) {
    final hint = pluginHint(line);
    if (hint != null && _hinted.add(hint)) _say('  note: $hint');
  }

  /// How long each stage of the command took, in the command's own words
  /// (`check`, or `build` when it built, `lock`, `launch`, `app`, `quit`),
  /// for the timing line.
  final spent = <String, Duration>{};

  bool _flag(String name) => r.options.contains(name) && r[name] == true;

  /// What `--lane auto` picked for this command, and why; null when the
  /// lane was named.
  late final LaneChoice? choice = autoChoiceOf(
    r,
    usage,
    root: root,
    film: browser,
    draft: _flag('draft'),
    script: script,
  );

  /// The lane the film is drawn in ([laneOf]).
  late final String lane = choice?.lane ?? laneWordOf(r, usage, root: root);

  /// The executable to launch: `--app`, else the app's build in its lane
  /// (made first when stale).
  Future<String> app() async {
    final w = Stopwatch()..start();
    var built = false;
    try {
      return await renderAppOf(
        r,
        usage,
        root: root,
        browser: browser,
        lane: lane,
        log: (m) {
          if (m.startsWith('built in')) built = true;
          _say('  $m');
        },
      );
    } finally {
      // A build is named as one: it was "check 61.9 s" in the timing line.
      spent[built ? 'build' : 'check'] = w.elapsed;
    }
  }

  /// Where the warm app of this folder and build (the headless one, or a
  /// Mac build's mode) keeps its state.
  String get warmState =>
      '$root/app_reels/out/warm/stills-'
      '${lane == headlessLane ? headlessMode : r['mode'] ?? defaultBuildMode}'
      '.json';

  /// Hands [environment]'s job to the warm app of [app] (starting it when
  /// none is up), which stays up [idle] after; it takes the lock while it
  /// draws and is watched as a launch is. Null when no warm app could be
  /// had: launch cold.
  Future<LaunchResult?> launchWarm(
    String app,
    Map<String, String> environment, {
    required String logFile,
    required Duration idle,
    bool Function(String line)? show,
  }) async {
    final lock = lockOf(r);
    final watchdog = watchdogOf(r, usage);
    final launched = Stopwatch()..start();
    final warm = WarmApp(
      app: app,
      statePath: warmState,
      environment: {
        ...launchEnvironment(root),
        'BLAQ_REEL_ROOT': root,
        'BLAQ_REEL_RENDER': '$root/app_reels/out/warm',
        'BLAQ_REEL_SHOT': script,
      },
      idle: idle,
      watchdog: watchdog,
      log: (m) => _say('  watchdog: $m'),
      diagnose: () => '$logFile.hang-1.txt',
    );
    final result = await warm.run(
      {...launchEnvironment(root), ...environment},
      lock: lock,
      onLine: (l) {
        if (l.contains(warmLockTaken)) {
          spent.putIfAbsent('lock', () => launched.elapsed - warm.startedIn);
        }
        final i = l.indexOf(appLineMark);
        if (i >= 0 &&
            !l.contains(warmLockTaken) &&
            !l.contains(warmLockLetGo) &&
            (show?.call(l) ?? false)) {
          _say('  ${l.substring(i + appLineMark.length)}');
        }
        _hintAt(l);
      },
    );
    if (result == null) return null;
    if (!warm.wasWarm) spent['warm start'] = warm.startedIn;
    spent['app'] = launched.elapsed;
    warmed = warm.wasWarm ? 'warm' : 'started warm';
    File(logFile)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(result.output);
    return result;
  }

  /// How the last launch ran: `warm` (a warm app took it), `started warm`
  /// (one was started for it), or null (a launch of its own).
  String? warmed;

  /// Launches [app] with [environment] under the lock and the watchdog;
  /// lines from the app are shown when [show] says so. Writes its output
  /// to [logFile].
  Future<LaunchResult> launch(
    String app,
    Map<String, String> environment, {
    required String logFile,
    bool Function(String line)? show,
  }) {
    final lock = lockOf(r);
    final watchdog = watchdogOf(r, usage);
    final waited = Stopwatch()..start();
    if (r['visible'] as bool && r['app'] == null && lane == headlessLane) {
      _say(
        '  --visible shows nothing in the headless lane (it has no window): '
        '--lane $appLane has one',
      );
    }
    return RenderLock.around(lock, () async {
      spent['lock'] = waited.elapsed;
      final launched = Stopwatch()..start();
      // The browser lane's "app" is its web build's folder: what is
      // launched is this program again, as the lane's host.
      final host = lane == browserLane && r['app'] == null
          ? browserHostLaunch()
          : null;
      final launch = AppLaunch(
        app: host?.executable ?? app,
        arguments: host?.arguments ?? const [],
        environment: {
          ...launchEnvironment(root),
          if (r['visible'] as bool) 'BLAQ_REEL_VISIBLE': '1',
          if (host != null) 'BLAQ_REEL_WEB': app,
          ...environment,
        },
        watchdog: watchdog,
        log: (m) => _say('  watchdog: $m'),
        onAttempt: (n) {
          if (n > 1) _say('  launch $n');
        },
        diagnose: (n) => '$logFile.hang-$n.txt',
        onLine: (l) {
          final i = l.indexOf(appLineMark);
          if (i >= 0) spent.putIfAbsent('launch', () => launched.elapsed);
          if (i >= 0 && (show?.call(l) ?? false)) {
            _say('  ${l.substring(i + appLineMark.length)}');
          }
          _hintAt(l);
        },
      );
      final result = await launch.run();
      spent['app'] = launched.elapsed;
      File(logFile)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(result.output);
      return result;
    }, waiting: (m) => _say('  $m'));
  }
}

/// How long [r]'s `--warm` keeps a warm app up (null: none, launch cold).
Duration? warmOf(ArgResults r, String usage) {
  // `options` names only those given or with a default (stills' has one).
  if (!r.options.contains('warm')) return null;
  final w = (r['warm'] as String).trim().toLowerCase();
  if (w == 'off' || w == '0' || w == 'none') return null;
  final n = double.tryParse(w.endsWith('m') ? w.substring(0, w.length - 1) : w);
  if (n == null || n < 0) {
    throw UsageException('--warm takes minutes or off: $w', usage);
  }
  return Duration(seconds: (n * 60).round());
}

/// `blaq_reel render <film.reel>`: the film's MP4, sound laid under it.
Future<int> renderSceneScript(ArgResults r, String usage) async {
  final run = MacReelRun(r, usage, browser: true);
  // A draft (half size, 15 fps, no blur) goes apart from the film, so it
  // never stands in for it.
  final draft =
      r.options.contains('draft') && r.wasParsed('draft') && r['draft'] as bool;
  final out = r['out'] != null
      ? Directory(r['out'] as String).absolute.path
      : '${run.root}/app_reels/out/${draft ? 'drafts' : 'render'}/${run.film}';
  // Stopping a render frees the Mac: never held back by the busy check.
  if (r.options.contains('cancel') && r['cancel'] as bool) {
    return cancelRenders([
      '$out/render.pid',
      if (r['out'] == null)
        '${run.root}/app_reels/out/${draft ? 'render' : 'drafts'}/${run.film}/render.pid',
    ]);
  }
  if (await stopsWhenBusy(r, short: draft)) return 3;
  for (final line in ignoredForScript(r, render: true)) {
    stderr.writeln(line);
  }
  final watch = Stopwatch()..start();
  stdout.writeln('Rendering ${run.film} (${_rel(run.script)})');
  if (draft) stdout.writeln('  a draft: half size, 15 fps, no motion blur');
  if (run.choice case final c?) {
    stdout.writeln('  lane: ${c.lane} (auto). ${c.why}');
    for (final line in c.instead) {
      stdout.writeln('    $line');
    }
  }
  Directory(out).createSync(recursive: true);
  for (final f in ['$out/error.txt']) {
    if (File(f).existsSync()) File(f).deleteSync();
  }
  final started = DateTime.now();
  // `--stills`: the sheet `stills --also actions` draws, first, in this
  // launch.
  final stills = r.options.contains('stills') && r['stills'] as bool
      ? (
          out: '${run.root}/app_reels/out/stills/${run.film}',
          pick: StillsPick.parse(
            also: withActionMoments(
              'actions',
              File(run.script).readAsStringSync(),
            ),
          ),
        )
      : null;
  if (stills != null) {
    Directory(stills.out).createSync(recursive: true);
    stdout.writeln(
      '  stills first (${stills.pick.words}) into ${_rel(stills.out)}: the '
      'sheet is ready a few seconds in, then the film renders on',
    );
  }
  // Which process renders this film now, for `render --cancel`.
  final pidFile = File('$out/render.pid')..writeAsStringSync('$pid\n');
  final int code;
  try {
    code = await _renderInto(
      run,
      r,
      out,
      watch,
      started,
      draft: draft,
      stills: stills,
    );
  } finally {
    if (pidFile.existsSync()) pidFile.deleteSync();
  }
  // The board plays the film now it is done (when the film has one).
  if (stills != null && code == 0) {
    refreshBoard(run.root, run.script, when: 'the film is done');
  }
  // The review page plays the newest render, draft or film, with the notes
  // the person pins to it.
  if (code == 0 && r['out'] == null) {
    await refreshReview(run.root, run.script);
  }
  return code;
}

Future<int> _renderInto(
  MacReelRun run,
  ArgResults r,
  String out,
  Stopwatch watch,
  DateTime started, {
  required bool draft,
  ({String out, StillsPick pick})? stills,
}) async {
  final app = await run.app();
  final progress = RenderProgress(run.film, file: '$out/progress.json');
  // `--stills`: the board shows the sheet as soon as it is drawn, while the
  // film renders on (it was the agent's to watch for and redo).
  Timer? sheetWatch;
  if (stills != null) {
    final json = File('${stills.out}/stills.json');
    sheetWatch = Timer.periodic(const Duration(milliseconds: 400), (t) {
      if (json.existsSync() && !json.lastModifiedSync().isBefore(started)) {
        t.cancel();
        refreshBoard(run.root, run.script, when: 'the sheet is drawn');
      }
    });
  }
  // Memory can run short halfway through, after the check at the start:
  // said when it does, and what it cost said under the speed.
  final memory = MemoryWatch(
    frames: () => progress.stage == RenderStage.drawing ? progress.done : 0,
    rate: () => progress.rate,
    say: progress.say,
  )..start();
  final result = await run.launch(
    app,
    {
      'BLAQ_REEL_ROOT': run.root,
      'BLAQ_REEL_RENDER': out,
      'BLAQ_REEL_SHOT': run.script,
      if (draft) 'BLAQ_REEL_DRAFT': '1',
      if (stills != null) ...{
        'BLAQ_REEL_STILLS_FIRST': stills.pick.words,
        'BLAQ_REEL_STILLS_OUT': stills.out,
        'BLAQ_REEL_STILLS_KEEP': '1',
      },
      if (r.options.contains('audio') && !(r['audio'] as bool))
        'BLAQ_REEL_SOUND': '0',
    },
    logFile: '$out/launch.txt',
    show: (l) {
      // The tracker says every line: progress as one line kept up to
      // date (or a line every 15 s out of a terminal), the rest as is.
      progress.feed(l.substring(l.indexOf(appLineMark) + appLineMark.length));
      return false;
    },
  );
  sheetWatch?.cancel();
  memory.stop();

  final reportFile = File('$out/${run.film}.report.json');
  final error = File('$out/error.txt');
  final ok =
      result.ok &&
      reportFile.existsSync() &&
      !reportFile.lastModifiedSync().isBefore(started);
  progress.finish(failed: !ok);
  if (!ok) {
    stderr.writeln(
      'The render failed: ${result.problem ?? 'it wrote no report'}.'
      '${error.existsSync() ? '\n  ${error.readAsLinesSync().first}\n  see ${error.path}' : ''}'
      '\n  the launch\'s output: $out/launch.txt',
    );
    return 1;
  }
  final report =
      jsonDecode(reportFile.readAsStringSync()) as Map<String, Object?>;
  final clip = '${report['clip']}';
  final frames = report['frames'];
  final seconds = (report['videoSeconds'] as num?)?.toDouble() ?? 0;
  final sound = report['sound'];
  final loud = sound is Map ? sound['loudness'] : null;
  stdout
    ..writeln('')
    ..writeln(clip)
    ..writeln(
      '  $frames frames, ${seconds.toStringAsFixed(2)} s of video at '
      '${report['fps']} fps, ${_size(File(clip))}; rendered in '
      '${_secs(watch.elapsed)} (the launch: '
      '${((report['wallSeconds'] as num?) ?? 0).toStringAsFixed(0)} s on the '
      'frame clock)',
    )
    ..writeln(
      sound is Map
          ? '  sound: ${sound['music']} music, ${sound['cueSounds']} cue sounds, '
                '${sound['voiceLines']} voice lines'
                '${loud is Map ? ', ${(loud['lufs'] as num).toStringAsFixed(1)} LUFS' : ''}'
          : '  sound: none (the film has nothing to hear)',
    )
    ..writeln(speedLine(report));
  if (memory.summary(
        (frames as num?)?.toInt() ?? 0,
        progress.drawnAt ?? progress.elapsed,
      )
      case final line?) {
    stdout.writeln(line);
  }
  stdout
    ..writeln('  report: ${reportFile.path}')
    ..writeln(
      '  time: ${timingLine(run.spent, (report['timings'] as Map?)?.cast<String, Object?>())}',
    );
  if (result.attempts > 1) {
    stdout.writeln(
      '  (took ${result.attempts} launches: the first drew no frame)',
    );
  }
  for (final w in unseenParts(report)) {
    stdout.writeln('  warning: $w');
  }
  if (stills != null) {
    final json = File('${stills.out}/stills.json');
    if (json.existsSync() && !json.lastModifiedSync().isBefore(started)) {
      final j = jsonDecode(json.readAsStringSync()) as Map<String, Object?>;
      stdout.writeln(
        '  stills: ${j['contactSheet']} '
        '(${(j['stills'] as List).length} stills, drawn first)',
      );
      // What `stills` says under each still: words over a phone's screen.
      for (final s in (j['stills'] as List).cast<Map<String, Object?>>()) {
        for (final w in s['wordsOverScreen'] as List? ?? const []) {
          stdout.writeln(
            '    warning at ${s['seconds']}s (${(s['scenes'] as List).join(' → ')}): $w',
          );
        }
      }
    }
  }
  if (r.options.contains('open') && r['open'] as bool) {
    await openFile(clip);
  }
  if (r.options.contains('reveal') && r['reveal'] as bool) {
    await revealFile(clip);
  }
  return 0;
}

/// The render's speed in plain numbers, from its report: how fast against
/// real time, and how long a frame took on the frame clock.
String speedLine(Map<String, Object?> report) {
  final frames = (report['frames'] as num?)?.toDouble() ?? 0;
  final wall = (report['wallSeconds'] as num?)?.toDouble() ?? 0;
  final video = (report['videoSeconds'] as num?)?.toDouble() ?? 0;
  if (frames <= 0 || wall <= 0) return '  speed: not reported';
  return '  speed: ${(frames / wall).toStringAsFixed(1)} frames a second '
      '(${(wall / frames * 1000).round()} ms a frame), '
      '${(video / wall).toStringAsFixed(2)}× real time';
}

/// What a JSON reel's options do for a `.reel`, a line each for those [r]
/// was given that it does not take ([render]: `render`'s, else `stills`'):
/// a film's size and rate are its own, and its other shapes come from its
/// `export` block.
List<String> ignoredForScript(ArgResults r, {required bool render}) {
  final why = <String, String>{
    'format':
        'the film keeps its own size; other shapes come from its '
        '`export` block (`dart run blaq_reel export <film.reel>`)',
    'fps': "the film's rate is its `fps` line",
    if (render) ...{
      '4k': 'the film renders at its `size`; set it there',
      'quick': 'a film renders one way; `stills` is the quick look',
      'half': 'a film renders one way; `stills` is the quick look',
      'loudness': "the mix is levelled to the film's own loudness",
      'jobs': 'a film renders in one launch',
      'lang': 'a film has one language',
      'hooks': 'a film has no hooks',
      'chapters': 'a film writes no chapters',
      'thumbnail': 'a film writes no poster image',
      'loop': 'a film makes no loop',
      'loop-width': 'a film makes no loop',
      'loop-fps': 'a film makes no loop',
    } else ...{
      'lang': 'a film has one language',
      'hooks': 'a film has no hooks',
    },
  };
  return [
    for (final MapEntry(:key, :value) in why.entries)
      if (r.options.contains(key) && r.wasParsed(key))
        '  --$key does nothing for a .reel: $value.',
  ];
}

/// `--also`'s moments with the word `actions` in them replaced by each
/// of the app's actions in the film [script] ([actionMoments]): `--also
/// actions`, or `--also actions,12s`.
String withActionMoments(String also, String script) => [
  for (final w in also.split(','))
    if (w.trim() == 'actions')
      ...actionMoments(script).map((t) => '${t}s')
    else if (w.trim().isNotEmpty)
      w.trim(),
].join(',');

/// `render --cancel`: stops the render whose process [pidFiles] name (the
/// film's, then its draft's), waits for it to end (its app stopped and the
/// render lock let go: the render's own stop does both), and says which.
/// 0 when one was stopped, 1 when none was running.
Future<int> cancelRenders(List<String> pidFiles) async {
  for (final path in pidFiles) {
    final f = File(path);
    if (!f.existsSync()) continue;
    final id = int.tryParse(f.readAsStringSync().trim());
    if (id == null || !_alive(id)) {
      f.deleteSync();
      continue;
    }
    Process.killPid(id, ProcessSignal.sigterm);
    final waited = Stopwatch()..start();
    while (_alive(id) && waited.elapsed < const Duration(seconds: 15)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    if (_alive(id)) Process.killPid(id, ProcessSignal.sigkill);
    if (f.existsSync()) f.deleteSync();
    stdout.writeln(
      'Stopped the render in ${File(path).parent.path} (process $id).',
    );
    return 0;
  }
  stdout.writeln('No render of this film is running.');
  return 1;
}

bool _alive(int id) => processAlive(id);

/// `blaq_reel stills <film.reel>`: the moments asked for as PNGs, and a
/// contact sheet of them all.
Future<int> stillsSceneScript(ArgResults r, String usage) async {
  final run = MacReelRun(r, usage, browser: true);
  if (await stopsWhenBusy(r, short: true)) return 3;
  for (final line in ignoredForScript(r, render: false)) {
    stderr.writeln(line);
  }
  final StillsPick pick;
  try {
    pick = StillsPick.parse(
      at: r.wasParsed('at') ? r['at'] as String : null,
      every: r.options.contains('every') ? r['every'] as String? : null,
      also: r.options.contains('also') && r['also'] != null
          ? withActionMoments(
              r['also'] as String,
              File(run.script).readAsStringSync(),
            )
          : null,
    );
  } on FormatException catch (e) {
    throw UsageException(e.message, usage);
  }
  final watch = Stopwatch()..start();
  stdout.writeln('Stills of ${run.film} (${_rel(run.script)}): ${pick.words}');
  final app = await run.app();
  // A few moments (`--at`) go in a folder of their own, so the film's
  // sheet stays whole for the next `--changed` and for the storyboard.
  final at = r.wasParsed('at');
  final out = r['out'] == null
      ? '${run.root}/app_reels/out/stills/${run.film}${at ? '/at' : ''}'
      : Directory(r['out'] as String).absolute.path;
  final changed = r.options.contains('changed') && r['changed'] as bool;
  // Last time's stills go, so the folder holds this run's only; with
  // --changed the app keeps the ones still current and removes the rest.
  final dir = Directory(out);
  if (dir.existsSync() && !changed) {
    for (final f in dir.listSync().whereType<File>()) {
      final n = f.uri.pathSegments.last;
      if (n.endsWith('.png') || n == 'stills.json' || n == 'error.txt') {
        f.deleteSync();
      }
    }
  }
  dir.createSync(recursive: true);
  final job = {
    'BLAQ_REEL_ROOT': run.root,
    'BLAQ_REEL_RENDER': out,
    'BLAQ_REEL_SHOT': run.script,
    'BLAQ_REEL_STILLS': pick.words,
    if (changed) 'BLAQ_REEL_STILLS_KEEP': '1',
  };
  final progress = RenderProgress(run.film, file: '$out/progress.json');
  bool show(String l) {
    progress.feed(l.substring(l.indexOf(appLineMark) + appLineMark.length));
    return false;
  }

  // A browser's page is opened for each sheet: no warm app there.
  final idle = r['visible'] as bool || run.lane == browserLane
      ? null
      : warmOf(r, usage);
  if (changed && run.lane == browserLane) {
    stdout.writeln(
      '  --changed keeps no stills in the $browserLane lane: they are all '
      'drawn again (a browser draws a sheet in seconds)',
    );
  }
  if (idle == null) WarmApp.stop(run.warmState);
  final result =
      (idle == null
          ? null
          : await run.launchWarm(
              app,
              job,
              logFile: '$out/launch.txt',
              idle: idle,
              show: show,
            )) ??
      await run.launch(app, job, logFile: '$out/launch.txt', show: show);
  progress.finish(failed: !result.ok);
  final json = File('$out/stills.json');
  final error = File('$out/error.txt');
  if (!result.ok || !json.existsSync()) {
    stderr.writeln(
      'The stills failed: ${result.problem ?? 'they wrote no stills.json'}.'
      '${error.existsSync() ? '\n  ${error.readAsLinesSync().first}\n  see ${error.path}' : ''}'
      '\n  the launch\'s output: $out/launch.txt',
    );
    return 1;
  }
  final j = jsonDecode(json.readAsStringSync()) as Map<String, Object?>;
  final stills = (j['stills'] as List).cast<Map<String, Object?>>();
  final kept = (j['kept'] as num?)?.toInt() ?? 0;
  stdout
    ..writeln('')
    ..writeln('${j['contactSheet']}')
    ..writeln(
      '  ${stills.length} stills'
      '${kept > 0 ? ', ${stills.length - kept} drawn and $kept unchanged since the last sheet' : ''} '
      '(${j['framesDrawn']} of ${j['filmFrames']} frames drawn) in '
      '${_secs(watch.elapsed)}; each in $out/',
    );
  for (final s in stills) {
    stdout.writeln(
      '    ${'${s['file']}'.split('/').last}  ${(s['scenes'] as List).join(' → ')}'
      '${s['kept'] == true ? '  (kept)' : ''}'
      '${s['displayChanged'] == true ? '  (the display changed as it was drawn)' : ''}',
    );
    for (final w in s['wordsOverScreen'] as List? ?? const []) {
      stdout.writeln('      warning: $w');
    }
  }
  final over = stills.where((s) => s['wordsOverScreen'] is List).length;
  if (over > 0) {
    stderr.writeln(
      '  warning: in $over still${over == 1 ? '' : 's'} words over the frame '
      'run onto the phone\'s screen: move the words, or the camera, so the '
      'app is not covered (or keep it, if it is meant).',
    );
  }
  if (j['displayChanged'] == true) {
    stderr.writeln(
      '  warning: the window\'s display changed while some stills were '
      'drawn, and again when they were drawn once more: they may not match '
      'a render. Run stills again once the displays are settled.',
    );
  }
  stdout.writeln(
    '  time: ${timingLine(run.spent, (j['timings'] as Map?)?.cast<String, Object?>())}'
    '${run.warmed == null ? '' : ' (${run.warmed}: the render app stays up ${_minutes(warmOf(r, usage)!)} idle)'}',
  );
  if (r.options.contains('open') && r['open'] as bool) {
    await openFile('${j['contactSheet']}');
  }
  return 0;
}

String _minutes(Duration d) => d.inSeconds % 60 == 0
    ? '${d.inMinutes} min'
    : '${(d.inSeconds / 60).toStringAsFixed(1)} min';

String _rel(String p) {
  final here = '${Directory.current.path}/';
  return p.startsWith(here) ? p.substring(here.length) : p;
}

String _secs(Duration d) => d.inSeconds < 90
    ? '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s'
    : '${d.inMinutes} min ${d.inSeconds % 60} s';

String _size(File f) {
  if (!f.existsSync()) return 'missing';
  final b = f.lengthSync();
  return b > 1 << 20
      ? '${(b / (1 << 20)).toStringAsFixed(1)} MB'
      : '${(b / 1024).toStringAsFixed(0)} KB';
}

/// The parts a render's [report] says were never found on any frame their
/// scene drew, one line each: such a part is never drawn (its scene shows
/// what is left, often only the ground). A part the render left out with a
/// warning of its own (`leftOut`: it named the part and what the screen
/// draws instead) is not said twice. A report from before parts said
/// whether they were found gives none.
List<String> unseenParts(Map<String, Object?> report) {
  final found = <(String, String), bool>{};
  final said = <(String, String)>{};
  for (final c
      in (report['checks'] as List? ?? const [])
          .whereType<Map<String, Object?>>()) {
    for (final s
        in (c['scenes'] as List? ?? const [])
            .whereType<Map<String, Object?>>()) {
      final parts = s['parts'];
      if (parts is! Map) continue;
      parts.forEach((id, v) {
        if (v is! Map || !v.containsKey('found')) return;
        final key = ('${s['scene']}', '$id');
        found[key] = (found[key] ?? false) || v['found'] == true;
        if (v['leftOut'] == true) said.add(key);
      });
    }
  }
  return [
    for (final MapEntry(:key, :value) in found.entries)
      if (!value && !said.contains(key))
        'part ${key.$2} in scene "${key.$1}" was never found on its '
            'screen, so '
            'it is never drawn: check its type and #n against `screens`, '
            'and the phone it is on',
  ];
}
