// The browser lane's half that a page cannot do: `blaq_reel render --lane
// browser` launches this (the hidden `browser-host` command) as it launches
// the render app in the other lanes, with the same environment, and it
// prints the same lines and leaves the same files, so the lock, the
// watchdog, the progress line and the summary are the ones every lane has.
//
// It serves the app's web build on 127.0.0.1, opens it in headless Chrome,
// hands the page the film's script and settings, and takes each frame's
// pixels as the page draws them: encoded with FFmpeg, the sound laid under
// them, and the render's report written, as the render app does. Stills
// (`stills --lane browser`, `render --stills`) come the same way: each
// still's pixels written as a PNG, the sheet the page drew, and
// `stills.json`, as the render app leaves them.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:args/command_runner.dart';

import '../src/clock/frame_encoder.dart';
import '../src/clock/frame_hash.dart';
import '../src/export/job.dart';
import '../src/export/launch.dart' show appLineMark;
import '../src/ffmpeg_path.dart';
import '../src/script/parser.dart';
import 'categories.dart';
import 'browser_app.dart' show SoundHostBuild;
import 'chrome_profile.dart';
import 'headless_app.dart' show packageRoots;
import 'hero.dart' show findChrome;

/// What every line the browser lane's sound host prints starts with (the
/// same words as `package:blaq_reel/sound_host.dart`'s, which this plain
/// Dart program cannot import).
const soundLineMark = 'blaq_reel sound: ';

/// What a browser's GPU line says when it draws on the CPU.
bool softwareGpu(String renderer) {
  final r = renderer.toLowerCase();
  return r.contains('swiftshader') ||
      r.contains('llvmpipe') ||
      r.contains('software') ||
      r.startsWith('none');
}

/// Whether this runs as root on Linux (a container): Chrome does not
/// start there with its sandbox on.
bool get _linuxRoot {
  if (!Platform.isLinux) return false;
  try {
    return '${Process.runSync('id', ['-u']).stdout}'.trim() == '0';
  } on Object {
    return false;
  }
}

/// The arguments Chrome is started with on top of BlaqReel's own: those
/// `BLAQ_REEL_CHROME_ARGS` in [env] names, and `--no-sandbox` when
/// [asRoot] (by default: running as root on Linux, as in a container,
/// where Chrome refuses to start with its sandbox). The page it opens is
/// BlaqReel's own, served from this machine.
List<String> chromeExtraArguments(Map<String, String> env, {bool? asRoot}) {
  final given = [
    for (final a in (env['BLAQ_REEL_CHROME_ARGS'] ?? '').split(' '))
      if (a.isNotEmpty) a,
  ];
  return [
    ...given,
    if ((asRoot ?? _linuxRoot) && !given.contains('--no-sandbox'))
      '--no-sandbox',
  ];
}

/// The MIME type a served file is sent as, by its name.
String mimeOf(String path) {
  final dot = path.lastIndexOf('.');
  return switch (dot < 0 ? '' : path.substring(dot + 1).toLowerCase()) {
    'html' => 'text/html; charset=utf-8',
    'js' || 'mjs' => 'text/javascript; charset=utf-8',
    'json' || 'map' => 'application/json',
    'wasm' => 'application/wasm',
    'css' => 'text/css',
    'png' => 'image/png',
    'jpg' || 'jpeg' => 'image/jpeg',
    'svg' => 'image/svg+xml',
    'ttf' => 'font/ttf',
    'otf' => 'font/otf',
    _ => 'application/octet-stream',
  };
}

/// The file under [folder] that the URL path [path] names, or null when it
/// names none or reaches outside it.
File? servedFile(String folder, String path) {
  final parts = [
    for (final p in path.split('/'))
      if (p.isNotEmpty && p != '.') p,
  ];
  if (parts.any((p) => p == '..' || p.contains('\\'))) return null;
  final file = File(
    parts.isEmpty ? '$folder/index.html' : '$folder/${parts.join('/')}',
  );
  return file.existsSync() ? file : null;
}

/// Chrome's arguments for a render of [url] in a window of [width] by
/// [height] points at [scale] pixels a point: headless, a profile of its
/// own in [profile], and the GPU asked for even where Chrome's own list
/// would leave it off. [uncapped] lets frames come as fast as they are
/// drawn, not at the display's rate: a film taken from the page's canvas
/// waits for each frame to be shown. [extra] (`BLAQ_REEL_CHROME_ARGS`) is
/// added as given.
List<String> chromeArguments({
  required String url,
  required String profile,
  required int width,
  required int height,
  double scale = 1,
  bool uncapped = false,
  List<String> extra = const [],
}) => [
  '--headless=new',
  '--user-data-dir=$profile',
  '--no-first-run',
  '--no-default-browser-check',
  '--disable-extensions',
  '--disable-background-timer-throttling',
  '--disable-renderer-backgrounding',
  '--enable-gpu',
  '--ignore-gpu-blocklist',
  '--window-size=$width,$height',
  '--force-device-scale-factor=${_number(scale)}',
  if (uncapped) ...['--disable-frame-rate-limit', '--disable-gpu-vsync'],
  ...extra,
  url,
];

String _number(double v) =>
    v == v.roundToDouble() ? '${v.round()}' : v.toString();

/// Points a headless window loses to its own frame, with some to spare:
/// a 1,100-point window showed 1,013.
const _windowFrame = 160;

/// The window a film is drawn in when its frames are taken from the page's
/// canvas: as many points as the film's stage, at as many pixels a point
/// as the job draws it (2 for the film, about 1 for a draft at half its
/// size), so the canvas's top left corner is the frame, pixel for pixel.
/// [script] is the film's `.reel`; one with no size line is 1080 by 1920.
({int width, int height, double scale}) canvasWindow(
  String script, {
  required bool draft,
}) {
  var (w, h) = (1080, 1920);
  final root = parseScript(script).root;
  if (root?.child('size')?.values['size'] case (final int sw, final int sh)) {
    (w, h) = (sw, sh);
  }
  // As a draft is fitted (draftJob): half the sides, kept even.
  int half(int px) => (px / 2 / 2).round() * 2;
  final fit = draft ? FrameFit.of(w, h, half(w), half(h)) : FrameFit.own(w, h);
  return (
    width: fit.pointsWidth.ceil(),
    height: fit.pointsHeight.ceil() + _windowFrame,
    scale: fit.ratio,
  );
}

/// `blaq_reel browser-host`: not for a person to run.
class BrowserHostCommand extends Command<int> {
  @override
  String get category => filmCategory;

  @override
  bool get hidden => true;

  @override
  String get name => 'browser-host';

  @override
  String get description =>
      'The browser lane\'s server (launched by `render --lane browser`).';

  @override
  Future<int> run() => BrowserHost(Platform.environment).run();
}

/// One render in the browser lane, from the environment a render launch
/// is given: `BLAQ_REEL_ROOT`, `BLAQ_REEL_SHOT`, `BLAQ_REEL_RENDER`,
/// `BLAQ_REEL_WEB` (the web build's folder), `BLAQ_REEL_DRAFT`,
/// `BLAQ_REEL_SOUND`; for stills, `BLAQ_REEL_STILLS` (stills alone, into
/// `BLAQ_REEL_RENDER`) or `BLAQ_REEL_STILLS_FIRST` and
/// `BLAQ_REEL_STILLS_OUT` (stills, then the film).
///
/// This program is plain Dart and the film's model is not (it names
/// colours and curves with Flutter's types), so nothing here reads the
/// film: the page says what it is ([_Start]), and the sound, which is made
/// from the film, runs beside it in Flutter's test runner
/// (`package:blaq_reel/sound_host.dart`).
class BrowserHost {
  /// A render from [env].
  BrowserHost(this.env);

  /// The launch's environment.
  final Map<String, String> env;

  final _log = StringBuffer();
  final _launched = DateTime.now();

  void _say(String s) {
    final line = '[${DateTime.now().toIso8601String()}] $appLineMark$s';
    _log.writeln(line);
    stdout.writeln(line);
  }

  String _need(String key) {
    final v = env[key];
    if (v == null || v.isEmpty) {
      throw StateError('$key is not set: this command is launched by render');
    }
    return v;
  }

  /// Runs the render; the exit code.
  Future<int> run() async {
    final root = _need('BLAQ_REEL_ROOT');
    final out = _need('BLAQ_REEL_RENDER');
    final script = _need('BLAQ_REEL_SHOT');
    final build = _need('BLAQ_REEL_WEB');
    // <buildRoot>/build/web_reel
    final buildRoot = Directory(build).parent.parent.path;
    // Stills alone (`stills`), or stills before the film (`render
    // --stills`), or none.
    final stillsOnly = env['BLAQ_REEL_STILLS'] ?? '';
    final stillsPick = stillsOnly.isNotEmpty
        ? stillsOnly
        : env['BLAQ_REEL_STILLS_FIRST'] ?? '';
    final stillsOut = stillsOnly.isNotEmpty
        ? out
        : env['BLAQ_REEL_STILLS_OUT'] ?? '';
    final wantSound = env['BLAQ_REEL_SOUND'] != '0' && stillsOnly.isEmpty;
    // Each frame taken from the page's canvas and encoded there, unless
    // BLAQ_REEL_CAPTURE=readback: then read back and sent here.
    final canvas = env['BLAQ_REEL_CAPTURE'] != 'readback';
    final killed = <Process>[];
    HttpServer? server;
    ChromeProfile? profile;
    Process? chromeProcess;
    String? stem;
    try {
      _say('started: the browser lane');
      final ffmpeg = reelFfmpeg(root: root, environment: env);
      final chromePath = findChrome();
      if (chromePath == null) {
        throw StateError(
          'No Chrome or Chromium found for the browser lane: install '
          'Chrome, or set BLAQ_REEL_CHROME to one.',
        );
      }
      final blaqReelLib = _blaqReelLib(buildRoot);
      Directory(out).createSync(recursive: true);

      final ended = Completer<String?>(); // null: done; else why it failed
      void fail(String why) {
        if (!ended.isCompleted) ended.complete(why);
      }

      Map<String, Object?>? pageReport;
      String? gpu;
      _Start? start;
      FrameEncoder? encoder;
      StreamEncoder? fromPage;
      Process? soundHost;
      // Frames come two at a time and may arrive out of order: they are
      // written in theirs.
      final waiting = <int, Uint8List>{};
      var next = 0;
      var writing = Future<void>.value();
      // When Chrome first asked for something (the page is open), and
      // when the app in it did (its code is loaded and running).
      DateTime? pageOpen, appUp;
      // Each still's PNG, being written; and whether `stills.json` is.
      final stillFiles = <Future<void>>[];
      var stillsWritten = false;
      // `stills --changed`: the last sheet's stills whose PNG still holds
      // what was drawn, by key; the page draws only stills whose key is
      // not here. And each drawn still's hash, by file name, made here
      // (a page hashing 8 MB a still in JavaScript is slow).
      final keep = stillsPick.isNotEmpty && env['BLAQ_REEL_STILLS_KEEP'] == '1'
          ? await keptStills('$stillsOut/stills.json', ffmpeg)
          : const <String, KeptStill>{};
      final shas = <String, String>{};

      // What a render before this one left of its talk with its sound
      // host; then this render's, started now so it is ready by the time
      // the frames are.
      for (final f in Directory(out).listSync().whereType<File>()) {
        if (const [
          '.captions.json',
          '.mix.json',
          '.sound.json',
          '.frames.ok',
          '.frames.failed',
        ].any(f.path.endsWith)) {
          f.deleteSync();
        }
      }
      if (wantSound) {
        soundHost = await _startSoundHost(
          root: root,
          script: script,
          out: out,
          ffmpeg: ffmpeg,
        );
        if (soundHost != null) killed.add(soundHost);
      }

      // Chrome's profile, kept between renders unless
      // BLAQ_REEL_CHROME_PROFILE=fresh, and the page served on the port it
      // was last time: Chrome files what it compiled by the page's address.
      final kept = ChromeProfile.open(
        buildRoot,
        fresh: env['BLAQ_REEL_CHROME_PROFILE'] == 'fresh',
      );
      profile = kept;
      if (kept.why case final why?) _say('Chrome profile: fresh ($why)');
      HttpServer? onPort;
      if (kept.port case final port?) {
        try {
          onPort = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
        } on SocketException {
          // Taken by something else now: any port will do.
        }
      }
      server = onPort ?? await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final bound = server;
      kept.port = bound.port;
      bound.listen((req) async {
        final res = req.response;
        try {
          final path = req.uri.path;
          const base = '/blaq_reel/';
          if (!path.startsWith(base)) {
            final f = req.method == 'GET' ? servedFile(build, path) : null;
            if (f == null) {
              res.statusCode = HttpStatus.notFound;
            } else {
              res.headers
                ..set('Cross-Origin-Opener-Policy', 'same-origin')
                ..set('Cross-Origin-Embedder-Policy', 'require-corp');
              await _sendFile(req, f);
            }
            return;
          }
          final what = path.substring(base.length);
          if (req.method == 'GET') {
            if (what == 'job.json') {
              appUp ??= DateTime.now();
              _json(
                res,
                jsonEncode({
                  'script': File(script).readAsStringSync(),
                  'draft': env['BLAQ_REEL_DRAFT'] == '1',
                  'sound': wantSound,
                  // Whether the page may encode its own canvas.
                  'capture': canvas ? 'canvas' : 'readback',
                  'check': ?int.tryParse(env['BLAQ_REEL_CANVAS_CHECK'] ?? ''),
                  if (stillsPick.isNotEmpty) ...{
                    'stills': stillsPick,
                    'stillsOut': stillsOut,
                    'stillsOnly': stillsOnly.isNotEmpty,
                    // What a still's key holds beyond the script: this
                    // build. And the stills it may keep, with their size
                    // and the words that ran onto a screen.
                    'build': webBuildIdentity(build),
                    'keep': [
                      for (final e in keep.entries)
                        {
                          'key': e.key,
                          'w': e.value.width,
                          'h': e.value.height,
                          'words': e.value.words,
                        },
                    ],
                  },
                }),
              );
            } else if (what == 'captions.json') {
              // Asked for only by a film with a voice-over: answered once
              // its lines are voiced and timed.
              final file = File('${start!.stem}.captions.json');
              final result = File('${start!.stem}.sound.json');
              while (!file.existsSync() && !result.existsSync()) {
                await Future<void>.delayed(const Duration(milliseconds: 100));
              }
              _json(res, file.existsSync() ? file.readAsStringSync() : '[]');
            } else if (what == 'kept') {
              // A kept still's pixels, for the page's contact sheet.
              final k = keep[req.uri.queryParameters['key']];
              if (k == null) {
                res.statusCode = HttpStatus.notFound;
              } else {
                res.headers.contentType = ContentType.binary;
                res.add(k.rgba);
              }
            } else if (what.startsWith('lib/') && blaqReelLib != null) {
              final f = servedFile(blaqReelLib, what.substring(4));
              if (f == null) {
                res.statusCode = HttpStatus.notFound;
              } else {
                await _sendFile(req, f);
              }
            } else {
              res.statusCode = HttpStatus.notFound;
            }
            return;
          }
          final body = BytesBuilder(copy: false);
          await req.forEach(body.add);
          final bytes = body.takeBytes();
          switch (what) {
            case 'gpu':
              pageOpen ??= DateTime.now();
              gpu = utf8.decode(bytes);
              _say(
                softwareGpu(gpu!)
                    ? 'warning: Chrome is drawing on the CPU here ($gpu): '
                          'the browser lane is only worth it on a GPU'
                    : 'drawing on the GPU: $gpu',
              );
            case 'say':
              _say(utf8.decode(bytes).trimRight());
            case 'start':
              final s = start = _Start.fromJson(
                (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>(),
                out,
              );
              stem = s.stem;
            case 'capture':
              // How the page sends the film: H.264 from its canvas, or
              // each frame's pixels. Said once, before the first frame.
              final s = start!;
              final preset =
                  s.job?.preset ?? env['BLAQ_REEL_PRESET'] ?? 'medium';
              final crf = s.job?.crf ?? 18;
              if (utf8.decode(bytes) == 'canvas') {
                // Kept as Chrome encodes it: encoding it again beside the
                // drawing cost a fifth of the time and lost quality. And
                // written once, with the mix beside it, which the sound
                // host makes while the first frames are drawn.
                final host = soundHost;
                final e = fromPage = StreamEncoder.start(
                  s.file,
                  fps: s.fps,
                  frames: s.frames,
                  ffmpeg: ffmpeg,
                  sound: host == null ? null : _mixOf(s.stem, host),
                );
                unawaited(
                  e.started.then((p) => killed.add(p), onError: (Object _) {}),
                );
                _say('the film keeps Chrome\'s own H.264');
              } else {
                encoder = await FrameEncoder.start(
                  s.file,
                  width: s.width,
                  height: s.height,
                  fps: s.fps,
                  ffmpeg: ffmpeg,
                  preset: preset,
                  crf: crf,
                );
                _say('encoding with ffmpeg');
              }
            case 'frame':
              final n = int.parse(req.uri.queryParameters['n']!);
              waiting[n] = bytes;
              while (waiting.containsKey(next)) {
                final frame = waiting.remove(next)!;
                next++;
                final to = encoder!;
                writing = writing.then((_) => to.add(frame));
              }
              // The page waits here while FFmpeg is behind.
              await writing;
            case 'h264':
              // The page's stream, in order; it waits while FFmpeg is
              // behind.
              await fromPage!.add(bytes);
            case 'still':
              final q = req.uri.queryParameters;
              final name = q['file']!;
              if (!RegExp(r'^f\d{4,}-[\d.]+s\.png$').hasMatch(name)) {
                throw StateError('a still named $name');
              }
              Directory(stillsOut).createSync(recursive: true);
              shas[name] = frameSha256(bytes);
              stillFiles.add(
                writePng(
                  ffmpeg,
                  bytes,
                  int.parse(q['w']!),
                  int.parse(q['h']!),
                  '$stillsOut/$name',
                ),
              );
            case 'contact':
              Directory(stillsOut).createSync(recursive: true);
              File('$stillsOut/contact.png').writeAsBytesSync(bytes);
            case 'stills':
              final j = (jsonDecode(utf8.decode(bytes)) as Map)
                  .cast<String, Object?>();
              final png = Stopwatch()..start();
              await Future.wait(stillFiles);
              hashStills(j, drawn: shas, kept: keep);
              writeStillsJson(
                stillsOut,
                j,
                script: script,
                pngMs: png.elapsedMicroseconds / 1000,
                chromeMs: pageOpen?.difference(_launched).inMicroseconds,
                pageLoadMs: (pageOpen != null && appUp != null)
                    ? appUp!.difference(pageOpen!).inMicroseconds
                    : null,
              );
              stillsWritten = true;
              final keptHere = (j['kept'] as num?)?.toInt() ?? 0;
              _say(
                'drew ${(j['stills'] as List).length - keptHere} stills'
                '${keptHere > 0 ? ' and kept $keptHere' : ''} '
                '(${j['framesDrawn']} frames) in '
                '${((j['wallSeconds'] as num?) ?? 0).toStringAsFixed(1)}s; '
                'contact sheet $stillsOut/contact.png',
              );
            case 'report':
              pageReport = (jsonDecode(utf8.decode(bytes)) as Map)
                  .cast<String, Object?>();
            case 'done':
              if (!ended.isCompleted) ended.complete(null);
            case 'failed':
              fail(utf8.decode(bytes));
            default:
              res.statusCode = HttpStatus.notFound;
          }
        } on Object catch (e, st) {
          res.statusCode = HttpStatus.internalServerError;
          fail('$e\n$st');
        } finally {
          await res.close();
        }
      });

      // Frames read back are drawn at the stage's own size whatever the
      // window's; frames taken from the canvas need the window to be the
      // stage, pixel for pixel (see canvasWindow).
      final window = canvas && stillsOnly.isEmpty
          ? canvasWindow(
              File(script).readAsStringSync(),
              draft: env['BLAQ_REEL_DRAFT'] == '1',
            )
          : (width: 1080, height: 1920, scale: 1.0);
      final chrome = await Process.start(
        chromePath,
        chromeArguments(
          url: 'http://127.0.0.1:${bound.port}/',
          profile: kept.path,
          width: window.width,
          height: window.height,
          scale: window.scale,
          uncapped: canvas && stillsOnly.isEmpty,
          extra: chromeExtraArguments(env),
        ),
      );
      killed.add(chrome);
      chromeProcess = chrome;
      chrome.stdout.drain<void>().ignore();
      chrome.stderr.drain<void>().ignore();
      unawaited(
        chrome.exitCode.then(
          (code) => fail('Chrome quit before the film was drawn (exit $code)'),
        ),
      );
      // Stopped from outside (the watchdog, Ctrl-C, `render --cancel`):
      // Chrome and the sound host go too.
      for (final sig in [ProcessSignal.sigterm, ProcessSignal.sigint]) {
        try {
          sig.watch().listen((_) {
            for (final p in killed) {
              p.kill();
            }
            exit(130);
          });
        } on Object {
          // A signal this system does not have.
        }
      }

      final problem = await ended.future;
      if (problem != null) throw StateError(problem);
      if (stillsOnly.isNotEmpty) {
        if (!stillsWritten) throw StateError('the page sent no stills');
        chrome.kill();
        File('$out/stills.log.txt').writeAsStringSync('$_log');
        return 0;
      }
      final report = pageReport;
      final s = start;
      if (report == null ||
          s == null ||
          (encoder == null && fromPage == null)) {
        throw StateError('the page sent no report');
      }
      await writing;
      final came = fromPage?.frames ?? next;
      if (came != s.frames) {
        throw StateError('${s.frames} frames were due and $came came');
      }
      chrome.kill();
      _say('closing the clip');
      final close = Stopwatch()..start();
      await (fromPage?.close() ?? encoder!.close());
      final closed = close.elapsedMicroseconds / 1000;

      // The sound: its host has been voicing and timing while the frames
      // were drawn, and lays the mix under them now they are encoded.
      Object? laid;
      double? mixed;
      final host = soundHost;
      if (host != null) {
        File(
          '${s.stem}.frames.ok',
        ).writeAsStringSync(fromPage?.withSound ?? false ? 'laid' : '');
        final result = File('${s.stem}.sound.json');
        final gone = host.exitCode;
        var exited = false;
        unawaited(gone.then((_) => exited = true));
        while (!result.existsSync() && !exited) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
        if (!result.existsSync()) {
          throw StateError(
            'the sound could not be made: its host quit with no result '
            '(exit ${await gone}); see $out/sound-host.txt',
          );
        }
        final j = (jsonDecode(result.readAsStringSync()) as Map)
            .cast<String, Object?>();
        if (j['error'] != null) {
          throw StateError('the sound could not be made: ${j['error']}');
        }
        laid = j['sound'];
        mixed = (j['ms'] as num?)?.toDouble();
      }
      final done = DateTime.now();
      for (final f in [
        'captions.json',
        'mix.json',
        'sound.json',
        'frames.ok',
      ]) {
        final file = File('${s.stem}.$f');
        if (file.existsSync()) file.deleteSync();
      }

      final timings =
          (report['timings'] as Map?)?.cast<String, Object?>() ?? {};
      final ms = (timings['ms'] as Map?)?.cast<String, Object?>() ?? {};
      final seconds = s.frames / s.fps;
      final wall = (report['wallSeconds'] as num?)?.toDouble() ?? 0;
      File('${s.stem}.report.json').writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          ...report,
          'script': script,
          'clip': s.file,
          'lane': 'browser',
          'gpu': gpu,
          'encoder': fromPage != null ? 'browser' : 'ffmpeg',
          'sound': laid,
          'timings': {
            'at': {
              'main': _launched.toIso8601String(),
              // The launch's own first moment: Chrome's start and the
              // page's load are stretches of it, named below.
              'firstFrame': _launched.toIso8601String(),
              'done': done.toIso8601String(),
            },
            'ms': {
              if (pageOpen case final open?)
                'chrome': open.difference(_launched).inMicroseconds / 1000,
              if ((pageOpen, appUp) case (final open?, final up?))
                'pageLoad': up.difference(open).inMicroseconds / 1000,
              ...ms,
              'encoderClose': closed,
              'soundMix': ?mixed,
            },
          },
          'frameSha256': const <String>[],
        }),
      );
      _say(
        'rendered ${s.frames} frames (${seconds}s of video) in '
        '${wall.toStringAsFixed(2)}s: '
        '${(wall <= 0 ? 0 : seconds / wall).toStringAsFixed(2)}x real time',
      );
      File('${s.stem}.log.txt').writeAsStringSync('$_log');
      return 0;
    } on Object catch (e, st) {
      _say('failed: $e');
      if (stem != null) File('$stem.frames.failed').writeAsStringSync('');
      File('$out/error.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('$e\n$st');
      return 1;
    } finally {
      for (final p in killed) {
        p.kill();
      }
      await server?.close(force: true);
      await profile?.release(chromeProcess);
    }
  }

  /// Sends [f] as the answer to [req], marked so Chrome keeps it but asks
  /// each time whether it changed (an unchanged file is answered with 304
  /// and no body). Chrome keeps the code it compiled from a script or a
  /// WebAssembly module beside the copy it keeps of the file, so a page
  /// sent as `no-store` is compiled again on every render.
  static Future<void> _sendFile(HttpRequest req, File f) async {
    final res = req.response;
    final stat = f.statSync();
    final tag = '"${stat.size}-${stat.modified.microsecondsSinceEpoch}"';
    res.headers
      ..set(HttpHeaders.contentTypeHeader, mimeOf(f.path))
      ..set(HttpHeaders.cacheControlHeader, 'no-cache')
      ..set(HttpHeaders.etagHeader, tag);
    if (req.headers.value(HttpHeaders.ifNoneMatchHeader) == tag) {
      res.statusCode = HttpStatus.notModified;
      return;
    }
    await res.addStream(f.openRead());
  }

  /// Answers with [json] as UTF-8: a script's words are not all Latin-1,
  /// which is what a response writes text as.
  static void _json(HttpResponse res, String json) {
    res.headers.set(
      HttpHeaders.contentTypeHeader,
      'application/json; charset=utf-8',
    );
    res.add(utf8.encode(json));
  }

  /// Starts the sound host (`SoundHostBuild`): Flutter's own runner on the
  /// program the build compiled, with what it needs in its environment.
  /// Its own lines are said as they come; all of its output goes to
  /// `sound-host.txt` in [out]. Null when there is no sound host here (no
  /// runner on this machine, or `--no-build` before one was made): the
  /// film is then silent, and says so.
  Future<Process?> _startSoundHost({
    required String root,
    required String script,
    required String out,
    required String ffmpeg,
  }) async {
    final build = SoundHostBuild(root);
    final launch = build.launch;
    if (launch == null ||
        !File(build.kernel).existsSync() ||
        !File(launch.executable).existsSync()) {
      _say(
        'note: no sound host here (${launch == null ? 'Flutter ships no runner for this machine' : 'it is not built: leave out --no-build'}): '
        'the film is silent',
      );
      return null;
    }
    final p = await Process.start(
      launch.executable,
      launch.arguments,
      workingDirectory: root,
      environment: {
        'BLAQ_REEL_ROOT': root,
        'BLAQ_REEL_SHOT': script,
        'BLAQ_REEL_RENDER': out,
        'BLAQ_REEL_FFMPEG': ffmpeg,
      },
    );
    final log = File('$out/sound-host.txt').openWrite();
    void line(String l) {
      log.writeln(l);
      final i = l.indexOf(soundLineMark);
      if (i >= 0) _say(l.substring(i + soundLineMark.length));
    }

    for (final stream in [p.stdout, p.stderr]) {
      stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(line, onError: (Object _) {});
    }
    unawaited(p.exitCode.then((_) => log.close()));
    return p;
  }

  /// The `lib/` of the blaq_reel package the web build was made with (its
  /// bundled fonts are read from there), from [buildRoot]'s package list;
  /// null when it cannot be found.
  String? _blaqReelLib(String buildRoot) {
    final config = File('$buildRoot/.dart_tool/package_config.json');
    if (!config.existsSync()) return null;
    final pkg = packageRoots(
      config.readAsStringSync(),
      config.uri,
    )['blaq_reel'];
    return pkg == null ? null : '$pkg/lib';
  }
}

/// What the page says the film is, before its first frame: the command
/// names the film's file and starts its encoder from this.
class _Start {
  _Start(
    this.name,
    this.width,
    this.height,
    this.fps,
    this.frames,
    this.job,
    this.out,
  );

  factory _Start.fromJson(Map<String, Object?> j, String out) => _Start(
    '${j['name']}',
    (j['width']! as num).toInt(),
    (j['height']! as num).toInt(),
    (j['fps']! as num).toInt(),
    (j['frames']! as num).toInt(),
    j['job'] is Map
        ? ExportJob.fromJson((j['job']! as Map).cast<String, Object?>())
        : null,
    out,
  );

  final String name, out;
  final int width, height, fps, frames;

  /// The draft's job, when the render is one.
  final ExportJob? job;

  /// The film's file: `<out>/<film>.mp4`, as every lane writes it.
  String get file => '$out/$name.mp4';

  /// [file] without its extension.
  String get stem => '$out/$name';
}

/// How `render --lane browser` starts the host: this same program again
/// (the Dart that runs it, its packages, its script) with `browser-host`.
({String executable, List<String> arguments}) browserHostLaunch() => (
  executable: Platform.resolvedExecutable,
  arguments: [
    if (Platform.packageConfig case final p?) '--packages=$p',
    Platform.script.toFilePath(),
    'browser-host',
  ],
);

/// A still of the last sheet that `stills --changed` may keep: its PNG,
/// read back and checked against the hash `stills.json` gives it.
class KeptStill {
  /// A still kept from [file], [width] × [height], its pixels [rgba]
  /// hashing to [sha], with the [words] that ran onto a screen in it.
  const KeptStill({
    required this.file,
    required this.sha,
    required this.rgba,
    required this.width,
    required this.height,
    this.words = const [],
  });

  /// Its PNG.
  final String file;

  /// Its pixels' SHA-256.
  final String sha;

  /// Its pixels, RGBA.
  final Uint8List rgba;

  /// Its size in pixels.
  final int width, height;

  /// Words over the frame that ran onto a phone's screen.
  final List<String> words;
}

/// The stills of the sheet `stills.json` at [path] describes that can be
/// kept, by key: each with a key and a hash whose PNG is there, the
/// sheet's size, and pixels that hash to what was drawn. None when there
/// is no sheet, or it was written before keys.
Future<Map<String, KeptStill>> keptStills(String path, String ffmpeg) async {
  final f = File(path);
  if (!f.existsSync()) return const {};
  final Map<String, Object?> j;
  try {
    j = (jsonDecode(f.readAsStringSync()) as Map).cast<String, Object?>();
  } on FormatException {
    return const {};
  }
  final size = j['size'];
  if (size is! List || size.length != 2) return const {};
  final w = (size[0] as num).toInt(), h = (size[1] as num).toInt();
  final kept = <String, KeptStill>{};
  await Future.wait([
    for (final s
        in (j['stills'] as List? ?? const []).cast<Map<String, Object?>>())
      if (s case {
        'key': final String key,
        'sha256': final String sha,
        'file': final String file,
      })
        () async {
          final rgba = await readPng(ffmpeg, file, w, h);
          if (rgba == null || frameSha256(rgba) != sha) return;
          kept[key] = KeptStill(
            file: file,
            sha: sha,
            rgba: rgba,
            width: w,
            height: h,
            words: [
              for (final x in s['wordsOverScreen'] as List? ?? const []) '$x',
            ],
          );
        }(),
  ]);
  return kept;
}

/// Puts each still's hash into what the page said of the stills ([page]):
/// a drawn one's from [drawn] (by file name), a kept one's from [kept]
/// (by key), and copies a kept PNG to the name it has now when that
/// differs. A still with no hash gets no key, so it is never kept.
void hashStills(
  Map<String, Object?> page, {
  required Map<String, String> drawn,
  required Map<String, KeptStill> kept,
}) {
  for (final s
      in (page['stills'] as List? ?? const []).cast<Map<String, Object?>>()) {
    final file = '${s['file']}';
    final String? sha;
    if (s['kept'] == true) {
      final k = kept[s['key']];
      sha = k?.sha;
      if (k != null && k.file != file) File(k.file).copySync(file);
    } else {
      sha = drawn[file.split('/').last];
    }
    s['sha256'] = sha;
    if (sha == null) s['key'] = null;
  }
}

/// What a web build is, for a still's key: its code's size and time, so a
/// still drawn by another build is never kept.
String webBuildIdentity(String folder) {
  final f = File('$folder/main.dart.js');
  if (!f.existsSync()) return 'none';
  final st = f.statSync();
  return '${st.size}-${st.modified.millisecondsSinceEpoch}';
}

/// The PNG at [file] read back as RGBA through FFmpeg; null when it is not
/// there or not [width] × [height].
Future<Uint8List?> readPng(
  String ffmpeg,
  String file,
  int width,
  int height,
) async {
  if (!File(file).existsSync()) return null;
  final p = await Process.start(ffmpeg, [
    '-loglevel', 'error', //
    '-i', file,
    '-f', 'rawvideo',
    '-pix_fmt', 'rgba',
    'pipe:1',
  ]);
  p.stderr.drain<void>().ignore();
  final b = BytesBuilder(copy: false);
  await p.stdout.forEach(b.add);
  if (await p.exitCode != 0) return null;
  final bytes = b.takeBytes();
  return bytes.length == width * height * 4 ? bytes : null;
}

/// [rgba] (straight or opaque) as a PNG at [file], through FFmpeg, as the
/// render app writes each still.
Future<void> writePng(
  String ffmpeg,
  Uint8List rgba,
  int width,
  int height,
  String file,
) async {
  final p = await Process.start(ffmpeg, [
    '-y', '-loglevel', 'error', //
    '-f', 'rawvideo',
    '-pix_fmt', 'rgba',
    '-s', '${width}x$height',
    '-i', 'pipe:0',
    '-frames:v', '1',
    file,
  ]);
  p.stdout.drain<void>().ignore();
  final why = p.stderr.transform(const SystemEncoding().decoder).join();
  p.stdin.add(rgba);
  await p.stdin.close();
  if (await p.exitCode != 0) {
    throw StateError(
      'FFmpeg could not write $file (${width}x$height, '
      '${rgba.length} bytes): ${(await why).trim()}',
    );
  }
}

/// Writes `stills.json` into [out] from what the page said of the stills
/// ([page]), with the [script], the time the PNGs took to finish
/// ([pngMs]) and Chrome's start and the page's load (microseconds) added
/// to its timings; stills of an earlier sheet that are not this one's go,
/// as the render app leaves the folder.
void writeStillsJson(
  String out,
  Map<String, Object?> page, {
  required String script,
  required double pngMs,
  int? chromeMs,
  int? pageLoadMs,
}) {
  final stills = (page['stills'] as List? ?? const [])
      .cast<Map<String, Object?>>();
  final files = {for (final s in stills) '${s['file']}'};
  for (final f in Directory(out).listSync().whereType<File>()) {
    if (RegExp(r'/f\d{4,}-[\d.]+s\.png$').hasMatch(f.path) &&
        !files.contains(f.path)) {
      f.deleteSync();
    }
  }
  final timings = (page['timings'] as Map?)?.cast<String, Object?>() ?? {};
  final ms = (timings['ms'] as Map?)?.cast<String, Object?>() ?? {};
  File('$out/stills.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      ...page,
      'script': script,
      'timings': {
        ...timings,
        'ms': {
          'chrome': ?(chromeMs == null ? null : chromeMs / 1000),
          'pageLoad': ?(pageLoadMs == null ? null : pageLoadMs / 1000),
          ...ms,
          'png': pngMs,
        },
      },
    }),
  );
}

/// The WAV the sound host mixed for the film [stem] names, once it has
/// (`<film>.mix.json`); null when the film has nothing to hear, or the host
/// stopped first (its `<film>.sound.json` then says why).
Future<String?> _mixOf(String stem, Process host) async {
  final file = File('$stem.mix.json');
  var exited = false;
  unawaited(host.exitCode.then((_) => exited = true));
  while (!file.existsSync()) {
    if (exited || File('$stem.sound.json').existsSync()) return null;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  final j = jsonDecode(file.readAsStringSync()) as Map;
  return j['wav'] as String?;
}
