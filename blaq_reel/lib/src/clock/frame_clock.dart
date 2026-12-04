import 'dart:async';
import 'dart:ui' as ui show Image, PictureRecorder, ViewFocusEvent;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'clock_timers.dart';

/// How a held frame reaches the screen.
enum FrameDrive {
  /// The frame is run straight away, the way `flutter test` pumps one: as
  /// fast as the machine draws, whether or not the window is on screen. The
  /// window does not show these frames (the engine only shows a frame it
  /// asked for), but the stage can be captured all the same.
  direct,

  /// The frame is asked of the engine and run on its next vsync, with the
  /// clock's time in place of the vsync's: the window shows every frame, at
  /// no more than the display's rate.
  vsync,
}

/// A binding whose frames can be **held** and **stepped**: while held,
/// nothing draws on its own; each [FrameClock.step] draws exactly one frame
/// at the time it is given, and every `Ticker` (so every
/// `AnimationController`, implicit animation, scroll fling and spinner)
/// sees that time and no other. The app's timers follow the same clock when
/// it was started with [FrameClock.run].
///
/// ```dart
/// void main() => FrameClock.run(() => runApp(const MyApp()));
///
/// // Later, to render: off the clock, so the driver's own I/O is real.
/// await FrameClock.offClock(() async {
///   final clock = FrameClock.instance..hold();
///   for (var n = 0; n < 90; n++) {
///     final t = Duration(microseconds: (n * 1e6 / 30).round());
///     clock.inApp(() => script.apply(t)); // taps, typing, scrolls due by t
///     await clock.step(t);
///     await clock.settle(); // assets and pictures land on this frame
///     final frame = await captureFrame(stageKey, pixelRatio: 2);
///     await encoder.add(frame.rgba);
///   }
///   clock.release();
/// });
/// ```
///
/// The stage being captured should sit at the view's origin with no
/// transform above it and a fixed `MediaQuery` of its own: some painting
/// (a text caret snapping to physical pixels) reads the stage's position in
/// the window and the window's pixel ratio.
class FrameClock extends WidgetsFlutterBinding {
  FrameClock._();

  static FrameClock? _instance;

  /// The clock, once [ensureInitialized] (or [run]) has made it.
  static FrameClock get instance => _instance!;

  /// The app's zone, when it was started with [run].
  static Zone? _zone;

  /// The timer queue the zone feeds.
  static final timers = ClockTimers();

  /// Makes the binding, if no other binding has been made yet.
  static FrameClock ensureInitialized() {
    if (_instance == null) FrameClock._();
    return _instance!;
  }

  /// Runs [body] (the app's `main`: `runApp(...)`) in a zone whose timers go
  /// on the clock while it is held, with the binding made inside it, so
  /// every frame, event and timer the app sees comes through the zone.
  static void run(void Function() body) {
    runZoned(() {
      _zone = Zone.current;
      ensureInitialized();
      body();
    }, zoneSpecification: timers.zone);
  }

  @override
  void initInstances() {
    super.initInstances();
    _instance = this;
  }

  late final _messages = _CountingMessenger(super.createBinaryMessenger());

  /// Messages to the platform still waiting for their answer: an asset
  /// being read, the asset manifest, a plugin call. Work in flight that
  /// will change a frame, so [settle] waits for it.
  int get pendingMessages => _messages.pending;

  @override
  BinaryMessenger createBinaryMessenger() => _messages;

  /// Channels the app's messages on are answered by the clock while it is
  /// held, rather than reaching the OS: by default the text input system,
  /// the mouse cursor and the platform's own calls (the clipboard, haptics,
  /// system sounds; see [heldChannelMessages]). Add a channel (with
  /// its codec) to keep a plugin out of a render; remove one to let it
  /// through.
  Map<String, MethodCodec> get isolatedChannels => _messages.isolated;

  /// How many messages on each isolated channel the clock answered.
  Map<String, int> get heldChannelMessages =>
      Map.unmodifiable(_messages.answered);

  bool _held = false;

  /// Whether frames are held: drawn only by [step].
  bool get held => _held;

  /// The clock's time: the last stepped frame's.
  Duration get now => _now;
  Duration _now = Duration.zero;

  Duration _rawBase = Duration.zero;
  Duration? _stepRaw;
  bool _dropping = false;
  Completer<void>? _vsyncFrame;
  AppLifecycleState? _realLifecycle;
  bool _synthetic = false;

  /// Frames stepped since the clock was held.
  int get stepped => _stepped;
  int _stepped = 0;

  /// Engine frames that arrived while held and were not run (a vsync asked
  /// for before the hold, say). None of them drew anything.
  int get dropped => _dropped;
  int _dropped = 0;

  /// Real pointer events that arrived while held and were ignored: the
  /// mouse over the window must not hover the stage mid-render.
  int get ignoredPointers => _ignoredPointers;
  int _ignoredPointers = 0;

  /// Whether something has asked for a frame since the last step: an
  /// animation running, a widget marked dirty.
  bool get wantsFrame => _wantsFrame;
  bool _wantsFrame = false;

  /// Holds frames from now: time is zero until the first [step]. The app's
  /// lifecycle is pinned at resumed and window focus changes are held back
  /// (so focus, cursors and frames do not depend on whether the window is
  /// in front), real pointer input is ignored, and new timers go on the
  /// clock.
  void hold() {
    if (_held) return;
    _held = true;
    _now = Duration.zero;
    _stepped = 0;
    _metricsChanges = 0;
    _events.clear();
    _messages.answered.clear();
    _messages.isolating = true;
    // Raw time stamps carry on from the last real frame, a second on, so
    // they only ever increase. Tickers measure from their own first frame,
    // so only differences matter, and those are exact.
    _rawBase = currentSystemFrameTimeStamp + const Duration(seconds: 1);
    _realLifecycle = lifecycleState;
    if (lifecycleState != AppLifecycleState.resumed) {
      super.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    }
    timers.capture();
  }

  /// Lets frames run on their own again, real time from now on.
  void release() {
    if (!_held) return;
    _held = false;
    _messages.isolating = false;
    timers.release();
    final real = _realLifecycle;
    if (real != null && real != lifecycleState) {
      super.handleAppLifecycleStateChanged(real);
    }
    if (_metricsHeld) {
      _metricsHeld = false;
      super.handleMetricsChanged();
    }
    if (_heldViewFocus.isNotEmpty) {
      final last = _heldViewFocus.last;
      _heldViewFocus.clear();
      super.handleViewFocusChanged(last);
    }
    // A frame dropped while held may have left the scheduler thinking one is
    // on its way; ask the engine directly so the app is not left frozen.
    ensureFrameCallbacksRegistered();
    platformDispatcher.scheduleFrame();
  }

  /// Runs [body] in the app's zone: anything an action does to the app
  /// (typing, a tap, a `setState`) makes its timers there.
  R inApp<R>(R Function() body) => (_zone ?? Zone.current).run(body);

  /// Runs [body] off the clock, in the root zone: for the code that drives
  /// the clock. Its timers are real, so its own I/O works while the clock
  /// is held — `Process.start`, for one, waits on a `Timer`, and in the
  /// app's zone that would wait for a step that never comes. It reaches
  /// the app through [inApp].
  static Future<T> offClock<T>(Future<T> Function() body) =>
      Zone.root.run(body);

  /// A real pause: drains microtasks, and waits [d] of wall time. Not on
  /// the clock, so it is safe while held.
  static Future<void> realPause([Duration d = Duration.zero]) {
    final done = Completer<void>();
    Zone.root.createTimer(d, done.complete);
    return done.future;
  }

  /// Draws one frame at [t] on the clock (from the hold), which must not be
  /// before the last. Timers due by [t] fire first, in order. With
  /// [FrameDrive.vsync] the frame waits for the display and is shown; with
  /// no [drive] named it is driven as [FrameClock.drive] says.
  Future<void> step(Duration t, {FrameDrive? drive}) async {
    assert(_held, 'hold() the clock before stepping it');
    if (t < _now) {
      throw ArgumentError.value(t, 't', 'before the last frame at $_now');
    }
    await timers.fireDue(t, realPause);
    _now = t;
    await _frame(drive);
    _stepped++;
  }

  /// Draws the frame at the clock's time again, without moving it: after
  /// something finished off the clock (a picture decoded).
  Future<void> redraw({FrameDrive? drive}) => _frame(drive);

  /// Waits (in real time) for work a frame started that finishes off the
  /// clock: messages to the platform (assets being read), pictures being
  /// decoded, and anything [busy] says is still going. Meanwhile the frame is drawn again and again at the same time
  /// (a decoded picture is only handed over inside a frame), so whatever
  /// it waited for lands on the frame that asked for it, every run, however
  /// long the machine took. Returns how many times the frame was redrawn.
  Future<int> settle({
    bool Function()? busy,
    Duration timeout = const Duration(seconds: 20),
    Duration poll = const Duration(milliseconds: 1),
    FrameDrive? drive,
  }) async {
    var redraws = 0;
    final watch = Stopwatch()..start();
    while (imageCache.pendingImageCount > 0 ||
        _messages.pending > 0 ||
        (busy?.call() ?? false)) {
      if (watch.elapsed > timeout) {
        throw TimeoutException(
          'the frame at $_now did not settle: '
          '${imageCache.pendingImageCount} pictures still decoding, '
          '${_messages.pending} platform messages unanswered'
          '${_messages.pending > 0 ? ' (on ${_messages.waitingWords})' : ''}',
          timeout,
        );
      }
      await realPause(poll);
      await _frame(drive);
      redraws++;
    }
    return redraws;
  }

  /// How many held frames' GPU work may still be queued, not yet done,
  /// before the next frame waits for the oldest; null for no bound.
  ///
  /// A frame's 3D drawing is sent to the GPU and not waited for, and a
  /// reading of pixels (a frame captured, the colour under a part) waits
  /// behind everything sent before it. A software GPU (a machine with no
  /// graphics card) draws a 3D frame slower than frames are stepped, so
  /// with no bound a warm-up pass queues minutes of drawing and the next
  /// reading waits for all of it. A real GPU keeps up, so it rarely waits.
  static int? gpuAhead = 2;

  final _gpuMarks = <Future<void>>[];

  /// Marks where the frame just drawn ends in the GPU's queue (a one-pixel
  /// picture read back, done once everything sent before it is), and waits
  /// for the oldest mark while more than [gpuAhead] are pending.
  Future<void> _paceGpu() async {
    final ahead = gpuAhead;
    if (ahead == null) return;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawRect(
      const Rect.fromLTWH(0, 0, 1, 1),
      Paint()..color = const Color(0xFF000000),
    );
    final ui.Image image = recorder.endRecording().toImageSync(1, 1);
    _gpuMarks.add(
      image
          .toByteData()
          .then<void>((_) {}, onError: (Object _) {})
          .whenComplete(image.dispose),
    );
    while (_gpuMarks.length > ahead) {
      await _gpuMarks.removeAt(0);
    }
  }

  /// How a held frame is driven when a [step], a [redraw] or a [settle]
  /// names no drive. [FrameDrive.vsync] is for a render that takes its
  /// pictures from what the window shows (a browser's canvas, handed to the
  /// browser's own video encoder): only a frame the engine asked for is
  /// shown.
  static FrameDrive drive = FrameDrive.direct;

  /// Called before each frame driven by [FrameDrive.vsync], for a future
  /// that completes once that frame is on screen; the frame is not done
  /// until it has. Null (the default) waits for nothing.
  ///
  /// Why: an engine may show a frame some time after it was drawn (a
  /// browser's waits on the picture being handed to its canvas), and one
  /// that is sent a second frame meanwhile shows only the later. A render
  /// that reads the screen needs every frame there, in turn.
  static Future<void> Function()? nextShown;

  Future<void> _frame(FrameDrive? asked) async {
    final drive = asked ?? FrameClock.drive;
    _wantsFrame = false;
    final raw = _rawBase + _now;
    if (drive == FrameDrive.vsync) {
      final shown = nextShown?.call();
      final done = _vsyncFrame = Completer<void>();
      _stepRaw = raw;
      ensureFrameCallbacksRegistered();
      platformDispatcher.scheduleFrame();
      await done.future;
      if (shown != null) await shown;
      await _paceGpu();
      return;
    }
    inApp(() {
      _stepRaw = raw;
      handleBeginFrame(raw);
      _stepRaw = null;
    });
    // The engine lets microtasks the animations queued run between the two
    // halves of a frame; so does this.
    await realPause();
    inApp(handleDrawFrame);
    await _paceGpu();
  }

  /// Sends [event] to the app as if it were real input, while held: a
  /// scripted tap.
  void dispatchSynthetic(PointerEvent event) {
    _synthetic = true;
    try {
      inApp(() => handlePointerEvent(event));
    } finally {
      _synthetic = false;
    }
  }

  @override
  void scheduleFrame() {
    if (_held) {
      _wantsFrame = true;
      return;
    }
    super.scheduleFrame();
  }

  @override
  void scheduleForcedFrame() {
    if (_held) {
      _wantsFrame = true;
      return;
    }
    super.scheduleForcedFrame();
  }

  @override
  void scheduleWarmUpFrame() {
    // A warm-up frame resets the scheduler's epoch, which would stall the
    // clock for a frame; while held the next step draws instead.
    if (_held) {
      _wantsFrame = true;
      return;
    }
    super.scheduleWarmUpFrame();
  }

  @override
  void handleViewFocusChanged(ui.ViewFocusEvent event) {
    // The window becoming key or not (the person clicking elsewhere, or
    // macOS answering a field's focus request) would move focus in the app
    // at a wall-clock moment: a field losing focus, or regaining it and
    // restarting its cursor's blink. Held back while held.
    if (_held) {
      _note(
        'view focus ${event.state.name} (${event.direction.name}), held back',
      );
      _heldViewFocus.add(event);
      return;
    }
    super.handleViewFocusChanged(event);
  }

  final _heldViewFocus = <ui.ViewFocusEvent>[];

  /// Window focus changes held back while held.
  int get heldViewFocusEvents => _heldViewFocus.length;

  /// Whether window metrics changes are held back while held (they are
  /// applied on [release]). Off: they reach the app as they come.
  bool holdMetrics = true;
  bool _metricsHeld = false;

  @override
  void handleMetricsChanged() {
    if (_held) {
      _metricsChanges++;
      final v = platformDispatcher.implicitView;
      final size = v == null
          ? '?'
          : '${v.physicalSize.width}x${v.physicalSize.height}';
      _note(
        'metrics: $size at ${v?.devicePixelRatio}x'
        '${holdMetrics ? ', held back' : ''}',
      );
      if (holdMetrics) {
        _metricsHeld = true;
        return;
      }
    }
    super.handleMetricsChanged();
  }

  @override
  void handleTextScaleFactorChanged() {
    _note('text scale');
    super.handleTextScaleFactorChanged();
  }

  @override
  void handlePlatformBrightnessChanged() {
    _note('brightness');
    super.handlePlatformBrightnessChanged();
  }

  @override
  void handleAccessibilityFeaturesChanged() {
    _note('accessibility features');
    super.handleAccessibilityFeaturesChanged();
  }

  /// What the platform told the app while held, and when on the clock:
  /// each one a way the world outside could reach into a frame.
  List<String> get heldEvents => List.unmodifiable(_events);
  final _events = <String>[];

  void _note(String what) {
    if (!_held) return;
    _events.add('${_now.inMicroseconds / 1e6}s (step $_stepped): $what');
  }

  /// How many times the window's metrics changed while held (it was
  /// resized, or moved to another display). The stage's own size does not
  /// follow the window, so these should not change a frame.
  int get metricsChanges => _metricsChanges;
  int _metricsChanges = 0;

  @override
  void handleAppLifecycleStateChanged(AppLifecycleState state) {
    if (_held) {
      _note('lifecycle ${state.name}, held back');
      _realLifecycle = state;
      return;
    }
    super.handleAppLifecycleStateChanged(state);
  }

  @override
  void handlePointerEvent(PointerEvent event) {
    if (_held && !_synthetic) {
      _ignoredPointers++;
      return;
    }
    super.handlePointerEvent(event);
  }

  @override
  void handleBeginFrame(Duration? rawTimeStamp) {
    if (_held) {
      final raw = _stepRaw;
      if (raw == null) {
        // Not a frame the clock asked for: run nothing.
        _dropping = true;
        _dropped++;
        return;
      }
      rawTimeStamp = raw;
    }
    super.handleBeginFrame(rawTimeStamp);
  }

  @override
  void handleDrawFrame() {
    if (_dropping) {
      _dropping = false;
      return;
    }
    super.handleDrawFrame();
    final done = _vsyncFrame;
    if (done != null) {
      _vsyncFrame = null;
      _stepRaw = null;
      done.complete();
    }
  }
}

/// The platform messenger: counts the messages still waiting for an
/// answer, and while the clock is held answers the [isolated] channels
/// itself, so the app's text fields and cursors do not reach the OS.
class _CountingMessenger extends BinaryMessenger {
  _CountingMessenger(this._inner);

  final BinaryMessenger _inner;
  int pending = 0;

  /// The messages waiting for their answer, by channel: what a frame that
  /// will not settle is waiting for.
  final waiting = <String, int>{};

  /// [waiting] in words: `flutter/platform ×2, plugins.x/y`.
  String get waitingWords => [
    for (final e in waiting.entries)
      if (e.value > 0) e.value == 1 ? e.key : '${e.key} ×${e.value}',
  ].join(', ');

  /// Whether the isolated channels are answered here (while held).
  bool isolating = false;

  /// Messages answered here instead of by the platform, by channel.
  final answered = <String, int>{};

  /// Channels answered here while held, with the codec their calls use.
  final isolated = <String, MethodCodec>{
    // A focused field opens a connection to the macOS text input system,
    // which answers by changing the window's state at a wall-clock moment
    // (and the frames drawn around it come out slightly different). The
    // clock types through the framework, so the OS is not needed.
    SystemChannels.textInput.name: SystemChannels.textInput.codec,
    // The pointer's shape on screen: not part of a frame.
    SystemChannels.mouseCursor.name: SystemChannels.mouseCursor.codec,
    // The platform's own calls: the clipboard a focused field asks about
    // (`Clipboard.hasStrings`, whose answer the hidden render app never
    // got, so the frame never settled), haptics, system sounds, the status
    // bar's style. None changes a frame, and a frame must never depend on
    // what the person's clipboard holds. Every caller takes no answer as
    // "nothing there".
    SystemChannels.platform.name: SystemChannels.platform.codec,
  };

  @override
  // ignore: deprecated_member_use
  Future<void> handlePlatformMessage(
    String channel,
    ByteData? data,
    PlatformMessageResponseCallback? callback,
  ) =>
      // ignore: deprecated_member_use
      _inner.handlePlatformMessage(channel, data, callback);

  /// Channels of Flutter's web engine itself (the page's service worker,
  /// the address bar following a route): in a browser their answers do not
  /// come while frames are held, and none changes a frame, so they are not
  /// waited for.
  static const webEngineChannels = {
    'flutter/service_worker',
    'flutter/navigation',
  };

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    if (kIsWeb && webEngineChannels.contains(channel)) {
      return _inner.send(channel, message);
    }
    final codec = isolating ? isolated[channel] : null;
    if (codec != null) {
      answered[channel] = (answered[channel] ?? 0) + 1;
      return Future.value(codec.encodeSuccessEnvelope(null));
    }
    final reply = _inner.send(channel, message);
    if (reply == null) return null;
    pending++;
    waiting[channel] = (waiting[channel] ?? 0) + 1;
    return reply.whenComplete(() {
      pending--;
      waiting[channel] = waiting[channel]! - 1;
    });
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) =>
      _inner.setMessageHandler(channel, handler);
}
