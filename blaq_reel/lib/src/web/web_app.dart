// A film drawn in a browser: the app's real screens on the 3D stage, built
// for the web and opened in headless Chrome by `blaq_reel render --lane
// browser`, so the film is drawn on the machine's GPU wherever Chrome
// reaches one (Flutter's own headless runner draws on the CPU off a Mac).
//
// The page has no files and no processes, so the command that opened it
// does that half: it serves this page, hands it the film's script and
// settings (`job.json`), and takes each frame's pixels, which it encodes,
// lays the sound under and reports on. Here the film is stepped on the
// frame clock exactly as the render app steps it ([FilmFrames]).
//
// Stills (`blaq_reel stills --lane browser`, and `render --stills`, which
// draws them before the film) are drawn here too, the way the render app
// draws them: each scene replayed from the frame it mounts on, the frames
// asked for captured and sent, and the contact sheet drawn here and sent
// whole. The command writes the files and `stills.json`.
import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../clock/frame_capture.dart';
import '../clock/frame_clock.dart';
import '../doc/film.dart';
import '../export/plan.dart';
import '../export/stills.dart' as plan;
import '../fonts.dart';
import '../ground.dart';
import '../reel.dart';
import '../shot/contact_sheet.dart';
import '../shot/film_frames.dart';
import '../shot/film_stage.dart';
import '../shot/shot_stage.dart' show shotPixelRatio;
import '../sound/captions.dart';
import '../spec.dart';
import '../stage3d/phone_model.dart';
import '../stage3d/stage.dart';

@JS('fetch')
external JSPromise<_Response> _fetch(JSString url, [_Init? init]);

extension type _Init._(JSObject _) implements JSObject {
  external factory _Init({JSString method, JSAny body});
}

extension type _Response._(JSObject _) implements JSObject {
  external bool get ok;
  external int get status;
  external JSPromise<JSString> text();
  external JSPromise<JSArrayBuffer> arrayBuffer();
}

/// Where the command that serves the page answers.
const _base = 'blaq_reel';

Future<void> _post(String path, Object body) async {
  final JSAny b = body is String ? body.toJS : (body as Uint8List).toJS;
  final r = await _fetch(
    '$_base/$path'.toJS,
    _Init(method: 'POST'.toJS, body: b),
  ).toDart;
  if (!r.ok) throw StateError('the render command answered ${r.status}');
}

Future<_Response> _get(String path) async {
  final r = await _fetch('$_base/$path'.toJS).toDart;
  if (!r.ok) throw StateError('no $path from the render command (${r.status})');
  return r;
}

/// Says [line] to the render command, which prints it as the render app's
/// own lines are printed. Never throws: a line lost is only a line.
Future<void> _say(String line) async {
  try {
    await _post('say', line);
  } on Object {
    // The command went away.
  }
}

/// Draws the film the render command names, in this page: the web twin of
/// `blaqReelStudio`'s render. The app's `app_reels/web_main.dart` is only
///
/// ```dart
/// void main() => blaqReelWeb(host: host, kit: kit);
/// ```
///
/// It is built with `flutter build web` and opened by `blaq_reel render
/// --lane browser`; opened by hand it has no command to ask and draws
/// nothing.
void blaqReelWeb({required ReelHost host, required ReelKit kit}) {
  FrameClock.run(() {
    WidgetsFlutterBinding.ensureInitialized();
    // The framework's errors go to the render's log at once, each kind
    // once: a screen that drew as an error must say why.
    final said = <String>{};
    void report(String what, Object? stack) {
      if (!said.add(what) || said.length > 20) return;
      _say('error: $what\n${stack ?? ''}');
    }

    FlutterError.onError = (d) => report(d.exceptionAsString(), d.stack);
    ui.PlatformDispatcher.instance.onError = (e, st) {
      report('$e', st);
      return true;
    };
    FrameClock.offClock(() async {
      try {
        await _WebRender(host, kit).run();
        await _post('done', '');
      } on Object catch (e, st) {
        try {
          await _post('failed', '$e\n$st');
        } on Object {
          // The command went away.
        }
      }
    });
  });
}

class _WebRender {
  _WebRender(this.host, this.kit);

  final ReelHost host;
  final ReelKit kit;

  final _stageKey = GlobalKey();
  final _time = ValueNotifier<Duration>(Duration.zero);

  /// The stage's handle: a new one each time the stage is mounted again.
  var _handle = FilmStageHandle();

  /// Counts the stage's mounts: a new count builds it afresh, as the
  /// render app mounts a scene anew for each run of stills.
  final _mounts = ValueNotifier<int>(0);

  /// Mounts the stage afresh, its screens built anew: what a scene first
  /// shown on the next frame drawn finds, as in a full render.
  void _remount() => FrameClock.instance.inApp(() {
    _handle = FilmStageHandle();
    _mounts.value++;
  });

  Future<void> run() async {
    final clock = FrameClock.instance;
    final launched = Stopwatch()..start();
    final job =
        (jsonDecode((await (await _get('job.json')).text().toDart).toDart)
                as Map)
            .cast<String, Object?>();
    var film = FilmDoc.fromScript('${job['script']}');
    // Stills asked for: the moments and where they go; with `stillsOnly`
    // they are all this launch draws (`stills`), else they come first
    // (`render --stills`).
    final stillsPick = switch (job['stills']) {
      final String w when w.isNotEmpty => plan.StillsPick.fromWords(w),
      _ => null,
    };
    final stillsOut = '${job['stillsOut'] ?? ''}';
    final stillsOnly = stillsPick != null && job['stillsOnly'] == true;
    final draft = job['draft'] == true ? draftJob(film, out: '') : null;
    if (draft != null && draft.fps != film.fps) {
      film = film.copy()
        ..fps = draft.fps
        ..tidy();
    }
    final fit = draft?.fit;
    final ratio = fit?.ratio ?? shotPixelRatio;
    final size = fit != null
        ? Size(fit.pointsWidth, fit.pointsHeight)
        : Size(film.width / shotPixelRatio, film.height / shotPixelRatio);
    final width = fit?.width ?? film.width, height = fit?.height ?? film.height;
    // The command names the film's file and starts its encoder from this.
    if (!stillsOnly) {
      await _post(
        'start',
        jsonEncode({
          'name': film.name,
          'width': width,
          'height': height,
          'fps': film.fps,
          'frames': film.frames,
          if (draft != null) 'job': draft.toJson(),
        }),
      );
    }
    if (!stillsOnly && draft == null && film.export.motionBlur != null) {
      await _say(
        'note: the browser lane draws no motion blur yet: this film is '
        'drawn without it (--lane headless draws it)',
      );
    }
    // A voice-over's captions are drawn on the frames, so the lines are
    // voiced and timed first: the command answers once they are.
    final voiced = film.sounds.any((s) => s.clip is VoiceClip);
    final captions = !stillsOnly && job['sound'] == true && voiced
        ? _captions(
            jsonDecode(
              (await (await _get('captions.json')).text().toDart).toDart,
            ),
          )
        : null;
    if (stillsOnly && voiced) {
      await _say(
        'note: stills drawn in a browser carry no captions (the film does): '
        '--lane headless draws them with the captions',
      );
    }
    if (!stillsOnly) {
      await _say(
        'rendering ${draft == null ? film.name : '${draft.id} (${draft.label})'}: '
        '${width}x$height at ${film.fps} fps, ${film.frames} frames, '
        '${film.scenes.length} scene${film.scenes.length == 1 ? '' : 's'}',
      );
    }

    // BlaqReel's own fonts come from the command (a page has no package
    // folder to read); the app's are in the web build's assets.
    bundledFileReader = (path) async => (await (await _get(
      'lib/$path',
    )).arrayBuffer().toDart).toDart.asUint8List();
    final watch = Stopwatch()..start();
    final spent = <String, double>{};
    Future<T> timed<T>(String name, Future<T> Function() body) async {
      final w = Stopwatch()..start();
      try {
        return await body();
      } finally {
        spent[name] = (spent[name] ?? 0) + w.elapsedMicroseconds / 1000;
      }
    }

    await timed('fonts', loadBundledFonts);
    await timed('groundShaders', GroundShaders.load);
    await timed('hostPrepare', () async => host.prepare?.call());
    final spec = PhoneSpec(screen: kit.device.size, bezel: kit.device.bezel);
    await timed('stage3d', () => Stage3DScene.create(spec: spec));
    final pool = Stage3DPool(spec);
    await _say('the 3D stage is up');

    clock.inApp(
      () => runApp(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: MediaQuery(
                  data: MediaQueryData(size: size, devicePixelRatio: ratio),
                  child: RepaintBoundary(
                    key: _stageKey,
                    child: SizedBox.fromSize(
                      size: size,
                      child: ValueListenableBuilder<int>(
                        valueListenable: _mounts,
                        builder: (_, mount, _) => FilmStage(
                          key: ValueKey(mount),
                          host: host,
                          kit: kit,
                          film: film,
                          pool: pool,
                          time: _time,
                          handle: _handle,
                          pixelRatio: ratio,
                          onClock: true,
                          frameSize: fit == null ? null : size,
                          fovScale: fit?.fovScale ?? 1,
                          captions: captions,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // The browser's own frames for a moment, so what loads as the page
    // starts (the first screen's pictures) has, before frames are held.
    await FrameClock.realPause(const Duration(milliseconds: 600));
    await _say('no warm-up pass');

    final frames = FilmFrames(
      film: () => film,
      handle: () => _handle,
      time: _time,
      warn: (line) => unawaited(_say(line)),
    );
    if (stillsPick != null) {
      await _stills(
        film: film,
        frames: frames,
        pick: stillsPick,
        out: stillsOut,
        ratio: ratio,
        spent: spent,
        pageStart: launched.elapsedMilliseconds - watch.elapsedMilliseconds,
      );
      if (stillsOnly) return;
      frames.runFrom = 0;
      // The film starts on a stage mounted afresh, as a full render does.
      _remount();
    }
    final total = film.frames;
    final checks = <Map<String, Object?>>[];
    var drawUs = 0, readUs = 0, sendUs = 0, redraws = 0;
    // A frame's pixels are sent while the next is drawn: at most two wait.
    final sending = <Future<void>>[];
    final clockWatch = Stopwatch()..start();
    clock.hold();
    var told = -10000;
    for (var n = 0; n < total; n++) {
      final one = Stopwatch()..start();
      redraws += await frames.frame(n);
      final drawn = one.elapsedMicroseconds;
      final shot = await captureFrame(_stageKey, pixelRatio: ratio);
      if (shot.width != width || shot.height != height) {
        throw StateError(
          'captured ${shot.width}x${shot.height}, not ${width}x$height',
        );
      }
      final read = one.elapsedMicroseconds;
      sending.add(_post('frame?n=$n&w=$width&h=$height', shot.rgba));
      while (sending.length > 2) {
        await sending.removeAt(0);
      }
      final sent = one.elapsedMicroseconds;
      drawUs += drawn;
      readUs += read - drawn;
      sendUs += sent - read;
      checks.add(frames.check(n, film.frameAt(n)));
      // A line now and then keeps the command's progress up to date.
      if (clockWatch.elapsedMilliseconds - told > 500 || n == total - 1) {
        told = clockWatch.elapsedMilliseconds;
        unawaited(_say('frame ${n + 1} of $total'));
      }
    }
    final sendWatch = Stopwatch()..start();
    await Future.wait(sending);
    sendUs += sendWatch.elapsedMicroseconds;
    clock.release();
    final per = total * 1000.0;
    await _post(
      'report',
      jsonEncode({
        'shot': film.name,
        if (draft != null) 'job': draft.toJson(),
        'size': [width, height],
        'fps': film.fps,
        'frames': total,
        'scenes': [
          for (var i = 0; i < film.scenes.length; i++)
            {
              'name': film.scenes[i].name,
              'startFrame': film.startFrame(i),
              'frames': film.scenes[i].frames,
            },
        ],
        'joins': [
          for (var k = 0; k < film.joins.length; k++)
            {
              ...film.joins[k].toJson(),
              'frames': film.joinFrames(k),
              'morphs': [for (final m in film.morphsAt(k)) m.name],
            },
        ],
        'seeThrough': false,
        'videoSeconds': total / film.fps,
        'wallSeconds': clockWatch.elapsedMicroseconds / 1e6,
        'speedVsRealTime':
            (total / film.fps) / (clockWatch.elapsedMicroseconds / 1e6),
        'msPerFrame': {
          'drawAndSettle': drawUs / per,
          'captureReadback': readUs / per,
          'sha256': 0,
          'toFfmpeg': sendUs / per,
        },
        'settleRedraws': redraws,
        'compiledTo': kIsWasm ? 'wasm' : 'js',
        'droppedEngineFrames': clock.dropped,
        'ignoredPointerEvents': clock.ignoredPointers,
        'heldEvents': clock.heldEvents,
        'channelMessagesAnsweredByClock': clock.heldChannelMessages,
        'timersFiredOnClock': FrameClock.timers.fired,
        'timersStillWaiting': FrameClock.timers.waiting,
        'timings': {
          'ms': {
            ...spent,
            'pageStart':
                launched.elapsedMilliseconds - watch.elapsedMilliseconds,
            'frames': clockWatch.elapsedMicroseconds / 1000,
          },
        },
        'checks': checks,
      }),
    );
  }

  /// Draws the stills [pick] asks of [film] and sends them, with their
  /// contact sheet and what `stills.json` says, to the command, which
  /// writes them into [out]: each run of frames on a stage mounted afresh
  /// from the frame its scene mounts on, as the render app draws them, so
  /// a still is the frame a full render draws there.
  Future<void> _stills({
    required FilmDoc film,
    required FilmFrames frames,
    required plan.StillsPick pick,
    required String out,
    required double ratio,
    required Map<String, double> spent,
    required int pageStart,
  }) async {
    final clock = FrameClock.instance;
    final spans = [
      for (var i = 0; i < film.scenes.length; i++)
        plan.SceneSpan(
          film.scenes[i].name,
          film.startFrame(i),
          film.endFrame(i),
        ),
    ];
    final picked = plan.stillsOf(pick, spans, film.fps);
    if (picked.isEmpty) throw StateError('no stills to draw');
    final runs = plan.stillRuns([for (final s in picked) s.frame], spans);
    final drawing = runs.fold(0, (a, r) => a + r.frames);
    await _say(
      'stills of ${film.name}: ${picked.length} moments, drawing $drawing of '
      '${film.frames} frames in ${runs.length} run${runs.length == 1 ? '' : 's'}',
    );
    final watch = Stopwatch()..start();
    final rgba = <int, Uint8List>{};
    final over = <int, List<String>>{};
    var width = 0, height = 0, drawn = 0, done = 0, told = -10000;
    // A still's pixels are sent while the next frames are drawn.
    final sending = <Future<void>>[];
    for (final run in runs) {
      clock.hold();
      frames.runFrom = run.from;
      _remount();
      final want = run.capture.toSet();
      try {
        for (var n = run.from; n < run.to; n++) {
          await frames.frame(n);
          drawn++;
          if (want.contains(n)) {
            final shot = await captureFrame(_stageKey, pixelRatio: ratio);
            (width, height) = (shot.width, shot.height);
            rgba[n] = shot.rgba;
            over[n] = _handle.wordsOverScreens();
            final still = picked.firstWhere((s) => s.frame == n);
            sending.add(
              _post(
                'still?file=${Uri.encodeQueryComponent(still.fileName)}'
                '&w=${shot.width}&h=${shot.height}',
                shot.rgba,
              ),
            );
            while (sending.length > 2) {
              await sending.removeAt(0);
            }
            done++;
          }
          if (watch.elapsedMilliseconds - told > 1000) {
            told = watch.elapsedMilliseconds;
            unawaited(
              _say(
                'frame $drawn of $drawing ($done of ${picked.length} stills)',
              ),
            );
          }
        }
      } finally {
        clock.release();
      }
      await FrameClock.realPause(const Duration(milliseconds: 100));
    }
    await _say('frame $drawn of $drawing ($done of ${picked.length} stills)');
    await Future.wait(sending);
    final drawnIn = watch.elapsedMicroseconds / 1000;
    final sheetWatch = Stopwatch()..start();
    final sheet = await drawContactSheet(
      layout: plan.ContactSheetLayout(
        picked.length,
        frameWidth: width,
        frameHeight: height,
      ),
      stills: [for (final s in picked) rgba[s.frame]!],
      // The browser's own font has no arrow: a join reads `a > b`.
      labels: [for (final s in picked) s.label.replaceAll('→', '>')],
      frameWidth: width,
      frameHeight: height,
      title:
          '${film.name} · ${film.scenes.length} scene'
          '${film.scenes.length == 1 ? '' : 's'} · '
          '${film.duration.toStringAsFixed(2)}s · ${picked.length} stills',
    );
    await _post('contact', sheet);
    final seconds = watch.elapsedMicroseconds / 1e6;
    await _post(
      'stills',
      jsonEncode({
        'film': film.name,
        'size': [width, height],
        'fps': film.fps,
        'filmFrames': film.frames,
        'pick': pick.words,
        'contactSheet': '$out/contact.png',
        'framesDrawn': drawing,
        'kept': 0,
        'runs': [
          for (final r in runs) {'from': r.from, 'capture': r.capture},
        ],
        'wallSeconds': seconds,
        'lane': 'browser',
        'stills': [
          for (final s in picked)
            {
              'frame': s.frame,
              'seconds': s.seconds,
              'scenes': s.scenes,
              'file': '$out/${s.fileName}',
              // Neither is made here: a browser's stills are always drawn
              // again (`--changed` keeps none).
              'sha256': null,
              'key': null,
              'kept': false,
              if (over[s.frame] case final w? when w.isNotEmpty)
                'wordsOverScreen': w,
            },
        ],
        'displayChanged': false,
        'heldEvents': clock.heldEvents,
        'timings': {
          'ms': {
            ...spent,
            'pageStart': pageStart,
            'draw': drawnIn,
            'contactSheet': sheetWatch.elapsedMicroseconds / 1000,
          },
        },
      }),
    );
  }

  /// The voice-over's captions the command timed, as it sends them:
  /// phrases of `[from, to, [word, start, end], …]`.
  static CaptionTrack? _captions(Object? json) {
    if (json is! List || json.isEmpty) return null;
    return CaptionTrack([
      for (final p in json.cast<List<Object?>>())
        CaptionPhrase(
          [
            for (final w in p.skip(2).cast<List<Object?>>())
              CaptionWord(
                '${w[0]}',
                (w[1]! as num).toDouble(),
                (w[2]! as num).toDouble(),
              ),
          ],
          (p[0]! as num).toDouble(),
          (p[1]! as num).toDouble(),
        ),
    ]);
  }
}
