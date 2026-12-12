// `blaq_reel setup`: check first, then ask. Before anything installs it
// reads what this machine has (doctor's checks), says how a film will draw
// here (on the GPU or the CPU, and roughly how long a frame takes), lists
// only what is missing with its download and disk sizes, estimates the wait
// from a short speed check, and asks once. Nothing installs without a yes.
//
// The plan itself ([setupPlan]) is pure: built from the checks and a few
// facts about the machine ([SetupFacts]), so every platform's plan can be
// tested on any of them.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:args/command_runner.dart';

import 'brief.dart';
import 'categories.dart';
import 'doctor.dart';
import 'hero.dart' show findChrome;
import 'lane_choice.dart';
import 'project.dart';
import 'voice/voice.dart';
import 'web_scan.dart';

/// How a missing thing is installed: one command, and what it asks of the
/// person while it runs.
class InstallStep {
  /// A step.
  const InstallStep(this.command, {this.password = false, this.window = false});

  /// The program and its arguments.
  final List<String> command;

  /// Whether it asks for the person's password (`sudo`): run only from a
  /// terminal they are at, never from an agent's.
  final bool password;

  /// Whether it opens a window the person finishes (Apple's installer for
  /// the command line tools): started here, finished there.
  final bool window;

  /// The command as typed.
  String get line => command.join(' ');

  /// As JSON.
  Map<String, Object?> toJson() => {
    'command': line,
    'password': password,
    'window': window,
  };
}

/// Something a film needs that this machine lacks, with what it costs.
class SetupItem {
  /// An item.
  const SetupItem({
    required this.id,
    required this.name,
    required this.why,
    this.downloadMb,
    this.diskMb,
    this.upTo = false,
    this.install,
    this.manual,
  });

  /// A stable id, for agents: `ffmpeg`, `command-line-tools`, …
  final String id;

  /// What it is.
  final String name;

  /// What BlaqReel uses it for.
  final String why;

  /// Roughly what it downloads, in MB; null when not known.
  final int? downloadMb;

  /// Roughly what it takes on disk, in MB; null when not known.
  final int? diskMb;

  /// Whether the sizes are the most it takes: less when some of what it
  /// brings along is there already (a package manager's dependencies).
  final bool upTo;

  /// How BlaqReel installs it; null when the person does.
  final InstallStep? install;

  /// What the person does when BlaqReel cannot install it.
  final String? manual;

  /// As JSON.
  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'why': why,
    'downloadMb': ?downloadMb,
    'diskMb': ?diskMb,
    'upTo': upTo,
    if (install != null) 'install': install!.toJson(),
    'manual': ?manual,
  };
}

/// Sizes measured on 1 December 2026, each against the installer the item
/// uses. A package manager's figure is the most it takes: on a machine that
/// has some of the dependencies, less.
///
/// - Command Line Tools 26: 852 MB in Apple's software update catalog;
///   1.87 GB installed on a Mac.
/// - FFmpeg 9.1 from Homebrew on Apple silicon: its bottle and its 13
///   dependencies' bottles, 47 MB; 152 MB in the Cellar.
/// - FFmpeg from apt on a bare Debian 12: 162 MB to get, 546 MB after.
/// - FFmpeg Essentials 9.0.2 from winget (Gyan.FFmpeg.Essentials): a
///   110 MB zip, 314 MB unpacked, with libx264 and every filter BlaqReel
///   uses.
/// - fonts-roboto from apt: 2.4 MB to get, 6.4 MB after.
/// - Flutter's engine artifacts for one desktop (the headless runner and
///   the shader compiler): a 29 to 31 MB zip, 78 MB unpacked.
/// - Flutter 3.47.2 for macOS: a 2,260 MB archive (2,259,806,751 bytes for
///   Apple silicon); 3.9 GB with its caches.
/// - Kokoro, the free voice (`voice setup`): about 170 MB.
const setupSizes = (
  commandLineTools: (download: 852, disk: 1870),
  ffmpegBrew: (download: 47, disk: 152),
  ffmpegApt: (download: 162, disk: 546),
  ffmpegWinget: (download: 110, disk: 314),
  fontsApt: (download: 3, disk: 7),
  engine: (download: 31, disk: 78),
  flutter: (download: 2260, disk: 3900),
  kokoro: (download: 170, disk: 170),
);

/// What a frame took on machines we measured, for an estimate before this
/// one has rendered anything: Khumio's launch film, 996 frames at 1080 by
/// 1920 and its 498-frame draft at 540 by 960.
///
/// - The GPU: an Apple silicon Mac in the headless runner on Metal, 24.2 s
///   for the 996 frames (24 ms a frame); the draft 16 to 22 s (32 to 44 ms:
///   a draft frame settles as much as a full one).
/// - The CPU: the runner's built-in software GPU in a Debian container with
///   10 cores, 765 s for the 996 frames (0.77 s) and 137 s for the draft
///   (0.27 s). On a machine with fewer cores, slower in proportion.
const frameTimes = (
  gpuFullMs: 25.0,
  gpuDraftMs: 40.0,
  cpuFullMs: 770.0,
  cpuDraftMs: 270.0,
  cpuCores: 10,
);

/// A render this app made on this machine: what its frames took.
class LastRender {
  /// A render.
  const LastRender({
    required this.film,
    required this.msPerFrame,
    required this.width,
    required this.height,
    required this.when,
  });

  /// The film's name.
  final String film;

  /// Wall-clock time a frame took, drawing and encoding.
  final double msPerFrame;

  /// Its size.
  final int width, height;

  /// When it finished.
  final DateTime when;

  /// Whether it was a draft (half size or smaller).
  bool get draft => width * height <= 540 * 960;

  /// The newest render report under [out] (`app_reels/out/render/*/`), or
  /// null.
  static LastRender? find(String out) {
    final dir = Directory('$out/render');
    if (!dir.existsSync()) return null;
    File? newest;
    for (final e in dir.listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.report.json')) continue;
      if (newest == null ||
          e.lastModifiedSync().isAfter(newest.lastModifiedSync())) {
        newest = e;
      }
    }
    if (newest == null) return null;
    try {
      final j = jsonDecode(newest.readAsStringSync()) as Map<String, Object?>;
      final frames = (j['frames'] as num?)?.toInt() ?? 0;
      final ms = ((j['timings'] as Map?)?['ms'] as Map?)?['frames'] as num?;
      final size = j['size'] as List?;
      if (frames <= 0 || ms == null || size == null || size.length != 2) {
        return null;
      }
      return LastRender(
        film: '${j['shot'] ?? newest.uri.pathSegments.last.split('.').first}',
        msPerFrame: ms / frames,
        width: (size[0] as num).toInt(),
        height: (size[1] as num).toInt(),
        when: newest.lastModifiedSync(),
      );
    } on Object {
      return null;
    }
  }
}

/// What this machine is, beyond doctor's checks: what [setupPlan] needs.
class SetupFacts {
  /// The facts.
  const SetupFacts({
    required this.os,
    this.osVersion = '',
    this.arch = '',
    this.cores = 1,
    this.freeMb,
    this.brew = false,
    this.apt = false,
    this.winget = false,
    this.root = false,
    this.lastRender,
    this.mbps,
    this.chrome = false,
    this.chromeGpu,
    this.web,
    this.namedLane,
  });

  /// The lane the app names for itself (`lane:` in app_reels/reel.yaml, or
  /// `BLAQ_REEL_LANE`) and where; null when it names none, so a film takes
  /// the default lane.
  final ({String word, String where})? namedLane;

  /// What Chrome draws with, as it says itself when asked (off a Mac);
  /// null when it was not asked or did not say.
  final String? chromeGpu;

  /// `macos`, `linux` or `windows`.
  final String os;

  /// Its version, as the system says it.
  final String osVersion;

  /// `arm64`, `x86_64`, …
  final String arch;

  /// Processor cores.
  final int cores;

  /// Free space where the app is, in MB; null when not read.
  final int? freeMb;

  /// Package managers here.
  final bool brew, apt, winget;

  /// Whether this runs as root (a container): apt needs no `sudo`.
  final bool root;

  /// The app's last render here, if any.
  final LastRender? lastRender;

  /// The connection's speed from the speed check, in Mbit/s; null when not
  /// measured.
  final double? mbps;

  /// Whether Chrome or Chromium is here: what the browser lane draws in.
  final bool chrome;

  /// Whether the app compiles for the web, read from the film's imports
  /// (`web-check`); null where it was not read: outside an app, before its
  /// host and kit, or on a Mac, whose own lane is on the GPU already.
  final WebScan? web;
}

/// The facts of [facts] that decide the lane.
LaneFacts laneFactsOf(SetupFacts facts) => LaneFacts(
  os: facts.os,
  chrome: facts.chrome,
  chromeGpu: facts.chromeGpu,
  web: facts.web,
);

/// The lane a film's draft takes here: the one the app names
/// ([SetupFacts.namedLane]) when it names one, as `render` does, else what
/// `--lane auto` picks. A named lane that is not the one auto would pick
/// says so, with auto's reason, in [LaneChoice.instead].
LaneChoice laneHere(SetupFacts facts) {
  final auto = chooseLane(laneFactsOf(facts), film: true, draft: true);
  final named = facts.namedLane;
  if (named == null || named.word == autoLane) return auto;
  return LaneChoice(
    named.word,
    '${named.where} names it (lane: ${named.word}).',
    instead: [
      if (auto.lane != named.word)
        '`--lane auto` would take ${auto.lane} here: ${auto.why}',
    ],
  );
}

/// Where a film is drawn on this machine.
enum DrawsOn {
  /// A real GPU.
  gpu,

  /// The CPU: the headless runner's own software GPU.
  cpu,

  /// Nowhere yet.
  none,
}

/// How a film will draw here, and roughly how long it takes.
class Drawing {
  /// A drawing.
  const Drawing({
    required this.on,
    required this.says,
    this.fullMs,
    this.draftMs,
    this.measured,
    this.browser,
    this.web,
    this.lane,
  });

  /// What the scan of the app's imports found, where it was read.
  final WebScan? web;

  /// The lane a film's draft takes here ([laneHere]: the app's own
  /// `lane:` when it names one, else `--lane auto`'s pick), and why; null
  /// where it was not worked out.
  final LaneChoice? lane;

  /// What the browser lane would add here (`render --lane browser`: the
  /// film drawn in headless Chrome, on the GPU where Chrome reaches one);
  /// null where it adds nothing (a Mac's own lane is on the GPU already).
  final String? browser;

  /// GPU, CPU or neither.
  final DrawsOn on;

  /// One plain line: what draws, and why there.
  final String says;

  /// Milliseconds a full-size frame (1080 by 1920) takes; null with none.
  final double? fullMs;

  /// Milliseconds a draft frame (540 by 960) takes; null with none.
  final double? draftMs;

  /// The render the figures come from; null when they are an estimate.
  final LastRender? measured;

  /// Seconds of drawing a 30-second film at 30 fps takes; null with none.
  double? get film30s => fullMs == null ? null : fullMs! * 900 / 1000;

  /// Seconds of drawing its draft (15 fps) takes; null with none.
  double? get draft30s => draftMs == null ? null : draftMs! * 450 / 1000;

  /// As JSON.
  Map<String, Object?> toJson() => {
    'on': on.name,
    'says': says,
    'fullMs': ?fullMs?.round(),
    'draftMs': ?draftMs?.round(),
    'film30sSeconds': ?film30s?.round(),
    'draft30sSeconds': ?draft30s?.round(),
    'browserLane': ?browser,
    'lane': ?lane?.toJson(),
    if (web case final w?)
      'webCheck': {
        'ready': w.ready,
        'blockers': [for (final b in w.blockers) b.toJson()],
      },
    'basis': measured == null
        ? 'estimate'
        : 'measured: ${measured!.film}, ${measured!.width}x${measured!.height}',
  };
}

/// How a film will draw on the machine [facts] and [checks] describe: on a
/// Mac with Metal, its GPU; on Linux, the CPU, because Flutter's headless
/// runner carries its own software GPU (SwiftShader) and does not reach a
/// real one there; on Windows, not yet. Frame times come from this app's
/// last render here when there is one, else from [frameTimes] (the CPU's
/// scaled by the cores).
Drawing drawingFor(SetupFacts facts, List<DoctorCheck> checks) {
  DoctorCheck? check(String id) {
    for (final c in checks) {
      if (c.id == id) return c;
    }
    return null;
  }

  final last = facts.lastRender;
  double? scale(double full, double draft, bool wantDraft) {
    if (last == null) return wantDraft ? draft : full;
    // Measured at one size: the other in the same proportion as ours.
    if (last.draft == wantDraft) return last.msPerFrame;
    return wantDraft
        ? last.msPerFrame * draft / full
        : last.msPerFrame * full / draft;
  }

  switch (facts.os) {
    case 'macos':
      final gpu = check('gpu');
      if (gpu != null && !gpu.ok) {
        return const Drawing(
          on: DrawsOn.none,
          says:
              'No Metal GPU found, so films cannot draw on this Mac (a '
              'virtual machine has none). Render on a Mac with one: any '
              'Apple silicon Mac.',
        );
      }
      final name = gpu?.name.replaceFirst('GPU with Metal: ', '') ?? 'Metal';
      return Drawing(
        on: DrawsOn.gpu,
        says: 'Films draw on the GPU: $name.',
        fullMs: scale(frameTimes.gpuFullMs, frameTimes.gpuDraftMs, false),
        draftMs: scale(frameTimes.gpuFullMs, frameTimes.gpuDraftMs, true),
        measured: last,
        lane: laneHere(facts),
      );
    case 'linux':
      final k = frameTimes.cpuCores / math.max(1, facts.cores);
      return Drawing(
        on: DrawsOn.cpu,
        says:
            "Films draw on the CPU. Flutter's headless runner carries its "
            'own software GPU (SwiftShader) and does not use a graphics '
            'card on Linux, so a frame takes about 30 times as long as on '
            "a Mac's GPU.",
        fullMs: scale(
          frameTimes.cpuFullMs * k,
          frameTimes.cpuDraftMs * k,
          false,
        ),
        draftMs: scale(
          frameTimes.cpuFullMs * k,
          frameTimes.cpuDraftMs * k,
          true,
        ),
        measured: last,
        browser: browserLaneNote(laneFactsOf(facts)),
        web: facts.web,
        lane: laneHere(facts),
      );
    default:
      return Drawing(
        on: DrawsOn.none,
        says:
            'Films do not render on ${facts.os == 'windows' ? 'Windows' : facts.os} '
            "yet: BlaqReel's headless lane runs on macOS and Linux. When it "
            "comes, Flutter's runner will draw on the CPU here too (its own "
            'software GPU), as on Linux.',
        browser: facts.os == 'windows'
            ? browserLaneNote(laneFactsOf(facts))
            : null,
        web: facts.os == 'windows' ? facts.web : null,
        lane: facts.os == 'windows' ? laneHere(facts) : null,
      );
  }
}

/// What a film needs that [checks] found missing, as [facts]' machine
/// installs it, in the order to install: the command line tools first
/// (Homebrew needs them), Flutter's own parts next, the rest after.
List<SetupItem> missingItems(
  SetupFacts facts,
  List<DoctorCheck> checks, {
  bool voice = false,
}) {
  bool missing(String id) => checks.any((c) => c.id == id && !c.ok);
  DoctorCheck? check(String id) {
    for (final c in checks) {
      if (c.id == id) return c;
    }
    return null;
  }

  final mac = facts.os == 'macos',
      linux = facts.os == 'linux',
      windows = facts.os == 'windows';
  final sudo = facts.root ? const <String>[] : const ['sudo'];
  final out = <SetupItem>[];
  if (mac && missing('command-line-tools')) {
    out.add(
      SetupItem(
        id: 'command-line-tools',
        name: "Apple's command line tools",
        why: 'git for Flutter, and Homebrew needs them',
        downloadMb: setupSizes.commandLineTools.download,
        diskMb: setupSizes.commandLineTools.disk,
        install: const InstallStep(['xcode-select', '--install'], window: true),
      ),
    );
  }
  if (missing('macos')) {
    out.add(
      const SetupItem(
        id: 'macos',
        name: 'macOS 12 or newer',
        why: "Flutter's GPU drawing needs it",
        manual: 'System Settings → General → Software Update',
      ),
    );
  }
  final flutter = check('flutter');
  if (flutter != null && !flutter.ok) {
    final absent = flutter.name.startsWith('flutter not on PATH');
    out.add(
      SetupItem(
        id: 'flutter',
        name: absent
            ? 'Flutter 3.47 or newer'
            : 'a newer Flutter (3.47 or newer)',
        why: 'films are drawn by Flutter itself',
        downloadMb: absent ? setupSizes.flutter.download : null,
        diskMb: absent ? setupSizes.flutter.disk : null,
        upTo: absent,
        install: absent ? null : const InstallStep(['flutter', 'upgrade']),
        manual: absent
            ? 'Install Flutter: https://docs.flutter.dev/get-started/install'
            : null,
      ),
    );
  }
  if (missing('headless-runner')) {
    out.add(
      SetupItem(
        id: 'headless-runner',
        name: "Flutter's headless runner",
        why: 'films render in it, with no app build',
        downloadMb: setupSizes.engine.download,
        diskMb: setupSizes.engine.disk,
        install: const InstallStep(['flutter', 'precache', '--universal']),
      ),
    );
  }
  final ffmpeg = check('ffmpeg');
  final ffmpegAbsent = ffmpeg != null && !ffmpeg.ok;
  final ffmpegLacks =
      !ffmpegAbsent &&
      checks.any(
        (c) => !c.ok && (c.id == 'libx264' || c.id.startsWith('filter-')),
      );
  if (ffmpegAbsent || ffmpegLacks) {
    const name = 'FFmpeg with libx264';
    const why = 'encodes every film and mixes its sound';
    if (mac && facts.brew) {
      out.add(
        SetupItem(
          id: 'ffmpeg',
          name: name,
          why: why,
          downloadMb: setupSizes.ffmpegBrew.download,
          diskMb: setupSizes.ffmpegBrew.disk,
          upTo: true,
          install: InstallStep([
            'brew',
            ffmpegLacks ? 'reinstall' : 'install',
            'ffmpeg',
          ]),
        ),
      );
    } else if (linux && facts.apt) {
      out.add(
        SetupItem(
          id: 'ffmpeg',
          name: name,
          why: why,
          downloadMb: setupSizes.ffmpegApt.download,
          diskMb: setupSizes.ffmpegApt.disk,
          upTo: true,
          install: InstallStep([
            ...sudo,
            'apt-get',
            'install',
            '-y',
            'ffmpeg',
          ], password: !facts.root),
        ),
      );
    } else if (windows && facts.winget) {
      out.add(
        SetupItem(
          id: 'ffmpeg',
          name: name,
          why: why,
          downloadMb: setupSizes.ffmpegWinget.download,
          diskMb: setupSizes.ffmpegWinget.disk,
          install: const InstallStep([
            'winget',
            'install',
            '--id',
            'Gyan.FFmpeg.Essentials',
            '-e',
            '--accept-source-agreements',
            '--accept-package-agreements',
          ]),
        ),
      );
    } else {
      out.add(
        SetupItem(
          id: 'ffmpeg',
          name: name,
          why: why,
          manual: mac
              ? 'Install Homebrew (https://brew.sh), then run setup again; or '
                    'set ffmpeg: in app_reels/reel.yaml to an FFmpeg you have'
              : 'Install FFmpeg with libx264 from your package manager, or set '
                    'ffmpeg: in app_reels/reel.yaml to one you have',
        ),
      );
    }
  }
  if (linux && missing('fonts')) {
    out.add(
      SetupItem(
        id: 'fonts',
        name: 'a font (Roboto)',
        why: 'text the app does not bundle draws blank without one',
        downloadMb: setupSizes.fontsApt.download,
        diskMb: setupSizes.fontsApt.disk,
        install: facts.apt
            ? InstallStep([
                ...sudo,
                'apt-get',
                'install',
                '-y',
                'fonts-roboto',
              ], password: !facts.root)
            : null,
        manual: facts.apt ? null : 'Install a font package (Roboto or DejaVu)',
      ),
    );
  }
  if (voice) {
    out.add(
      SetupItem(
        id: 'voice',
        name: 'Kokoro, the free voice',
        why: 'app_reels/brief.md wants a voice-over',
        downloadMb: setupSizes.kokoro.download,
        diskMb: setupSizes.kokoro.disk,
        install: const InstallStep([
          'dart',
          'run',
          'blaq_reel',
          'voice',
          'setup',
        ]),
      ),
    );
  }
  return out;
}

/// Everything `setup` says before it asks: the machine, how a film draws
/// here, what is missing and what it costs, and what is left to `init`.
class SetupPlan {
  /// A plan.
  const SetupPlan({
    required this.facts,
    required this.drawing,
    required this.missing,
    this.appSteps = 0,
  });

  /// The machine.
  final SetupFacts facts;

  /// How a film draws here.
  final Drawing drawing;

  /// What is missing, in install order.
  final List<SetupItem> missing;

  /// How many of the app's own checks (its film package) fail: `init`'s
  /// work, not an install.
  final int appSteps;

  /// MB to download, summed over what has a size.
  int get downloadMb => missing.fold(0, (a, i) => a + (i.downloadMb ?? 0));

  /// MB on disk, summed over what has a size.
  int get diskMb => missing.fold(0, (a, i) => a + (i.diskMb ?? 0));

  /// Whether any size is the most it takes.
  bool get upTo => missing.any((i) => i.upTo);

  /// Whether some size is not known.
  bool get unsized => missing.any((i) => i.downloadMb == null);

  /// Whether the disk is short of what the downloads take.
  bool get shortOfDisk => facts.freeMb != null && facts.freeMb! < diskMb;

  /// Minutes the downloads take: at the measured speed, or at 10 and
  /// 100 Mbit/s when it was not measured. Never under one.
  ({int low, int high}) get minutes {
    int at(double mbps) => math.max(1, (downloadMb * 8 / mbps / 60).ceil());
    final m = facts.mbps;
    if (m != null && m > 0) return (low: at(m), high: at(m));
    return (low: at(100), high: at(10));
  }

  /// What BlaqReel can install now ([terminal]: a person is at this
  /// terminal to type a password).
  List<SetupItem> installable({required bool terminal}) => [
    for (final i in missing)
      if (i.install != null && (terminal || !i.install!.password)) i,
  ];

  /// As JSON, for an agent.
  Map<String, Object?> toJson() => {
    'machine': {
      'os': facts.os,
      'version': facts.osVersion,
      'arch': facts.arch,
      'cores': facts.cores,
      'freeMb': ?facts.freeMb,
    },
    'draws': drawing.toJson(),
    'missing': [for (final i in missing) i.toJson()],
    'totals': {
      'downloadMb': downloadMb,
      'diskMb': diskMb,
      'upTo': upTo,
      'minutes': {'low': minutes.low, 'high': minutes.high},
      'mbps': ?facts.mbps?.round(),
    },
    'appSteps': appSteps,
  };
}

/// The plan for [facts]' machine from doctor's [checks]. [voice]: the
/// brief wants a voice-over and Kokoro is not set up.
SetupPlan setupPlan(
  SetupFacts facts,
  List<DoctorCheck> checks, {
  bool voice = false,
}) => SetupPlan(
  facts: facts,
  drawing: drawingFor(facts, checks),
  missing: missingItems(facts, checks, voice: voice),
  appSteps: checks
      .where((c) => c.group == 'editor' && c.required && !c.ok)
      .length,
);

String _mb(int mb) =>
    mb >= 1000 ? '${(mb / 1000).toStringAsFixed(1)} GB' : '$mb MB';

String _secs(double s) {
  if (s < 90) return '${s.round()} s';
  final m = s / 60;
  return m < 90
      ? '${m.round()} minutes'
      : '${(m / 60).toStringAsFixed(1)} hours';
}

String _ms(double ms) =>
    ms >= 1000 ? '${(ms / 1000).toStringAsFixed(1)} s' : '${ms.round()} ms';

/// [plan] as `setup` prints it.
List<String> setupReport(SetupPlan plan) {
  final f = plan.facts, d = plan.drawing;
  final osName = switch (f.os) {
    'macos' => 'macOS',
    'linux' => 'Linux',
    'windows' => 'Windows',
    final o => o,
  };
  final out = <String>[
    'This machine',
    // A distribution's name says Linux itself (Debian GNU/Linux 12).
    '  ${f.os == 'linux' && f.osVersion.isNotEmpty ? f.osVersion : '$osName${f.osVersion.isEmpty ? '' : ' ${f.osVersion}'}'}'
        '${f.arch.isEmpty ? '' : ' on ${f.arch}'}, ${f.cores} cores'
        '${f.freeMb == null ? '' : ', ${_mb(f.freeMb!)} free'}',
    '',
    d.says,
  ];
  if (d.fullMs != null) {
    final m = d.measured;
    out.add(
      '  About ${_ms(d.fullMs!)} a full-size frame: a 30-second film draws '
      'in about ${_secs(d.film30s!)}, its draft in about ${_secs(d.draft30s!)}.',
    );
    out.add(
      m == null
          ? '  (An estimate from a machine we measured; your first render '
                'measures this one.)'
          : '  (From your last render here: ${m.film}, '
                '${m.width}x${m.height}, ${_ms(m.msPerFrame)} a frame.)',
    );
  }
  if (d.browser case final b?) out.add('  $b');
  if (d.lane case final l?) {
    out.add('  A draft takes the ${l.lane} lane: ${l.why}');
    for (final i in l.instead) {
      out.add('    $i');
    }
  }
  out.add('');
  if (plan.missing.isEmpty) {
    out.add('Nothing to install: everything a film needs is here.');
  } else {
    out.add('Needed, and missing here');
    for (final i in plan.missing) {
      final size = i.downloadMb == null
          ? 'size not known'
          : '${i.upTo ? 'up to ' : ''}${_mb(i.downloadMb!)} download, '
                '${_mb(i.diskMb!)} on disk';
      out.add('  ○ ${i.name}: $size');
      out.add('      ${i.why}');
      final s = i.install;
      if (s != null) {
        out.add(
          '      ${s.line}'
          '${s.password ? '   (asks for your password)' : ''}'
          '${s.window ? "   (opens Apple's installer)" : ''}',
        );
      } else if (i.manual != null) {
        out.add('      ${i.manual}');
      }
    }
    final mins = plan.minutes;
    final speed = f.mbps == null
        ? 'at 10 to 100 Mbit/s'
        : 'at ${f.mbps!.round()} Mbit/s (measured just now)';
    final time = mins.low == mins.high
        ? 'about ${mins.low} minute${mins.low == 1 ? '' : 's'}'
        : '${mins.low} to ${mins.high} minutes';
    out.add(
      'In all: ${plan.upTo ? 'up to ' : ''}${_mb(plan.downloadMb)} to '
      'download, ${_mb(plan.diskMb)} on disk${plan.unsized ? ', and what Flutter itself takes' : ''}. '
      'The downloads take $time $speed, plus installing.',
    );
    if (plan.shortOfDisk) {
      out.add('  ✗ Only ${_mb(f.freeMb!)} free: clear some space first.');
    }
  }
  if (plan.appSteps > 0) {
    out.add('');
    out.add(
      "Then the app's film package: dart run blaq_reel init (doctor lists "
      'the ${plan.appSteps} thing${plan.appSteps == 1 ? '' : 's'} it sets up).',
    );
  }
  return out;
}

// ---------------------------------------------------------------- gathering

/// Free MB where [path] is, or null when it cannot be read.
Future<int?> freeMbAt(String path) async {
  try {
    if (Platform.isWindows) {
      final drive = path.length >= 2 && path[1] == ':' ? path[0] : 'C';
      final r = await Process.run('powershell', [
        '-NoProfile',
        '-Command',
        '(Get-PSDrive $drive).Free',
      ]);
      final b = int.tryParse('${r.stdout}'.trim());
      return b == null ? null : b ~/ (1024 * 1024);
    }
    final r = await Process.run('df', ['-Pk', path]);
    final lines = '${r.stdout}'.trim().split('\n');
    if (lines.length < 2) return null;
    final kb = int.tryParse(lines[1].split(RegExp(r'\s+'))[3]);
    return kb == null ? null : kb ~/ 1024;
  } on Object {
    return null;
  }
}

Future<bool> _has(String exe) async {
  try {
    final r = await Process.run(Platform.isWindows ? 'where' : 'which', [exe]);
    return r.exitCode == 0;
  } on Object {
    return false;
  }
}

/// The connection's speed in Mbit/s from fetching the first [bytes] of a
/// file Flutter itself downloads (this engine's artifacts for this
/// platform, on Flutter's own storage), or null when it cannot be read in
/// [limit]. Nothing but the request leaves the machine.
Future<double?> measureMbps({
  int bytes = 4 << 20,
  Duration limit = const Duration(seconds: 15),
}) async {
  String? engine;
  try {
    final flutter = Platform.environment['FLUTTER'] ?? 'flutter';
    final r = await Process.run(flutter, ['--version', '--machine']);
    final j = jsonDecode('${r.stdout}');
    if (j is Map) engine = '${j['engineRevision'] ?? ''}';
  } on Object {
    return null;
  }
  if (engine == null || engine.isEmpty) return null;
  final platform = Platform.isMacOS
      ? 'darwin-x64'
      : Platform.isWindows
      ? 'windows-x64'
      : 'linux-x64';
  final url = Uri.parse(
    'https://storage.googleapis.com/flutter_infra_release/flutter/$engine/'
    '$platform/artifacts.zip',
  );
  final client = HttpClient()..connectionTimeout = limit;
  try {
    final watch = Stopwatch()..start();
    final req = await client.getUrl(url);
    req.headers.set(HttpHeaders.rangeHeader, 'bytes=0-${bytes - 1}');
    final res = await req.close().timeout(limit);
    if (res.statusCode != 206 && res.statusCode != 200) return null;
    var got = 0;
    await for (final chunk in res.timeout(limit)) {
      got += chunk.length;
      if (got >= bytes) break;
    }
    final s = watch.elapsedMicroseconds / 1e6;
    if (got < bytes ~/ 4 || s <= 0) return null;
    return got * 8 / s / 1e6;
  } on Object {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// This machine's facts; [mbps] measured only when [speed].
Future<SetupFacts> gatherFacts(Project? project, {required bool speed}) async {
  var arch = '';
  try {
    if (!Platform.isWindows) {
      arch = '${(await Process.run('uname', ['-m'])).stdout}'.trim();
    } else {
      arch = Platform.environment['PROCESSOR_ARCHITECTURE'] ?? '';
    }
  } on Object {
    arch = '';
  }
  var version = Platform.operatingSystemVersion;
  if (Platform.isMacOS) {
    try {
      version = '${(await Process.run('sw_vers', ['-productVersion'])).stdout}'
          .trim();
    } on Object {
      // Keep Dart's own.
    }
  }
  var root = false;
  if (Platform.isLinux) {
    // The distribution, not the kernel's build string.
    try {
      final m = RegExp(
        r'^PRETTY_NAME="?([^"\n]*)"?',
        multiLine: true,
      ).firstMatch(File('/etc/os-release').readAsStringSync());
      if (m != null) version = m.group(1)!;
    } on Object {
      // Keep Dart's own.
    }
    try {
      root = '${(await Process.run('id', ['-u'])).stdout}'.trim() == '0';
    } on Object {
      root = false;
    }
  }
  // What decides the lane off a Mac: what Chrome draws with (asked: a
  // second, kept for a day) and whether the app compiles for the web.
  final lane = laneFactsHere(project?.root.path);
  return SetupFacts(
    os: Platform.operatingSystem,
    osVersion: version,
    arch: arch,
    cores: Platform.numberOfProcessors,
    freeMb: await freeMbAt(project?.root.path ?? Directory.current.path),
    brew: Platform.isMacOS && await _has('brew'),
    apt: Platform.isLinux && await _has('apt-get'),
    winget: Platform.isWindows && await _has('winget'),
    root: root,
    lastRender: project != null && project.initialized
        ? LastRender.find(project.out)
        : null,
    mbps: speed ? await measureMbps() : null,
    chrome: findChrome() != null,
    chromeGpu: lane.chromeGpu,
    web: lane.web,
    namedLane: project == null ? null : namedLaneOf(project.root.path),
  );
}

/// The checks and facts for [project] (null outside an app), and the plan
/// made from them. The speed check runs only when something is to be
/// downloaded and [offline] is not set.
Future<SetupPlan> planHere(Project? project, {bool offline = false}) async {
  final checks = await doctorChecks(project, optional: false);
  final brief = project == null ? null : Brief.read(project);
  final voice =
      brief?.voice == true &&
      voiceDoctor().any((c) => c.name.startsWith('Kokoro') && !c.ok);
  var facts = await gatherFacts(project, speed: false);
  var plan = setupPlan(facts, checks, voice: voice);
  if (!offline && plan.downloadMb > 0) {
    facts = SetupFacts(
      os: facts.os,
      osVersion: facts.osVersion,
      arch: facts.arch,
      cores: facts.cores,
      freeMb: facts.freeMb,
      brew: facts.brew,
      apt: facts.apt,
      winget: facts.winget,
      root: facts.root,
      lastRender: facts.lastRender,
      mbps: await measureMbps(),
      chrome: facts.chrome,
      chromeGpu: facts.chromeGpu,
      web: facts.web,
      namedLane: facts.namedLane,
    );
    plan = setupPlan(facts, checks, voice: voice);
  }
  return plan;
}

/// `blaq_reel setup`.
class SetupCommand extends Command<int> {
  @override
  String get category => setUpCategory;

  /// The command.
  SetupCommand() {
    argParser
      ..addFlag(
        'yes',
        negatable: false,
        help:
            'Install what is missing without asking (an agent passes it '
            'after the person said yes). Steps that need a password run '
            'only from a terminal the person is at.',
      )
      ..addFlag(
        'json',
        negatable: false,
        help:
            'Print the plan as JSON (the machine, how a film draws here, '
            'what is missing with its sizes, the totals), and install '
            'nothing unless --yes is given too.',
      )
      ..addFlag(
        'offline',
        negatable: false,
        help: 'Skip the speed check: give the wait as a range.',
      );
  }

  @override
  String get name => 'setup';

  @override
  String get description =>
      'Check this machine before a film: how a film will draw here (GPU or '
      'CPU, and how long), what is missing with its download and disk '
      'sizes, and the wait. Then ask once before installing anything.';

  @override
  Future<int> run() async {
    final args = argResults!;
    final json = args['json'] as bool;
    final yes = args['yes'] as bool;
    Project? project;
    try {
      project = Project.find();
    } on CliError {
      project = null;
    }
    if (!json) stdout.writeln('Checking this machine…');
    final plan = await planHere(project, offline: args['offline'] as bool);
    if (json) {
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(plan.toJson()));
    } else {
      stdout.writeln('');
      setupReport(plan).forEach(stdout.writeln);
    }
    if (plan.missing.isEmpty) return plan.drawing.on == DrawsOn.none ? 1 : 0;
    // Dart takes /dev/null for a terminal; a person at one sees the output
    // there too, an agent never does.
    final terminal = stdin.hasTerminal && stdout.hasTerminal;
    final can = plan.installable(terminal: terminal);
    if (can.isEmpty) {
      if (!json) {
        stdout.writeln('');
        stdout.writeln(
          'Nothing here BlaqReel can install for you: do the '
          'steps above, then run setup again.',
        );
      }
      return 1;
    }
    var go = yes;
    if (!go && !json && terminal) {
      stdout.write(
        '\nInstall ${can.length == plan.missing.length ? 'them' : 'the ${can.length} BlaqReel can'} now? [y/N] ',
      );
      go = (stdin.readLineSync() ?? '').trim().toLowerCase().startsWith('y');
    }
    if (!go) {
      if (!json) {
        stdout.writeln('');
        stdout.writeln(
          'Nothing installed. To install: dart run blaq_reel setup --yes '
          '(or run the commands above yourself).',
        );
      }
      return 1;
    }
    for (final i in can) {
      final s = i.install!;
      stderr.writeln('\n→ ${i.name}: ${s.line}');
      final p = await Process.start(
        s.command.first,
        s.command.skip(1).toList(),
        mode: ProcessStartMode.inheritStdio,
        runInShell: Platform.isWindows,
      );
      final code = await p.exitCode;
      if (code != 0) {
        stderr.writeln('  ${s.line} stopped with exit code $code.');
        return 1;
      }
      if (s.window) {
        stderr.writeln(
          "  Finish in Apple's installer window, then run "
          'dart run blaq_reel setup again for the rest.',
        );
        return 1;
      }
    }
    final left = [
      for (final i in plan.missing)
        if (!can.contains(i)) i,
    ];
    stderr.writeln('');
    if (left.isEmpty) {
      stderr.writeln(
        'Installed. Run dart run blaq_reel setup again to check'
        '${Platform.isWindows ? ' (in a new terminal, so the new PATH is read)' : ''}.',
      );
      return 0;
    }
    stderr.writeln(
      'Installed what BlaqReel could. Still to do yourself: '
      '${left.map((i) => i.install?.line ?? i.manual ?? i.name).join('; ')}.',
    );
    return 1;
  }
}
