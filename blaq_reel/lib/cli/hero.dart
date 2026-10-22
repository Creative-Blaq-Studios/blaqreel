/// `blaq_reel hero`: 3D hero clips of the app's own screens, rendered
/// offline in headless Chrome by the WebGL renderer shipped in
/// `lib/hero/`.
///
/// A small local server hands the page its job (the scene, resolved, and
/// the pictures it needs) and takes each frame back as a PNG; frames land
/// in `<out>/hero/<name>/<format>/`, a `hero.json` beside them records what
/// they were made from, and FFmpeg encodes them into `<name>-<format>.mp4`.
/// Frames are kept by a key of the scene, its pictures, the renderer and
/// the GPU, so an unchanged scene is never drawn twice.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:args/command_runner.dart';

import '../src/hero/clip.dart';
import '../src/hero/hash.dart';
import '../src/hero/scene.dart';
import 'categories.dart';
import 'files.dart';
import 'project.dart';

/// The renderer's folder: `lib/hero/` in the blaq_reel package, or
/// `BLAQ_REEL_HERO_DIR`. Found through the package config, from the
/// isolate (under `dart run`) or the nearest `.dart_tool/package_config
/// .json` (under `flutter test`, which cannot resolve package URIs).
String heroRendererDir() {
  final env = Platform.environment['BLAQ_REEL_HERO_DIR'];
  if (env != null && env.isNotEmpty) return env;
  try {
    final uri = Isolate.resolvePackageUriSync(
      Uri.parse('package:blaq_reel/hero/index.html'),
    );
    if (uri != null) return File.fromUri(uri).parent.path;
  } on UnsupportedError {
    // Read the package config below.
  }
  for (
    Directory? d = Directory.current.absolute;
    d != null;
    d = d.parent.path == d.path ? null : d.parent
  ) {
    final config = File('${d.path}/.dart_tool/package_config.json');
    if (!config.existsSync()) continue;
    final json = jsonDecode(config.readAsStringSync());
    for (final p
        in (json is Map ? json['packages'] as List? : null) ?? const []) {
      if (p is! Map || p['name'] != 'blaq_reel') continue;
      final root = config.uri.resolve('${p['rootUri']}/');
      final lib = root.resolve('${p['packageUri'] ?? 'lib/'}');
      final dir = Directory.fromUri(lib.resolve('hero/'));
      if (File('${dir.path}/index.html').existsSync()) {
        return dir.path.endsWith('/')
            ? dir.path.substring(0, dir.path.length - 1)
            : dir.path;
      }
    }
    break;
  }
  throw const CliError(
    'Cannot find the hero renderer (package:blaq_reel/hero/). '
    'Run `dart pub get` in the app.',
  );
}

/// The moods' presets, from `presets/<mood>.json` in [rendererDir].
Map<String, Map<String, Object?>> loadHeroPresets(String rendererDir) => {
  for (final mood in heroMoods)
    if (File('$rendererDir/presets/$mood.json').existsSync())
      mood:
          (jsonDecode(
                    File('$rendererDir/presets/$mood.json').readAsStringSync(),
                  )
                  as Map)
              .cast<String, Object?>(),
};

/// A hash of every file the renderer is made of, so a change to it
/// renders scenes again.
String heroRendererHash(String rendererDir) {
  final h = HeroHash();
  final files =
      Directory(rendererDir)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => !f.path.endsWith('.DS_Store'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in files) {
    h.string(f.path.substring(rendererDir.length));
    h.file(f);
  }
  return h.hex;
}

/// The cache key without the GPU: the job (with each picture as its
/// contents' hash) and the renderer.
String heroInputsKey(
  Map<String, Object?> job,
  List<String> textures,
  String rendererHash,
) {
  final h = HeroHash()
    ..string(jsonEncode(job))
    ..string(rendererHash);
  for (final t in textures) {
    h.file(File(t));
  }
  return h.hex;
}

/// The full cache key: [inputsKey] on [gpu].
String heroKey(String inputsKey, String gpu) =>
    (HeroHash()
          ..string(inputsKey)
          ..string(gpu))
        .hex;

/// A render the page reported as failed, or that stopped.
class HeroRenderError implements Exception {
  /// What went wrong.
  final String message;

  /// An error.
  const HeroRenderError(this.message);

  @override
  String toString() => message;
}

/// The server the renderer page talks to:
///
/// - `GET /` and the renderer's files from [rendererDir];
/// - `GET /job`: [job]; `GET /tex/<i>`: the picture [textures] lists at i;
/// - `POST /ready` `{gpu, software}`: completes [ready];
/// - `GET /next`: `{"frame": i}` from [frames] in turn, then
///   `{"done": true}`;
/// - `POST /frame/<i>`: the PNG, handed to [onFrame] with the page's
///   `X-Render-Ms`; once every frame is in, [done] completes (with no
///   frames to draw, the caller completes it);
/// - `POST /error` `{message}`: [done] fails with it.
class HeroServer {
  /// Where the page and its scripts are.
  final String rendererDir;

  /// The job, as the page reads it.
  final Map<String, Object?> job;

  /// The pictures behind `tex/<i>`.
  final List<String> textures;

  /// The frames to render, in order.
  final List<int> frames;

  /// Takes each frame as it arrives.
  final FutureOr<void> Function(int frame, Uint8List png, double ms) onFrame;

  /// A server.
  HeroServer({
    required this.rendererDir,
    required this.job,
    required this.textures,
    required this.frames,
    required this.onFrame,
  });

  HttpServer? _server;
  var _next = 0;
  final _received = <int>{};

  /// What the page said once its scene was built: `gpu`, `software`.
  final ready = Completer<Map<String, Object?>>();

  /// Completes when every frame is in; fails if the page reports an error.
  final done = Completer<void>();

  /// When the page last did anything, for noticing a stall.
  DateTime lastHeard = DateTime.now();

  /// The port it listens on, on 127.0.0.1.
  int get port => _server!.port;

  /// The page's address.
  String get url => 'http://127.0.0.1:$port/index.html';

  /// Starts listening on a free port.
  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen((req) => unawaited(_handle(req)));
    // A failure before the page is ready also fails [done], where it is
    // reported; this one need not be awaited.
    ready.future.ignore();
  }

  /// Stops listening.
  Future<void> close() async => _server?.close(force: true);

  void _fail(String message) {
    if (!done.isCompleted) done.completeError(HeroRenderError(message));
    if (!ready.isCompleted) ready.completeError(HeroRenderError(message));
  }

  static const _types = {
    'html': 'text/html; charset=utf-8',
    'js': 'text/javascript; charset=utf-8',
    'json': 'application/json',
    'png': 'image/png',
    'jpg': 'image/jpeg',
  };

  Future<void> _send(HttpRequest req, String type, List<int> body) async {
    req.response
      ..statusCode = 200
      ..headers.set('Content-Type', type)
      ..headers.set('Cache-Control', 'no-store')
      ..add(body);
    await req.response.close();
  }

  Future<void> _json(HttpRequest req, Object? body) =>
      _send(req, _types['json']!, utf8.encode(jsonEncode(body)));

  Future<void> _notFound(HttpRequest req) async {
    req.response.statusCode = 404;
    await req.response.close();
  }

  Future<void> _handle(HttpRequest req) async {
    lastHeard = DateTime.now();
    final path = req.uri.path;
    try {
      if (req.method == 'GET' && path == '/job') return await _json(req, job);
      if (req.method == 'GET' && path == '/next') {
        if (_next < frames.length) {
          return await _json(req, {'frame': frames[_next++]});
        }
        return await _json(req, {'done': true});
      }
      if (req.method == 'GET' && path.startsWith('/tex/')) {
        final i = int.tryParse(path.substring(5));
        if (i == null || i < 0 || i >= textures.length) {
          return await _notFound(req);
        }
        final f = File(textures[i]);
        if (!f.existsSync()) return await _notFound(req);
        return await _send(req, 'image/png', f.readAsBytesSync());
      }
      if (req.method == 'POST') {
        final body = await req.fold<BytesBuilder>(
          BytesBuilder(copy: false),
          (b, chunk) => b..add(chunk),
        );
        final bytes = body.takeBytes();
        if (path == '/ready') {
          final info = (jsonDecode(utf8.decode(bytes)) as Map)
              .cast<String, Object?>();
          if (!ready.isCompleted) ready.complete(info);
          return await _json(req, {'ok': true});
        }
        if (path == '/error') {
          final info = jsonDecode(utf8.decode(bytes));
          _fail('The renderer failed: ${info is Map ? info['message'] : info}');
          return await _json(req, {'ok': true});
        }
        if (path.startsWith('/frame/')) {
          final i = int.tryParse(path.substring(7));
          if (i == null || !frames.contains(i)) return await _notFound(req);
          final ms =
              double.tryParse(req.headers.value('x-render-ms') ?? '') ?? 0;
          try {
            await onFrame(i, bytes, ms);
          } on Object catch (e) {
            _fail('Could not keep frame $i: $e');
          }
          _received.add(i);
          await _json(req, {'ok': true});
          if (_received.length == frames.length && !done.isCompleted) {
            done.complete();
          }
          return;
        }
        return await _notFound(req);
      }
      // The renderer's own files, and nothing outside its folder.
      final rel = path == '/' ? 'index.html' : path.substring(1);
      if (rel.split('/').any((s) => s == '..' || s.startsWith('.'))) {
        return await _notFound(req);
      }
      final f = File('$rendererDir/$rel');
      if (!f.existsSync()) return await _notFound(req);
      final ext = rel.split('.').last;
      await _send(
        req,
        _types[ext] ?? 'application/octet-stream',
        f.readAsBytesSync(),
      );
    } on Object catch (e) {
      try {
        req.response.statusCode = 500;
        req.response.write('$e');
        await req.response.close();
      } on Object {
        // The page went away.
      }
    }
  }
}

/// Where Chrome (or Chromium) is: `BLAQ_REEL_CHROME` or `CHROME` if set,
/// else the usual places; null when there is none.
String? findChrome() {
  for (final k in ['BLAQ_REEL_CHROME', 'CHROME']) {
    final v = Platform.environment[k];
    if (v != null && v.isNotEmpty && File(v).existsSync()) return v;
  }
  if (Platform.isMacOS) {
    for (final p in [
      '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
      '/Applications/Chromium.app/Contents/MacOS/Chromium',
      '/Applications/Google Chrome Canary.app/Contents/MacOS/Google Chrome Canary',
      '${Platform.environment['HOME']}/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
    ]) {
      if (File(p).existsSync()) return p;
    }
    return null;
  }
  if (Platform.isWindows) {
    for (final base in [
      Platform.environment['PROGRAMFILES'],
      Platform.environment['PROGRAMFILES(X86)'],
      Platform.environment['LOCALAPPDATA'],
    ]) {
      if (base == null) continue;
      final p = '$base\\Google\\Chrome\\Application\\chrome.exe';
      if (File(p).existsSync()) return p;
    }
    return null;
  }
  for (final name in [
    'google-chrome',
    'google-chrome-stable',
    'chromium',
    'chromium-browser',
  ]) {
    try {
      final r = Process.runSync('which', [name]);
      final p = '${r.stdout}'.trim();
      if (r.exitCode == 0 && p.isNotEmpty) return p;
    } on ProcessException {
      return null;
    }
  }
  return null;
}

/// The flags Chrome is started with: headless, on the GPU (Metal on macOS),
/// never throttled, with a throwaway profile in [profile]. Extra flags come
/// from `BLAQ_REEL_CHROME_FLAGS`.
List<String> chromeFlags(String profile, String url) => [
  '--headless=new',
  '--user-data-dir=$profile',
  '--no-first-run',
  '--no-default-browser-check',
  '--disable-extensions',
  '--disable-background-networking',
  '--disable-sync',
  '--mute-audio',
  '--hide-scrollbars',
  '--disable-background-timer-throttling',
  '--disable-renderer-backgrounding',
  '--disable-backgrounding-occluded-windows',
  '--enable-gpu',
  '--ignore-gpu-blocklist',
  '--disable-gpu-watchdog',
  '--enable-unsafe-swiftshader',
  if (Platform.isMacOS) '--use-angle=metal',
  '--window-size=1280,720',
  ...?Platform.environment['BLAQ_REEL_CHROME_FLAGS']
      ?.split(' ')
      .where((f) => f.isNotEmpty),
  url,
];

/// What a render did.
class HeroResult {
  /// The folder of frames.
  final String dir;

  /// The video, if one was made.
  final String? video;

  /// Whether the frames were already there.
  final bool cached;

  /// How many frames were drawn this time.
  final int drawn;

  /// The GPU that drew them.
  final String gpu;

  /// Seconds a frame took on average, wall time, and on the GPU.
  final double wallPerFrame, gpuPerFrame;

  /// A result.
  const HeroResult({
    required this.dir,
    required this.video,
    required this.cached,
    required this.drawn,
    required this.gpu,
    this.wallPerFrame = 0,
    this.gpuPerFrame = 0,
  });
}

/// Renders hero scene [name] of [project]: reads its scene file
/// (`app_reels/hero/NAME.json`, or [scenePath]), finds its faces in the catalogue ([catalogue],
/// else the studio's, drawn first if it is missing), and draws every frame
/// not already kept for its key into [out] (the project's by default),
/// then the video. [only] draws just those frames and skips the video.
Future<HeroResult> renderHero(
  Project project,
  String name, {
  String? scenePath,
  String? format,
  bool draft = false,
  int? spp,
  String? catalogue,
  String? out,
  List<int>? only,
  bool video = true,
  void Function(String line)? log,
  void Function(int done, int total)? progress,
}) async {
  void say(String s) {
    if (log != null) {
      log(s);
    } else {
      stdout.writeln(s);
    }
  }

  final file = File(scenePath ?? '${project.reels}/hero/$name.json');
  if (!file.existsSync()) {
    throw CliError(
      'No hero scene at ${file.path}. Start one with '
      '`dart run blaq_reel hero new $name --mood studio`.',
    );
  }
  final rendererDir = heroRendererDir();
  final presets = loadHeroPresets(rendererDir);
  Object? json;
  try {
    json = jsonDecode(file.readAsStringSync());
  } on FormatException catch (e) {
    throw CliError('${file.path} is not JSON: ${e.message}');
  }
  final HeroScene scene;
  try {
    scene = HeroScene.parse(
      json,
      name: name,
      presets: presets,
      format: format,
      source: file.path,
    );
  } on HeroSceneError catch (e) {
    throw CliError('$e');
  }
  if (scene.leftOut.isNotEmpty) {
    say('  left out (no face given): ${scene.leftOut.join(', ')}');
  }
  final catDir = catalogue ?? '${project.out}/studio/catalogue';
  var cat = HeroCatalogue.load(catDir);
  if (cat == null && catalogue == null) {
    say('Drawing the app\'s screens for the catalogue first…');
    final code = await project.renderTest({'BLAQ_REEL_TASK': 'catalogue'});
    if (code != 0) throw CliError('Could not draw the catalogue.');
    cat = HeroCatalogue.load(catDir);
  }
  if (cat == null) throw CliError('No catalogue at $catDir (map.json).');
  final brand = heroBrand(project.reels);
  var s = scene;
  if (spp != null) {
    s = HeroScene(
      name: s.name,
      mood: s.mood,
      length: s.length,
      fps: s.fps,
      pixels: s.pixels,
      format: s.format,
      transparent: s.transparent,
      spp: spp,
      world: s.world,
      camera: s.camera,
      focus: s.focus,
      objects: s.objects,
      leftOut: s.leftOut,
    );
  }
  final ({Map<String, Object?> job, List<String> textures}) built;
  try {
    built = heroJob(s, cat, brand: brand, draft: draft, source: file.path);
  } on HeroSceneError catch (e) {
    throw CliError('$e');
  }
  final outRoot = out ?? project.out;
  final dir = heroFramesDir(outRoot, name, s.format, draft: draft);
  Directory(dir).createSync(recursive: true);
  final inputsKey = heroInputsKey(
    built.job,
    built.textures,
    heroRendererHash(rendererDir),
  );
  final inputs = heroInputs(
    scene: file,
    brand: brand,
    textures: built.textures,
  );
  final host = Platform.localHostname;
  final total = s.frames;
  final wanted = only ?? [for (var i = 0; i < total; i++) i];
  bool have(int i) => File('$dir/${heroFrameName(i)}').existsSync();
  final mp4 = heroVideo(outRoot, name, s.format, draft: draft);
  final was = HeroManifest.read(dir);
  Future<String?> encode() async {
    if (!video || only != null) return null;
    await _encode(
      project.ffmpeg,
      dir,
      s.fps,
      mp4,
      size: s.pixels,
      transparent: s.transparent,
    );
    return mp4;
  }

  // Unchanged on this machine: nothing to draw, no browser to start.
  if (was != null &&
      was.inputsKey == inputsKey &&
      was.host == host &&
      wanted.every(have)) {
    say('  unchanged since the last render: kept ${wanted.length} frames');
    final v = video && only == null
        ? (File(mp4).existsSync() ? mp4 : await encode())
        : null;
    return HeroResult(dir: dir, video: v, cached: true, drawn: 0, gpu: was.gpu);
  }

  final chrome = findChrome();
  if (chrome == null) {
    throw const CliError(
      'Hero clips render in Chrome, and no Chrome or Chromium was found. '
      'Install Google Chrome, or set BLAQ_REEL_CHROME to its path.',
    );
  }
  final times = <double>[];
  final pending = <int>[];
  var key = '';
  final server = HeroServer(
    rendererDir: rendererDir,
    job: built.job,
    textures: built.textures,
    frames: pending,
    onFrame: (i, png, ms) {
      File('$dir/${heroFrameName(i)}').writeAsBytesSync(png);
      times.add(ms);
      progress?.call(times.length, pending.length);
      if (times.length % 10 == 0 || times.length == pending.length) {
        say(
          '  frame ${times.length}/${pending.length}  '
          '${(ms / 1000).toStringAsFixed(2)} s',
        );
      }
    },
  );
  // The frames to draw are known once the page says which GPU it has.
  await server.start();
  final profile = Directory.systemTemp.createTempSync('blaq_reel_chrome');
  final process = await Process.start(
    chrome,
    chromeFlags(profile.path, server.url),
  );
  final chromeLog = StringBuffer();
  process.stderr
      .transform(utf8.decoder)
      .listen(
        (s) => chromeLog.write(s.length > 2000 ? s.substring(0, 2000) : s),
      );
  process.stdout.drain<void>().ignore();
  var exited = false;
  unawaited(
    process.exitCode.then((code) {
      exited = true;
      server._fail('Chrome closed (exit $code) before the render finished.');
    }),
  );
  final watch = Timer.periodic(const Duration(seconds: 5), (_) {
    // A page that never starts (its scripts did not load, the GPU process
    // hung) fails in a minute, so Chrome is closed rather than left behind.
    if (!server.ready.isCompleted &&
        DateTime.now().difference(server.lastHeard).inSeconds > 60) {
      server._fail('The renderer page did not start within a minute.');
    }
    if (DateTime.now().difference(server.lastHeard).inSeconds > 300) {
      server._fail('The renderer stopped answering for five minutes.');
    }
  });
  final started = DateTime.now();
  try {
    final info = await server.ready.future;
    final gpu = '${info['gpu']}';
    say('  GPU: $gpu');
    if (info['software'] == true) {
      stderr.writeln(
        '  ! Chrome is drawing without a GPU ($gpu): expect it to be about '
        '20–50× slower. Check that Chrome has hardware acceleration on.',
      );
    }
    key = heroKey(inputsKey, gpu);
    if (was == null || was.key != key) {
      // Made from something else: clear the old frames.
      for (final f in Directory(dir).listSync().whereType<File>()) {
        if (f.path.endsWith('.png')) f.deleteSync();
      }
    }
    pending.addAll(wanted.where((i) => !have(i)));
    HeroManifest(
      key: key,
      inputsKey: inputsKey,
      inputs: inputs,
      gpu: gpu,
      host: host,
      fps: s.fps,
      frames: total,
      spp: built.job['spp']! as int,
      size: [s.pixels.$1, s.pixels.$2],
      complete: false,
      transparent: s.transparent,
    ).write(dir);
    if (pending.isEmpty) {
      say('  every frame is already there');
      server.done.complete();
    } else {
      say(
        '  drawing ${pending.length} frame${pending.length == 1 ? '' : 's'} '
        'at ${built.job['spp']} samples a pixel…',
      );
    }
    await server.done.future;
    final wall = DateTime.now().difference(started).inMilliseconds / 1000;
    final complete = [for (var i = 0; i < total; i++) i].every(have);
    final avg = times.isEmpty
        ? 0.0
        : times.reduce((a, b) => a + b) / times.length;
    HeroManifest(
      key: key,
      inputsKey: inputsKey,
      inputs: inputs,
      gpu: gpu,
      host: host,
      fps: s.fps,
      frames: total,
      spp: built.job['spp']! as int,
      size: [s.pixels.$1, s.pixels.$2],
      complete: complete,
      transparent: s.transparent,
      msPerFrame: avg,
    ).write(dir);
    final perFrame = times.isEmpty ? 0.0 : wall / times.length;
    if (times.isNotEmpty) {
      say(
        '  ${times.length} frames in ${wall.toStringAsFixed(1)} s: '
        '${perFrame.toStringAsFixed(2)} s a frame '
        '(${(avg / 1000).toStringAsFixed(2)} s drawing)',
      );
    }
    return HeroResult(
      dir: dir,
      video: complete ? await encode() : null,
      cached: false,
      drawn: times.length,
      gpu: gpu,
      wallPerFrame: perFrame,
      gpuPerFrame: avg / 1000,
    );
  } on HeroRenderError catch (e) {
    final log = chromeLog.toString().trim();
    throw CliError(
      '$e${exited && log.isNotEmpty ? '\nChrome said:\n$log' : ''}',
    );
  } finally {
    watch.cancel();
    if (!exited) process.kill();
    await server.close();
    await process.exitCode.timeout(
      const Duration(seconds: 5),
      onTimeout: () => -1,
    );
    try {
      profile.deleteSync(recursive: true);
    } on FileSystemException {
      // Chrome may still hold a file for a moment; the system cleans it.
    }
  }
}

Future<void> _encode(
  String ffmpeg,
  String dir,
  int fps,
  String mp4, {
  required (int, int) size,
  bool transparent = false,
}) async {
  final input = ['-framerate', '$fps', '-i', '$dir/frame-%04d.png'];
  // A clear background shows on a mid grey in the video; the frames (and
  // a ProRes 4444 .mov) keep it clear for placing.
  final args = [
    '-y',
    '-hide_banner',
    '-loglevel',
    'error',
    ...input,
    if (transparent) ...[
      '-filter_complex',
      'color=c=0x808080:s=${size.$1}x${size.$2}:r=$fps[bg];'
          '[bg][0:v]overlay=shortest=1,format=yuv420p',
    ] else ...[
      '-pix_fmt',
      'yuv420p',
    ],
    '-c:v',
    'libx264',
    '-preset',
    'slow',
    '-crf',
    '16',
    '-movflags',
    '+faststart',
    mp4,
  ];
  final r = await Process.run(ffmpeg, args);
  if (r.exitCode != 0) {
    throw CliError('FFmpeg could not encode the clip:\n${r.stderr}');
  }
  if (transparent) {
    final mov = '${mp4.substring(0, mp4.length - 4)}.mov';
    await Process.run(ffmpeg, [
      '-y',
      '-hide_banner',
      '-loglevel',
      'error',
      ...input,
      '-c:v',
      'prores_ks',
      '-profile:v',
      '4',
      '-pix_fmt',
      'yuva444p10le',
      mov,
    ]);
  }
}

/// Lines for `doctor`: whether Chrome is there, for hero clips.
List<({bool ok, String name, String? fix})> heroDoctor() {
  final chrome = findChrome();
  return [
    (
      ok: chrome != null,
      name: chrome == null
          ? 'Chrome, for 3D hero clips'
          : 'Chrome for 3D hero clips: $chrome',
      fix: chrome == null
          ? 'Install Google Chrome, or set BLAQ_REEL_CHROME to Chrome or '
                'Chromium. It must have a GPU; without one (SwiftShader) '
                'rendering is about 20–50× slower.'
          : null,
    ),
  ];
}

/// `blaq_reel hero`: render, list and start hero scenes.
class HeroCommand extends Command<int> {
  @override
  String get category => jsonCategory;

  /// The command.
  HeroCommand() {
    addSubcommand(_HeroRender());
    addSubcommand(_HeroList());
    addSubcommand(_HeroNew());
  }

  @override
  String get name => 'hero';

  @override
  String get description =>
      '3D hero clips of the app\'s screens (app_reels/hero/), rendered in '
      'Chrome.';
}

class _HeroRender extends Command<int> {
  _HeroRender() {
    argParser
      ..addFlag(
        'draft',
        negatable: false,
        help:
            'A quick look: $heroDraftSpp samples a pixel, kept apart from '
            'the full render.',
      )
      ..addOption(
        'format',
        abbr: 'f',
        help:
            'wide, vertical, square or portrait; the scene\'s size by '
            'default.',
      )
      ..addOption('spp', help: 'Samples a pixel, over the scene\'s quality.')
      ..addOption(
        'frames',
        help: 'Only these frames (counted from 0), e.g. 0,60,119; no video.',
      )
      ..addOption(
        'catalogue',
        help:
            'A catalogue folder (map.json and its pictures) other than the '
            'studio\'s.',
      )
      ..addOption('out', help: 'Where hero/ goes, over reel.yaml\'s out.')
      ..addFlag('open', negatable: false, help: 'Open the video.');
  }

  @override
  String get name => 'render';

  @override
  String get description =>
      'Render app_reels/hero/<name>.json to frames and an MP4.';

  @override
  String get invocation =>
      'blaq_reel hero render <name> [--draft] [--format wide]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name a hero scene.', usage);
    final project = Project.find();
    final name = r.rest.first;
    final only = (r['frames'] as String?)
        ?.split(',')
        .map((x) => int.tryParse(x.trim()))
        .toList();
    if (only != null && only.any((x) => x == null || x < 0)) {
      throw UsageException('--frames: frame numbers from 0, e.g. 0,60', usage);
    }
    final spp = r['spp'] == null ? null : int.tryParse(r['spp'] as String);
    if (r['spp'] != null && (spp == null || spp < 1)) {
      throw UsageException('--spp: a whole number above 0', usage);
    }
    final draft = r['draft'] as bool;
    stdout.writeln('Rendering hero $name${draft ? ' (draft)' : ''}…');
    final result = await renderHero(
      project,
      name,
      format: r['format'] as String?,
      draft: draft,
      spp: spp,
      catalogue: r['catalogue'] as String?,
      out: r['out'] as String?,
      only: only?.cast<int>(),
    );
    stdout.writeln('  ✓ frames: ${result.dir}');
    if (result.video != null) {
      stdout
        ..writeln(
          '  ✓ ${result.video}  (${readableSize(File(result.video!).lengthSync())})',
        )
        ..writeln('    ${fileLink(result.video!)}');
      if (r['open'] as bool) await openFile(result.video!);
    }
    return 0;
  }
}

class _HeroList extends Command<int> {
  _HeroList() {
    argParser.addOption(
      'format',
      abbr: 'f',
      help: 'The format to report on; the scene\'s own by default.',
    );
  }

  @override
  String get name => 'list';

  @override
  String get description => 'The hero scenes, and whether each is rendered.';

  @override
  Future<int> run() async {
    final project = Project.find();
    final list = heroScenes(project, format: argResults!['format'] as String?);
    if (list.isEmpty) {
      stdout.writeln(
        'No hero scenes yet: `dart run blaq_reel hero new <name> --mood studio`.',
      );
    }
    for (final s in list) {
      stdout.writeln(
        '${s['name']}  ${s['mood'] ?? '?'}  ${s['length'] ?? '?'}s  '
        '${s['format']}: ${s['status']}',
      );
    }
    return 0;
  }
}

/// The project's hero scenes with their mood, length and state for
/// [format] (each scene's own size by default): `rendered`, `draft`, or
/// why not.
List<Map<String, Object?>> heroScenes(Project project, {String? format}) {
  final dir = Directory('${project.reels}/hero');
  if (!dir.existsSync()) return const [];
  final brand = heroBrand(project.reels);
  final files =
      dir
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return [
    for (final f in files)
      () {
        final name = f.uri.pathSegments.last.replaceAll('.json', '');
        Map<String, Object?> json;
        try {
          json = (jsonDecode(f.readAsStringSync()) as Map)
              .cast<String, Object?>();
        } on Object {
          return {'name': name, 'format': format ?? '?', 'status': 'not JSON'};
        }
        final size = json['size'];
        final fmt = format ?? (size is String ? size : 'wide');
        final full = heroFramesDir(project.out, name, fmt);
        final draft = heroFramesDir(project.out, name, fmt, draft: true);
        final why = heroStale(full, f, brand);
        final draftWhy = heroStale(draft, f, brand);
        final video = heroVideo(project.out, name, fmt);
        final draftVideo = heroVideo(project.out, name, fmt, draft: true);
        return {
          'name': name,
          'mood': json['mood'],
          'length': json['length'],
          'format': fmt,
          'status': why == null
              ? 'rendered'
              : draftWhy == null
              ? 'draft only'
              : why,
          'rendered': why == null,
          'drafted': draftWhy == null,
          if (File(video).existsSync())
            'video': video.substring(project.out.length + 1),
          if (File(draftVideo).existsSync())
            'draftVideo': draftVideo.substring(project.out.length + 1),
        };
      }(),
  ];
}

class _HeroNew extends Command<int> {
  _HeroNew() {
    argParser
      ..addOption(
        'mood',
        defaultsTo: 'studio',
        allowed: heroMoods,
        help: 'The preset to start from.',
      )
      ..addFlag('force', negatable: false, help: 'Overwrite the scene.');
  }

  @override
  String get name => 'new';

  @override
  String get description =>
      'Start app_reels/hero/<name>.json from a mood, with the app\'s first '
      'screen and parts on it.';

  @override
  String get invocation => 'blaq_reel hero new <name> [--mood orbit]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name the scene.', usage);
    final project = Project.find();
    final name = r.rest.first;
    final file = File('${project.reels}/hero/$name.json');
    if (file.existsSync() && !(r['force'] as bool)) {
      throw CliError('${file.path} is already there (--force replaces it).');
    }
    final cat = HeroCatalogue.load('${project.out}/studio/catalogue');
    final mood = r['mood'] as String;
    final scene = starterHeroScene(
      mood,
      loadHeroPresets(heroRendererDir())[mood] ?? const {},
      cat,
    );
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(scene)}\n',
    );
    stdout
      ..writeln('  ✓ ${file.path}')
      ..writeln('Next: `dart run blaq_reel hero render $name --draft`.');
    return 0;
  }
}

/// A first scene for [mood] from its [preset]: the preset's phone on the
/// catalogue's first screen that has parts, and its other faces on that
/// screen's largest parts.
Map<String, Object?> starterHeroScene(
  String mood,
  Map<String, Object?> preset,
  HeroCatalogue? cat,
) {
  final screens = [
    for (final s in (cat?.map['screens'] as List?) ?? const [])
      (s as Map).cast<String, Object?>(),
  ].where((s) => (s['kind'] ?? 'screen') == 'screen').toList();
  final withParts = screens.firstWhere(
    (s) => ((s['parts'] as List?) ?? const []).isNotEmpty,
    orElse: () => screens.isEmpty ? <String, Object?>{} : screens.first,
  );
  final id = '${withParts['id'] ?? 'home'}';
  final parts = [
    for (final p in (withParts['parts'] as List?) ?? const [])
      (p as Map).cast<String, Object?>(),
  ];
  double area(Map<String, Object?> p) {
    final r = p['rect']! as List;
    return ((r[2] as num) * (r[3] as num)).toDouble();
  }

  final big = [...parts]..sort((a, b) => area(b).compareTo(area(a)));
  final names = [
    for (final p in big)
      () {
        final n = '${p['name']}';
        // The nth of that name, in screen order.
        final nth = parts.where((x) => x['name'] == n).toList().indexOf(p) + 1;
        return nth > 1 ? '$id/$n#$nth' : '$id/$n';
      }(),
  ];
  final objects = <Map<String, Object?>>[];
  var next = 0;
  for (final o in (preset['objects'] as List?) ?? const []) {
    final m = (o as Map).cast<String, Object?>();
    final kind = m['kind'];
    if (kind == 'phone') {
      objects.add({'id': m['id'], 'face': id});
    } else if ((kind == 'card' ||
            (kind == 'glass' && (m['material'] as Map?)?['shape'] != 'cube')) &&
        next < names.length) {
      objects.add({'id': m['id'], 'face': names[next++]});
    }
  }
  return {
    'mood': mood,
    'length': preset['length'] ?? 4,
    'size': 'wide',
    'objects': objects,
  };
}

/// The studio's hero endpoints, for the editor's Media tab:
///
/// - `GET /api/hero?format=wide`: `{scenes, jobs}`, each scene as
///   [heroScenes] gives it, each job `{state, done, total, error}` by name;
/// - `POST /api/hero/render` `{name, format, draft}`: starts a render in
///   the background (one per scene at a time).
///
/// The videos are served from `/out/` like any other.
class HeroStudio {
  /// The app.
  final Project project;

  /// Renders a scene: [renderHero], or a stand-in in tests.
  final Future<HeroResult> Function(
    Project project,
    String name, {
    String? format,
    bool draft,
    void Function(String line)? log,
    void Function(int done, int total)? progress,
  })
  render;

  /// The endpoints for [project].
  HeroStudio(this.project, {this.render = _render});

  static Future<HeroResult> _render(
    Project project,
    String name, {
    String? format,
    bool draft = false,
    void Function(String line)? log,
    void Function(int done, int total)? progress,
  }) => renderHero(
    project,
    name,
    format: format,
    draft: draft,
    log: log,
    progress: progress,
  );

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

    if (path == '/api/hero' && req.method == 'GET') {
      await send({
        'scenes': heroScenes(
          project,
          format: req.uri.queryParameters['format'],
        ),
        'jobs': _jobs,
      });
      return true;
    }
    if (path == '/api/hero/render' && req.method == 'POST') {
      final body = jsonDecode(await utf8.decodeStream(req));
      final name = body is Map ? body['name'] : null;
      if (name is! String || name.isEmpty) {
        await send({'error': 'Which hero scene?'}, 400);
        return true;
      }
      if (_jobs[name]?['state'] == 'rendering') {
        await send({'error': '$name is already rendering'}, 409);
        return true;
      }
      final job = <String, Object?>{'state': 'rendering', 'done': 0};
      _jobs[name] = job;
      unawaited(() async {
        try {
          await render(
            project,
            name,
            format: (body as Map)['format'] as String?,
            draft: body['draft'] != false,
            log: (line) => job['log'] = line.trim(),
            progress: (done, total) => job
              ..['done'] = done
              ..['total'] = total,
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
