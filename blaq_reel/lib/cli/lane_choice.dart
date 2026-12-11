// `--lane auto`: the lane that fits this machine and this app, found by
// looking, with Flutter's own runner as the one that always draws.
//
// On a Mac that runner is on the GPU and nothing beats it. Off a Mac it
// draws on the CPU, and a browser may reach the GPU: the browser lane is
// taken when Chrome is here, Chrome really draws on a GPU (asked, not
// assumed: a container or a remote desktop gives it a software one), and
// the app compiles for the web. When one of those fails the film is drawn
// in the runner all the same, and the reason is said, with what would
// change it.
import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import 'browser_app.dart' show scanAppForWeb;
import 'browser_host.dart' show chromeExtraArguments, softwareGpu;
import 'hero.dart' show findChrome;
import 'web_scan.dart';

/// The lane word that asks for the choice to be made here.
const autoLane = 'auto';

/// The lane the app in [root] names for itself, before any `--lane`:
/// `BLAQ_REEL_LANE` in [environment], else `lane:` in
/// `app_reels/reel.yaml`; with where it was named, for messages. Null when
/// neither names one. The word is as written (trimmed, not checked):
/// `render` checks it, and `setup` reports it, so the two agree on what
/// a film will be drawn in.
({String word, String where})? namedLaneOf(
  String root, {
  Map<String, String>? environment,
}) {
  final env = environment ?? Platform.environment;
  final fromEnv = env['BLAQ_REEL_LANE']?.trim() ?? '';
  if (fromEnv.isNotEmpty) return (word: fromEnv, where: 'BLAQ_REEL_LANE');
  final yaml = File('$root/app_reels/reel.yaml');
  if (!yaml.existsSync()) return null;
  Object? doc;
  try {
    doc = loadYaml(yaml.readAsStringSync());
  } on YamlException {
    // A reel.yaml that does not read says nothing about the lane.
    return null;
  }
  if (doc is! YamlMap) return null;
  final word = '${doc['lane'] ?? ''}'.trim();
  return word.isEmpty ? null : (word: word, where: 'app_reels/reel.yaml');
}

/// What decides the lane.
class LaneFacts {
  /// The facts.
  const LaneFacts({
    required this.os,
    this.chrome = false,
    this.chromeGpu,
    this.web,
  });

  /// `macos`, `linux` or `windows`.
  final String os;

  /// Whether Chrome or Chromium is here.
  final bool chrome;

  /// What Chrome draws with, as it says itself (its WebGL renderer); null
  /// when it was not asked or did not say.
  final String? chromeGpu;

  /// Whether the app compiles for the web, read from the film's imports;
  /// null when there was nothing to read.
  final WebScan? web;

  /// Whether Chrome draws on a real GPU here.
  bool get chromeOnGpu => chromeGpu != null && !softwareGpu(chromeGpu!);
}

/// The lane chosen, and why.
class LaneChoice {
  /// A choice.
  const LaneChoice(this.lane, this.why, {this.instead = const []});

  /// `headless` or `browser`.
  final String lane;

  /// Why this lane, in a sentence.
  final String why;

  /// What stands between this machine and a faster lane, a line each, with
  /// what to do; empty when the fastest was taken.
  final List<String> instead;

  /// As JSON.
  Map<String, Object?> toJson() => {
    'lane': lane,
    'why': why,
    if (instead.isNotEmpty) 'instead': instead,
  };
}

/// Why the browser lane cannot draw on a GPU here, a line each; empty
/// when it can.
List<String> browserBlockers(LaneFacts f) {
  final out = <String>[];
  if (!f.chrome) {
    out.add(
      'Chrome is not here: install Google Chrome (or set BLAQ_REEL_CHROME '
      'to a Chromium), and a browser can draw the film.',
    );
  } else if (f.chromeGpu == null) {
    out.add(
      'Chrome did not start, or did not say what it draws with '
      '(BLAQ_REEL_CHROME names another one; BLAQ_REEL_CHROME_ARGS adds '
      'arguments).',
    );
  } else if (f.chromeGpu!.startsWith('none')) {
    out.add(
      'Chrome has nothing to draw 3D with here (no WebGL2: a machine '
      'with no graphics card, or a container): a browser cannot draw the '
      'film.',
    );
  } else if (!f.chromeOnGpu) {
    out.add(
      'Chrome draws on the CPU here (${f.chromeGpu}): a browser would be '
      'no faster.',
    );
  }
  final web = f.web;
  if (web == null) {
    out.add(
      'Whether the app compiles for the web is not known yet: it is read '
      'from app_reels/host.dart and kit.dart.',
    );
  } else if (!web.ready) {
    final b = web.blockers.first;
    out.add(
      'The app does not compile for the web yet: '
      '${b.file == null ? 'it reaches ${b.library}' : '${b.file}:${b.line} imports ${b.imports}, which reaches ${b.library}'} '
      '(`dart run blaq_reel web-check` shows the way there and what to '
      'change).',
    );
  }
  return out;
}

/// The lane for a command on a machine with [f].
///
/// [film] is whether the command can draw in a browser at all (a film or
/// its draft or its stills: `export` and `repeat` cannot). [draft] is whether it
/// is a draft, and [motionBlur] whether the film asks for motion blur,
/// which only the runner draws: a final that asks for it is drawn there,
/// where there is one.
LaneChoice chooseLane(
  LaneFacts f, {
  required bool film,
  bool draft = false,
  bool motionBlur = false,
}) {
  if (f.os == 'macos') {
    return const LaneChoice(
      'headless',
      "Flutter's own runner draws on this Mac's GPU: the fastest lane here.",
    );
  }
  final runner = f.os != 'windows';
  if (!film) {
    return const LaneChoice(
      'headless',
      "Stills, export and repeat draw in Flutter's own runner, on the CPU "
          'off a Mac.',
    );
  }
  final blockers = browserBlockers(f);
  // On a GPU, or on Windows where a browser is the one lane there is.
  final canBrowse =
      blockers.isEmpty || (!runner && f.chrome && (f.web?.ready ?? false));
  if (!canBrowse) {
    return LaneChoice(
      'headless',
      runner
          ? "Flutter's own runner draws the film, on the CPU here."
          : 'A film is drawn in a browser on Windows, and it cannot be '
                'here yet.',
      instead: blockers,
    );
  }
  if (!draft && motionBlur && runner) {
    return const LaneChoice(
      'headless',
      'This film asks for motion blur, which a browser does not draw: the '
          "final is drawn in Flutter's own runner, on the CPU here.",
      instead: [
        'Its draft (--draft), which has no motion blur, takes the browser, '
            'on the GPU; so does the final with --lane browser, without '
            'the blur.',
      ],
    );
  }
  return LaneChoice(
    'browser',
    blockers.isEmpty
        ? 'Chrome draws on the GPU here (${f.chromeGpu}) and the app '
              'compiles for the web.'
        : 'A browser is the lane there is on Windows, and Chrome draws on '
              'the CPU here (${f.chromeGpu ?? 'it did not say with what'}).',
    instead: [
      if (!draft && motionBlur)
        'This film asks for motion blur, which a browser does not draw: it '
            'is drawn without.',
    ],
  );
}

/// What to tell a person about a browser on a machine with [f], in a
/// sentence or two: that it is the fast lane here, or what stands in its
/// way. Null on a Mac, whose own runner is on the GPU.
String? browserLaneNote(LaneFacts f) {
  if (f.os == 'macos') return null;
  final untried = f.os == 'windows' ? ' Not yet tried on Windows.' : '';
  final blockers = browserBlockers(f);
  if (blockers.isEmpty) {
    return 'A browser is the fast lane here: Chrome draws on the GPU '
        '(${f.chromeGpu}) and this app compiles for the web. `render '
        '<film>.reel --lane auto` takes it (about 55 ms a full-size frame '
        "on a Mac's GPU), and `lane: auto` in app_reels/reel.yaml keeps "
        'it.$untried';
  }
  return 'A browser can draw a film on a GPU (`render <film>.reel --lane '
      'auto` takes it when it can), but not here yet. '
      '${blockers.join(' ')}$untried';
}

/// The page a probe opens: it writes what WebGL draws with onto its body.
const _probePage = '''
<!DOCTYPE html><html><body><script>
var info = 'none: this browser has no WebGL2';
try {
  var gl = document.createElement('canvas').getContext('webgl2');
  if (gl) {
    var e = gl.getExtension('WEBGL_debug_renderer_info');
    info = e ? gl.getParameter(e.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
  }
} catch (err) { info = 'unknown: ' + err; }
document.body.setAttribute('data-gpu', info);
</script></body></html>
''';

/// What Chrome's answer to a probe says it draws with; null when the page
/// it printed says nothing.
String? gpuOfProbe(String dom) {
  final m = RegExp('data-gpu="([^"]*)"').firstMatch(dom);
  if (m == null) return null;
  return m[1]!
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>');
}

/// Where the last probe's answer is kept: a machine's GPU seldom changes,
/// and a probe starts Chrome.
String get _keptProbe {
  final home =
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  return '${home ?? Directory.systemTemp.path}/.blaqreel/chrome-gpu.json';
}

/// What the Chrome at [chrome] draws with, as it says itself: headless
/// Chrome is started for a moment, with the arguments a render starts it
/// with ([extra]: `BLAQ_REEL_CHROME_ARGS`), on a page that asks WebGL.
/// The answer is kept for a day (for that Chrome and those arguments), so
/// most calls start nothing. Null when Chrome does not start or does not
/// say.
String? chromeGpuOf(
  String chrome, {
  List<String> extra = const [],
  Duration keep = const Duration(days: 1),
}) {
  final file = File(chrome);
  final key =
      '$chrome ${file.existsSync() ? file.lastModifiedSync().millisecondsSinceEpoch : 0} '
      '${extra.join(' ')}';
  final kept = File(_keptProbe);
  try {
    final j = jsonDecode(kept.readAsStringSync()) as Map<String, Object?>;
    final at = DateTime.tryParse('${j['at']}');
    if (j['key'] == key &&
        j['gpu'] is String &&
        at != null &&
        DateTime.now().difference(at) < keep) {
      return j['gpu']! as String;
    }
  } on Object {
    // None kept, or one that does not read: ask.
  }
  final dir = Directory.systemTemp.createTempSync('blaq_reel_gpu');
  try {
    final page = File('${dir.path}/gpu.html')..writeAsStringSync(_probePage);
    final result = Process.runSync(chrome, [
      '--headless=new',
      '--user-data-dir=${dir.path}/profile',
      '--no-first-run',
      '--no-default-browser-check',
      '--disable-extensions',
      '--enable-gpu',
      '--ignore-gpu-blocklist',
      ...extra,
      '--dump-dom',
      page.uri.toString(),
    ]);
    final gpu = gpuOfProbe('${result.stdout}');
    if (gpu != null) {
      try {
        kept
          ..createSync(recursive: true)
          ..writeAsStringSync(
            jsonEncode({
              'key': key,
              'gpu': gpu,
              'at': DateTime.now().toIso8601String(),
            }),
          );
      } on Object {
        // Not kept: the next call asks again.
      }
    }
    return gpu;
  } on Object {
    return null;
  } finally {
    try {
      dir.deleteSync(recursive: true);
    } on Object {
      // Chrome still letting go of it: the system's temp folder clears.
    }
  }
}

/// The facts of this machine and the app at [root] (null outside an app)
/// that decide the lane. On a Mac nothing is asked: its runner is on the
/// GPU, and that settles it.
LaneFacts laneFactsHere(String? root, {Map<String, String>? environment}) {
  final os = Platform.operatingSystem;
  if (Platform.isMacOS) return LaneFacts(os: os);
  final env = environment ?? Platform.environment;
  final chrome = findChrome();
  WebScan? web;
  if (root != null) {
    try {
      web = scanAppForWeb(root);
    } on Object {
      web = null;
    }
  }
  return LaneFacts(
    os: os,
    chrome: chrome != null,
    chromeGpu: chrome == null
        ? null
        : chromeGpuOf(chrome, extra: chromeExtraArguments(env)),
    web: web,
  );
}

/// Whether the scene script [text] asks for motion blur (a `motion blur`
/// line in its export).
bool asksForMotionBlur(String text) =>
    RegExp(r'^[ \t]*motion[ \t]+blur\b', multiLine: true).hasMatch(text);
