/// `blaq_reel clip`: device clips, recordings of the real app on an iOS
/// simulator or Android emulator for what widgets can't draw (a live
/// camera, a map, a share sheet, a permission dialog, the system keyboard).
///
/// A clip's flow is a Maestro flow in `app_reels/clips/<name>.yaml`,
/// started from a line of the script by `clip new`. `clip record` boots the
/// simulator (or uses the running emulator), installs the app if reel.yaml
/// names a build, sets a clean status bar, records the screen while the
/// flow runs, cuts the dead time at both ends and leaves
/// `<out>/clips/<name>/`: `clip.mp4`, its frames for reels and `clip.json`.
/// A recording is kept by a key of its flow, the app's build and the
/// device, so an unchanged clip is never recorded twice.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:args/command_runner.dart';

import '../src/clips/clip.dart';
import '../src/clips/flow.dart';
import '../src/hero/hash.dart';
import 'categories.dart';
import 'files.dart';
import 'project.dart';

/// The simulator picked when reel.yaml names none and none is running.
const defaultSimulator = 'iPhone 17 Pro';

/// How long the recording runs on after the flow, so its last step has
/// finished moving: the cut ends when the screen settles.
const afterFlow = Duration(milliseconds: 2500);

/// Runs [exe] with [args]; throws [CliError] with its output when it fails.
Future<ProcessResult> _run(
  String exe,
  List<String> args, {
  bool check = true,
  Map<String, String>? env,
}) async {
  final r = await Process.run(exe, args, environment: env);
  if (check && r.exitCode != 0) {
    throw CliError(
      '`$exe ${args.join(' ')}` failed (${r.exitCode}): '
      '${'${r.stderr}'.trim().isEmpty ? '${r.stdout}'.trim() : '${r.stderr}'.trim()}',
    );
  }
  return r;
}

/// Whether [exe] runs.
bool _has(String exe, List<String> args) {
  try {
    return Process.runSync(exe, args).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// Maestro, from `BLAQ_REEL_MAESTRO`, `~/.maestro/bin` or the path.
String maestroPath() {
  final env = Platform.environment['BLAQ_REEL_MAESTRO'];
  if (env != null && env.isNotEmpty) return env;
  final home = Platform.environment['HOME'];
  final own = '$home/.maestro/bin/maestro';
  if (home != null && File(own).existsSync()) return own;
  return 'maestro';
}

/// adb, from `ANDROID_HOME` or `ANDROID_SDK_ROOT`, else the path.
String adbPath() {
  for (final k in ['ANDROID_HOME', 'ANDROID_SDK_ROOT']) {
    final sdk = Platform.environment[k];
    if (sdk != null && File('$sdk/platform-tools/adb').existsSync()) {
      return '$sdk/platform-tools/adb';
    }
  }
  return 'adb';
}

/// `doctor`'s lines for device clips: Maestro, the iOS simulator tools and
/// adb.
List<({bool ok, String name, String? fix})> clipDoctor() {
  final maestro = _has(maestroPath(), ['--version']);
  final simctl = Platform.isMacOS && _has('xcrun', ['simctl', 'help']);
  final adb = _has(adbPath(), ['version']);
  return [
    (
      ok: maestro,
      name: 'Maestro, to drive the app for device clips',
      fix: maestro
          ? null
          : 'curl -fsSL "https://get.maestro.mobile.dev" | bash (needs Java '
                '17 or later); or record by hand and `clip import`',
    ),
    (
      ok: simctl,
      name: 'iOS simulators (xcrun simctl)',
      fix: simctl ? null : 'Install Xcode (macOS only)',
    ),
    (
      ok: adb,
      name: 'Android emulators (adb)',
      fix: adb
          ? null
          : 'Install the Android SDK platform-tools, or set ANDROID_HOME',
    ),
  ];
}

/// A recording under way.
class ClipRecording {
  /// When its first frame was taken, on the wall clock.
  final DateTime started;

  final Future<void> Function() _stop;

  /// A recording.
  ClipRecording(this.started, this._stop);

  /// Stops it, leaving the video where it was asked to go.
  Future<void> stop() => _stop();
}

/// A simulator or emulator a clip is recorded on.
abstract class ClipDevice {
  /// `ios` or `android`.
  String get platform;

  /// Its id: a simulator's UDID, an emulator's serial.
  String get id;

  /// Its name, as recorded in `clip.json`.
  String get name;

  /// Puts its status bar in the clean state reels draw: 9:41, full
  /// battery and signal.
  Future<void> cleanStatusBar();

  /// Installs the app build at [path].
  Future<void> install(String path);

  /// Starts recording its screen to [path].
  Future<ClipRecording> record(String path);

  /// Puts back what [cleanStatusBar] changed, and shuts it down if this
  /// command started it.
  Future<void> restore();
}

/// An iOS simulator, through `xcrun simctl`.
class IosSimulator implements ClipDevice {
  @override
  final String id;

  @override
  final String name;

  /// Whether this command booted it, and so shuts it down.
  final bool booted;

  IosSimulator._(this.id, this.name, {required this.booted});

  @override
  String get platform => 'ios';

  /// The simulator named [want] (a name or UDID), else a booted iPhone, else
  /// [defaultSimulator], else the first iPhone; booted and ready.
  static Future<IosSimulator> pick(String? want) async {
    if (!Platform.isMacOS) {
      throw const CliError('iOS simulators need macOS and Xcode.');
    }
    final r = await _run('xcrun', [
      'simctl',
      'list',
      'devices',
      'available',
      '-j',
    ]);
    final json = jsonDecode('${r.stdout}') as Map<String, Object?>;
    final all = <Map<String, Object?>>[
      for (final list in ((json['devices'] as Map?) ?? const {}).values)
        for (final d in (list as List)) (d as Map).cast<String, Object?>(),
    ];
    Map<String, Object?>? found;
    if (want != null) {
      found = all
          .where((d) => d['udid'] == want || d['name'] == want)
          .firstOrNull;
      if (found == null) {
        throw CliError(
          'No simulator "$want". These are available: '
          '${all.map((d) => d['name']).toSet().join(', ')}',
        );
      }
    }
    bool phone(Map<String, Object?> d) => '${d['name']}'.startsWith('iPhone');
    found ??=
        all.where((d) => phone(d) && d['state'] == 'Booted').firstOrNull ??
        all.where((d) => d['name'] == defaultSimulator).firstOrNull ??
        all.where(phone).firstOrNull;
    if (found == null) {
      throw const CliError(
        'No iPhone simulator is available. Add one in Xcode (Window → '
        'Devices and Simulators).',
      );
    }
    final udid = '${found['udid']}';
    final boot = found['state'] != 'Booted';
    if (boot) {
      stdout.writeln('  booting ${found['name']}…');
      await _run('xcrun', ['simctl', 'boot', udid]);
    }
    await _run('xcrun', ['simctl', 'bootstatus', udid, '-b']);
    return IosSimulator._(udid, '${found['name']}', booted: boot);
  }

  @override
  Future<void> cleanStatusBar() => _run('xcrun', [
    'simctl',
    'status_bar',
    id,
    'override',
    '--time',
    '9:41',
    '--dataNetwork',
    'wifi',
    '--wifiMode',
    'active',
    '--wifiBars',
    '3',
    '--cellularMode',
    'active',
    '--cellularBars',
    '4',
    '--operatorName',
    '',
    '--batteryState',
    'charged',
    '--batteryLevel',
    '100',
  ]);

  @override
  Future<void> install(String path) =>
      _run('xcrun', ['simctl', 'install', id, path]);

  @override
  Future<ClipRecording> record(String path) async {
    final p = await Process.start('xcrun', [
      'simctl',
      'io',
      id,
      'recordVideo',
      '--codec',
      'h264',
      '--force',
      path,
    ]);
    final started = Completer<DateTime>();
    final log = StringBuffer();
    void read(String line) {
      log.writeln(line);
      if (line.contains('Recording started') && !started.isCompleted) {
        started.complete(DateTime.now());
      }
    }

    final done = [
      p.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .forEach(read),
      p.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .forEach(read),
    ];
    unawaited(
      p.exitCode.then((code) {
        if (!started.isCompleted) {
          started.completeError(
            CliError('The simulator would not record ($code): $log'),
          );
        }
      }),
    );
    final at = await started.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () {
        p.kill();
        throw const CliError('The simulator did not start recording.');
      },
    );
    return ClipRecording(at, () async {
      p.kill(ProcessSignal.sigint);
      await p.exitCode.timeout(
        const Duration(seconds: 20),
        onTimeout: () {
          p.kill(ProcessSignal.sigkill);
          return -1;
        },
      );
      await Future.wait(done);
    });
  }

  @override
  Future<void> restore() async {
    await _run('xcrun', ['simctl', 'status_bar', id, 'clear'], check: false);
    if (booted) {
      stdout.writeln('  shutting $name down');
      await _run('xcrun', ['simctl', 'shutdown', id], check: false);
    }
  }
}

/// An Android emulator (or device) that is already running, through adb.
class AndroidEmulator implements ClipDevice {
  @override
  final String id;

  final String _adb;

  AndroidEmulator._(this.id, this._adb);

  @override
  String get platform => 'android';

  @override
  String get name => id;

  /// The running emulator [want] (a serial), else the first one adb lists.
  static Future<AndroidEmulator> pick(String? want) async {
    final adb = adbPath();
    final r = await _run(adb, ['devices']);
    final serials = [
      for (final line in '${r.stdout}'.split('\n').skip(1))
        if (line.trim().endsWith('device')) line.split(RegExp(r'\s+')).first,
    ];
    if (serials.isEmpty) {
      throw const CliError(
        'No Android emulator is running. Start one first: '
        '`emulator -avd <name>` (or from Android Studio), then record again.',
      );
    }
    final id = want ?? serials.first;
    if (!serials.contains(id)) {
      throw CliError('No running emulator "$id": ${serials.join(', ')}');
    }
    return AndroidEmulator._(id, adb);
  }

  Future<ProcessResult> _shell(List<String> args, {bool check = true}) =>
      _run(_adb, ['-s', id, 'shell', ...args], check: check);

  Future<void> _demo(Map<String, String> extras) => _shell([
    'am',
    'broadcast',
    '-a',
    'com.android.systemui.demo',
    for (final MapEntry(:key, :value) in extras.entries) ...['-e', key, value],
  ]);

  @override
  Future<void> cleanStatusBar() async {
    await _shell(['settings', 'put', 'global', 'sysui_demo_allowed', '1']);
    await _demo({'command': 'enter'});
    await _demo({'command': 'clock', 'hhmm': '0941'});
    await _demo({'command': 'battery', 'level': '100', 'plugged': 'false'});
    await _demo({'command': 'network', 'wifi': 'show', 'level': '4'});
    await _demo({
      'command': 'network',
      'mobile': 'show',
      'level': '4',
      'datatype': 'none',
    });
    await _demo({'command': 'notifications', 'visible': 'false'});
  }

  @override
  Future<void> install(String path) =>
      _run(_adb, ['-s', id, 'install', '-r', path]);

  @override
  Future<ClipRecording> record(String path) async {
    const remote = '/sdcard/blaqreel-clip.mp4';
    final p = await Process.start(_adb, [
      '-s',
      id,
      'shell',
      'screenrecord',
      '--bit-rate',
      '12000000',
      remote,
    ]);
    // screenrecord starts within a moment and prints nothing.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final at = DateTime.now().subtract(const Duration(milliseconds: 300));
    return ClipRecording(at, () async {
      await _shell(['pkill', '-INT', 'screenrecord'], check: false);
      await p.exitCode.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          p.kill();
          return -1;
        },
      );
      // The file is finished a moment after screenrecord exits.
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await _run(_adb, ['-s', id, 'pull', remote, path]);
      await _shell(['rm', remote], check: false);
    });
  }

  @override
  Future<void> restore() async {
    await _demo({'command': 'exit'});
  }
}

/// The appId a Maestro flow names.
String? flowAppId(String flow) => RegExp(
  r'^appId:\s*"?([^"\s#]+)"?',
  multiLine: true,
).firstMatch(flow)?.group(1);

/// When the flow's clip starts and ends, from Maestro's debug output in
/// [dir] (`commands-*.json` and `maestro.log`), on the wall clock.
///
/// It starts with the step labelled [clipStartLabel] (else the first after
/// `launchApp` and other setup): at the moment its log says it acted (a tap,
/// typing, a swipe), since a step first waits for its element and the
/// screen to settle; else as the step began. It ends as the last step
/// ended. Null when Maestro left nothing.
({DateTime start, DateTime end})? flowSpan(String dir) {
  final d = Directory(dir);
  if (!d.existsSync()) return null;
  final files = d
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.uri.pathSegments.last.startsWith('commands'))
      .where((f) => f.path.endsWith('.json'))
      .toList();
  if (files.isEmpty) return null;
  final steps = <({String kind, String? label, int at, int took})>[];
  for (final f in files) {
    final json = jsonDecode(f.readAsStringSync());
    if (json is! List) continue;
    for (final c in json) {
      if (c is! Map) continue;
      final command = (c['command'] as Map?)?.cast<String, Object?>() ?? {};
      final meta = (c['metadata'] as Map?)?.cast<String, Object?>() ?? {};
      final at = meta['timestamp'];
      if (at is! num) continue;
      final kind = command.keys.firstOrNull ?? '';
      final body = command[kind];
      steps.add((
        kind: kind,
        label: body is Map ? body['label'] as String? : null,
        at: at.toInt(),
        took: (meta['duration'] as num?)?.toInt() ?? 0,
      ));
    }
  }
  if (steps.isEmpty) return null;
  steps.sort((a, b) => a.at.compareTo(b.at));
  const setup = {
    'launchAppCommand',
    'applyConfigurationCommand',
    'defineVariablesCommand',
    'clearStateCommand',
    'stopAppCommand',
    'setPermissionsCommand',
    'openLinkCommand',
  };
  final labelled = steps.where((s) => s.label == clipStartLabel).firstOrNull;
  final launched = steps.lastIndexWhere((s) => setup.contains(s.kind));
  final first =
      labelled ??
      (launched + 1 < steps.length ? steps[launched + 1] : steps.first);
  final last = steps.reduce((a, b) => a.at + a.took >= b.at + b.took ? a : b);
  DateTime t(int ms) => DateTime.fromMillisecondsSinceEpoch(ms);
  final log = File('$dir/maestro.log');
  final acted = log.existsSync()
      ? firstAction(log.readAsStringSync(), after: t(first.at))
      : null;
  return (start: acted ?? t(first.at), end: t(last.at + last.took));
}

/// The first moment in Maestro's [log] at or after [after] that it acted
/// on the app: a line from `maestro.Maestro.<step>` other than launching,
/// waiting and reading the device. Log lines carry the time of day only;
/// the day is [after]'s.
DateTime? firstAction(String log, {required DateTime after}) {
  const quiet = {
    'cachedDeviceInfo',
    'deviceInfo',
    'launchApp',
    'stopApp',
    'clearAppState',
    'setPermissions',
    'waitForAnimationToEnd',
    'waitForAppToSettle',
    'viewHierarchy',
    'takeScreenshot',
  };
  final line = RegExp(
    r'^(\d\d):(\d\d):(\d\d)\.(\d{3}) \[\s*\w+\] maestro\.Maestro\.([A-Za-z]+)',
    multiLine: true,
  );
  for (final m in line.allMatches(log)) {
    if (quiet.contains(m.group(5))) continue;
    var at = DateTime(
      after.year,
      after.month,
      after.day,
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
      int.parse(m.group(4)!),
    );
    // A log that runs past midnight.
    if (at.isBefore(after.subtract(const Duration(hours: 12)))) {
      at = at.add(const Duration(days: 1));
    }
    if (!at.isBefore(after.subtract(const Duration(milliseconds: 50)))) {
      return at;
    }
  }
  return null;
}

/// The length of the video at [path] and its frame size, from FFmpeg's
/// report of it.
Future<({double length, List<int> size})> probeVideo(
  String ffmpeg,
  String path,
) async {
  final r = await Process.run(ffmpeg, ['-hide_banner', '-i', path]);
  final log = '${r.stderr}';
  final d = RegExp(r'Duration: (\d+):(\d+):([\d.]+)').firstMatch(log);
  final s = RegExp(r'Video: .*?(\d{2,5})x(\d{2,5})').firstMatch(log);
  if (d == null) throw CliError('FFmpeg could not read $path');
  return (
    length:
        int.parse(d.group(1)!) * 3600 +
        int.parse(d.group(2)!) * 60 +
        double.parse(d.group(3)!),
    size: s == null
        ? const <int>[]
        : [int.parse(s.group(1)!), int.parse(s.group(2)!)],
  );
}

/// How FFmpeg reads a simulator's recording: by its frames' presentation
/// times alone. Its decode times are out of step (negative, and jumping
/// back after a long still), and FFmpeg would otherwise move later frames
/// back by the jump.
const _readRaw = ['-fflags', '+igndts'];

/// The filter that makes a recording steady: [clipFps] frames a second,
/// its last frame held for [pad] seconds more. A simulator writes a frame
/// only when the screen changes, so a recording that ends on a still
/// screen stops at its last change; [pad] puts back the time to when it
/// was stopped.
String steadyFilter(double pad) =>
    'fps=$clipFps'
    '${pad > 0.02 ? ',tpad=stop_mode=clone:stop_duration=${pad.toStringAsFixed(3)}' : ''}';

/// Where nothing moves in the video at [path] of [length] seconds (its
/// last frame held [pad] seconds more): FFmpeg's `freezedetect` (noise
/// -60 dB, at least [minimum] seconds).
Future<List<Still>> detectStills(
  String ffmpeg,
  String path,
  double length, {
  double pad = 0,
  double minimum = 0.3,
}) async {
  final r = await Process.run(ffmpeg, [
    '-hide_banner',
    '-nostats',
    ..._readRaw,
    '-i',
    path,
    '-vf',
    '${steadyFilter(pad)},freezedetect=n=-60dB:d=$minimum',
    '-map',
    '0:v',
    '-f',
    'null',
    '-',
  ]);
  if (r.exitCode != 0) throw CliError('FFmpeg could not read $path');
  return parseFreezes('${r.stderr}', length);
}

/// Cuts [raw] to [trim], at [clipFps], into [video] (H.264), and its frames
/// (JPEG, at most [clipFrameHeight] tall) into [frames]. Returns how many
/// frames there are.
Future<int> cutClip(
  String ffmpeg,
  String raw, {
  required ({double from, double to}) trim,
  required String video,
  required String frames,
  double pad = 0,
}) async {
  await _run(ffmpeg, [
    '-hide_banner',
    '-y',
    ..._readRaw,
    '-i',
    raw,
    '-ss',
    '${trim.from}',
    '-to',
    '${trim.to}',
    '-vf',
    '${steadyFilter(pad)},format=yuv420p',
    '-an',
    '-c:v',
    'libx264',
    '-crf',
    '16',
    '-preset',
    'medium',
    '-movflags',
    '+faststart',
    video,
  ]);
  final dir = Directory(frames);
  if (dir.existsSync()) dir.deleteSync(recursive: true);
  dir.createSync(recursive: true);
  // The device's own status bar (its clock, island or notch, icons) is
  // filled with the app's background from just under it, so the reel's
  // drawn bar is the only one: the same time and no island on a phone
  // drawn without one.
  final band = await statusBand(ffmpeg, video);
  final size = "scale=-2:'min($clipFrameHeight,ih)'";
  final slice = math.max(2, (band * 0.06).round());
  await _run(ffmpeg, [
    '-hide_banner',
    '-y',
    '-i',
    video,
    if (band > 0) ...[
      '-filter_complex',
      '[0:v]split[a][b];'
          '[b]crop=iw:$slice:0:$band,scale=iw:$band,setsar=1[top];'
          '[a][top]overlay=0:0,$size',
    ] else ...[
      '-vf',
      size,
    ],
    '-q:v',
    '3',
    '$frames/frame-%04d.jpg',
  ]);
  return dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.jpg'))
      .length;
}

/// How many rows of [video] the device's own status bar takes: from the
/// top, past the time, the island or notch and the icons, to halfway down
/// the plain strip under them. Read from the first frame's top seventh; 0
/// when nothing there looks like a bar (a recording that starts below it,
/// or a screen dark all the way up).
Future<int> statusBand(String ffmpeg, String video) async {
  const w = 160;
  final r = await Process.run(ffmpeg, [
    '-hide_banner',
    '-v',
    'error',
    '-i',
    video,
    '-frames:v',
    '1',
    '-vf',
    'crop=iw:ih/7:0:0,scale=$w:ih,format=gray',
    '-f',
    'rawvideo',
    '-',
  ], stdoutEncoding: null);
  if (r.exitCode != 0) return 0;
  final bytes = r.stdout as List<int>;
  final rows = bytes.length ~/ w;
  if (rows < 8) return 0;
  // How much of each row stands out from its own middle grey.
  final busy = [
    for (var y = 0; y < rows; y++)
      () {
        final row = bytes.sublist(y * w, y * w + w)..sort();
        final mid = row[w ~/ 2];
        return row.where((v) => (v - mid).abs() > 24).length / w;
      }(),
  ];
  bool quiet(int y) => busy[y] < 0.01;
  // The bar's marks start right at the top (within 3% of the frame, a
  // fifth of the rows read), so a header lower down is never taken for one…
  final start = [
    for (var y = 0; y < rows * 0.21; y++) y,
  ].firstWhere((y) => !quiet(y), orElse: () => -1);
  if (start < 0) return 0;
  // …and end where four quiet rows follow.
  var end = start;
  while (end < rows - 4 &&
      !(quiet(end) && quiet(end + 1) && quiet(end + 2) && quiet(end + 3))) {
    end++;
  }
  if (end >= rows - 4) return 0;
  // The app starts after the quiet strip, or below the seventh read.
  var next = end;
  while (next < rows && quiet(next)) {
    next++;
  }
  return (end + (next - end) / 2).round();
}

/// What a recording left.
typedef ClipResult = ({String dir, ClipManifest manifest, bool cached});

/// Turns the raw recording [raw] into clip [name]'s folder: the stills
/// found, the dead time cut ([flowStart] and [flowEnd] on the recording's
/// clock, null for none), the video, the frames and `clip.json`. [stopped]
/// is how long the recording ran on the wall clock, when known: a
/// recording that stops short of it ended on a still screen, held to it.
Future<ClipManifest> finishClip(
  Project project,
  String name,
  String raw, {
  required String key,
  required String source,
  required String input,
  required String? app,
  required String platform,
  required String device,
  double? flowStart,
  double? flowEnd,
  double? stopped,
  bool trim = true,
}) async {
  final ffmpeg = project.ffmpeg;
  final dir = clipDir(project.out, name);
  final probe = await probeVideo(ffmpeg, raw);
  final pad = stopped == null || stopped <= probe.length
      ? 0.0
      : stopped - probe.length;
  final length = probe.length + pad;
  final cut = !trim
      ? (from: 0.0, to: length)
      : clipTrim(
          length: length,
          flowStart: flowStart,
          flowEnd: flowEnd,
          still: await detectStills(ffmpeg, raw, length, pad: pad),
        );
  // Frames of an older recording go: their folder is named by its key.
  for (final old in Directory(dir).listSync().whereType<Directory>()) {
    if (old.uri.pathSegments
        .where((s) => s.isNotEmpty)
        .last
        .startsWith('frames-')) {
      old.deleteSync(recursive: true);
    }
  }
  final count = await cutClip(
    ffmpeg,
    raw,
    trim: cut,
    video: clipVideo(project.out, name),
    frames: clipFramesDir(project.out, name, key),
    pad: pad,
  );
  final size = (await probeVideo(ffmpeg, clipVideo(project.out, name))).size;
  final m = ClipManifest(
    key: key,
    source: source,
    input: input,
    app: app,
    platform: platform,
    device: device,
    fps: clipFps,
    frames: count,
    size: size,
    trim: cut,
    recorded: DateTime.now().toUtc().toIso8601String(),
    flow: flowStart == null || flowEnd == null
        ? null
        : (start: flowStart, end: flowEnd),
  );
  m.write(dir);
  return m;
}

/// Records clip [name]: its flow run on a simulator ([platform] `ios`) or
/// the running emulator (`android`), as described in the library's doc.
/// [app] is a build to install (`.app` or `.apk`) or the app's id; null
/// takes reel.yaml's `clips.<platform>.app`, else the app must be
/// installed. With [byHand], no flow runs: the screen is recorded until
/// [waitForHand] returns, kept as `app_reels/clips/<name>.mp4` and
/// imported ([importClip]), for `{"clip": {"file": …}}`. [keepRaw] keeps the whole recording beside the
/// clip as `raw.mp4`.
Future<ClipResult> recordClip(
  Project project,
  String name, {
  String? platform,
  String? app,
  String? device,
  bool force = false,
  bool byHand = false,
  bool keepRaw = false,
  Future<void> Function()? waitForHand,
  void Function(String line)? log,
}) async {
  final void Function(String) say = log ?? stdout.writeln;
  final root = project.root.path;
  final settings = clipSettings(root);
  final os = platform ?? '${settings['device'] ?? 'ios'}';
  if (!clipPlatforms.contains(os)) {
    throw CliError('--device: ios or android, not "$os"');
  }
  final own = clipSettings(root, os);
  final flowFile = File(clipFlowPath(project.reels, name));
  if (!byHand && !flowFile.existsSync()) {
    throw CliError(
      'No flow app_reels/clips/$name.yaml. Start one from the script: '
      '`dart run blaq_reel clip new $name --from <reel> --line <n>`',
    );
  }
  // What to install: a build (a path), or nothing (an id, or none).
  final named = app ?? own['app'] as String?;
  String? build;
  if (named != null &&
      (named.endsWith('.app') ||
          named.endsWith('.apk') ||
          named.contains('/'))) {
    build = named.startsWith('/') ? named : '$root/$named';
    if (FileSystemEntity.typeSync(build) == FileSystemEntityType.notFound) {
      throw CliError(
        'No build at $named. Build it first '
        '(${os == 'ios' ? '`flutter build ios --simulator --debug`' : '`flutter build apk --debug`'}).',
      );
    }
  }
  final flow = byHand ? '' : flowFile.readAsStringSync();
  final appId = flowAppId(flow);
  if (!byHand && (appId == null || appId == 'com.example.app')) {
    throw CliError(
      'app_reels/clips/$name.yaml names no app: set its appId to the '
      'app\'s bundle id (iOS) or package (Android).',
    );
  }
  if (named != null && build == null && appId != null && named != appId) {
    say('  note: the flow launches $appId, not $named');
  }
  final buildKey = build == null ? null : appBuildKey(build);
  final want =
      device ?? own['simulator'] as String? ?? own['emulator'] as String?;
  final dir = clipDir(project.out, name);
  final input = byHand ? 'by hand' : hashFile(flowFile);
  // The cache: the same flow, build and device need no new recording.
  final was = ClipManifest.read(dir);
  if (!force && !byHand && was != null && was.platform == os) {
    final key = clipKey(
      source: input,
      app: buildKey,
      platform: os,
      device: want ?? was.device,
    );
    if (was.key == key && clipStale(dir, input: input, app: buildKey) == null) {
      say(
        '  ✓ $name is up to date (${was.length.toStringAsFixed(1)} s, ${was.device}); --force records it again',
      );
      return (dir: dir, manifest: was, cached: true);
    }
  }

  final ClipDevice target = os == 'ios'
      ? await IosSimulator.pick(want)
      : await AndroidEmulator.pick(want);
  Directory(dir).createSync(recursive: true);
  final raw = '$dir/raw.mp4';
  final debug = Directory('$dir/maestro');
  ({DateTime start, DateTime end})? span;
  late ClipRecording recording;
  late DateTime stoppedAt;
  try {
    if (build != null) {
      say('  installing ${build.split('/').last}…');
      await target.install(build);
    }
    await target.cleanStatusBar();
    say('  recording ${target.name}…');
    recording = await target.record(raw);
    try {
      if (byHand) {
        await (waitForHand ?? _waitForEnter)();
      } else {
        if (debug.existsSync()) debug.deleteSync(recursive: true);
        say('  running the flow…');
        final r = await Process.run(
          maestroPath(),
          [
            'test',
            '--udid',
            target.id,
            '--no-ansi',
            '--debug-output',
            debug.path,
            '--flatten-debug-output',
            flowFile.path,
          ],
          environment: const {
            'MAESTRO_CLI_NO_ANALYTICS': '1',
            'MAESTRO_CLI_ANALYSIS_NOTIFICATION_DISABLED': 'true',
          },
        );
        if (r.exitCode != 0) {
          final out = '${r.stdout}\n${r.stderr}'.trim().split('\n');
          throw CliError(
            'The flow app_reels/clips/$name.yaml failed on ${target.name}:\n'
            '${out.skip(out.length > 12 ? out.length - 12 : 0).join('\n')}',
          );
        }
        span = flowSpan(debug.path);
        // Time for the last step to finish moving on screen.
        await Future<void>.delayed(afterFlow);
      }
    } finally {
      stoppedAt = DateTime.now();
      await recording.stop();
    }
  } finally {
    await target.restore();
  }
  double? since(DateTime? t) =>
      t == null ? null : t.difference(recording.started).inMicroseconds / 1e6;
  say('  cutting it…');
  if (byHand) {
    // Kept as a recording made by hand: `{"clip": {"file": …}}` plays it.
    final file = 'app_reels/clips/$name.mp4';
    final kept = File('${project.root.path}/$file');
    kept.parent.createSync(recursive: true);
    if (kept.existsSync()) kept.deleteSync();
    File(raw).renameSync(kept.path);
    return importClip(project, file, stopped: since(stoppedAt));
  }
  final key = clipKey(
    source: input,
    app: buildKey,
    platform: os,
    device: target.name,
  );
  final m = await finishClip(
    project,
    name,
    raw,
    key: key,
    source: byHand ? 'file' : 'flow',
    input: input,
    app: buildKey,
    platform: os,
    device: target.name,
    flowStart: since(span?.start),
    flowEnd: since(span?.end),
    stopped: since(stoppedAt),
  );
  if (!keepRaw) File(raw).deleteSync();
  return (dir: dir, manifest: m, cached: false);
}

Future<void> _waitForEnter() async {
  stdout.writeln('  Do it on the simulator now; press Enter to stop.');
  await stdin.transform(utf8.decoder).transform(const LineSplitter()).first;
}

/// Imports a recording made by hand at [file] (relative to the app) as the
/// clip `{"clip": {"file": "<file>"}}` plays: the still time at both ends
/// cut (unless [trim] is off), frames and `clip.json` written.
Future<ClipResult> importClip(
  Project project,
  String file, {
  bool trim = true,
  double? stopped,
}) async {
  final path = file.startsWith('/') ? file : '${project.root.path}/$file';
  if (!File(path).existsSync()) throw CliError('No video at $file');
  final name = clipNameOfFile(file);
  final input = hashFile(File(path));
  final dir = clipDir(project.out, name);
  Directory(dir).createSync(recursive: true);
  final key = clipKey(
    source: input,
    app: null,
    platform: 'file',
    device: 'by hand',
  );
  final m = await finishClip(
    project,
    name,
    path,
    key: key,
    source: 'file',
    input: input,
    app: null,
    platform: 'file',
    device: 'by hand',
    trim: trim,
    stopped: stopped,
  );
  return (dir: dir, manifest: m, cached: false);
}

/// The project's clips: each flow in `app_reels/clips/` and each clip
/// imported by hand, with its state (`recorded`, or why not), length,
/// device and the command that makes it.
List<Map<String, Object?>> clipList(Project project) {
  final root = project.root.path;
  final names = <String>{};
  final flows = Directory('${project.reels}/clips');
  if (flows.existsSync()) {
    for (final f in flows.listSync().whereType<File>()) {
      if (f.path.endsWith('.yaml')) {
        names.add(clipNameOfFile(f.path));
      }
    }
  }
  final out = Directory('${project.out}/clips');
  final imported = <String>{};
  if (out.existsSync()) {
    for (final d in out.listSync().whereType<Directory>()) {
      final n = d.uri.pathSegments.where((s) => s.isNotEmpty).last;
      if (ClipManifest.read(d.path)?.source == 'file') imported.add(n);
    }
  }
  final device = '${clipSettings(root)['device'] ?? 'ios'}';
  return [
    for (final n in [...names, ...imported.difference(names)]..sort())
      () {
        final m = ClipManifest.read(clipDir(project.out, n));
        final byHand = imported.contains(n) && !names.contains(n);
        final settings = <String, Object?>{'flow': n};
        String state;
        String command;
        if (byHand) {
          state = 'recorded';
          command = 'dart run blaq_reel clip import <file>';
        } else {
          command = clipCommand(
            settings,
            platform: m == null || m.platform == 'file' ? device : m.platform,
          );
          try {
            findClip(root: root, out: project.out, settings: settings);
            state = 'recorded';
          } on ClipError catch (e) {
            final why = RegExp(r'cannot play: (.*?)\. ').firstMatch(e.message);
            state = why?.group(1) ?? e.message;
          }
        }
        final video = clipVideo(project.out, n);
        return {
          'name': n,
          'source': byHand ? 'file' : 'flow',
          if (!byHand) 'flow': 'app_reels/clips/$n.yaml',
          'state': state,
          'recorded': state == 'recorded',
          'command': command,
          if (m != null) ...{
            'length': double.parse(m.length.toStringAsFixed(2)),
            'device': m.device,
            'platform': m.platform,
            'size': m.size,
            'when': m.recorded,
          },
          if (File(video).existsSync())
            'video': video.substring(project.out.length + 1),
        };
      }(),
  ];
}

/// `blaq_reel clip`: device clips, recorded from flows.
class ClipCommand extends Command<int> {
  @override
  String get category => jsonCategory;

  /// The command.
  ClipCommand() {
    addSubcommand(_ClipNew());
    addSubcommand(_ClipRecord());
    addSubcommand(_ClipImport());
    addSubcommand(_ClipList());
  }

  @override
  String get name => 'clip';

  @override
  String get description =>
      'Device clips: the real app recorded on a simulator, for what widgets '
      'can\'t draw.';
}

class _ClipNew extends Command<int> {
  _ClipNew() {
    argParser
      ..addOption('from', help: 'The reel whose script it follows.')
      ..addOption('line', help: 'The line, counted from 1.')
      ..addOption(
        'app-id',
        help:
            'The app\'s bundle id or package; reel.yaml\'s clips.id, else '
            'read from the iOS build it names.',
      )
      ..addFlag('force', negatable: false, help: 'Overwrite the flow.');
  }

  @override
  String get name => 'new';

  @override
  String get description =>
      'Start app_reels/clips/<name>.yaml, a Maestro flow, from a line of '
      'the script.';

  @override
  String get invocation => 'blaq_reel clip new <name> --from <reel> --line <n>';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name the clip.', usage);
    final reel = r['from'] as String?;
    final line = int.tryParse('${r['line']}');
    if (reel == null || line == null || line < 1) {
      throw UsageException('--from <reel> and --line <n> (from 1)', usage);
    }
    final project = Project.find();
    final name = r.rest.first;
    final file = File(clipFlowPath(project.reels, name));
    if (file.existsSync() && !(r['force'] as bool)) {
      throw CliError('${file.path} is already there (--force replaces it).');
    }
    final specFile = File('${project.reels}/specs/$reel.json');
    if (!specFile.existsSync()) {
      throw CliError('No reel app_reels/specs/$reel.json');
    }
    final spec = (jsonDecode(specFile.readAsStringSync()) as Map)
        .cast<String, Object?>();
    final String flow;
    try {
      flow = clipFlow(
        spec,
        line - 1,
        name: name,
        appId: r['app-id'] as String? ?? await guessAppId(project),
        reel: reel,
      );
    } on RangeError catch (e) {
      throw CliError('--line: ${e.message} (${e.start}–${e.end})');
    } on FormatException catch (e) {
      throw CliError('$reel: ${e.message}');
    }
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(flow);
    stdout
      ..writeln('  ✓ ${file.path}')
      ..writeln(
        'Fill in its TODOs, then `dart run blaq_reel clip record $name`.',
      );
    return 0;
  }
}

/// The app's id: reel.yaml's `clips.id`, else the bundle id of the iOS
/// build it names, else null.
Future<String?> guessAppId(Project project) async {
  final all = clipSettings(project.root.path);
  if (all['id'] is String) return all['id']! as String;
  final ios = clipSettings(project.root.path, 'ios')['app'];
  if (ios is String && Platform.isMacOS) {
    final plist =
        '${ios.startsWith('/') ? ios : '${project.root.path}/$ios'}/Info.plist';
    if (File(plist).existsSync()) {
      final r = await Process.run('plutil', [
        '-extract',
        'CFBundleIdentifier',
        'raw',
        plist,
      ]);
      if (r.exitCode == 0) return '${r.stdout}'.trim();
    }
  }
  return null;
}

class _ClipRecord extends Command<int> {
  _ClipRecord() {
    argParser
      ..addOption(
        'device',
        abbr: 'd',
        allowed: clipPlatforms,
        help:
            'ios (a simulator) or android (the running emulator); '
            'reel.yaml\'s clips.device, else ios.',
      )
      ..addOption(
        'app',
        help:
            'A build to install first (.app or .apk), or the app\'s id; '
            'reel.yaml\'s clips.<device>.app by default.',
      )
      ..addOption(
        'on',
        help: 'Which simulator (name or UDID) or emulator (serial).',
      )
      ..addFlag(
        'by-hand',
        negatable: false,
        help:
            'Run no flow: record until Enter is pressed (drive the app '
            'yourself, or with Patrol).',
      )
      ..addFlag('force', negatable: false, help: 'Record even if up to date.')
      ..addFlag(
        'keep-raw',
        negatable: false,
        help: 'Keep the whole recording beside the clip, as raw.mp4.',
      )
      ..addFlag('open', negatable: false, help: 'Open the clip.');
  }

  @override
  String get name => 'record';

  @override
  String get description =>
      'Record app_reels/clips/<name>.yaml on a simulator or emulator.';

  @override
  String get invocation =>
      'blaq_reel clip record <name> [--device ios|android] [--app <build>]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name the clip.', usage);
    final project = Project.find();
    final name = r.rest.first;
    stdout.writeln('Recording clip $name…');
    final result = await recordClip(
      project,
      name,
      platform: r['device'] as String?,
      app: r['app'] as String?,
      device: r['on'] as String?,
      force: r['force'] as bool,
      byHand: r['by-hand'] as bool,
      keepRaw: r['keep-raw'] as bool,
    );
    final m = result.manifest;
    final video = clipVideo(project.out, name);
    if (!result.cached) {
      stdout
        ..writeln(
          '  ✓ $video  (${m.length.toStringAsFixed(1)} s, '
          '${m.size.join('×')}, ${m.frames} frames, '
          'cut ${m.trim.from}–${m.trim.to} s of the recording)',
        )
        ..writeln('    ${fileLink(video)}');
    }
    stdout.writeln('Place it on a word: "do": {"<anchor>": {"clip": "$name"}}');
    if (r['open'] as bool) await openFile(video);
    return 0;
  }
}

class _ClipImport extends Command<int> {
  _ClipImport() {
    argParser.addFlag(
      'trim',
      defaultsTo: true,
      help: 'Cut the still time at both ends.',
    );
  }

  @override
  String get name => 'import';

  @override
  String get description =>
      'Make a clip of a video recorded by hand, for {"clip": {"file": …}}.';

  @override
  String get invocation => 'blaq_reel clip import <video>';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name the video.', usage);
    final project = Project.find();
    final file = r.rest.first;
    final result = await importClip(project, file, trim: r['trim'] as bool);
    final m = result.manifest;
    stdout
      ..writeln(
        '  ✓ ${clipVideo(project.out, clipNameOfFile(file))}  '
        '(${m.length.toStringAsFixed(1)} s, ${m.frames} frames)',
      )
      ..writeln('Place it on a word: {"clip": {"file": "$file"}}');
    return 0;
  }
}

class _ClipList extends Command<int> {
  @override
  String get name => 'list';

  @override
  String get description => 'The clips, and whether each is recorded.';

  @override
  Future<int> run() async {
    final project = Project.find();
    final list = clipList(project);
    if (list.isEmpty) {
      stdout.writeln(
        'No clips yet: `dart run blaq_reel clip new <name> --from <reel> '
        '--line <n>`.',
      );
    }
    for (final c in list) {
      stdout.writeln(
        '${c['name']}  ${c['state']}'
        '${c['length'] == null ? '' : '  ${c['length']} s  ${c['device']}'}'
        '${c['recorded'] == true ? '' : '\n    ${c['command']}'}',
      );
    }
    return 0;
  }
}

/// The studio's clip endpoints: `GET /api/clips` (the clips and the jobs
/// under way) and `POST /api/clips/record {name, device}`, which runs
/// `clip record` as a job.
class ClipStudio {
  /// The app.
  final Project project;

  /// Records a clip: [recordClip], or a stand-in in tests.
  final Future<ClipResult> Function(
    Project project,
    String name, {
    String? platform,
    void Function(String line)? log,
  })
  record;

  /// The endpoints for [project].
  ClipStudio(this.project, {this.record = _record});

  static Future<ClipResult> _record(
    Project project,
    String name, {
    String? platform,
    void Function(String line)? log,
  }) => recordClip(project, name, platform: platform, log: log);

  final _jobs = <String, Map<String, Object?>>{};

  /// Answers [req] if it is one of these endpoints; false if it is not.
  Future<bool> handle(HttpRequest req) async {
    final path = req.uri.path;
    Future<void> send(Object? body, [int code = 200]) async {
      req.response
        ..statusCode = code
        ..headers.contentType = ContentType.json
        ..write(jsonEncode(body));
      await req.response.close();
    }

    if (path == '/api/clips' && req.method == 'GET') {
      await send({'clips': clipList(project), 'jobs': _jobs});
      return true;
    }
    if (path == '/api/clips/record' && req.method == 'POST') {
      final body = jsonDecode(await utf8.decodeStream(req));
      final name = body is Map ? body['name'] : null;
      if (name is! String || name.isEmpty || name.contains('/')) {
        await send({'error': 'Which clip?'}, 400);
        return true;
      }
      if (_jobs.values.any((j) => j['state'] == 'recording')) {
        await send({'error': 'A clip is already recording'}, 409);
        return true;
      }
      final job = <String, Object?>{'state': 'recording', 'log': 'starting'};
      _jobs[name] = job;
      unawaited(() async {
        try {
          await record(
            project,
            name,
            platform: (body as Map)['device'] as String?,
            log: (line) => job['log'] = line.trim(),
          );
          job['state'] = 'done';
        } on Object catch (e) {
          job
            ..['state'] = 'failed'
            ..['error'] = '$e';
        }
      }());
      await send({'ok': true});
      return true;
    }
    return false;
  }
}
