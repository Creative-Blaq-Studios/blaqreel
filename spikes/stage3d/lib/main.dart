// Step 1 spike: the layered 3D stage in a macOS app.
//
// Proof 5: a real 3D phone, light and floor shadow under an orbiting camera,
//          at the display's rate (frame timings over 12 s per mode).
// Proof 6: a live Flutter layer painted through the same camera sits on the
//          3D glass (corner markers found in captured frames, 72 angles).
// Proof 7: the cost of "Make 3D": a live card baked into the scene with
//          WidgetComponent, casting a real shadow on the screen.
//
// With AUTORUN (the default) it runs every measurement, writes PNGs and
// results.json to OUT_DIR, and quits. See docs/step1/stage3d.md.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:blaq_reel/stage3d.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;
import 'package:vector_math/vector_math_64.dart' as vm64;

import 'live_card.dart';
import 'measure.dart';

// Both are absolute paths, given as dart-defines when the spike is built.
const outDir = String.fromEnvironment('OUT_DIR');
const screenPng = String.fromEnvironment('SCREEN_PNG');
const autorun = bool.fromEnvironment('AUTORUN', defaultValue: true);
const measureSeconds = int.fromEnvironment('MEASURE_SECONDS', defaultValue: 12);
const sweepCount = int.fromEnvironment('SWEEP', defaultValue: 72);

void main() {
  if (outDir.isEmpty || screenPng.isEmpty) {
    stderr.writeln(
      'Build with --dart-define=OUT_DIR=<folder> '
      '--dart-define=SCREEN_PNG=<a screen render>.',
    );
    exit(64);
  }
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const MaterialApp(debugShowCheckedModeBanner: false, home: SpikePage()),
  );
}

enum Mode {
  sceneOnly,
  layered,
  cardLive,
  make3d,
  make3dStatic,
  // Diagnostics for the live card's raster spikes (DIAG=true).
  cardLiveStill, // the live card, camera held still
  cardFrozen, // a frozen card, camera moving
  screenOnly, // the live screen layer alone, camera moving
}

const core = [
  Mode.sceneOnly,
  Mode.layered,
  Mode.cardLive,
  Mode.make3d,
  Mode.make3dStatic,
];
const diagnostics = [Mode.cardLiveStill, Mode.cardFrozen, Mode.screenOnly];
const diag = bool.fromEnvironment('DIAG');

enum FlutterMarkers { none, disc, ring }

/// The slow orbit the timing runs use.
StageCamera orbit(double t) => StageCamera(
  yaw: 32 * math.pi / 180 * math.sin(2 * math.pi * t / 12),
  pitch: (10 + 7 * math.sin(2 * math.pi * t / 8 + 0.5)) * math.pi / 180,
  distance: 17,
);

/// The drift sweep: wider than the orbit, and with the distance changing,
/// so perspective is stressed.
StageCamera sweep(int i, int n) => StageCamera(
  yaw: (-60 + 120 * i / (n - 1)) * math.pi / 180,
  pitch: (25 * math.sin(i * 0.9) - 5) * math.pi / 180,
  distance: 15 + 5 * (0.5 + 0.5 * math.cos(i * 0.37)),
);

const markerLift = 0.6; // pt above the glass, above the 0.2 pt screen cap
const markerRadius = 6.0; // pt
const cardRect = Rect.fromLTWH(18, 330, 357, 98);
const cardLift = 40.0; // pt toward the viewer

class SpikePage extends StatefulWidget {
  const SpikePage({super.key});
  @override
  State<SpikePage> createState() => _SpikePageState();
}

class _SpikePageState extends State<SpikePage>
    with SingleTickerProviderStateMixin {
  Stage3DScene? _stage;
  Texture2D? _screenTex;
  final _camera = ValueNotifier<StageCamera>(orbit(0));
  final _hud = ValueNotifier<String>('loading');
  final _boundary = GlobalKey();
  late final Ticker _ticker;

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  bool _paused = false;
  Duration _orbitClock = Duration.zero;
  Duration _lastTick = Duration.zero;

  Mode _mode = Mode.layered;
  FlutterMarkers _flutterMarkers = FlutterMarkers.none;
  final List<Node> _markers3d = [];

  // Measurement state.
  bool _recording = false;
  final List<FrameTiming> _timings = [];
  final List<double> _captureMs = [];

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final dt = elapsed - _lastTick;
      _lastTick = elapsed;
      if (_paused) return;
      _orbitClock += dt;
      _camera.value = orbit(_orbitClock.inMicroseconds / 1e6);
    })..start();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _hud.addListener(() => stdout.writeln('[stage3d] ${_hud.value}'));
    _init();
  }

  void _onTimings(List<FrameTiming> t) {
    if (_recording) _timings.addAll(t);
  }

  Future<void> _init() async {
    final stage = await Stage3DScene.create();
    final bytes = await File(screenPng).readAsBytes();
    _screenTex = await Texture2D.fromEncodedBytes(bytes);
    // Four red discs on the screen rectangle's corners, in the 3D scene.
    final spec = stage.phone.spec;
    const u = stageUnitsPerPoint;
    final red = UnlitMaterial()..baseColorFactor = vm.Vector4(1, 0, 0, 1);
    final disc = capGeometry(
      squircle(2 * markerRadius * u, 2 * markerRadius * u, markerRadius * u, 2),
      0,
      -1,
      1,
      1,
    );
    for (final c in _corners(spec.screen)) {
      final m = mul([
        stage.phone.screenToWorld(lift: markerLift),
        vm.Matrix4.translationValues(c.dx, c.dy, 0),
        vm.Matrix4.diagonal3Values(1 / u, -1 / u, 1 / u),
      ]);
      final node =
          Node(name: 'marker', mesh: Mesh(disc, red), localTransform: m)
            ..visible = false
            ..shadowCastingMode = ShadowCastingMode.off;
      stage.scene.add(node);
      _markers3d.add(node);
    }
    setState(() => _stage = stage);
    _applyMode(_mode);
    if (autorun) {
      // Let the window settle and the pipelines compile before measuring.
      await Future<void>.delayed(const Duration(seconds: 3));
      await _run();
    }
  }

  static List<Offset> _corners(Size s) => [
    Offset.zero,
    Offset(s.width, 0),
    Offset(s.width, s.height),
    Offset(0, s.height),
  ];

  void _applyMode(Mode mode) {
    final stage = _stage!;
    _mode = mode;
    stage.phone.setScreen(
      mode == Mode.layered || mode == Mode.screenOnly ? null : _screenTex,
    );
    setState(() {});
  }

  void _show3dMarkers(bool on) {
    for (final m in _markers3d) {
      m.visible = on;
    }
  }

  List<StageLayer> _layers(Stage3DScene stage) {
    final phone = stage.phone;
    final spec = phone.spec;
    return [
      if (_mode == Mode.layered || _mode == Mode.screenOnly)
        StageLayer(
          id: 'screen',
          size: spec.screen,
          placement: () => phone.screenToWorld(),
          clip: spec.screenPath(),
          child: Image.file(
            File(screenPng),
            fit: BoxFit.fill,
            filterQuality: FilterQuality.medium,
          ),
        ),
      if (_mode == Mode.cardLiveStill)
        StageLayer(
          id: 'card',
          size: LiveCard.size,
          placement: () => phone.rectToWorld(cardRect, lift: cardLift),
          child: const LiveCard(),
        ),
      if (_mode == Mode.cardFrozen)
        StageLayer(
          id: 'card-frozen',
          size: LiveCard.size,
          placement: () => phone.rectToWorld(cardRect, lift: cardLift),
          child: const LiveCard(ticking: false),
        ),
      if (_mode == Mode.layered) ...[
        StageLayer(
          id: 'card',
          size: LiveCard.size,
          placement: () => phone.rectToWorld(cardRect, lift: cardLift),
          child: const LiveCard(),
        ),
      ],
      if (_mode == Mode.cardLive)
        StageLayer(
          id: 'card',
          size: LiveCard.size,
          placement: () => phone.rectToWorld(cardRect, lift: cardLift),
          child: const LiveCard(),
        ),
      if (_mode == Mode.make3d)
        StageLayer(
          id: 'card-baked',
          size: LiveCard.size,
          placement: () => phone.rectToWorld(cardRect, lift: cardLift),
          make3d: true,
          pixelRatio: 3,
          cornerRadius: 22,
          child: const LiveCard(),
        ),
      if (_mode == Mode.make3dStatic)
        StageLayer(
          id: 'card-baked-static',
          size: LiveCard.size,
          placement: () => phone.rectToWorld(cardRect, lift: cardLift),
          make3d: true,
          pixelRatio: 3,
          cornerRadius: 22,
          update: WidgetUpdatePolicy.manual,
          child: const LiveCard(ticking: false),
        ),
      if (_flutterMarkers != FlutterMarkers.none)
        StageLayer(
          id: 'markers-${_flutterMarkers.name}',
          size: spec.screen,
          placement: () => phone.screenToWorld(lift: markerLift),
          child: CustomPaint(
            painter: _MarkerPainter(_flutterMarkers, _corners(spec.screen)),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final stage = _stage;
    return Scaffold(
      backgroundColor: const Color(0xFFE3E4E9),
      body: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            key: _boundary,
            child: stage == null
                ? const SizedBox.expand()
                : Stage3D(
                    stage: stage,
                    camera: _camera,
                    layers: _layers(stage),
                    background: const _Backdrop(),
                    onBakedCapture: (id, d) {
                      if (_recording) _captureMs.add(d.inMicroseconds / 1000);
                    },
                  ),
          ),
          Positioned(
            left: 12,
            top: 10,
            child: ValueListenableBuilder<String>(
              valueListenable: _hud,
              builder: (context, s, _) => Text(
                s,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF6B6E78),
                  fontFamily: 'Menlo',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── the autorun ─────────────────────────

  Future<void> _frames(int n) async {
    for (var i = 0; i < n; i++) {
      SchedulerBinding.instance.scheduleFrame();
      await SchedulerBinding.instance.endOfFrame;
    }
  }

  Future<ui.Image> _grab() async {
    final b =
        _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return b.toImage(pixelRatio: View.of(context).devicePixelRatio);
  }

  Future<void> _savePng(ui.Image img, String name) async {
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    await File('$outDir/$name').writeAsBytes(png!.buffer.asUint8List());
  }

  Future<Map<String, Object>> _measure(Mode mode) async {
    _applyMode(mode);
    _paused = mode == Mode.cardLiveStill;
    _hud.value = 'measuring ${mode.name}…';
    await Future<void>.delayed(const Duration(seconds: 2)); // settle
    final scene = _stage!.scene;
    final paced0 = scene.pacedFrameCount;
    _timings.clear();
    _captureMs.clear();
    final start = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    _recording = true;
    await Future<void>.delayed(Duration(seconds: measureSeconds));
    final end = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    final captures = [..._captureMs];
    // Timings arrive in batches; give the last batch time to land.
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    _recording = false;
    final all = [..._timings];
    var inWindow = all.where((t) {
      final v = t.timestampInMicroseconds(ui.FramePhase.vsyncStart);
      return v >= start.inMicroseconds && v <= end.inMicroseconds;
    }).toList();
    final clockMatched = inWindow.length > all.length / 2;
    if (!clockMatched) inWindow = all;
    final build = [
      for (final t in inWindow) t.buildDuration.inMicroseconds / 1000,
    ];
    final raster = [
      for (final t in inWindow) t.rasterDuration.inMicroseconds / 1000,
    ];
    final total = [for (final t in inWindow) t.totalSpan.inMicroseconds / 1000];
    final vs = [
      for (final t in inWindow)
        t.timestampInMicroseconds(ui.FramePhase.vsyncStart),
    ]..sort();
    final intervals = [
      for (var i = 1; i < vs.length; i++) (vs[i] - vs[i - 1]) / 1000,
    ];
    final spanS = vs.length > 1 ? (vs.last - vs.first) / 1e6 : 0.0;
    final fps = spanS > 0 ? (vs.length - 1) / spanS : 0.0;
    final refresh = ui.PlatformDispatcher.instance.displays.first.refreshRate;
    final period = 1000 / refresh;
    final missed = intervals.where((d) => d > period * 1.5).length;
    final overBudget = inWindow
        .where(
          (t) =>
              t.buildDuration.inMicroseconds / 1000 > period ||
              t.rasterDuration.inMicroseconds / 1000 > period,
        )
        .length;
    final r = <String, Object>{
      'mode': mode.name,
      'frames': inWindow.length,
      'seconds': double.parse(spanS.toStringAsFixed(2)),
      'fps': double.parse(fps.toStringAsFixed(2)),
      'refreshHz': refresh,
      'missedVsyncs': missed,
      'framesOverBudget': overBudget,
      // Against a 60 Hz budget (16.7 ms), whatever the display runs at.
      'framesOver16_7ms': inWindow
          .where(
            (t) =>
                t.buildDuration.inMicroseconds > 16667 ||
                t.rasterDuration.inMicroseconds > 16667,
          )
          .length,
      'buildMs': Stats(build).toJson(),
      'rasterMs': Stats(raster).toJson(),
      'totalSpanMs': Stats(total).toJson(),
      'frameIntervalMs': Stats(intervals).toJson(),
      'pacedFrames': scene.pacedFrameCount - paced0,
      'timingClockMatched': clockMatched,
      if (captures.isNotEmpty) 'captureMs': Stats(captures).toJson(),
      if (captures.isNotEmpty)
        'capturesPerSecond': double.parse(
          (captures.length / measureSeconds).toStringAsFixed(1),
        ),
    };
    stdout.writeln(
      '[stage3d] ${mode.name}: fps ${fps.toStringAsFixed(1)}  '
      'build ${Stats(build)}  raster ${Stats(raster)}'
      '${captures.isNotEmpty ? '  capture ${Stats(captures)}' : ''}',
    );
    return r;
  }

  Future<Map<String, Object>> _driftSweep() async {
    _applyMode(Mode.layered);
    _paused = true;
    final stage = _stage!;
    final phone = stage.phone;
    final size =
        (_boundary.currentContext!.findRenderObject()! as RenderBox).size;
    final dpr = View.of(context).devicePixelRatio;
    final corners = _corners(phone.spec.screen);
    final rows = <Map<String, Object>>[];
    var maxMath = 0.0, maxMeasured = 0.0, maxScene = 0.0, maxFlutter = 0.0;
    final measured = <double>[];
    var skipped = 0;
    for (var i = 0; i < sweepCount; i++) {
      final cam = sweep(i, sweepCount);
      _camera.value = cam;
      _hud.value = 'drift sweep ${i + 1}/$sweepCount';
      // Predicted: the Flutter matrix and flutter_scene's own projection.
      final layerToWorld = phone.screenToWorld(lift: markerLift);
      final m = cam.layerTransform(size, layerToWorld);
      final predFlutter = <Offset>[];
      final predScene = <Offset>[];
      for (final c in corners) {
        final v = m.transform(vm64Vector4(c.dx, c.dy));
        predFlutter.add(Offset(v.x / v.w, v.y / v.w));
        final w = layerToWorld.transformed3(vm.Vector3(c.dx, c.dy, 0));
        predScene.add(cam.project(w, size)!);
      }
      // Rendered: 3D markers alone, then the Flutter markers alone.
      _show3dMarkers(true);
      setState(() => _flutterMarkers = FlutterMarkers.none);
      await _frames(6);
      final a = await Capture.of(await _grab(), dpr);
      _show3dMarkers(false);
      setState(() => _flutterMarkers = FlutterMarkers.disc);
      await _frames(4);
      final b = await Capture.of(await _grab(), dpr);
      for (var k = 0; k < 4; k++) {
        final math0 = (predFlutter[k] - predScene[k]).distance;
        maxMath = math.max(maxMath, math0);
        final inView = Offset.zero & size;
        if (!inView.deflate(markerRadius * 2).contains(predScene[k])) {
          skipped++;
          continue;
        }
        final r3 = a.centroid(predScene[k], 0);
        final rf = b.centroid(predFlutter[k], 1);
        if (r3 == null || rf == null) {
          skipped++;
          continue;
        }
        final d = (r3.at - rf.at).distance;
        final ds = (r3.at - predScene[k]).distance;
        final df = (rf.at - predFlutter[k]).distance;
        measured.add(d);
        maxMeasured = math.max(maxMeasured, d);
        maxScene = math.max(maxScene, ds);
        maxFlutter = math.max(maxFlutter, df);
        rows.add({
          'angle': i,
          'yawDeg': _r3(cam.yaw * 180 / math.pi),
          'pitchDeg': _r3(cam.pitch * 180 / math.pi),
          'distance': _r3(cam.distance),
          'corner': k,
          'predicted': [_r3(predScene[k].dx), _r3(predScene[k].dy)],
          'scene3d': [_r3(r3.at.dx), _r3(r3.at.dy)],
          'flutter': [_r3(rf.at.dx), _r3(rf.at.dy)],
          'driftPx': _r3(d),
          'pixels3d': r3.pixels,
          'pixelsFlutter': rf.pixels,
        });
      }
      if (i == 0 || i == sweepCount ~/ 2) {
        await _savePng(await _grabImage(a), 'drift-a$i-3d-markers.png');
      }
    }
    _show3dMarkers(false);
    setState(() => _flutterMarkers = FlutterMarkers.none);
    final r = <String, Object>{
      'angles': sweepCount,
      'cornerSamples': measured.length,
      'skipped': skipped,
      'maxMathDriftPx': maxMath,
      'maxMeasuredDriftPx': _r3(maxMeasured),
      'measuredDriftPx': Stats(measured).toJson(),
      'max3dVsPredictedPx': _r3(maxScene),
      'maxFlutterVsPredictedPx': _r3(maxFlutter),
      'devicePixelRatio': dpr,
      'viewport': [size.width, size.height],
      'rows': rows,
    };
    stdout.writeln(
      '[stage3d] drift: max measured ${maxMeasured.toStringAsFixed(3)} px '
      'over ${measured.length} corner samples; max math $maxMath',
    );
    return r;
  }

  // A capture's bytes back into an image, for saving.
  Future<ui.Image> _grabImage(Capture c) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(c.bytes);
    final desc = ui.ImageDescriptor.raw(
      buffer,
      width: c.width,
      height: c.height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await desc.instantiateCodec();
    return (await codec.getNextFrame()).image;
  }

  // Zoomed corners: the 3D red disc and the Flutter green ring together.
  Future<void> _evidence() async {
    _applyMode(Mode.layered);
    _paused = true;
    final size =
        (_boundary.currentContext!.findRenderObject()! as RenderBox).size;
    final dpr = View.of(context).devicePixelRatio;
    final phone = _stage!.phone;
    for (final (name, cam) in [
      ('left', const StageCamera(yaw: -0.5, pitch: 0.12, distance: 17)),
      ('front', const StageCamera(yaw: 0, pitch: 0.05, distance: 17)),
      ('right', const StageCamera(yaw: 0.55, pitch: 0.25, distance: 16)),
    ]) {
      _camera.value = cam;
      _hud.value = 'evidence $name';
      await _frames(8);
      await _savePng(await _grab(), 'layered-$name.png');
      // Markers: red disc (3D) inside a green ring (Flutter).
      _show3dMarkers(true);
      setState(() => _flutterMarkers = FlutterMarkers.ring);
      await _frames(6);
      final img = await _grab();
      await _savePng(img, 'lock-$name.png');
      final layerToWorld = phone.screenToWorld(lift: markerLift);
      final pts = [
        for (final c in _corners(phone.spec.screen))
          cam.project(
            layerToWorld.transformed3(vm.Vector3(c.dx, c.dy, 0)),
            size,
          )!,
      ];
      await _savePng(await _zoomMosaic(img, pts, dpr), 'lock-$name-zoom.png');
      _show3dMarkers(false);
      setState(() => _flutterMarkers = FlutterMarkers.none);
    }
    for (final mode in [Mode.make3d, Mode.cardLive, Mode.sceneOnly]) {
      _applyMode(mode);
      for (final (name, cam) in [
        ('left', const StageCamera(yaw: -0.5, pitch: 0.12, distance: 17)),
        (
          'close',
          const StageCamera(yaw: 0.35, pitch: 0.3, distance: 9, targetY: 0.8),
        ),
      ]) {
        _camera.value = cam;
        await _frames(12);
        await _savePng(await _grab(), '${mode.name}-$name.png');
      }
    }
    // The live layer close up, beside the baked one.
    _applyMode(Mode.layered);
    _camera.value = const StageCamera(
      yaw: 0.35,
      pitch: 0.3,
      distance: 9,
      targetY: 0.8,
    );
    await _frames(8);
    await _savePng(await _grab(), 'layered-close.png');
  }

  Future<ui.Image> _zoomMosaic(
    ui.Image img,
    List<Offset> pts,
    double dpr,
  ) async {
    const half = 24.0, scale = 8.0, tile = half * 2 * scale;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final paint = Paint()..filterQuality = FilterQuality.none;
    for (var k = 0; k < pts.length; k++) {
      final p = pts[k];
      final src = Rect.fromLTRB(
        (p.dx - half) * dpr,
        (p.dy - half) * dpr,
        (p.dx + half) * dpr,
        (p.dy + half) * dpr,
      );
      final dst = Rect.fromLTWH(k * (tile + 8), 0, tile, tile);
      c.drawRect(dst.inflate(4), Paint()..color = const Color(0xFF15161A));
      c.drawImageRect(img, src, dst, paint);
      // The predicted point, as a thin white cross.
      final cx = dst.center.dx, cy = dst.center.dy;
      final w = Paint()
        ..color = const Color(0xFFFFFFFF)
        ..strokeWidth = 1;
      c.drawLine(Offset(cx - 20, cy), Offset(cx - 8, cy), w);
      c.drawLine(Offset(cx + 8, cy), Offset(cx + 20, cy), w);
      c.drawLine(Offset(cx, cy - 20), Offset(cx, cy - 8), w);
      c.drawLine(Offset(cx, cy + 8), Offset(cx, cy + 20), w);
    }
    return rec.endRecording().toImage(
      (pts.length * (tile + 8)).round(),
      tile.round(),
    );
  }

  Future<void> _run() async {
    Directory(outDir).createSync(recursive: true);
    final results = <String, Object>{
      'flutter':
          '3.47.2 stable (Impeller, Metal), profile=${const bool.fromEnvironment('dart.vm.product') ? 'release' : (kProfileMode ? 'profile' : 'debug')}',
      'flutter_scene': '0.24.3',
      'viewport': [
        (_boundary.currentContext!.findRenderObject()! as RenderBox).size.width,
        (_boundary.currentContext!.findRenderObject()! as RenderBox)
            .size
            .height,
      ],
      'devicePixelRatio': View.of(context).devicePixelRatio,
      'refreshHz': ui.PlatformDispatcher.instance.displays.first.refreshRate,
      'measureSeconds': measureSeconds,
    };
    final runs = <Object>[];
    for (final mode in diag ? diagnostics : core) {
      // A window that stopped drawing (covered, asleep) yields too few
      // frames to mean anything: measure that mode again, up to twice.
      var r = await _measure(mode);
      for (var tries = 0; tries < 2 && (r['fps'] as double) < 30; tries++) {
        stdout.writeln('[stage3d] ${mode.name}: too few frames, again');
        r = await _measure(mode);
      }
      runs.add(r);
    }
    results['timing'] = runs;
    if (!diag) {
      results['drift'] = await _driftSweep();
      await _evidence();
    }
    File('$outDir/${diag ? 'diagnostics' : 'results'}.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(results));
    stdout.writeln('[stage3d] done: $outDir');
    await stdout.flush();
    exit(0);
  }
}

double _r3(double v) => (v * 1000).roundToDouble() / 1000;

/// A point as a homogeneous column for Flutter's (64-bit) Matrix4.
vm64.Vector4 vm64Vector4(double x, double y) => vm64.Vector4(x, y, 0, 1);

class _MarkerPainter extends CustomPainter {
  _MarkerPainter(this.style, this.corners);
  final FlutterMarkers style;
  final List<Offset> corners;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF00FF00)
      ..isAntiAlias = true;
    for (final c in corners) {
      if (style == FlutterMarkers.disc) {
        canvas.drawCircle(c, markerRadius, p);
      } else {
        canvas.drawCircle(
          c,
          markerRadius + 5,
          p
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MarkerPainter old) => old.style != style;
}

/// The page behind the scene: a light, cool grey with a faint warm glow.
class _Backdrop extends StatelessWidget {
  const _Backdrop();
  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFEDEEF1), Color(0xFFE3E4E9)],
      ),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-0.45, -0.55),
          radius: 0.9,
          colors: [Color(0x33FFD97A), Color(0x00FFD97A)],
        ),
      ),
    ),
  );
}
