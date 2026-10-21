// One shot on the 3D stage: the app's real screen live on the 3D phone's
// glass, the parts the script lifts as live copies in front of it, each
// leaving a ghost in its slot and a soft shadow on the screen, all moved
// by the script's camera at the time it is given.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clock/clock.dart' show Clock;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../clock/frame_clock.dart';
import '../editor/screen_mount.dart';
import '../layer.dart';
import '../reel.dart';
import '../spec.dart';
import '../stage3d/phone_model.dart';
import '../stage3d/stage.dart';
import '../stage3d/stage_camera.dart';
import '../time.dart';
import 'shot_script.dart';

/// What a [ShotStage] reports to whoever drives it: whether every part has
/// been found and its ground read (draw no frame of the shot before), and,
/// for a check, what each part's copy is showing against the screen.
class ShotStageHandle {
  /// Whether every part is found, copied and its slot's colour known.
  bool get ready => _ready;
  bool _ready = false;

  /// For part [i]: the words its live copy shows and the words the part
  /// shows in the screen itself, as laid out in the last frame.
  (String copy, String screen)? texts(int i) => _texts?.call(i);
  (String, String)? Function(int i)? _texts;

  /// For part [i]: where it sits on the screen, in screen points.
  Rect? slot(int i) => _slot?.call(i);
  Rect? Function(int i)? _slot;

  /// For part [i]: where its ghost's copy is drawn, in the same screen
  /// points: the slot, if the ghost sits in it.
  Rect? ghost(int i) => _ghost?.call(i);
  Rect? Function(int i)? _ghost;
}

/// The shot [script] on [stage], drawn at [time].
///
/// The screen is the kit's [ReelKit.screens] entry the script names,
/// mounted live through the host as the editor mounts it ([ScreenMount]),
/// and painted on the phone's glass through the camera. Each part is found
/// in that screen as drawn, then copied live (the copy rebuilds from the
/// screen's own widget every frame, so it shows what the app holds: words
/// as they are heard, a figure as it changes) and moved along its path.
class ShotStage extends StatefulWidget {
  /// A shot.
  const ShotStage({
    super.key,
    required this.host,
    required this.kit,
    required this.script,
    required this.stage,
    required this.time,
    this.handle,
    this.transparent = false,
    this.pixelRatio,
    this.onClock = false,
  });

  /// How the app's screens are drawn.
  final ReelHost host;

  /// The app's screens, phone and status bar.
  final ReelKit kit;

  /// The shot.
  final ShotScript script;

  /// The 3D scene: the phone, its light and floor.
  final Stage3DScene stage;

  /// The moment drawn.
  final ValueListenable<Duration> time;

  /// Told when the shot is ready, and asked for checks.
  final ShotStageHandle? handle;

  /// No ground behind the phone: a see-through render.
  final bool transparent;

  /// The 3D layer's pixels per logical pixel (pinned for a render).
  final double? pixelRatio;

  /// Whether the 3D layer runs on the frame clock (a render): its ticks then
  /// read [FrameClock.now] and advance the scene by the clock's own deltas.
  final bool onClock;

  @override
  State<ShotStage> createState() => _ShotStageState();
}

class _Found {
  _Found(this.element, this.slot, this.card, this.ghost);

  /// The part in the screen.
  Element element;

  /// Where it sits, in screen points.
  Rect slot;

  /// Its live copies: the one that lifts, and the ghost's.
  final Widget card, ghost;
  final _Built cardBuilt = _Built(), ghostBuilt = _Built();

  /// The colour it sat on: the ghost's patch.
  final ground = ValueNotifier<Color>(const Color(0x00000000));

  /// Whether [ground] has been read (or given).
  bool groundKnown = false;
}

/// The element a live copy last built, for checks.
class _Built {
  Element? element;
}

class _ShotStageState extends State<ShotStage> {
  final _screenKey = GlobalKey();
  late final Device _device = widget.kit.device;
  late final ReelScreen _screen = widget.kit.screens[widget.script.screen]!;
  late final PhoneSpec _spec = PhoneSpec(
    screen: _device.size,
    bezel: _device.bezel,
  );
  late final ui.Path _clip = _spec.screenPath();
  // Built once: the host's wrap holds the app's scopes, which must not be
  // made again every frame.
  late final Widget _mount = ScreenMount(
    host: widget.host,
    screen: _screen,
    device: _device,
    boundary: _screenKey,
    statusBar: widget.kit.statusBar,
  );
  late final ValueNotifier<StageCamera> _camera = ValueNotifier(
    widget.script.cameraAt(widget.time.value),
  );
  final _found = <int, _Found>{};
  bool _looking = false;
  bool _reading = false;

  static final _clockClock = Clock(
    () => DateTime.fromMicrosecondsSinceEpoch(
      FrameClock.instance.now.inMicroseconds,
      isUtc: true,
    ),
  );

  @override
  void initState() {
    super.initState();
    widget.time.addListener(_onTime);
    widget.handle?._texts = _texts;
    widget.handle?._slot = (i) => _found[i]?.slot;
    widget.handle?._ghost = _ghostRect;
    _lookSoon();
  }

  @override
  void dispose() {
    widget.time.removeListener(_onTime);
    _camera.dispose();
    super.dispose();
  }

  void _onTime() {
    _camera.value = widget.script.cameraAt(widget.time.value);
    setState(() {});
    _lookSoon();
  }

  void _lookSoon() {
    if (_looking) return;
    _looking = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _looking = false;
      _look();
    });
  }

  // ── Finding the parts ────────────────────────────────────────────────

  void _look() {
    if (!mounted) return;
    final root = _screenKey.currentContext;
    if (root is! Element) {
      _lookSoon();
      return;
    }
    var changed = false;
    final parts = widget.script.parts;
    for (var i = 0; i < parts.length; i++) {
      final f = _found[i];
      final e = f != null && f.element.mounted
          ? f.element
          : _find(root, parts[i].pick);
      if (e == null) continue;
      final rect = _rectIn(root, e);
      if (rect == null) continue;
      if (f == null) {
        final found = _Found(
          e,
          rect,
          _copy(e, rect, i, ghost: false),
          _copy(e, rect, i, ghost: true),
        );
        final given = parts[i].ghost.patch;
        if (given != null) {
          found
            ..ground.value = given
            ..groundKnown = true;
        }
        _found[i] = found;
        changed = true;
      } else if (f.element != e || f.slot != rect) {
        f
          ..element = e
          ..slot = rect;
        changed = true;
      }
    }
    if (changed) setState(() {});
    final all = _found.length == parts.length;
    if (all && _found.values.any((f) => !f.groundKnown)) {
      _readGrounds(root);
    }
    widget.handle?._ready = all && _found.values.every((f) => f.groundKnown);
    if (!all) _lookSoon();
  }

  /// The first element [pick] names among what the screen shows (a route
  /// the app has covered is passed over), with [Pick.inner] inside it if
  /// it names one, and [Pick.index] counting matches.
  static Element? _find(Element root, Pick pick) {
    var seen = 0;
    Element? match;
    bool holds(Element e, Pick inner) {
      var found = false;
      void look(Element c) {
        if (found) return;
        if (inner.test(c.widget)) {
          found = true;
          return;
        }
        c.debugVisitOnstageChildren(look);
      }

      e.debugVisitOnstageChildren(look);
      return found;
    }

    void visit(Element e) {
      if (match != null) return;
      if (pick.test(e.widget) &&
          (pick.inner == null || holds(e, pick.inner!)) &&
          seen++ == pick.index) {
        match = e;
        return;
      }
      e.debugVisitOnstageChildren(visit);
    }

    root.debugVisitOnstageChildren(visit);
    return match;
  }

  /// [e]'s box in the screen's own points.
  static Rect? _rectIn(Element root, Element e) {
    final rootBox = root.findRenderObject();
    final box = e.findRenderObject();
    if (rootBox is! RenderBox || box is! RenderBox) return null;
    if (!rootBox.hasSize || !box.hasSize || !box.attached) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(rootBox),
      Offset.zero & box.size,
    );
  }

  /// Reads the colour the screen shows just left of each part (its ground),
  /// from one capture of the screen: a ghost's patch. Done before the shot's
  /// first frame is drawn (the driver waits for [ShotStageHandle.ready]).
  Future<void> _readGrounds(Element root) async {
    if (_reading) return;
    _reading = true;
    try {
      final boundary = root.findRenderObject();
      if (boundary is! RenderRepaintBoundary) return;
      final image = await boundary.toImage();
      final ByteData? bytes;
      try {
        bytes = await image.toByteData();
      } finally {
        image.dispose();
      }
      if (bytes == null || !mounted) return;
      final w = boundary.size.width.round();
      for (final f in _found.values) {
        if (f.groundKnown) continue;
        final x = (f.slot.left - 4).round().clamp(0, w - 1);
        final y = f.slot.center.dy.round();
        final o = (y * w + x) * 4;
        f
          ..ground.value = Color.fromARGB(
            255,
            bytes.getUint8(o),
            bytes.getUint8(o + 1),
            bytes.getUint8(o + 2),
          )
          ..groundKnown = true;
      }
      setState(() {});
      _lookSoon();
    } finally {
      _reading = false;
    }
  }

  /// The box a part's copy is laid out in: as wide as the part, and tall
  /// enough for it to grow (a sentence running onto another line) without
  /// the box changing. The copy sits at its top, at its own height.
  static Size _box(Rect slot) =>
      Size(slot.width, math.max(slot.height * 1.8, slot.height + 72));

  /// A live copy of the part [e] at [slot], laid out in its [_box]. The
  /// ghost's copy is faded, softened and greyed over a patch of the colour
  /// the part sat on (grown by a point, so the part's own anti-aliased edge
  /// is covered), and its box is a point larger all round to hold that.
  Widget _copy(Element e, Rect slot, int i, {required bool ghost}) {
    Widget copy = _LiveCopy(
      source: e,
      first: e.widget,
      time: widget.time,
      onBuilt: (el) {
        final f = _found[i];
        if (f == null) return;
        (ghost ? f.ghostBuilt : f.cardBuilt).element = el;
      },
    );
    if (ghost) {
      final g = widget.script.parts[i].ghost;
      copy = Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -1,
            top: -1,
            right: -1,
            bottom: -1,
            child: _Ground(of: () => _found[i]?.ground),
          ),
          Opacity(
            opacity: g.opacity,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: g.blur,
                sigmaY: g.blur,
                tileMode: TileMode.decal,
              ),
              child: ColorFiltered(
                colorFilter: ColorFilter.matrix(_saturation(g.saturation)),
                child: copy,
              ),
            ),
          ),
        ],
      );
    }
    final box = _box(slot);
    return SizedBox(
      width: box.width + (ghost ? 2 : 0),
      height: box.height + (ghost ? 2 : 0),
      child: MediaQuery(
        data: _device.media,
        child: widget.host.wrap(
          Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: EdgeInsets.all(ghost ? 1 : 0),
              child: SizedBox(width: slot.width, child: copy),
            ),
          ),
        ),
      ),
    );
  }

  /// A colour matrix keeping [s] of the colour (Rec. 709 luma).
  static List<double> _saturation(double s) {
    const r = 0.2126, g = 0.7152, b = 0.0722;
    final i = 1 - s;
    return [
      r * i + s, g * i, b * i, 0, 0, //
      r * i, g * i + s, b * i, 0, 0,
      r * i, g * i, b * i + s, 0, 0,
      0, 0, 0, 1, 0,
    ];
  }

  (String, String)? _texts(int i) {
    final f = _found[i];
    final built = f?.cardBuilt.element;
    if (f == null || built == null || !built.mounted || !f.element.mounted) {
      return null;
    }
    return (_textOf(built), _textOf(f.element));
  }

  /// The ghost copy's box in the screen's points, through the paint
  /// transforms both share (the camera's, which cancels out).
  Rect? _ghostRect(int i) {
    final built = _found[i]?.ghostBuilt.element;
    final screen = _screenKey.currentContext?.findRenderObject();
    final box = built != null && built.mounted
        ? built.findRenderObject()
        : null;
    if (box is! RenderBox || screen is! RenderBox) return null;
    if (!box.hasSize || !screen.hasSize) return null;
    final toScreen = Matrix4.tryInvert(screen.getTransformTo(null));
    if (toScreen == null) return null;
    return MatrixUtils.transformRect(
      toScreen..multiply(box.getTransformTo(null)),
      Offset.zero & box.size,
    );
  }

  static String _textOf(Element e) {
    final out = StringBuffer();
    void visit(RenderObject r) {
      if (r is RenderParagraph) out.write(r.text.toPlainText());
      r.visitChildren(visit);
    }

    final r = e.findRenderObject();
    if (r != null) visit(r);
    return '$out';
  }

  // ── Drawing ──────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = secondsOf(widget.time.value);
    final phone = widget.stage.phone;
    final parts = widget.script.parts;
    final bg = widget.script.background;

    final screenChildren = <Widget>[_mount];
    final layers = <StageLayer>[];
    for (var i = 0; i < parts.length; i++) {
      final f = _found[i];
      if (f == null) continue;
      final part = parts[i];
      final up = t >= part.lift;
      final p = part.path.at(t);
      final box = _box(f.slot);
      // The ghost, over a patch of what the part sat on.
      screenChildren.add(
        Positioned(
          left: f.slot.left - 1,
          top: f.slot.top - 1,
          child: Visibility(
            visible: up,
            maintainState: true,
            maintainAnimation: true,
            maintainSize: true,
            child: f.ghost,
          ),
        ),
      );
      if (up && part.shadow > 0) {
        screenChildren.add(
          Positioned.fill(
            child: CustomPaint(
              painter: _ShadowPainter(
                slot: f.slot,
                at: p,
                light: widget.stage.keyLight,
                darkness: part.shadow,
                radius: widget.kit.liftRadius,
              ),
            ),
          ),
        );
      }
      final rect = Rect.fromLTWH(
        f.slot.left + p.x,
        f.slot.top + p.y,
        box.width,
        box.height,
      );
      layers.add(
        StageLayer(
          id: 'part-$i',
          size: box,
          placement: () => phone.rectToWorld(rect, lift: 0.2 + p.z),
          child: Visibility(
            visible: up,
            maintainState: true,
            maintainAnimation: true,
            child: f.card,
          ),
        ),
      );
    }
    layers.insert(
      0,
      StageLayer(
        id: 'screen',
        size: _device.size,
        placement: phone.screenToWorld,
        clip: _clip,
        child: Stack(clipBehavior: Clip.none, children: screenChildren),
      ),
    );

    return Stage3D(
      stage: widget.stage,
      camera: _camera,
      layers: layers,
      pixelRatio: widget.pixelRatio,
      clock: widget.onClock ? _clockClock : null,
      onTick: widget.onClock
          ? (_, dt) => widget.stage.scene.update(dt)
          : null,
      background: widget.transparent || bg.isEmpty
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: bg.length == 1 ? [bg[0], bg[0]] : bg,
                ),
              ),
            ),
    );
  }
}

/// The patch under a ghost: the colour its part sat on, once read.
class _Ground extends StatelessWidget {
  const _Ground({required this.of});

  final ValueNotifier<Color>? Function() of;

  @override
  Widget build(BuildContext context) {
    final ground = of();
    if (ground == null) return const SizedBox.shrink();
    return ValueListenableBuilder<Color>(
      valueListenable: ground,
      builder: (_, color, _) => ColoredBox(color: color),
    );
  }
}

/// A part's shadow on the screen: the part's outline cast along the key
/// light onto the glass from its height, softer and lighter the higher it
/// is. In screen points.
class _ShadowPainter extends CustomPainter {
  _ShadowPainter({
    required this.slot,
    required this.at,
    required this.light,
    required this.darkness,
    required this.radius,
  });

  final Rect slot;
  final vm.Vector3 at;
  final vm.Vector3 light;
  final double darkness;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final h = at.z;
    if (h <= 0.5) return;
    // The light travels +z into the glass; world y is up, screen y down.
    final k = h / light.z;
    final dx = at.x + light.x * k, dy = at.y - light.y * k;
    final grow = h * 0.04;
    final rect = slot.shift(Offset(dx, dy)).inflate(grow);
    final rise = (h / 40).clamp(0.0, 1.0);
    final alpha = darkness * rise * (1 - 0.45 * (h / 320).clamp(0.0, 1.0));
    final sigma = 4 + h * 0.07;
    canvas.drawPath(
      RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(radius + grow),
      ).getOuterPath(rect),
      Paint()
        ..color = Color.fromRGBO(16, 20, 32, alpha)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma),
    );
  }

  @override
  bool shouldRepaint(_ShadowPainter old) =>
      old.slot != slot || old.at != at || old.darkness != darkness;
}

/// A copy of [source]'s widget as the screen has it now: rebuilt whenever
/// [time] moves, and read during layout (a [LayoutBuilder]), after every
/// build of the frame, so it never shows the screen's widget from a frame
/// before. [first] once the screen no longer has it.
class _LiveCopy extends StatelessWidget {
  const _LiveCopy({
    required this.source,
    required this.first,
    required this.time,
    required this.onBuilt,
  });

  final Element source;
  final Widget first;
  final Listenable time;
  final ValueChanged<Element> onBuilt;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: time,
    builder: (_, _) => LayoutBuilder(
      builder: (context, _) {
        onBuilt(context as Element);
        return source.mounted ? source.widget : first;
      },
    ),
  );
}
