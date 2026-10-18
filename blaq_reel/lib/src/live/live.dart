import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../fonts.dart';
import '../format.dart';
import '../ground.dart';
import '../mark.dart';
import '../media.dart';
import '../reel.dart';
import '../reel_locale.dart';
import '../runner.dart' show ReelBuilder;
import '../scene.dart';
import '../spec.dart';
import '../stage.dart';
import '../time.dart';
import 'bridge.dart';

/// Runs an app's reels as the studio's live preview: the real [ReelStage],
/// with the app's real screens, drawn in a browser at the speed the editor
/// plays it. `blaq_reel studio` builds the app's `app_reels/live.dart` for
/// the web and shows it in the editor in place of rendered frames.
///
/// The editor drives it with messages (JSON, `{"blaq": …}`):
///
/// * `load`: `reel`, `format`, `t`, and `spec`, the reel's spec as the
///   editor holds it, unsaved edits and all. The reel is built from it and
///   the stage swapped in; the app's screens stay built across the swap.
/// * `time`: `t`, seconds on the video's clock; `marks: true` asks where
///   the marked pieces (logos, lines) landed once the frame is drawn.
///
/// It answers `ready` once fonts and shaders are in, `loaded` (`length`,
/// `ms`) when a reel is on the stage, `marks`, `perf` (`fps`, `build`,
/// `raster`) while frames are drawn, and `error`. Every file the reel reads
/// (its timing, pictures, the faces) comes through the studio that served
/// the page, from the app's folder (the page's `root` query).
void blaqReelLive({
  required ReelHost host,
  ReelKit? kit,
  Map<String, ReelBuilder> reels = const {},
  String config = 'app_reels/reel.yaml',
  String specs = 'app_reels/specs',
}) {
  final bridge = StudioBridge();
  bridge.readFilesThroughStudio(bridge.query['root'] ?? '/');
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    LivePreview(
      bridge: bridge,
      host: host,
      kit: kit,
      reels: reels,
      configPath: config,
      specs: specs,
    ),
  );
}

/// The live preview's one widget: the stage, fitted to the window.
class LivePreview extends StatefulWidget {
  /// The editor's page.
  final StudioBridge bridge;

  /// How the app's screens are drawn.
  final ReelHost host;

  /// What a spec can use, for reels written as specs.
  final ReelKit? kit;

  /// Reels written in Dart, by name.
  final Map<String, ReelBuilder> reels;

  /// reel.yaml, from the app's folder.
  final String configPath;

  /// The specs' folder, from the app's folder.
  final String specs;

  /// The preview.
  const LivePreview({
    super.key,
    required this.bridge,
    required this.host,
    required this.kit,
    required this.reels,
    required this.configPath,
    required this.specs,
  });

  @override
  State<LivePreview> createState() => _LivePreviewState();
}

class _LivePreviewState extends State<LivePreview> {
  ReelConfig? _config;
  Reel? _reel;
  ReelHost? _host;
  GlobalObjectKey<ReelStageState>? _stageKey;
  final _time = ValueNotifier<Duration>(Duration.zero);
  final _boundary = GlobalKey();
  StreamSubscription<Map<String, Object?>>? _sub;

  /// The last moment drawn, on the reel's clock: presses between it and the
  /// next are made.
  Duration _last = const Duration(microseconds: -1);

  /// What each cue's seam was last fed.
  final _heard = <String, String>{};

  bool _prepared = false;
  Map<String, Object?>? _waiting;
  int _build = 0;
  String? _error;
  var _decoding = false;
  var _pointer = 900;

  // Frame timings, sent once a second while frames are drawn.
  var _frames = 0;
  var _buildUs = 0, _rasterUs = 0;
  final _perfClock = Stopwatch()..start();

  @override
  void initState() {
    super.initState();
    _sub = widget.bridge.messages.listen(_on);
    SchedulerBinding.instance.addTimingsCallback(_timings);
    unawaited(_prepare());
  }

  @override
  void dispose() {
    _sub?.cancel();
    SchedulerBinding.instance.removeTimingsCallback(_timings);
    super.dispose();
  }

  Future<void> _prepare() async {
    try {
      _config = ReelConfig.load(widget.configPath);
      await loadBundledFonts();
      await GroundShaders.load();
      await widget.host.prepare?.call();
      _prepared = true;
      widget.bridge.send({'blaq': 'ready'});
      final waiting = _waiting;
      _waiting = null;
      if (waiting != null) _load(waiting);
    } on Object catch (e, st) {
      _fail(e, st);
    }
  }

  void _on(Map<String, Object?> m) {
    switch (m['blaq']) {
      case 'load':
        _load(m);
      case 'time':
        _seek((m['t'] as num?)?.toDouble() ?? 0);
        if (m['marks'] == true) _sendMarksAfterFrame();
      case 'marks':
        _sendMarksAfterFrame();
      case 'parts':
        _sendPartsAfterFrame();
    }
  }

  void _load(Map<String, Object?> m) {
    if (!_prepared) {
      _waiting = m;
      return;
    }
    final id = ++_build;
    final watch = Stopwatch()..start();
    try {
      final config = _config!;
      final name = '${m['reel']}';
      final format = m['format'] == null
          ? config.format
          : Format.named('${m['format']}');
      final spec = m['spec'];
      final kit = widget.kit;
      final Reel reel;
      if (spec is Map && kit != null) {
        reel = ReelSpec(
          spec.cast<String, Object?>(),
        ).build(name: name, kit: kit, config: config, format: format);
      } else if (widget.reels[name] case final build?) {
        reel = build(format);
      } else if (kit != null) {
        reel = ReelSpec.load(
          '${widget.specs}/$name.json',
        ).build(name: name, kit: kit, config: config, format: format);
      } else {
        throw ArgumentError.value(name, 'reel', 'no such reel');
      }
      final host = localizedHost(
        widget.host,
        reelLanguageOf(widget.specs, name),
      );
      setState(() {
        _reel = reel;
        _host = host;
        _stageKey = GlobalObjectKey<ReelStageState>(reel);
        _error = null;
        _last = const Duration(microseconds: -1);
        _heard.clear();
      });
      _seek((m['t'] as num?)?.toDouble() ?? 0);
      WidgetsBinding.instance.addPostFrameCallback((_) => _prime(id, watch));
    } on Object catch (e, st) {
      _fail(e, st);
    }
  }

  /// Sets the screens as each scene starts and finds the lifted parts, as
  /// the renderer does once a reel is mounted.
  Future<void> _prime(int id, Stopwatch watch) async {
    final stage = _stageKey?.currentState;
    if (stage == null || id != _build) return;
    try {
      stage.prime();
      for (var i = 0; i < 60 && !stage.ready && id == _build; i++) {
        await _nextFrame();
      }
      if (id != _build) return;
      if (!stage.ready) {
        widget.bridge.send({
          'blaq': 'warn',
          'message':
              'These lifts matched nothing in their screens: '
              '${stage.missing.join(', ')}',
        });
      }
      final reel = _reel!;
      widget.bridge.send({
        'blaq': 'loaded',
        'reel': reel.name,
        'format': reel.format.name,
        'length': secondsOf(reel.playedLength),
        'ms': watch.elapsedMilliseconds,
      });
      _sendMarksAfterFrame();
    } on Object catch (e, st) {
      _fail(e, st);
    }
  }

  Future<void> _nextFrame() {
    WidgetsBinding.instance.scheduleFrame();
    return WidgetsBinding.instance.endOfFrame;
  }

  /// Moves the stage to [video] seconds on the video's clock, making any
  /// press due on the way and feeding the app what it has heard by then.
  void _seek(double video) {
    final reel = _reel;
    if (reel == null) return;
    final t = reel.atVideo(Duration(microseconds: (video * 1e6).round()));
    final stage = _stageKey?.currentState;
    if (stage != null && stage.mounted) {
      if (t > _last) {
        for (final press in stage.pressesBetween(_last, t)) {
          _press(press.at);
        }
      }
      for (final MapEntry(:key, :value) in stage.heardAt(t).entries) {
        if (_heard[key] == value) continue;
        _heard[key] = value;
        _host?.cues[key]?.call(value);
      }
    }
    _last = t;
    _time.value = t;
    if (ReelImage.hasPending && !_decoding) {
      _decoding = true;
      unawaited(
        ReelImage.decodePending().whenComplete(() {
          _decoding = false;
          WidgetsBinding.instance.scheduleFrame();
        }),
      );
    }
  }

  /// A finger down and up at [at], in the window, as a tester's tap is.
  void _press(Offset at) {
    final g = GestureBinding.instance;
    final pointer = ++_pointer;
    g.handlePointerEvent(
      PointerDownEvent(
        pointer: pointer,
        position: at,
        kind: PointerDeviceKind.touch,
      ),
    );
    g.handlePointerEvent(
      PointerUpEvent(
        pointer: pointer,
        position: at,
        kind: PointerDeviceKind.touch,
      ),
    );
  }

  void _sendMarksAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final root = _boundary.currentContext;
      if (root == null) return;
      widget.bridge.send({
        'blaq': 'marks',
        't': secondsOf(_reel?.played(_time.value) ?? Duration.zero),
        'marks': marksIn(root),
      });
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// The named parts of the screen showing, where each is drawn on the
  /// stage, for the editor to pick one to act on.
  void _sendPartsAfterFrame() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final stage = _stageKey?.currentState;
      final box = _boundary.currentContext?.findRenderObject();
      if (stage == null || box is! RenderBox) return;
      widget.bridge.send({
        'blaq': 'parts',
        't': secondsOf(_reel?.played(_time.value) ?? Duration.zero),
        'parts': stage.partsAt(_time.value, box),
      });
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _timings(List<FrameTiming> timings) {
    for (final t in timings) {
      _frames++;
      _buildUs += t.buildDuration.inMicroseconds;
      _rasterUs += t.rasterDuration.inMicroseconds;
    }
    final ms = _perfClock.elapsedMilliseconds;
    if (ms < 1000) return;
    widget.bridge.send({
      'blaq': 'perf',
      'fps': _frames * 1000 / ms,
      'build': _frames == 0 ? 0 : _buildUs / _frames / 1000,
      'raster': _frames == 0 ? 0 : _rasterUs / _frames / 1000,
    });
    _frames = 0;
    _buildUs = 0;
    _rasterUs = 0;
    _perfClock.reset();
  }

  void _fail(Object e, StackTrace st) {
    debugPrint('blaq_reel live: $e\n$st');
    widget.bridge.send({'blaq': 'error', 'message': '$e'});
    if (mounted) setState(() => _error = '$e');
  }

  @override
  Widget build(BuildContext context) {
    final reel = _reel, host = _host;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF0C0C0E),
        child: reel == null || host == null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _error ?? '',
                    style: const TextStyle(
                      color: Color(0xFFEF4444),
                      fontSize: 13,
                    ),
                  ),
                ),
              )
            // Filling the window, the format's shape kept: the stage is
            // painted at the size it is shown, so it stays sharp. Clipped,
            // as a rendered frame is: grounds and glows reach past the edge.
            : SizedBox.expand(
                child: FittedBox(
                  child: ClipRect(
                    child: SizedBox.fromSize(
                      size: reel.format.logical,
                      child: RepaintBoundary(
                        key: _boundary,
                        child: ReelStage(
                          key: _stageKey,
                          reel: reel,
                          host: host,
                          time: _time,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
