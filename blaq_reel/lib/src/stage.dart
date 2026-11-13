import 'dart:math' as math;
import 'dart:ui' show ImageFilter, TileMode;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' hide Layer;
import 'package:flutter/services.dart' show TextInputFormatter;
import 'package:flutter/widgets.dart';

import 'backdrop.dart';
import 'camera.dart';
import 'layer.dart';
import 'lens.dart';
import 'mark.dart';
import 'media.dart';
import 'moves/brackets.dart';
import 'moves/cursor.dart';
import 'moves/diagram.dart';
import 'moves/move.dart';
import 'moves/push.dart';
import 'part_shape.dart';
import 'reel.dart';
import 'scene.dart';
import 'time.dart';
import 'words.dart';
import 'steady_ink.dart';

/// Where a layer is: its scene and its index in that scene.
typedef LayerKey = (int scene, int layer);

/// Where something acting on a layer is: its scene, layer and own index.
typedef PartKey = (int scene, int layer, int part);

/// A press the renderer should make in the app: where on the stage, in
/// logical units.
class Press {
  /// The point, in stage coordinates.
  final Offset at;

  /// A press.
  const Press(this.at);
}

/// Draws a [Reel] at the moment [time] holds.
///
/// Everything on the stage is a function of that moment, so the same moment
/// always draws the same frame. Every scene's screens are built once, when
/// the stage is, and kept — offstage while their scene is not showing — so
/// the clock never rebuilds the app: only transforms, blurs and opacities
/// around it change, and the scrolls and typing scenes ask for.
class ReelStage extends StatefulWidget {
  /// The reel.
  final Reel reel;

  /// How the app's screens are drawn.
  final ReelHost host;

  /// The moment to draw.
  final ValueListenable<Duration> time;

  /// A stage.
  const ReelStage({
    super.key,
    required this.reel,
    required this.host,
    required this.time,
  });

  @override
  State<ReelStage> createState() => ReelStageState();
}

/// A part the reel acts on (a tap's, a focus's), looked for in its screen.
class PartCheck {
  /// What acts on it: `tap` or `focus`.
  final String kind;

  /// When, on the reel's clock.
  final Duration at;

  /// Its scene and layer.
  final int scene, layer;

  /// The widget the layer's screen is, for a message.
  final String screen;

  /// For a tap: whether the app is meant to receive it.
  final bool press;

  /// Whether the part is on the screen's widget tree at all.
  final bool found;

  /// Whether it sits on the screen, not scrolled out of it.
  final bool onScreen;

  /// A part checked.
  const PartCheck({
    required this.kind,
    required this.at,
    required this.scene,
    required this.layer,
    required this.screen,
    required this.press,
    required this.found,
    required this.onScreen,
  });
}

/// The stage's state: the screens it has built and what it has found in
/// them.
class ReelStageState extends State<ReelStage> {
  /// Clear space kept around a lifted widget, so its own shadow is not cut
  /// off by the host's app around it.
  static const _liftPad = 24.0;

  final Map<LayerKey, GlobalKey> _keys = {};
  final Map<LayerKey, GlobalKey> _shots = {};
  final Map<LayerKey, Widget> _contents = {};
  final Map<PartKey, _Lifted> _lifted = {};
  final Map<PartKey, Rect> _tapRects = {};
  final Map<PartKey, Rect> _spotRects = {};

  /// Each spotlight's part's outline, with the size it was read at: read
  /// again only when the part changes size.
  final Map<PartKey, (Size, PartShape?)> _spotShapes = {};

  /// When each spotlight's part left the screen (a press took the app to
  /// another page): the focus lets go then, not at its own end.
  final Map<PartKey, Duration> _spotGone = {};

  /// When spotlight [k] of layer [j] in scene [i] lets go.
  Duration _spotUntil(int i, int j, int k, Spotlight spot) {
    final gone = _spotGone[(i, j, k)];
    return gone != null && gone < spot.until ? gone : spot.until;
  }

  final Map<PartKey, ScrollPosition> _scrolls = {};
  final Map<PartKey, Element> _fields = {};
  final Map<PartKey, MoveTarget> _moveTargets = {};

  /// Each diagram's copies, by scene, diagram and part.
  final Map<PartKey, List<_Piece>> _pieces = {};

  /// The lifted copies as built, by part, to type into a copy whose field
  /// keeps its own text.
  final Map<PartKey, Element> _copies = {};

  /// Each field typed into: what it held before, and how many characters
  /// have been keyed in since.
  final Map<TextEditingController, (TextEditingValue, int)> _keyed = {};

  /// How many times larger than the format a render draws the frame (2 for
  /// 4K): a lens's snapshot of the world is taken at that size too, so its
  /// edges stay sharp.
  double renderScale = 1;

  final Map<int, SnapshotController> _lensSnaps = {};
  final Map<int, LensPainter> _lensPainters = {};

  /// The part in focus in each scene, copied to be drawn live over the lens,
  /// by its spotlight; let go when the focus is.
  final Map<PartKey, _Focus> _focused = {};

  /// Keys that keep each layer, lift, hand and pointer as it is when the
  /// lens's focus moves it in or out of the lens's picture.
  final Map<Object, GlobalKey> _worldKeys = {};

  GlobalKey _worldKey(Object id) => _worldKeys[id] ??= GlobalKey();

  Size get _stage => widget.reel.format.logical;

  /// Whether every [Lift] in every scene has been found and cloned.
  bool get ready {
    var n = 0, parts = 0;
    for (final s in widget.reel.scenes) {
      for (final l in s.layers) {
        n += l.lifts.length;
      }
      for (final d in s.diagrams) {
        parts += d.parts.length;
      }
    }
    return _lifted.length == n && _pieces.length == parts;
  }

  /// The lifts not found yet, as "scene/layer/lift" for an error message.
  List<String> get missing => [
    for (final (i, s) in widget.reel.scenes.indexed)
      for (final (j, l) in s.layers.indexed)
        for (var k = 0; k < l.lifts.length; k++)
          if (!_lifted.containsKey((i, j, k))) '${s.name}/layer $j/lift $k',
    for (final (i, s) in widget.reel.scenes.indexed)
      for (final (d, diagram) in s.diagrams.indexed)
        for (var p = 0; p < diagram.parts.length; p++)
          if (!_pieces.containsKey((i, d, p))) '${s.name}/diagram $d/part $p',
  ];

  /// The keys of the app screens on the last stage built, by the screen's
  /// widget and which of its uses it is. A stage built for a new version of
  /// the same reel (the studio swapping in an edit) takes the same keys for
  /// the same screens, so Flutter moves those screens across as they are,
  /// already built and settled, instead of building them again.
  static Map<(Object, int), (GlobalKey, GlobalKey)> _kept = {};

  @override
  void initState() {
    super.initState();
    final scenes = widget.reel.scenes;
    final kept = <(Object, int), (GlobalKey, GlobalKey)>{};
    final uses = <Object, int>{};
    for (var i = 0; i < scenes.length; i++) {
      for (var j = 0; j < scenes[i].layers.length; j++) {
        final layer = scenes[i].layers[j];
        if (layer.isScreen) {
          final use = (
            layer.child,
            uses[layer.child] = (uses[layer.child] ?? -1) + 1,
          );
          final keys = _kept[use] ?? (GlobalKey(), GlobalKey());
          kept[use] = keys;
          _keys[(i, j)] = keys.$1;
          _shots[(i, j)] = keys.$2;
        } else {
          _keys[(i, j)] = GlobalKey();
          _shots[(i, j)] = GlobalKey();
        }
        _contents[(i, j)] = layer.isScreen
            ? MediaQuery(
                data: layer.device!.media,
                child: steadyWrap(widget.host, layer.child),
              )
            : layer.child;
      }
    }
    _kept = kept;
    widget.time.addListener(_act);
  }

  /// Sets every scene's screens as they are when the scene starts — scrolled
  /// and typed into — and then looks for lifted widgets, once the next frame
  /// has laid that out. The renderer calls this once the host is ready.
  void prime() {
    for (final span in widget.reel.timeline) {
      _actOn(span, Duration.zero);
    }
    _lookAgain();
  }

  /// Looks for lifts after the next frame. A post-frame callback does not
  /// ask for a frame, and a test's pump draws one only when asked, so ask.
  void _lookAgain() {
    WidgetsBinding.instance
      ..addPostFrameCallback(_findLifts)
      ..scheduleFrame();
  }

  @override
  void dispose() {
    widget.time.removeListener(_act);
    for (final c in _lensSnaps.values) {
      c.dispose();
    }
    for (final p in _lensPainters.values) {
      p.dispose();
    }
    super.dispose();
  }

  // ── Finding things in screens ────────────────────────────────────────

  /// The element [pick] names in screen [key], among what the screen shows:
  /// a route the app has covered, or anything else kept offstage, is passed
  /// over, so a part is the one on screen, not one a page beneath it holds.
  Element? _find(LayerKey key, Pick pick) {
    final root = _keys[key]?.currentContext;
    if (root is! Element) return null;
    final inner = pick.inner;
    var seen = 0;
    Element? match;

    if (inner == null) {
      void visit(Element e) {
        if (match != null) return;
        if (pick.test(e.widget) && seen++ == pick.index) {
          match = e;
          return;
        }
        e.debugVisitOnstageChildren(visit);
      }

      root.debugVisitOnstageChildren(visit);
      return match;
    }

    // Innermost first: a child that matches wins over its parent.
    bool holds(Element e) {
      var found = false;
      void look(Element c) {
        if (found) return;
        if (_matches(c, inner)) {
          found = true;
          return;
        }
        c.debugVisitOnstageChildren(look);
      }

      e.debugVisitOnstageChildren(look);
      return found;
    }

    bool visit(Element e) {
      var child = false;
      e.debugVisitOnstageChildren((c) {
        if (match == null && visit(c)) child = true;
      });
      if (match != null) return true;
      if (!child && pick.test(e.widget) && holds(e)) {
        if (seen++ == pick.index) match = e;
        return true;
      }
      return child;
    }

    root.debugVisitOnstageChildren((e) {
      if (match == null) visit(e);
    });
    return match;
  }

  static bool _matches(Element e, Pick pick) => pick.test(e.widget);

  /// [e]'s box, in its screen's own coordinates.
  Rect? _rectIn(LayerKey key, Element e) {
    final rootBox = _keys[key]?.currentContext?.findRenderObject();
    final box = e.findRenderObject();
    if (rootBox is! RenderBox || box is! RenderBox) return null;
    if (!rootBox.hasSize || !box.hasSize || !box.attached) return null;
    return MatrixUtils.transformRect(
      box.getTransformTo(rootBox),
      Offset.zero & box.size,
    );
  }

  /// [child], faded out along any edge where [shown] cuts [full], by
  /// [amount] (1 fully faded, 0 not at all): a lifted list that ran on
  /// under something ends softly while it is still cut. Always the same
  /// widgets, so the lifted copy keeps its state as the fade goes.
  static Widget _fadeCut(Rect full, Rect shown, double amount, Widget child) {
    const fade = 28.0;
    final top = shown.top > full.top + 0.5;
    final bottom = shown.bottom < full.bottom - 0.5;
    final f = shown.height <= 0 ? 0.0 : (fade / shown.height).clamp(0.0, 0.5);
    final edge = Color.fromRGBO(0, 0, 0, 1 - amount);
    const solid = Color(0xFF000000);
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [top ? edge : solid, solid, solid, bottom ? edge : solid],
        stops: [0, f, 1 - f, 1],
      ).createShader(bounds),
      child: child,
    );
  }

  /// [e], or the nearest widget around it that can be copied. A widget
  /// keyed with a GlobalKey cannot be in the tree twice, so a copy is safe
  /// only if every such widget inside it is built afresh by the copy (by a
  /// widget inside it) rather than handed down from outside: the text inside
  /// a field is not, but the field around it is. With [strict], null when
  /// nothing around [e] can be copied, rather than [e] itself, which a copy
  /// would break.
  static Element? _liftable(Element? e, {bool strict = false}) {
    Element? parentOf(Element x) {
      Element? p;
      x.visitAncestorElements((a) {
        p = a;
        return false;
      });
      return p;
    }

    bool within(Element x, Element root) {
      for (Element? w = x; w != null; w = parentOf(w)) {
        if (identical(w, root)) return true;
      }
      return false;
    }

    // A wrapper's own `child`, if it has one.
    Widget? heldChild(Widget w) {
      try {
        // Tooling: any widget may hold its child as `child`.
        // ignore: avoid_dynamic_calls
        final c = (w as dynamic).child;
        return c is Widget ? c : null;
      } on NoSuchMethodError {
        return null;
      }
    }

    // Whether [d]'s GlobalKey is made afresh when [root] is copied. Keys
    // live in a State, so follow the widget up through anything that only
    // hands down its `child`, and through stateless builds (a Builder's
    // closure returns what was made before), to the State that made it:
    // inside [root], the copy's own new State makes a new key.
    bool fresh(Element d, Element root) {
      final path = <Element>[d];
      for (var x = parentOf(d); x != null; x = parentOf(x)) {
        if (x is ComponentElement) {
          final held = heldChild(x.widget);
          final handedDown =
              held != null && path.any((p) => identical(p.widget, held));
          if (!handedDown && x is StatefulElement) return within(x, root);
          if (identical(x, root)) return false;
        }
        path.add(x);
      }
      return false;
    }

    bool copyable(Element root) {
      if (root.widget.key is GlobalKey) return false;
      var ok = true;
      void visit(Element d) {
        if (!ok) return;
        if (d.widget.key is GlobalKey && !fresh(d, root)) ok = false;
        d.visitChildren(visit);
      }

      root.visitChildren(visit);
      return ok;
    }

    var walk = e;
    for (var n = 0; walk != null && n < 64; n++) {
      if (copyable(walk)) return walk;
      walk = parentOf(walk);
    }
    return strict ? null : e;
  }

  /// The part of [e] that shows in screen [key]: its rect cut by every clip
  /// above it — a scrolling list's viewport, a page's rounded foot — so a
  /// card that runs on under a tab bar is only what can be seen of it.
  Rect? _visibleIn(LayerKey key, Element e) {
    final full = _rectIn(key, e);
    final rootBox = _keys[key]?.currentContext?.findRenderObject();
    final box = e.findRenderObject();
    if (full == null || rootBox is! RenderBox || box is! RenderBox) {
      return null;
    }
    var visible = full;
    RenderObject child = box;
    var parent = box.parent;
    while (parent != null && !identical(child, rootBox)) {
      // In the parent's own coordinates.
      final clip = parent.describeApproximatePaintClip(child);
      if (clip != null) {
        visible = visible.intersect(
          MatrixUtils.transformRect(parent.getTransformTo(rootBox), clip),
        );
      }
      if (identical(parent, rootBox)) break;
      child = parent;
      parent = parent.parent;
    }
    return visible.width > 0 && visible.height > 0 ? visible : null;
  }

  void _findLifts(Duration _) {
    if (!mounted) return;
    var found = false;
    final scenes = widget.reel.scenes;
    for (var i = 0; i < scenes.length; i++) {
      for (var j = 0; j < scenes[i].layers.length; j++) {
        final layer = scenes[i].layers[j];
        for (var k = 0; k < layer.lifts.length; k++) {
          if (_lifted.containsKey((i, j, k))) continue;
          if (layer.lifts[k].box case final box?) {
            final cut = _cut(layer, box, layer.lifts[k].radius);
            cut.ground = _groundAround((i, j), cut.rect);
            _lifted[(i, j, k)] = cut;
            found = true;
            continue;
          }
          final match = _liftable(_find((i, j), layer.lifts[k].where));
          if (match == null) continue;
          final full = _rectIn((i, j), match);
          final rect = _visibleIn((i, j), match);
          if (full == null || rect == null) continue;
          final media = layer.device?.media ?? MediaQuery.of(context);
          final key = (i, j, k);
          final lifted = _Lifted(
            rect,
            full,
            // Wrapped once: the host's wrap holds the app's scopes, which
            // must not be made again every frame. Inside it the copy follows
            // the screen's widget as it is now, so it shows what the screen
            // does after it was found: text typed, a figure that changed.
            MediaQuery(
              data: media,
              child: steadyWrap(
                widget.host,
                _CopyProbe(
                  onBuilt: (e) => _copies[key] = e,
                  child: SizedBox.fromSize(
                    size: full.size,
                    child: _LiveCopy(
                      source: match,
                      first: match.widget,
                      time: widget.time,
                    ),
                  ),
                ),
              ),
            ),
          );
          _lifted[key] = lifted..ground = _groundAround((i, j), rect);
          found = true;
        }
      }
      for (var d = 0; d < scenes[i].diagrams.length; d++) {
        final parts = scenes[i].diagrams[d].parts;
        for (var p = 0; p < parts.length; p++) {
          if (_pieces.containsKey((i, d, p))) continue;
          final pieces = _piecesOf(i, parts[p]);
          if (pieces.isEmpty) continue;
          _pieces[(i, d, p)] = pieces;
          found = true;
        }
      }
    }
    if (found) setState(() {});
    if (!ready) _lookAgain();
  }

  /// The copies of [part] in scene [i]: the whole screen, or each match.
  List<_Piece> _piecesOf(int i, DiagramPart part) {
    final scene = widget.reel.scenes[i];
    if (part.layer < 0 || part.layer >= scene.layers.length) return const [];
    final layer = scene.layers[part.layer];
    final key = (i, part.layer);
    const white = Color(0xFFFFFFFF);
    final pick = part.pick;
    if (pick == null) {
      final radius = layer.device?.radius ?? 0;
      final whole = _cut(layer, const Rect.fromLTWH(0, 0, 1, 1), radius);
      if (_keys[key]?.currentContext == null) return const [];
      return [
        _Piece(whole, _read(key, whole.rect).ground ?? white, const [], radius),
      ];
    }
    final matches = <Element>[];
    for (var n = 0; n < (part.every ? 12 : 1); n++) {
      final e = _find(
        key,
        part.every ? Pick(pick.test, inner: pick.inner, index: n) : pick,
      );
      if (e == null) break;
      final copyable = _liftable(e)!;
      if (!matches.any((m) => identical(m, copyable))) matches.add(copyable);
    }
    final media = layer.device?.media ?? MediaQuery.of(context);
    return [
      for (final match in matches)
        if ((_rectIn(key, match), _visibleIn(key, match)) case (
          final full?,
          final rect?,
        ))
          _Piece(
            _Lifted(
              rect,
              full,
              MediaQuery(
                data: media,
                // With the themes over the part where it sits (its text
                // style under a Material, its icon theme), so the copy
                // reads as the screen does.
                child: steadyWrap(
                  widget.host,
                  InheritedTheme.captureAll(
                    match,
                    SizedBox.fromSize(
                      size: full.size,
                      child: _LiveCopy(
                        source: match,
                        first: match.widget,
                        time: widget.time,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _read(key, rect).ground ?? white,
            _textsIn(match),
            0,
          ),
    ];
  }

  /// The colour screen [key] shows around [rect]: what a part that leaves
  /// its place is left on. Null where no solid fill is read there.
  Color? _groundAround(LayerKey key, Rect rect) =>
      _read(key, rect.inflate(6)).ground;

  /// The words in [e], in the order it builds them.
  static List<String> _textsIn(Element e) {
    final out = <String>[];
    void visit(Element c) {
      final w = c.widget;
      if (w is RichText) {
        final t = w.text.toPlainText().trim();
        if (t.isNotEmpty) out.add(t);
      }
      c.visitChildren(visit);
    }

    visit(e);
    return out;
  }

  /// A box lift: a second copy of [layer]'s screen, cut to [box] (in
  /// fractions of the screen) and rounded to [radius].
  _Lifted _cut(Layer layer, Rect box, double radius) {
    final size = layer.size;
    final rect = Rect.fromLTWH(
      box.left * size.width,
      box.top * size.height,
      box.width * size.width,
      box.height * size.height,
    );
    final media = layer.device?.media ?? MediaQuery.of(context);
    return _Lifted(
      rect,
      rect,
      ClipRSuperellipse(
        borderRadius: BorderRadius.circular(radius),
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: size.width,
          maxWidth: size.width,
          minHeight: size.height,
          maxHeight: size.height,
          child: Transform.translate(
            offset: -rect.topLeft,
            child: MediaQuery(
              data: media,
              child: steadyWrap(widget.host, layer.child),
            ),
          ),
        ),
      ),
    );
  }

  // ── Acting on screens ────────────────────────────────────────────────

  /// Scrolls and types for the moment the clock has just moved to, before
  /// the frame is built.
  void _act() {
    final t = widget.time.value;
    for (final span in widget.reel.timeline) {
      if (span.shows(t)) _actOn(span, span.scene.local(t - span.start));
    }
  }

  void _actOn(SceneSpan span, Duration local) {
    final i = span.index;
    for (var j = 0; j < span.scene.layers.length; j++) {
      final layer = span.scene.layers[j];
      for (var k = 0; k < layer.scrolls.length; k++) {
        final position =
            _scrolls[(i, j, k)] ?? _scrollable((i, j), layer.scrolls[k].where);
        if (position == null || !position.hasContentDimensions) continue;
        _scrolls[(i, j, k)] = position;
        final target = layer.scrolls[k].offset
            .at(local)
            .clamp(position.minScrollExtent, position.maxScrollExtent);
        if (target != position.pixels) position.jumpTo(target);
      }
      for (var k = 0; k < layer.typing.length; k++) {
        final typing = layer.typing[k];
        final field = _fields[(i, j, k)] ?? _field((i, j), typing.where);
        if (field == null) continue;
        _fields[(i, j, k)] = field;
        _keyInto(field, typing.typedAt(local));
        // A lifted copy of the field shows what the screen's holds, where
        // it keeps its own text rather than sharing the screen's.
        final shown = (field.widget as EditableText).controller.value;
        for (var m = 0; m < layer.lifts.length; m++) {
          if (!identical(layer.lifts[m].where, typing.where)) continue;
          final copy = _copies[(i, j, m)];
          final inCopy = copy == null || !copy.mounted
              ? null
              : _editableIn(copy)?.widget;
          if (inCopy is EditableText && inCopy.controller.text != shown.text) {
            inCopy.controller.value = shown;
          }
        }
      }
      for (var k = 0; k < layer.taps.length; k++) {
        final tap = layer.taps[k];
        // A pointer rests at its last tap and sets off for the next early,
        // so it needs every tap's place.
        final lead = layer.pointer == null ? 100.ms : 2.s;
        final unknown =
            layer.pointer != null && !_tapRects.containsKey((i, j, k));
        if (!unknown && (local < tap.arrives - lead || local > tap.leaves)) {
          continue;
        }
        if (tap.spot case final spot?) {
          final p = Offset(
            spot.dx * layer.size.width,
            spot.dy * layer.size.height,
          );
          _tapRects[(i, j, k)] = Rect.fromCenter(
            center: p,
            width: 0,
            height: 0,
          );
          continue;
        }
        final match = _find((i, j), tap.where);
        final rect = match == null ? null : _rectIn((i, j), match);
        if (rect != null) _tapRects[(i, j, k)] = rect;
      }
      // A move's part, followed while it is near; what is under it, once.
      for (var k = 0; k < layer.moves.length; k++) {
        final move = layer.moves[k];
        final known = _moveTargets[(i, j, k)];
        final near =
            local >= move.at - 1.s &&
            local <= (move.until ?? move.at + 3.s) + 500.ms;
        if (known != null && (!near || move.where == null)) continue;
        final rect = _moveRect((i, j), layer, move);
        if (rect == null) continue;
        _moveTargets[(i, j, k)] =
            known?.at(rect) ??
            (move.readsScreen ? _read((i, j), rect) : MoveTarget(rect));
      }
      // A spotlight on a named part follows it while it is near.
      for (var k = 0; k < layer.spotlights.length; k++) {
        final spot = layer.spotlights[k];
        final where = spot.where;
        if (where == null) continue;
        final near = local >= spot.at - 1.s && local <= spot.until + 500.ms;
        if (!near && _spotRects.containsKey((i, j, k))) continue;
        final match = _find((i, j), where);
        final rect = match == null ? null : _rectIn((i, j), match);
        if (rect != null) {
          _spotRects[(i, j, k)] = rect;
          final held = _spotShapes[(i, j, k)]?.$1;
          if (held == null ||
              (held.width - rect.width).abs() > 0.5 ||
              (held.height - rect.height).abs() > 0.5) {
            _spotShapes[(i, j, k)] = (rect.size, PartShape.of(match!));
          }
          _spotGone.remove((i, j, k));
        } else if (_spotRects.containsKey((i, j, k)) && local > spot.at) {
          _spotGone.putIfAbsent((i, j, k), () => local);
        }
      }
    }
  }

  /// Where [move]'s part is in screen [key], in its own units; null for a
  /// part not found.
  Rect? _moveRect(LayerKey key, Layer layer, ScreenMove move) {
    final box = move.box;
    if (box != null) {
      final size = layer.size;
      return Rect.fromLTWH(
        box.left * size.width,
        box.top * size.height,
        box.width * size.width,
        box.height * size.height,
      );
    }
    final match = _find(key, move.where!);
    return match == null ? null : _rectIn(key, match);
  }

  /// What [rect] of screen [key] sits on: the colour the screen paints
  /// behind it (its solid fills over all of it, in paint order, from white),
  /// and the text most inside it, with its style and how it is aligned.
  MoveTarget _read(LayerKey key, Rect rect) {
    final root = _keys[key]?.currentContext;
    if (root is! Element) return MoveTarget(rect);
    final inner = rect.deflate(math.min(rect.shortestSide * 0.25, 4));
    var ground = const Color(0xFFFFFFFF);
    var found = false;
    RichText? text;
    Rect? textRect;
    var best = 0.0;
    void visit(Element e) {
      final w = e.widget;
      Color? fill;
      if (w is ColoredBox) {
        fill = w.color;
      } else if (w is DecoratedBox &&
          w.position == DecorationPosition.background) {
        final d = w.decoration;
        fill = switch (d) {
          BoxDecoration() => d.color ?? d.gradient?.colors.first,
          ShapeDecoration() => d.color ?? d.gradient?.colors.first,
          _ => null,
        };
      } else if (e is RenderObjectElement) {
        final ro = e.renderObject;
        if (ro is RenderPhysicalModel) fill = ro.color;
        if (ro is RenderPhysicalShape) fill = ro.color;
      }
      if (fill != null && fill.a > 0) {
        final r = _rectIn(key, e);
        if (r != null &&
            r.contains(inner.topLeft) &&
            r.contains(inner.bottomRight)) {
          ground = Color.alphaBlend(fill, ground);
          found = true;
        }
      }
      if (w is RichText) {
        final r = _rectIn(key, e);
        final o = r?.intersect(rect);
        if (r != null && o != null && o.width > 0 && o.height > 0) {
          final area = o.width * o.height;
          final least = math.min(r.width * r.height, rect.width * rect.height);
          if (area > best && area >= least * 0.5) {
            best = area;
            text = w;
            textRect = r;
          }
        }
      }
      e.visitChildren(visit);
    }

    root.visitChildren(visit);
    final span = text?.text;
    final style =
        span?.style ??
        (span is TextSpan && (span.children?.isNotEmpty ?? false)
            ? span.children!.first.style
            : null);
    return MoveTarget(
      rect,
      ground: found ? ground : null,
      style: style,
      textRect: textRect,
      align: text?.textAlign ?? TextAlign.start,
    );
  }

  /// Where spotlight [k] of layer [j] in scene [i] is, in its screen's own
  /// units; null for a part not found.
  Rect? _spotRect(int i, int j, Layer layer, int k) {
    final box = layer.spotlights[k].box;
    if (box == null) return _spotRects[(i, j, k)];
    final size = layer.size;
    return Rect.fromLTWH(
      box.left * size.width,
      box.top * size.height,
      box.width * size.width,
      box.height * size.height,
    );
  }

  /// The outline spotlight [k] of layer [j] in scene [i] is drawn in: its
  /// part's own, when it has one and the spotlight takes it; null for the
  /// spotlight's own corner radius.
  PartShape? _spotShape(int i, int j, Layer layer, int k) =>
      layer.spotlights[k].fitShape && layer.spotlights[k].where != null
      ? _spotShapes[(i, j, k)]?.$2
      : null;

  /// Where the part most in focus at [t] sits on the stage, how far its
  /// focus has come in (0 to 1), and which spotlight it is (layer, then
  /// spotlight); null with nothing in focus. Measured from the part as last
  /// laid out, through every transform above it.
  ({Rect rect, double shown, int layer, int spot})? _focusOnStage(
    SceneSpan span,
    Duration t,
  ) {
    final scene = span.scene;
    ({Rect rect, double shown, int layer, int spot})? best;
    for (var j = 0; j < scene.layers.length; j++) {
      final layer = scene.layers[j];
      for (var k = 0; k < layer.spotlights.length; k++) {
        final shown = layer.spotlights[k].shownAt(
          t,
          until: _spotUntil(span.index, j, k, layer.spotlights[k]),
        );
        if (shown <= 0 || (best != null && best.shown >= shown)) continue;
        final rect = _spotRect(span.index, j, layer, k);
        final root = _keys[(span.index, j)]?.currentContext?.findRenderObject();
        if (rect == null || root is! RenderBox || !root.attached) continue;
        if (!root.hasSize) continue;
        best = (
          rect: Rect.fromPoints(
            root.localToGlobal(rect.topLeft),
            root.localToGlobal(rect.bottomRight),
          ),
          shown: shown,
          layer: j,
          spot: k,
        );
      }
    }
    return best;
  }

  /// [pose] closed in on the scene's spotlights at [t]: zoomed about the
  /// lit part's screen, the part pulled toward where the screen's centre
  /// sat (72% of the way at a zoom of 1.55), eased in and out.
  CameraPose _spotlit(SceneSpan span, CameraPose pose, Duration t) {
    final scene = span.scene;
    final events =
        <
          ({
            Duration at,
            Duration until,
            double z,
            Offset d,
            Offset p,
            double? pull,
            Size? cover,
            Offset rest,
          })
        >[];
    for (var j = 0; j < scene.layers.length; j++) {
      final layer = scene.layers[j];
      if (layer.spotlights.isEmpty) continue;
      final m = layer.motion.at(t);
      for (var k = 0; k < layer.spotlights.length; k++) {
        final spot = layer.spotlights[k];
        if (spot.zoom == 1 && spot.pull == null) continue;
        final rect = _spotRect(span.index, j, layer, k);
        if (rect == null) continue;
        events.add((
          at: spot.at,
          until: _spotUntil(span.index, j, k, spot),
          z: spot.zoom,
          d: rect.center - layer.size.center(Offset.zero),
          p: layer.position + Offset(m.x, m.y),
          pull: spot.pull,
          cover: spot.keepCovered ? layer.size : null,
          rest: Offset(
            spot.rest.dx * _stage.width,
            spot.rest.dy * _stage.height,
          ),
        ));
      }
    }
    if (events.isEmpty) return pose;
    events.sort((a, b) => a.at.compareTo(b.at));
    var cur = -1, prev = -1;
    for (var n = 0; n < events.length; n++) {
      if (t >= events[n].at) {
        if (t < events[n].until) {
          cur = n;
        } else {
          prev = n;
        }
      }
    }
    double z, restK;
    Offset d, p;
    final held = cur >= 0 ? events[cur] : (prev >= 0 ? events[prev] : null);
    if (cur >= 0) {
      final c = events[cur];
      final b = cur > 0 ? events[cur - 1] : null;
      final chained = b != null && c.at - b.until < 300.ms;
      final e = progress(t, c.at, c.at + 420.ms, curve: Ease.inOut);
      z = (chained ? b.z : 1) + (c.z - (chained ? b.z : 1)) * e;
      d = Offset.lerp(chained ? b.d : Offset.zero, c.d, e)!;
      p = c.p;
      restK = chained ? 1 : e;
    } else if (prev >= 0) {
      final c = events[prev];
      final e = progress(t, c.until, c.until + 450.ms, curve: Ease.inOut);
      z = c.z + (1 - c.z) * e;
      d = Offset.lerp(c.d, Offset.zero, e)!;
      p = c.p;
      restK = 1 - e;
    } else {
      return pose;
    }
    if (z == 1 && held?.pull == null) return pose;
    final k = held?.pull ?? ((z - 1) / 0.55).clamp(0.0, 1.0) * 0.72;
    final z0 = pose.zoom;
    var pan =
        pose.pan +
        p * z0 -
        p * (z0 * z) -
        d * (z0 * z * k) +
        (held?.rest ?? Offset.zero) * restK;
    // A screen that fills the frame keeps filling it: the pull stops at its
    // edge.
    final cover = held?.cover;
    if (cover != null) {
      final stage = _stage;
      final slack = Offset(
        math.max(0, (cover.width * z0 * z - stage.width) / 2),
        math.max(0, (cover.height * z0 * z - stage.height) / 2),
      );
      pan = Offset(
        pan.dx.clamp(-slack.dx, slack.dx),
        pan.dy.clamp(-slack.dy, slack.dy),
      );
    }
    return CameraPose(
      tilt: pose.tilt,
      turn: pose.turn,
      roll: pose.roll,
      zoom: z0 * z,
      pan: pan,
      focus: pose.focus,
      aperture: pose.aperture,
      depth: pose.depth,
      blur: pose.blur,
      distance: pose.distance,
    );
  }

  ScrollPosition? _scrollable(LayerKey key, Pick where) {
    final e = _find(key, where);
    if (e is StatefulElement && e.state is ScrollableState) {
      return (e.state as ScrollableState).position;
    }
    return null;
  }

  Element? _field(LayerKey key, Pick where) {
    final e = _find(key, where);
    return e == null ? null : _editableIn(e);
  }

  /// The first `EditableText` at or under [e], or the one [e] is a piece
  /// of: the text a field paints can be lifted on its own.
  static Element? _editableIn(Element e) {
    if (e.widget is EditableText) return e;
    Element? around;
    var up = 0;
    e.visitAncestorElements((a) {
      if (a.widget is EditableText) around = a;
      // A field wraps its text in a scrollable: a few dozen widgets.
      return around == null && ++up < 40;
    });
    if (around != null) return around;
    Element? found;
    void visit(Element c) {
      if (found != null) return;
      if (c.widget is EditableText) {
        found = c;
        return;
      }
      c.visitChildren(visit);
    }

    e.visitChildren(visit);
    return found;
  }

  /// Brings the field [e] to [typed] keyed in, a character at a time as a
  /// keyboard sends them: each through the field's input formatters, then
  /// its `onChanged`. Typed less than before (the clock went back), the
  /// field goes back to what it held and is typed again.
  void _keyInto(Element e, String typed) {
    final field = e.widget;
    if (!e.mounted || field is! EditableText) return;
    final c = field.controller;
    var (before, count) = _keyed[c] ?? (c.value, 0);
    if (typed.length < count) {
      c.value = before;
      count = 0;
    }
    while (count < typed.length) {
      final old = c.value;
      final sel = old.selection.isValid
          ? old.selection
          : TextSelection.collapsed(offset: old.text.length);
      final key = typed[count];
      var next = TextEditingValue(
        text: old.text.replaceRange(sel.start, sel.end, key),
        selection: TextSelection.collapsed(offset: sel.start + key.length),
      );
      for (final f in field.inputFormatters ?? const <TextInputFormatter>[]) {
        next = f.formatEditUpdate(old, next);
      }
      c.value = next;
      if (next.text != old.text) field.onChanged?.call(next.text);
      count++;
    }
    _keyed[c] = (before, count);
  }

  /// What each cue's seam should have heard at [t], by name, from the
  /// screens on the stage then: the renderer feeds any that changed.
  Map<String, String> heardAt(Duration t) {
    final out = <String, String>{};
    for (final span in widget.reel.timeline) {
      if (t < span.start) continue;
      for (final layer in span.scene.layers) {
        for (final cue in layer.hearing) {
          final heard = cue.heardAt(t - span.start);
          if (heard != null) out[cue.name] = heard;
        }
      }
    }
    return out;
  }

  /// The presses whose moment falls after [from] and at or before [to], on
  /// the stage, for the renderer to make. A press whose part is not on its
  /// screen is made by nobody; [onMiss] hears of it, with its moment.
  List<Press> pressesBetween(
    Duration from,
    Duration to, {
    void Function(Duration at)? onMiss,
  }) {
    final out = <Press>[];
    for (final span in widget.reel.timeline) {
      for (var j = 0; j < span.scene.layers.length; j++) {
        final layer = span.scene.layers[j];
        for (final tap in layer.taps.where((t) => t.press)) {
          final at = span.start + tap.at;
          if (at <= from || at > to) continue;
          if (tap.spot case final spot?) {
            final root = _keys[(span.index, j)]?.currentContext
                ?.findRenderObject();
            if (root is! RenderBox || !root.hasSize) {
              onMiss?.call(at);
              continue;
            }
            out.add(
              Press(
                root.localToGlobal(
                  Offset(spot.dx * root.size.width, spot.dy * root.size.height),
                ),
              ),
            );
            continue;
          }
          final e = _find((span.index, j), tap.where);
          final box = e?.findRenderObject();
          if (box is! RenderBox || !box.hasSize) {
            onMiss?.call(at);
            continue;
          }
          out.add(Press(box.localToGlobal(tap.point.alongSize(box.size))));
        }
      }
    }
    return out;
  }

  // ── Checking the reel's parts ────────────────────────────────────────

  /// The taps and named focuses whose moment is within [within] of [t], each
  /// looked for in its screen as the screen is now: whether the part is
  /// there at all, and whether it sits on the screen rather than scrolled
  /// out of it. What a render would draw silently wrong (a finger that
  /// never arrives, a focus that closes in on nothing), this says.
  List<PartCheck> checkParts(
    Duration t, {
    Duration within = const Duration(milliseconds: 40),
  }) {
    final out = <PartCheck>[];
    for (final span in widget.reel.timeline) {
      if (!span.shows(t)) continue;
      for (var j = 0; j < span.scene.layers.length; j++) {
        final layer = span.scene.layers[j];
        final screen = Offset.zero & layer.size;
        final name = layer.child.runtimeType.toString();
        PartCheck look(
          String kind,
          Duration at,
          Pick? where, {
          bool press = false,
          bool fixed = false,
        }) {
          // A place on the screen, not a part: nothing to find.
          if (fixed) {
            return PartCheck(
              kind: kind,
              at: at,
              scene: span.index,
              layer: j,
              screen: name,
              press: press,
              found: true,
              onScreen: true,
            );
          }
          final match = where == null ? null : _find((span.index, j), where);
          final rect = match == null ? null : _rectIn((span.index, j), match);
          return PartCheck(
            kind: kind,
            at: at,
            scene: span.index,
            layer: j,
            screen: name,
            press: press,
            found: rect != null,
            onScreen: rect != null && _mostlyIn(rect, screen),
          );
        }

        for (final tap in layer.taps) {
          final at = span.start + tap.at;
          if ((at - t).abs() > within) continue;
          out.add(
            look(
              'tap',
              at,
              tap.where,
              press: tap.press,
              fixed: tap.spot != null,
            ),
          );
        }
        for (final spot in layer.spotlights) {
          // A dim over the whole screen, or a box, names no part.
          if (spot.where == null) continue;
          final at = span.start + spot.at;
          if ((at - t).abs() > within) continue;
          out.add(look('focus', at, spot.where));
        }
      }
    }
    return out;
  }

  /// Whether most of [rect] is inside [screen], or its middle is (a part
  /// taller than the screen still counts as on it).
  static bool _mostlyIn(Rect rect, Rect screen) {
    if (rect.width <= 0 || rect.height <= 0) return false;
    final seen = rect.intersect(screen);
    if (seen.width <= 0 || seen.height <= 0) return false;
    return seen.width * seen.height >= rect.width * rect.height * 0.4 ||
        screen.contains(rect.center);
  }

  /// A picture, as one number, of what screen [key] is showing: the widgets
  /// on screen and the text they hold. A page the app has gone to is a
  /// different number; the same page is the same.
  int structureOf(LayerKey key) {
    final root = _keys[key]?.currentContext;
    if (root is! Element) return 0;
    final out = StringBuffer();
    void visit(Element e) {
      final w = e.widget;
      out.write(w.runtimeType);
      if (w is Text) out.write(w.data ?? w.textSpan?.toPlainText() ?? '');
      e.debugVisitOnstageChildren(visit);
    }

    root.debugVisitOnstageChildren(visit);
    return out.toString().hashCode;
  }

  /// The screens showing at [t] whose app is on its splash: no screen of
  /// the reel's is a splash itself, but the app inside it has not left the
  /// one it opens on. Each is the screen's widget, as "Layer 0 (AppFlow)".
  List<String> splashLayers(Duration t) {
    final splash = RegExp('splash', caseSensitive: false);
    final out = <String>[];
    for (final span in widget.reel.timeline) {
      if (!span.shows(t)) continue;
      for (var j = 0; j < span.scene.layers.length; j++) {
        final layer = span.scene.layers[j];
        final name = layer.child.runtimeType.toString();
        if (!layer.isScreen || splash.hasMatch(name)) continue;
        final root = _keys[(span.index, j)]?.currentContext;
        if (root is! Element) continue;
        var found = false;
        void visit(Element e) {
          if (found) return;
          if (splash.hasMatch(e.widget.runtimeType.toString())) {
            found = true;
            return;
          }
          e.debugVisitOnstageChildren(visit);
        }

        root.debugVisitOnstageChildren(visit);
        if (found) out.add('layer $j ($name)');
      }
    }
    return out;
  }

  // ── Mapping screens ──────────────────────────────────────────────────

  /// Whether [e] is drawn: no offstage scene, faded-out layer or hidden
  /// widget above it on the stage.
  static bool _shown(Element e) {
    var shown = true;
    e.visitAncestorElements((a) {
      final w = a.widget;
      if ((w is Offstage && w.offstage) ||
          (w is Opacity && w.opacity < 0.05) ||
          (w is Visibility && !w.visible)) {
        shown = false;
        return false;
      }
      return w is! ReelStage;
    });
    return shown;
  }

  /// The parts of every screen showing at [t], each as [mapScreen] names it
  /// with `stage`, where it is drawn on [stage] as fractions of its box
  /// (through the camera's moves), and the `scene` and `layer` it is on. The
  /// studio's live preview lets the editor pick one to act on.
  List<Map<String, Object?>> partsAt(Duration t, RenderBox stage) {
    if (!stage.attached || !stage.hasSize) return const [];
    final size = stage.size;
    double r4(double v) => (v * 10000).roundToDouble() / 10000;
    final out = <Map<String, Object?>>[];
    for (final span in widget.reel.timeline) {
      if (t < span.start || t >= span.end) continue;
      for (var j = 0; j < span.scene.layers.length; j++) {
        if (!span.scene.layers[j].isScreen) continue;
        final el = _keys[(span.index, j)]?.currentContext;
        final root = el?.findRenderObject();
        if (el is! Element || root is! RenderBox) continue;
        if (!root.attached || !root.hasSize || !_shown(el)) continue;
        final m = root.getTransformTo(stage);
        final frame = Offset.zero & size;
        for (final p in mapScreen((span.index, j), small: true)) {
          final r = MatrixUtils.transformRect(m, p.rect);
          if (r.width <= 0 || r.height <= 0) continue;
          // Most of it in the frame: a screen waiting off to one side is not.
          final seen = r.intersect(frame);
          if (seen.isEmpty ||
              seen.width * seen.height < 0.5 * r.width * r.height) {
            continue;
          }
          out.add({
            ...p.toJson(),
            'scene': span.index,
            'layer': j,
            'stage': [
              r4(r.left / size.width),
              r4(r.top / size.height),
              r4(r.width / size.width),
              r4(r.height / size.height),
            ],
          });
        }
      }
    }
    return out;
  }

  /// The screen [key] as drawn, flat, without the camera: for the map.
  RenderRepaintBoundary? screenBoundary(LayerKey key) {
    final ro = _shots[key]?.currentContext?.findRenderObject();
    return ro is RenderRepaintBoundary ? ro : null;
  }

  /// Every widget in screen [key] that could be lifted, tapped or featured:
  /// cards, panels, rows and fields big enough to read, each named the way
  /// the app's own code names it, with a [Pick] that finds it again. With
  /// [small], the studio's stage: chips, small buttons, icons and lines of
  /// text too, inside the bigger parts, so any of them can be moved.
  List<ScreenPart> mapScreen(LayerKey key, {bool small = false}) {
    final root = _keys[key]?.currentContext;
    final rootBox = root?.findRenderObject();
    if (root is! Element || rootBox is! RenderBox || !rootBox.hasSize) {
      return const [];
    }
    final screen = Offset.zero & rootBox.size;
    final byOwner = <Element, ScreenPart>{};
    final typeOrder = <String, List<Element>>{};

    void collectTypes(Element e) {
      (typeOrder[e.widget.runtimeType.toString()] ??= []).add(e);
      e.visitChildren(collectTypes);
    }

    root.visitChildren(collectTypes);

    void visit(Element e) {
      // Only the element that made a box: wrappers share their child's.
      final ro = e is RenderObjectElement ? e.renderObject : null;
      final text = small && ro is RenderParagraph;
      if (ro is RenderBox && ro.hasSize && (_cardish(ro) || text)) {
        final rect = _rectIn(key, e);
        // Photos count from a smaller size than panels: a receipt's
        // thumbnail is worth featuring.
        final min = small
            ? 24 / screen.width
            : ro is RenderImage
            ? 0.16
            : 0.3;
        if (rect != null &&
            rect.width >= screen.width * min &&
            rect.height >= (small ? 12 : 30) &&
            rect.width * rect.height <= screen.width * screen.height * 0.75 &&
            screen.overlaps(rect)) {
          // A line of text is named by the Text that drew it.
          final owner = _liftable(
            _owner(e, key, rect) ?? (text ? _textOf(e) : e),
          )!;
          if (!byOwner.containsKey(owner)) {
            final part = _describe(owner, key, rect, typeOrder);
            // Only what shows: a card half off the side is outlined where it
            // can be seen.
            final shows = (_visibleIn(key, owner) ?? part.rect).intersect(
              screen,
            );
            if (shows.width > 0 && shows.height >= (small ? 12 : 24)) {
              byOwner[owner] = ScreenPart(
                name: part.name,
                text: part.text,
                rect: shows,
                full: part.rect,
                pick: part.pick,
                field: _editableIn(owner) != null,
                label: _labelOf(owner),
                shape: PartShape.of(owner),
              );
            }
          }
        }
      }
      e.visitChildren(visit);
    }

    root.visitChildren(visit);
    final named = byOwner.values.where((p) => !_wrapper(p.name)).toList();
    bool near(Rect a, Rect b) =>
        (a.left - b.left).abs() < 14 &&
        (a.top - b.top).abs() < 14 &&
        (a.right - b.right).abs() < 14 &&
        (a.bottom - b.bottom).abs() < 14;
    // A box the app did not name is kept only where no named one sits, and
    // never when it spans the screen: that is a page or a band, not a part.
    byOwner.removeWhere(
      (_, p) =>
          (_wrapper(p.name) || p.name.startsWith('Physical')) &&
          (named.any((n) => near(n.rect, p.rect)) ||
              p.rect.width >= screen.width * 0.94),
    );
    final entries = byOwner.values.toList()
      ..sort((a, b) {
        final dy = a.rect.top.compareTo(b.rect.top);
        return dy != 0 ? dy : a.rect.left.compareTo(b.rect.left);
      });
    return entries;
  }

  /// The accessibility label of [owner]: that of a `Semantics` inside it or
  /// just round it that is its own size, null when it has none.
  static String? _labelOf(Element owner) {
    final top = owner.findRenderObject();
    if (top is! RenderBox || !top.hasSize) return null;
    String? labelAt(Element e) {
      final w = e.widget;
      final label = w is Semantics ? w.properties.label : null;
      final ro = e.findRenderObject();
      if (label == null || label.isEmpty || ro is! RenderBox) return null;
      final same =
          ro.hasSize &&
          (ro.size.width - top.size.width).abs() <= 2 &&
          (ro.size.height - top.size.height).abs() <= 2;
      return same ? label : null;
    }

    String? found;
    void look(Element c) {
      if (found != null) return;
      found = labelAt(c);
      if (found == null) c.visitChildren(look);
    }

    look(owner);
    if (found != null) return found;
    var up = 0;
    owner.visitAncestorElements((a) {
      found = labelAt(a);
      return found == null && ++up < 6;
    });
    return found;
  }

  static bool _cardish(RenderBox ro) {
    if (ro is RenderPhysicalShape || ro is RenderPhysicalModel) return true;
    if (ro is RenderImage) return ro.image != null;
    // `Container(color:)` and `ColoredBox` paint with a private box.
    if (ro.runtimeType.toString() == '_RenderColoredBox') return true;
    if (ro is RenderEditable) return true;
    if (ro is RenderDecoratedBox) {
      final d = ro.decoration;
      if (d is BoxDecoration) {
        return d.color != null || d.border != null || d.gradient != null;
      }
      if (d is ShapeDecoration) return d.color != null || d.gradient != null;
    }
    return false;
  }

  /// Layout widgets the app also makes, which never name a feature.
  static const _generic = {
    'Padding',
    'SizedBox',
    'Column',
    'Row',
    'Container',
    'DecoratedBox',
    'Align',
    'Center',
    'Expanded',
    'Flexible',
    'Stack',
    'Positioned',
    'ConstrainedBox',
    'ClipRSuperellipse',
    'ClipRRect',
    'ClipPath',
    'Material',
    'InkWell',
    'GestureDetector',
    'Opacity',
    'Builder',
    'LayoutBuilder',
    'IntrinsicHeight',
    'IntrinsicWidth',
    'Wrap',
    'Semantics',
    'KeyedSubtree',
    'MediaQuery',
    'Theme',
    'DefaultTextStyle',
    'IconTheme',
    'Transform',
    'FractionallySizedBox',
    'AspectRatio',
    'Consumer',
    'HookBuilder',
    'ValueListenableBuilder',
    'AnimatedBuilder',
    'ListenableBuilder',
    'StreamBuilder',
    'FutureBuilder',
    'SafeArea',
    'ColoredBox',
    'Ink',
    'Card',
    'ListTile',
    'Text',
    'RichText',
  };

  /// Wrappers that sit around a feature without being one.
  static bool _wrapper(String name) =>
      _generic.contains(name) ||
      const [
        'Scope',
        'Menu',
        'Provider',
        'Listener',
        'Builder',
        'Theme',
        'Frame',
        'Consumer',
        'Notifier',
        'Region',
        'Detector',
        'Boundary',
      ].any(name.contains);

  /// The widget that owns [e]'s box: the outermost widget the app's own code
  /// made that draws exactly that box and is a feature rather than a
  /// wrapper. Null when the box belongs to nothing the app named.
  Element? _owner(Element e, LayerKey key, Rect rect) {
    Element? best;
    var depth = 0;
    Element? walk = e;
    final top = _keys[key]?.currentContext;
    while (walk != null && depth < 16) {
      final w = walk.widget;
      final name = w.runtimeType.toString();
      if (debugIsWidgetLocalCreation(w) && !_wrapper(name)) {
        final r = _rectIn(key, walk);
        if (r != null && _same(r, rect)) best = walk;
      }
      Element? parent;
      walk.visitAncestorElements((p) {
        parent = p;
        return false;
      });
      if (parent == null || parent == top) break;
      walk = parent;
      depth++;
    }
    return best;
  }

  static bool _same(Rect a, Rect b) =>
      (a.left - b.left).abs() < 6 &&
      (a.top - b.top).abs() < 6 &&
      (a.right - b.right).abs() < 6 &&
      (a.bottom - b.bottom).abs() < 6;

  ScreenPart _describe(
    Element owner,
    LayerKey key,
    Rect rect,
    Map<String, List<Element>> typeOrder,
  ) {
    final name = owner.widget.runtimeType.toString();
    final same = typeOrder[name] ?? [owner];
    final text = _firstText(owner);
    String pick;
    final base = name.startsWith('_')
        ? "Pick.typeName('$name')"
        : 'Pick.type<$name>()';
    if (same.length <= 1) {
      pick = base;
    } else if (text != null) {
      final quoted = text.replaceAll("'", r"\'");
      pick = "$base.containing(Pick.text('$quoted'))";
    } else {
      pick = '$base.nth(${same.indexOf(owner)})';
    }
    return ScreenPart(
      name: name,
      text: text,
      rect: _rectIn(key, owner) ?? rect,
      pick: pick,
    );
  }

  /// The `Text` that built the paragraph [e], or [e] when another widget did.
  static Element _textOf(Element e) {
    Element? up;
    e.visitAncestorElements((a) {
      up = a;
      return false;
    });
    return up?.widget is Text ? up! : e;
  }

  static String? _firstText(Element e) {
    String? found;
    void look(Element c) {
      if (found != null) return;
      final w = c.widget;
      final t = w is Text
          ? (w.data ?? w.textSpan?.toPlainText())
          : (w is RichText ? w.text.toPlainText() : null);
      if (t != null && t.trim().length > 1) {
        found = t.trim();
        return;
      }
      c.visitChildren(look);
    }

    e.visitChildren(look);
    return found;
  }

  // ── Drawing ──────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final stage = _stage;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: MediaQuery(
        data: MediaQueryData(
          size: stage,
          devicePixelRatio: widget.reel.format.pixelRatio,
        ),
        child: SizedBox.fromSize(
          size: stage,
          child: ValueListenableBuilder<Duration>(
            valueListenable: widget.time,
            builder: (context, t, _) => Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: BackdropPainter(widget.reel.backdrop, t),
                  ),
                ),
                ?_backdropImage(widget.reel.backdrop, t),
                for (final span in widget.reel.timeline)
                  Positioned.fill(
                    key: ValueKey('scene ${span.index}'),
                    child: _scene(span, t),
                  ),
                // Over the whole reel, on its clock.
                for (final m in widget.reel.media) m.drawn(t, stage),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// [b]'s picture, if it has one: filling the frame, pushing in slowly,
  /// dimmed toward the ground's own colour so what sits on it reads.
  Widget? _backdropImage(Backdrop b, Duration t) {
    final image = b.image;
    if (image == null) return null;
    final dim = b.imageDim.clamp(0.0, 1.0);
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Transform.scale(
              // A slow push in and out, however long the reel runs.
              scale: 1.04 + 0.025 * math.sin(secondsOf(t) * 0.25),
              child: ReelImage(image),
            ),
            if (dim > 0)
              ColoredBox(
                color: (b.light ?? false ? b.top : b.bottom).withValues(
                  alpha: dim,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _scene(SceneSpan span, Duration t) {
    final scene = span.scene;
    final i = span.index;
    final showing = span.shows(t);
    final onScreen = t < span.start
        ? Duration.zero
        : (t >= span.end ? span.end - span.start : t - span.start);
    final local = scene.local(onScreen);
    final effect = showing ? span.effect(t, _stage) : SceneEffect.none;
    final leaving = span.leaving(t);
    final raw = _spotlit(span, scene.camera.at(local), local);
    final pose = effect.apply(raw);

    final world = <(double, int, Widget)>[];
    final carried = <(double, int, Widget)>[];
    // Lifts given a layer: their screen, and the layer.
    final stacked = <(Object, int), (LayerKey, int)>{};
    for (var j = 0; j < scene.layers.length; j++) {
      final layer = scene.layers[j];
      final carry = leaving && layer.carry;
      _layerEntry(
        into: carry ? carried : world,
        key: (i, j),
        layer: layer,
        camera: scene.camera,
        pose: carry ? raw : pose,
        t: local,
      );
      for (var k = 0; k < layer.lifts.length; k++) {
        final lift = layer.lifts[k];
        final liftCarry = leaving && lift.carry;
        final into = liftCarry ? carried : world, before = into.length;
        _liftEntry(
          into: into,
          key: (i, j, k),
          layer: layer,
          lift: lift,
          camera: scene.camera,
          pose: liftCarry ? raw : pose,
          t: local,
        );
        // A lift not found yet adds nothing.
        if (lift.layer != null && into.length > before) {
          stacked[(into, before)] = ((i, j), lift.layer!);
        }
      }
    }
    _pointerEntry(into: world, span: span, pose: pose, t: local);
    int order((double, int, Widget) a, (double, int, Widget) b) {
      final byDepth = a.$1.compareTo(b.$1);
      return byDepth != 0 ? byDepth : a.$2.compareTo(b.$2);
    }

    world.sort(order);
    carried.sort(order);
    _restack(world, stacked);
    _restack(carried, stacked);

    final safe = widget.reel.format.safe;
    final stage = _stage;
    final safeWidth = stage.width * (1 - safe.left - safe.right);
    final safeHeight = stage.height * (1 - safe.top - safe.bottom);
    // How tall words may be and stay in the safe area, where their
    // alignment and offset put them (less a plate's padding).
    double room(Words w) {
      final ay = w.align.y, dy = w.offset.dy * stage.height;
      // The lowest they may reach: the safe area's foot, or above a floor.
      final limit =
          safeHeight - math.max(0.0, (w.floor - safe.bottom) * stage.height);
      var h = safeHeight;
      if (ay < 1) {
        h = math.min(h, (2 * (limit - dy) - safeHeight * (ay + 1)) / (1 - ay));
      }
      if (ay > -1) h = math.min(h, safeHeight + 2 * dy / (1 + ay));
      final pad = w.plate == null ? 0.0 : (w.style.fontSize ?? 40) * 0.3;
      return h - pad;
    }

    final fitted = [
      for (final w in scene.words)
        w.fitted(safeWidth * w.maxWidth, maxHeight: room(w)),
    ];
    // Pictures and words set behind the layers, then the layers, then the
    // rest. Through a lens, the world (all of it but the words laid over
    // it) is one picture, softened where the lens says. While a part is in
    // focus, only what is behind it is in that picture: the part, and every
    // layer above it, are drawn live over it, never blurred.
    final lensPose = scene.camera.lensed ? scene.camera.at(local) : null;
    final focus = lensPose?.lens?.active ?? false
        ? _focusOnStage(span, local)
        : null;
    _focused.removeWhere(
      (k, _) =>
          k.$1 == i && (focus == null || k != (i, focus.layer, focus.spot)),
    );
    final focusAt = focus == null
        ? -1
        : world.indexWhere(
            (e) => e.$3.key == _worldKey(('layer', i, focus.layer)),
          );
    final live = focusAt < 0 ? 0 : world.length - focusAt - 1;
    final under = [
      for (final a in scene.art)
        if (!a.front) _art(a, local),
      for (final m in scene.media)
        if (m.behind) m.drawn(local, stage),
      for (final (k, words) in fitted.indexed)
        if (words.behind) _words(k, words, local, stage, safe, safeWidth),
      for (final (_, _, child) in world.take(world.length - live)) child,
      if (focusAt < 0)
        for (final a in scene.art)
          if (a.front) _art(a, local),
    ];
    Widget body = Stack(
      children: [
        if (scene.backdrop != null)
          Positioned.fill(
            child: CustomPaint(painter: BackdropPainter(scene.backdrop!, t)),
          ),
        if (scene.backdrop != null) ?_backdropImage(scene.backdrop!, t),
        if (lensPose != null) _lens(i, lensPose, under, focus) else ...under,
        if (focusAt >= 0) ...[
          ?_focusCopy(span, pose, local, focus!),
          for (final (_, _, child) in world.skip(world.length - live)) child,
          for (final a in scene.art)
            if (a.front) _art(a, local),
        ],
        // Diagrams beside the phone: out of the lens, crisp.
        for (final (d, diagram) in scene.diagrams.indexed)
          if (local >= diagram.at - 100.ms && local < diagram.until)
            _diagram(span, d, diagram, local, pose),
        for (final m in scene.media)
          if (!m.behind) m.drawn(local, stage),
        for (final (k, words) in fitted.indexed)
          if (!words.behind) _words(k, words, local, stage, safe, safeWidth),
      ],
    );
    final clip = effect.clip;
    if (clip != null) {
      final diagonal = math.sqrt(
        stage.width * stage.width + stage.height * stage.height,
      );
      body = ClipPath(
        clipper: _Circle(
          effect.clipCenter.withinRect(Offset.zero & stage),
          clip * diagonal,
        ),
        child: body,
      );
    }
    return Offstage(
      offstage: !showing,
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: effect.opacity.clamp(0.0, 1.0),
              child: body,
            ),
          ),
          for (final (_, _, child) in carried) child,
        ],
      ),
    );
  }

  /// Diagram [d] of [span]'s scene at [t], its copies placed where their
  /// parts sit in the frame through [pose].
  Widget _diagram(
    SceneSpan span,
    int d,
    FrameDiagram diagram,
    Duration t,
    CameraPose pose,
  ) {
    final scene = span.scene;
    final copies = <List<DiagramCopy>>[];
    for (var p = 0; p < diagram.parts.length; p++) {
      final part = diagram.parts[p];
      final pieces = _pieces[(span.index, d, p)] ?? const <_Piece>[];
      if (pieces.isEmpty) {
        copies.add(const []);
        continue;
      }
      final layer = scene.layers[part.layer];
      final motion = layer.motion.at(t);
      final m = scene.camera.project(
        pose: pose,
        stage: _stage,
        size: layer.size,
        position: layer.position,
        motion: motion,
      );
      copies.add([
        for (final piece in pieces)
          DiagramCopy(
            child: piece.lifted.content,
            size: piece.lifted.full.size,
            onStage: MatrixUtils.transformRect(m, piece.lifted.full),
            shown: motion.opacity.clamp(0.0, 1.0),
            ground: piece.ground,
            texts: piece.texts,
            radius: piece.radius,
          ),
      ]);
    }
    return Positioned.fill(
      key: ValueKey('diagram ${span.index}.$d'),
      child: IgnorePointer(child: diagram.build(t, _stage, copies)),
    );
  }

  Widget _art(FrameArt art, Duration t) => Positioned.fill(
    child: IgnorePointer(child: CustomPaint(painter: _ArtPainter(art, t))),
  );

  /// The part in [focus], drawn live: a copy of it over its place in the
  /// screen, through the same camera as the screen, so what the lens left
  /// sharp is the app itself, not a picture of it. It comes in as the focus
  /// does. Null for a focus on a box, a lift's dim, or a part that cannot be
  /// copied; the lens keeps that part sharp as a picture.
  Widget? _focusCopy(
    SceneSpan span,
    CameraPose pose,
    Duration t,
    ({Rect rect, double shown, int layer, int spot}) focus,
  ) {
    final scene = span.scene, i = span.index;
    final j = focus.layer, k = focus.spot;
    final layer = scene.layers[j], spot = layer.spotlights[k];
    final where = spot.where;
    if (!spot.cut || where == null) return null;
    var held = _focused[(i, j, k)];
    if (held == null) {
      final part = _find((i, j), where);
      final source = part == null ? null : _liftable(part, strict: true);
      final area = part == null ? null : _rectIn((i, j), part);
      final full = source == null ? null : _rectIn((i, j), source);
      // A copy much larger than the part is a page around it: not worth
      // building twice.
      if (part == null || source == null || area == null || full == null) {
        return null;
      }
      if (full.isEmpty ||
          full.width * full.height > area.width * area.height * 6 + 100) {
        return null;
      }
      final media = layer.device?.media ?? MediaQuery.of(context);
      held = _focused[(i, j, k)] = _Focus(
        part,
        source,
        // Wrapped once, as a lift's copy is, with the themes over the part
        // where it sits.
        MediaQuery(
          data: media,
          child: steadyWrap(
            widget.host,
            InheritedTheme.captureAll(
              source,
              SizedBox.fromSize(
                size: full.size,
                child: _LiveCopy(
                  source: source,
                  first: source.widget,
                  time: widget.time,
                ),
              ),
            ),
          ),
        ),
        full.size,
      );
    }
    if (!held.part.mounted || !held.source.mounted) {
      _focused.remove((i, j, k));
      return null;
    }
    // Where it is now, as the screen has moved or scrolled it.
    final full = _rectIn((i, j), held.source);
    final shown = _visibleIn((i, j), held.part);
    if (full == null || shown == null) return null;
    final motion = layer.motion.at(t);
    // Clipped to the part's own outline when all of it shows, else to the
    // spotlight's corner radius.
    final area = _spotRect(i, j, layer, k);
    final shape = _spotShape(i, j, layer, k);
    Widget clip(Widget child) =>
        shape != null && area != null && _same(shown, area)
        ? ClipPath(clipper: _PartClip(shape), child: child)
        : ClipRSuperellipse(
            borderRadius: BorderRadius.circular(spot.radius),
            child: child,
          );
    return _placed(
      key: ValueKey('focus $i'),
      matrix: scene.camera.project(
        pose: pose,
        stage: _stage,
        size: layer.size,
        position: layer.position,
        motion: motion,
      ),
      size: layer.size,
      sigma: motion.blur,
      opacity: motion.opacity * focus.shown,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fromRect(
            rect: shown,
            child: clip(
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: full.left - shown.left,
                    top: full.top - shown.top,
                    width: held.size.width,
                    height: held.size.height,
                    child: held.content,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// [world] drawn as one picture through the camera's lens at [pose]: the
  /// snapshot is taken afresh every frame, at the render's own size.
  Widget _lens(
    int scene,
    CameraPose pose,
    List<Widget> world, [
    ({Rect rect, double shown, int layer, int spot})? focus,
  ]) {
    final snap = _lensSnaps[scene] ??= SnapshotController(
      allowSnapshotting: true,
    );
    final painter = _lensPainters[scene] ??= LensPainter();
    final center = _stage.center(Offset.zero) + pose.pan;
    var lens = pose.lens;
    // While a part is in focus, the sharp zone is on it, wide enough to hold
    // it: the lens softens what is not being talked about, never the part
    // that is.
    if (lens != null && focus != null) {
      final short = math.min(_stage.width, _stage.height);
      final k = focus.shown;
      final aim = (focus.rect.center - (center + lens.focus * short)) / short;
      final half = focus.rect.longestSide / 2 / short * 1.1;
      lens = Lens(
        blur: lens.blur,
        focus: lens.focus + aim * k,
        band: lens.band + math.max(0.0, half - lens.band) * k,
        reach: lens.reach + math.max(0.0, half * 1.6 - lens.reach) * k,
        stretch: lens.stretch + (1 - lens.stretch) * k,
        angle: lens.angle,
        bloom: lens.bloom,
      );
    }
    painter
      ..lens = lens
      ..center = center;
    // Nothing to soften: the world is drawn as it is.
    final on = lens != null && lens.active;
    if (snap.allowSnapshotting != on) snap.allowSnapshotting = on;
    snap.clear();
    return Positioned.fill(
      child: MediaQuery(
        data: MediaQueryData(
          size: _stage,
          devicePixelRatio: widget.reel.format.pixelRatio * renderScale,
        ),
        child: SnapshotWidget(
          controller: snap,
          painter: painter,
          mode: SnapshotMode.permissive,
          child: Stack(children: world),
        ),
      ),
    );
  }

  /// Stacks a screen's lifted widgets by their layers, where any has one:
  /// they swap among the places their heights gave them, so the screen and
  /// everything else keep theirs.
  static void _restack(
    List<(double, int, Widget)> list,
    Map<(Object, int), (LayerKey, int)> stacked,
  ) {
    if (!stacked.keys.any((k) => identical(k.$1, list))) return;
    final groups = <LayerKey, List<int>>{};
    for (var p = 0; p < list.length; p++) {
      final s = stacked[(list, list[p].$2)];
      if (s != null) (groups[s.$1] ??= []).add(p);
    }
    for (final at in groups.values) {
      final entries = [for (final p in at) list[p]]
        ..sort((a, b) {
          final la = stacked[(list, a.$2)]!.$2, lb = stacked[(list, b.$2)]!.$2;
          return la != lb ? la.compareTo(lb) : a.$1.compareTo(b.$1);
        });
      for (var n = 0; n < at.length; n++) {
        list[at[n]] = entries[n];
      }
    }
  }

  void _layerEntry({
    required List<(double, int, Widget)> into,
    required LayerKey key,
    required Layer layer,
    required Camera camera,
    required CameraPose pose,
    required Duration t,
  }) {
    final motion = layer.motion.at(t);
    final m = camera.project(
      pose: pose,
      stage: _stage,
      size: layer.size,
      position: layer.position,
      motion: motion,
    );
    final drawn = layer.isScreen
        ? _screen(key, layer, t)
        : layer.builder != null
        ? KeyedSubtree(key: _keys[key], child: layer.builder!(t))
        : KeyedSubtree(key: _keys[key], child: _contents[key]!);
    final child = layer.mark == null
        ? drawn
        : ReelMark(id: layer.mark!, shown: motion.opacity > 0.05, child: drawn);
    into.add((
      motion.z,
      into.length,
      _placed(
        key: _worldKey(('layer', key.$1, key.$2)),
        matrix: m,
        size: layer.size,
        sigma: (layer.ignoreFocus ? 0 : pose.blurAt(motion.z)) + motion.blur,
        opacity: motion.opacity,
        glass: layer.glass,
        radius: layer.radius,
        child: child,
      ),
    ));
    // A hand reaches in from past the phone and taps what it taps, lifted
    // or not: drawn in the screen's own place, in front of everything in
    // the scene.
    if (layer.isScreen && widget.reel.hand != null && layer.taps.isNotEmpty) {
      final (i, j) = key;
      into.add((
        motion.z + 100000,
        into.length,
        _placed(
          key: _worldKey(('hand', key.$1, key.$2)),
          matrix: m,
          size: layer.size,
          sigma: 0,
          opacity: motion.opacity,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var k = 0; k < layer.taps.length; k++)
                if (_tapRects[(i, j, k)] case final rect?)
                  _finger(layer.taps[k], rect, t),
            ],
          ),
        ),
      ));
    }
  }

  /// The scene's pointer, where its screens have one: where it goes is
  /// every tap and every field typed into on them, in time order; it is
  /// drawn on the screen it is heading for, in front of everything.
  void _pointerEntry({
    required List<(double, int, Widget)> into,
    required SceneSpan span,
    required CameraPose pose,
    required Duration t,
  }) {
    final scene = span.scene, i = span.index;
    Pointer? pointer;
    final stops = <PointerStop>[];
    for (var j = 0; j < scene.layers.length; j++) {
      final layer = scene.layers[j];
      if (layer.pointer == null) continue;
      pointer ??= layer.pointer;
      for (var k = 0; k < layer.taps.length; k++) {
        final rect = _tapRects[(i, j, k)];
        if (rect == null) continue;
        final tap = layer.taps[k];
        stops.add(PointerStop(tap.at, tap.point.withinRect(rect), layer: j));
      }
      for (var k = 0; k < layer.typing.length; k++) {
        final field = _fields[(i, j, k)];
        final r = field == null ? null : _rectIn((i, j), field);
        if (r == null) continue;
        final typing = layer.typing[k];
        stops.add(
          PointerStop(
            typing.at,
            Offset(r.left + r.width * 0.7, r.center.dy),
            until: typing.done + 250.ms,
            layer: j,
          ),
        );
      }
      for (final box in layer.boxes) {
        if (box.words.isEmpty) continue;
        final b = box.box, size = layer.size;
        stops.add(
          PointerStop(
            box.words.first.$1 - 250.ms,
            Offset(
              (b.left + b.width * 0.86) * size.width,
              (b.top + b.height / 2) * size.height,
            ),
            until: box.words.last.$1 + 400.ms,
            layer: j,
          ),
        );
      }
    }
    if (pointer == null) return;
    final screen = scene.layers.firstWhere((l) => l.pointer != null).size;
    final at = pointerAt(stops, t, screen);
    if (at == null) return;
    final layer = scene.layers[at.layer];
    final motion = layer.motion.at(t);
    final m = scene.camera.project(
      pose: pose,
      stage: _stage,
      size: layer.size,
      position: layer.position,
      motion: motion,
    );
    into.add((
      motion.z + 200000,
      into.length,
      _placed(
        key: _worldKey(('pointer', i)),
        matrix: m,
        size: layer.size,
        sigma: 0,
        opacity: 1,
        child: IgnorePointer(
          child: CustomPaint(painter: PointerPainter(pointer, at)),
        ),
      ),
    ));
  }

  /// How far along its way to its place [lift]'s part is at [t], 0 to 1.
  double _travel(Lift lift, Duration t) =>
      lift.to == null ? 0.0 : (lift.travel?.at(t) ?? 1);

  /// How far [lift]'s part has opened out at [t], 0 to 1: while it sits on
  /// the screen it is what the screen showed of it; as it rises (or travels)
  /// it opens out to all of it, the cut edge's fade going as it does.
  double _reveal(Lift lift, Duration t) {
    final top = lift.motion.z.keys.fold<double>(
      0,
      (m, k) => math.max(m, k.value),
    );
    final risen = top <= 0 ? 1.0 : (lift.motion.at(t).z / top).clamp(0.0, 1.0);
    final open = lift.open?.at(t) ?? 0;
    return Curves.easeInOut.transform(
      (math.max(math.max(risen, open), _travel(lift, t)) / 0.75).clamp(
        0.0,
        1.0,
      ),
    );
  }

  void _liftEntry({
    required List<(double, int, Widget)> into,
    required PartKey key,
    required Layer layer,
    required Lift lift,
    required Camera camera,
    required CameraPose pose,
    required Duration t,
  }) {
    final lifted = _lifted[key];
    if (lifted == null) return;
    final screen = layer.motion.at(t);
    final own = lift.motion.at(t);
    final travel = _travel(lift, t);
    final reveal = _reveal(lift, t);
    final cut = Rect.lerp(lifted.rect, lifted.full, reveal)!;
    final box = cut.inflate(_liftPad);
    const rad = math.pi / 180;
    // Toward a place on the screen, from wherever it was found.
    final shift = lift.to == null
        ? Offset.zero
        : (layer.size.center(Offset.zero) + lift.to! - cut.center) * travel;
    final content = Padding(
      padding: const EdgeInsets.all(_liftPad),
      child: SizedBox.fromSize(
        size: cut.size,
        child: _fadeCut(
          lifted.full,
          lifted.rect,
          1 - reveal,
          ClipRect(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: lifted.full.left - cut.left,
                  top: lifted.full.top - cut.top,
                  width: lifted.full.width,
                  height: lifted.full.height,
                  child: lifted.content,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final m =
        camera.project(
            pose: pose,
            stage: _stage,
            size: layer.size,
            position: layer.position,
            motion: screen,
          )
          ..multiply(
            Matrix4.translationValues(
              cut.center.dx + own.x + shift.dx,
              cut.center.dy + own.y + shift.dy,
              -own.z,
            ),
          )
          ..multiply(Matrix4.rotationX(-own.tilt * rad))
          ..multiply(Matrix4.rotationY(own.turn * rad))
          ..multiply(Matrix4.rotationZ(own.roll * rad))
          ..multiply(Matrix4.diagonal3Values(own.scale, own.scale, 1))
          ..multiply(
            Matrix4.translationValues(-box.width / 2, -box.height / 2, 0),
          );
    final depth = screen.z + own.z;
    into.add((
      depth,
      into.length,
      _placed(
        key: _worldKey(('lift', key.$1, key.$2, key.$3)),
        matrix: m,
        size: box.size,
        sigma: pose.blurAt(depth) + own.blur,
        opacity: own.opacity,
        glass: lift.glass,
        radius: lift.radius,
        inset: _liftPad,
        child: lift.sweep == null
            ? content
            : Stack(
                children: [
                  Positioned.fill(child: content),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(_liftPad),
                      child: CustomPaint(
                        painter: _SweepPainter(lift.sweep!, t, lift.radius),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    ));
  }

  /// One of a scene's words, in the frame's safe area: aligned, moved by
  /// its offset, on its plate if it has one.
  Widget _words(
    int k,
    Words words,
    Duration local,
    Size stage,
    EdgeInsets safe,
    double safeWidth,
  ) {
    Widget text = CustomPaint(
      size: WordsPainter.layout(words, safeWidth * words.maxWidth).size,
      painter: WordsPainter(words, local, maxWidth: safeWidth * words.maxWidth),
    );
    if (words.plate != null) {
      // The plate comes and goes with the words.
      final shown =
          progress(local, words.at, words.at + 300.ms) *
          (words.until == null
              ? 1
              : 1 - progress(local, words.until!, words.until! + 400.ms));
      final size = words.style.fontSize ?? 40;
      final plate = words.plateBlur > 0
          ? BackdropFilter(
              filter: ImageFilter.blur(
                sigmaX: words.plateBlur,
                sigmaY: words.plateBlur,
              ),
              child: ColoredBox(color: words.plate!),
            )
          : ColoredBox(color: words.plate!);
      text = Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: shown,
              child: words.plateRadius > 0
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(
                        size * words.plateRadius,
                      ),
                      child: plate,
                    )
                  : ClipRect(child: plate),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              size * 0.28,
              size * 0.12,
              size * 0.28,
              size * 0.18,
            ),
            child: text,
          ),
        ],
      );
    }
    return Positioned.fill(
      key: ValueKey('words $k'),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          stage.width * safe.left,
          stage.height * safe.top,
          stage.width * safe.right,
          stage.height * safe.bottom,
        ),
        child: Align(
          alignment: words.align,
          child: Transform.translate(
            offset: Offset(
              words.offset.dx * stage.width,
              words.offset.dy * stage.height,
            ),
            child: words.mark == null
                ? text
                : ReelMark(
                    id: words.mark!,
                    // On screen from when they start to arrive until they
                    // have gone.
                    shown:
                        local >= words.at &&
                        (words.until == null || local < words.until! + 450.ms),
                    child: text,
                  ),
          ),
        ),
      ),
    );
  }

  /// A box drawn through [matrix], softened by [sigma], with an optional
  /// glass edge behind it.
  Widget _placed({
    required Key key,
    required Matrix4 matrix,
    required Size size,
    required double sigma,
    required double opacity,
    required Widget child,
    Glass? glass,
    double radius = 0,
    double inset = 0,
  }) {
    final slab = <Widget>[];
    if (glass != null) {
      final shape = RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(radius),
      );
      for (var s = glass.slices; s >= 1; s--) {
        slab.add(
          _at(
            matrix.clone()..multiply(
              Matrix4.translationValues(0, 0, glass.depth * s / glass.slices),
            ),
            size,
            Padding(
              padding: EdgeInsets.all(inset),
              child: DecoratedBox(
                decoration: ShapeDecoration(shape: shape, color: glass.color),
              ),
            ),
          ),
        );
      }
    }
    return Positioned.fill(
      key: key,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: ImageFiltered(
          enabled: sigma > 0.05,
          imageFilter: ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.decal,
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [...slab, _at(matrix, size, child)],
          ),
        ),
      ),
    );
  }

  static Widget _at(Matrix4 matrix, Size size, Widget child) => Positioned(
    left: 0,
    top: 0,
    width: size.width,
    height: size.height,
    child: Transform(transform: matrix, child: child),
  );

  /// A device screen: its shadow, the app clipped to its corners, the status
  /// bar, what its lifted widgets leave, fingers, and a glass edge. A bare
  /// device ([Device.bare]) draws only the app, the lifts' traces and the
  /// fingers: a piece of the app on the ground as it is.
  Widget _screen(LayerKey key, Layer layer, Duration t) {
    final device = layer.device!;
    final radius = BorderRadius.circular(device.radius);
    final shape = RoundedSuperellipseBorder(borderRadius: radius);
    final (i, j) = key;

    final frame = device.frame;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (frame && device.shadow)
          Positioned.fill(
            child: DecoratedBox(
              decoration: ShapeDecoration(
                shape: shape,
                shadows: const [
                  BoxShadow(
                    color: Color(0x73000000),
                    blurRadius: 70,
                    offset: Offset(0, 36),
                  ),
                ],
              ),
            ),
          ),
        Positioned.fill(
          child: ClipRSuperellipse(
            borderRadius: radius,
            clipBehavior: frame ? Clip.antiAlias : Clip.none,
            child: _slid(
              layer,
              t,
              Stack(
                clipBehavior: frame ? Clip.hardEdge : Clip.none,
                children: [
                  // The screen and its status bar, captured together: a
                  // picture of the screen (the catalogue, a 3D phone's
                  // face) shows what the phone in the reel shows.
                  Positioned.fill(
                    child: RepaintBoundary(
                      key: _shots[key],
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: KeyedSubtree(
                              key: _keys[key],
                              child: _contents[key]!,
                            ),
                          ),
                          if (frame && layer.statusBar != null)
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              height: device.padding.top,
                              child: layer.statusBar!,
                            ),
                        ],
                      ),
                    ),
                  ),
                  // Recordings of the real app, over it and its status bar.
                  for (final clip in layer.clips) ?clip.drawn(t),
                  for (var k = 0; k < layer.lifts.length; k++)
                    if (_lifted[(i, j, k)] case final lifted?) ...[
                      if (layer.lifts[k].hole != null)
                        Positioned.fromRect(
                          rect: lifted.rect,
                          child: layer.lifts[k].hole!,
                        ),
                      if (layer.lifts[k].hole == null &&
                          layer.lifts[k].slot &&
                          lifted.ground != null)
                        _slot(layer, layer.lifts[k], lifted, t),
                      _groundShadow(
                        layer.lifts[k],
                        lifted.rect,
                        layer.lifts[k].motion.z.at(t),
                      ),
                    ],
                  // A fingertip stays on the glass; a hand is drawn apart,
                  // over the lifted parts too (see _layerEntry).
                  // Words said into the screen, then the spotlights' dims.
                  for (final box in layer.boxes)
                    if (box.shownAt(t).isNotEmpty &&
                        (box.until == null || t < box.until!))
                      Positioned.fill(
                        child: CustomPaint(painter: _TypeBoxPainter(box, t)),
                      ),
                  // Moves on the screen itself go under the dim; callouts
                  // over it.
                  for (var k = 0; k < layer.moves.length; k++)
                    if (!layer.moves[k].overDim)
                      ?_move(layer.moves[k], _moveTargets[(i, j, k)], t),
                  for (var k = 0; k < layer.spotlights.length; k++)
                    if (layer.spotlights[k].shownAt(
                          t,
                          until: _spotUntil(i, j, k, layer.spotlights[k]),
                        ) >
                        0)
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _SpotPainter(
                            layer.spotlights[k],
                            layer.spotlights[k].cut
                                ? _spotRect(i, j, layer, k)
                                : null,
                            layer.spotlights[k].shownAt(
                              t,
                              until: _spotUntil(i, j, k, layer.spotlights[k]),
                            ),
                            t,
                            _spotShape(i, j, layer, k),
                          ),
                        ),
                      ),
                  for (var k = 0; k < layer.moves.length; k++)
                    if (layer.moves[k].overDim)
                      ?_move(layer.moves[k], _moveTargets[(i, j, k)], t),
                  if (widget.reel.hand == null && layer.pointer == null)
                    for (var k = 0; k < layer.taps.length; k++)
                      if (_tapRects[(i, j, k)] case final rect?)
                        _finger(layer.taps[k], rect, t),
                ],
              ),
            ),
          ),
        ),

        if (frame && device.edge)
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  shape: RoundedSuperellipseBorder(
                    borderRadius: radius,
                    side: const BorderSide(
                      color: Color(0x47FFFFFF),
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// [move] drawn at [t] over its screen, once its part is found and its
  /// time has come; null otherwise.
  static Widget? _move(ScreenMove move, MoveTarget? target, Duration t) {
    if (target == null || t < move.at) return null;
    if (move.until case final until? when t > until + 600.ms) return null;
    return Positioned.fill(
      child: CustomPaint(painter: _MovePainter(move, target, t)),
    );
  }

  /// [child], moved across by [layer]'s slide at [t], with the shadow its
  /// leading edge casts on the screen beneath ([PushShadow]) while it is on
  /// its way in, fading as it lands (at rest the shadow would fall on the
  /// phone's rim and the ground). Always wrapped the same way when the layer
  /// has a slide, so the screen inside is never rebuilt.
  static Widget _slid(Layer layer, Duration t, Widget child) {
    final slide = layer.slide;
    if (slide == null) return child;
    final x = slide.at(t);
    return Transform.translate(
      offset: Offset(x * layer.size.width, 0),
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          child,
          Positioned(
            left: -PushShadow.width,
            width: PushShadow.width,
            top: 0,
            bottom: 0,
            child: IgnorePointer(
              child: PushShadow(strength: 0.24 * (x * 8).clamp(0.0, 1.0)),
            ),
          ),
        ],
      ),
    );
  }

  /// The place [lift]'s part left in [layer]'s screen: an empty slot in the
  /// screen's own colour, sunk a little, and a soft clearing round where the
  /// part's copy is, so what sits near it fades back. Both come as the part
  /// rises, and go as it settles.
  Widget _slot(Layer layer, Lift lift, _Lifted lifted, Duration t) {
    final own = lift.motion.at(t);
    final height = math.max(0.0, own.z);
    final travel = _travel(lift, t);
    final up = math.max(height / math.min(lift.shadowHeight * 0.4, 48), travel);
    // A part moved by its own `open` leaves its place open however faint
    // it is; one lifted opens as it rises, and only while it shows.
    final open = lift.open != null
        ? Curves.easeOut.transform(lift.open!.at(t).clamp(0.0, 1.0))
        : Curves.easeOut.transform(up.clamp(0.0, 1.0)) *
              own.opacity.clamp(0.0, 1.0);
    if (open <= 0.01) return const SizedBox.shrink();
    final cut = Rect.lerp(lifted.rect, lifted.full, _reveal(lift, t))!;
    final toward = lift.to == null
        ? Offset.zero
        : (layer.size.center(Offset.zero) + lift.to! - cut.center) * travel;
    final foot = Rect.fromCenter(
      center: cut.center + Offset(own.x, own.y) + toward,
      width: cut.width * own.scale,
      height: cut.height * own.scale,
    );
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(
          painter: _SlotPainter(
            slot: lifted.rect,
            foot: foot,
            radius: lift.radius,
            ground: lifted.ground!,
            open: open,
            height: height,
          ),
        ),
      ),
    );
  }

  /// The shadow a lifted widget casts on the screen it left: under it and a
  /// little below, darker and tighter near the surface, wider and softer as
  /// it rises.
  Widget _groundShadow(Lift lift, Rect rect, double height) {
    final h = height.clamp(0.0, double.infinity);
    final strength = (h / lift.shadowHeight).clamp(0.0, 1.0);
    if (strength <= 0) return const SizedBox.shrink();
    return Positioned.fromRect(
      rect: rect.shift(Offset(0, h * 0.16)).deflate(4),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(lift.radius),
          ),
          shadows: [
            BoxShadow(
              color: Color.fromRGBO(0, 0, 0, lift.shadow * strength),
              blurRadius: 10 + h * 0.3,
              spreadRadius: h * 0.02,
            ),
          ],
        ),
      ),
    );
  }

  /// A fingertip: it drifts in, presses with a ripple, lifts and fades.
  Widget _finger(Tap tap, Rect rect, Duration t) {
    if (t < tap.arrives || t > tap.leaves) return const SizedBox.shrink();
    final point = tap.point.withinRect(rect);
    final arrive = progress(t, tap.arrives, tap.at, curve: Ease.out);
    final press = progress(t, tap.at - 80.ms, tap.at + 120.ms);
    final release = progress(t, tap.at + 120.ms, tap.at + 260.ms);
    final fade = progress(t, tap.at + 300.ms, tap.leaves, curve: Ease.leave);
    final ripple = progress(t, tap.at, tap.at + 550.ms, curve: Ease.out);
    final down = press * (1 - release);
    final hand = widget.reel.hand;
    if (hand != null) {
      // The hand comes in from below and to the side, its fingertip on the
      // point, and presses: it dips and shrinks a touch.
      final size = ReelImage.sizeOf(hand.image);
      final w = hand.width,
          h = size == null ? w * 1.4 : w * size.height / size.width;
      final from = Offset(60, 120) * (1 - arrive);
      final s = 1 - 0.05 * down;
      return Positioned(
        left: point.dx - hand.tip.dx * w + from.dx,
        top: point.dy - hand.tip.dy * h + from.dy + 4 * down,
        width: w,
        height: h,
        child: IgnorePointer(
          child: Opacity(
            opacity: (arrive * (1 - fade)).clamp(0, 1),
            child: Transform.scale(
              scale: s,
              alignment: Alignment(hand.tip.dx * 2 - 1, hand.tip.dy * 2 - 1),
              child: ReelImage(
                hand.image,
                fit: BoxFit.contain,
                alignment: Alignment.topLeft,
              ),
            ),
          ),
        ),
      );
    }
    const size = 46.0;
    final scale = 1.25 - 0.25 * arrive - 0.14 * down;
    final drift = const Offset(26, 34) * (1 - arrive);
    final alpha = arrive * (1 - fade);
    // On a light screen the fingertip is the ink, ringed in white.
    final ink = tap.ink;
    final fill = ink == null
        ? Color.fromRGBO(255, 255, 255, 0.42 * alpha)
        : ink.withValues(alpha: 0.3 * alpha);
    final ring = ink ?? const Color(0xFFFFFFFF);
    return Positioned(
      left: point.dx - 70 + drift.dx,
      top: point.dy - 70 + drift.dy,
      width: 140,
      height: 140,
      child: IgnorePointer(
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (ripple > 0 && ripple < 1)
              Container(
                width: size + 80 * ripple,
                height: size + 80 * ripple,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: ring.withValues(alpha: 0.7 * (1 - ripple)),
                    width: 2,
                  ),
                ),
              ),
            Transform.scale(
              scale: scale,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: fill,
                  border: Border.all(
                    color: Color.fromRGBO(255, 255, 255, 0.95 * alpha),
                    width: ink == null ? 2 : 3,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Color.fromRGBO(0, 0, 0, 0.28 * alpha),
                      blurRadius: 16,
                      offset: Offset(0, 6 * (1 - down)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A diagram's copy of a part: the copy, the colour behind it on its
/// screen, its words, and (for a whole screen) its corner radius.
class _Piece {
  final _Lifted lifted;
  final Color ground;
  final List<String> texts;
  final double radius;

  const _Piece(this.lifted, this.ground, this.texts, this.radius);
}

class _Lifted {
  /// What the screen showed of it: where it was cut by a list or a foot.
  final Rect rect;

  /// All of it, laid out as on the screen.
  final Rect full;

  /// The copy.
  final Widget content;

  /// The colour the screen shows around it, for the slot it leaves when it
  /// lifts; null where the screen paints none to read.
  Color? ground;

  _Lifted(this.rect, this.full, this.content);
}

/// A part in focus, copied to be drawn live over the lens: the copy, and the
/// widget it follows in its screen.
class _Focus {
  /// The part itself, as the focus names it, for what shows of it.
  final Element part;

  /// The widget the copy was made of (the part, or what holds it).
  final Element source;

  /// The copy, as large as [source] when it was made.
  final Widget content;

  final Size size;

  const _Focus(this.part, this.source, this.content, this.size);
}

/// A lifted copy of [source]'s widget as the screen has it at each moment of
/// [time]; [first] once the screen no longer has it.
class _LiveCopy extends StatelessWidget {
  final Element source;
  final Widget first;
  final ValueListenable<Duration> time;

  const _LiveCopy({
    required this.source,
    required this.first,
    required this.time,
  });

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Duration>(
    valueListenable: time,
    builder: (_, _, _) => source.mounted ? source.widget : first,
  );
}

/// Hands its element to [onBuilt] whenever it builds: how the stage finds a
/// lifted copy's own fields.
class _CopyProbe extends StatelessWidget {
  final ValueChanged<Element> onBuilt;
  final Widget child;

  const _CopyProbe({required this.onBuilt, required this.child});

  @override
  Widget build(BuildContext context) {
    onBuilt(context as Element);
    return child;
  }
}

/// What a lifted part leaves in its screen: the empty [slot] it came out
/// of, in the screen's [ground] colour with a soft sink at its edge, and a
/// feathered clearing about its [foot] (where its copy is now) that fades
/// back the content near it. [open] is how far both have come, 0 to 1;
/// [height] how high the part is, which widens the clearing.
class _SlotPainter extends CustomPainter {
  final Rect slot;
  final Rect foot;
  final double radius;
  final Color ground;
  final double open;
  final double height;

  const _SlotPainter({
    required this.slot,
    required this.foot,
    required this.radius,
    required this.ground,
    required this.open,
    required this.height,
  });

  Path _shape(Rect rect, double r) => RoundedSuperellipseBorder(
    borderRadius: BorderRadius.circular(r),
  ).getOuterPath(rect);

  @override
  void paint(Canvas canvas, Size size) {
    // The clearing: the screen's colour over what is near the copy, soft at
    // its edge, wider the higher the part is.
    final reach = 6 + height * 0.18;
    canvas.drawPath(
      _shape(foot.inflate(reach), radius + reach),
      Paint()
        ..color = ground.withValues(alpha: ground.a * 0.5 * open)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, reach * 0.8),
    );
    // The slot: empty, and sunk a little where its edge meets the screen.
    final path = _shape(slot, radius);
    canvas.drawPath(
      path,
      Paint()..color = ground.withValues(alpha: ground.a * open),
    );
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(slot.inflate(48)),
        path.shift(const Offset(0, 3)),
      ),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, 0.16 * open)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SlotPainter old) =>
      old.slot != slot ||
      old.foot != foot ||
      old.radius != radius ||
      old.ground != ground ||
      old.open != open ||
      old.height != height;
}

class _ArtPainter extends CustomPainter {
  final FrameArt art;
  final Duration t;

  const _ArtPainter(this.art, this.t);

  @override
  void paint(Canvas canvas, Size size) => art.paint(canvas, size, t);

  @override
  bool shouldRepaint(_ArtPainter old) => old.t != t || old.art != art;
}

class _Circle extends CustomClipper<Path> {
  final Offset center;
  final double radius;

  const _Circle(this.center, this.radius);

  @override
  Path getClip(Size size) =>
      Path()..addOval(Rect.fromCircle(center: center, radius: radius));

  @override
  bool shouldReclip(_Circle old) =>
      old.center != center || old.radius != radius;
}

/// A widget in a screen that could be featured: its type, the first text in
/// it, where it is in the screen, and a [Pick] that finds it.
class ScreenPart {
  /// Its type, as the app names it.
  final String name;

  /// The first text inside it.
  final String? text;

  /// Where it shows in its screen, in the screen's own units: cut by
  /// any list or page edge it runs on under.
  final Rect rect;

  /// All of it, as laid out, where it runs on past what shows.
  final Rect? full;

  /// Dart that picks it: paste into a `lift:` or `Tap(where:)`.
  final String pick;

  /// Whether it holds a text field, which a reel can type into.
  final bool field;

  /// The accessibility label it carries (the `Semantics` that is its own
  /// size), which a spec can name it by: `{"label": …}`.
  final String? label;

  /// The outline its widgets draw, when they draw one that fits it: the
  /// shape a spotlight's ring, brackets and cutout take.
  final PartShape? shape;

  /// An entry.
  const ScreenPart({
    required this.name,
    required this.text,
    required this.rect,
    required this.pick,
    this.full,
    this.field = false,
    this.label,
    this.shape,
  });

  /// As JSON.
  Map<String, Object?> toJson() => {
    'name': name,
    'text': text,
    'rect': [rect.left, rect.top, rect.width, rect.height],
    if (full != null && full != rect)
      'full': [full!.left, full!.top, full!.width, full!.height],
    'pick': pick,
    if (field) 'field': true,
    if (label != null) 'label': label,
    if (shape != null) 'shape': shape!.toJson(),
  };
}

class _SweepPainter extends CustomPainter {
  final Sweep sweep;
  final Duration t;
  final double radius;

  const _SweepPainter(this.sweep, this.t, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final p = progress(t, sweep.at, sweep.at + sweep.length, curve: Ease.inOut);
    if (p <= 0) return;
    final fade =
        1 -
        progress(
          t,
          sweep.at + sweep.length,
          sweep.at + sweep.length + const Duration(milliseconds: 350),
        );
    if (fade <= 0) return;
    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
    );
    final y = size.height * p;
    // The glow it leaves behind, fading upward.
    final trail = Rect.fromLTRB(0, y - size.height * 0.35, size.width, y);
    canvas.drawRect(
      trail,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            sweep.color.withValues(alpha: 0),
            sweep.color.withValues(alpha: 0.28 * fade),
          ],
        ).createShader(trail),
    );
    // The line itself, with a soft halo.
    canvas.drawRect(
      Rect.fromLTRB(0, y - 6, size.width, y + 6),
      Paint()
        ..color = sweep.color.withValues(alpha: 0.35 * fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawRect(
      Rect.fromLTRB(0, y - 1.5, size.width, y + 1.5),
      Paint()..color = sweep.color.withValues(alpha: fade),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SweepPainter old) => old.t != t;
}

/// Draws a [Spotlight]'s dim over a screen, with its part cut out and
/// ringed when there is one.
class _SpotPainter extends CustomPainter {
  final Spotlight spot;
  final Rect? rect;
  final double shown;
  final Duration t;

  /// The part's own outline; null draws the spotlight's corner radius.
  final PartShape? shape;

  const _SpotPainter(this.spot, this.rect, this.shown, this.t, this.shape);

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final dim = Paint()
      ..color = spot.color.withValues(alpha: spot.color.a * spot.dim * shown);
    final r = rect;
    if (r == null) {
      canvas.drawRect(all, dim);
      return;
    }
    final look = shape ?? PartShape.superellipse(spot.radius);
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(all)
        ..addPath(look.pathIn(r), Offset.zero),
      dim,
    );
    if (spot.brackets case final color?) {
      paintBrackets(
        canvas,
        r,
        t: t,
        at: spot.at,
        shown: shown,
        color: color,
        radius: spot.radius,
        bounds: all,
        shape: shape,
      );
    } else if (spot.ring > 0) {
      canvas.drawPath(
        look.pathIn(r, grow: spot.ring / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = spot.ring
          ..color = spot.color.withValues(alpha: spot.color.a * shown),
      );
    }
  }

  @override
  bool shouldRepaint(_SpotPainter old) =>
      old.shown != shown ||
      old.rect != rect ||
      old.shape != shape ||
      old.spot != spot ||
      (spot.brackets != null && old.t != t);
}

/// Clips to a part's own [shape], as large as the box it is given.
class _PartClip extends CustomClipper<Path> {
  final PartShape shape;

  const _PartClip(this.shape);

  @override
  Path getClip(Size size) => shape.pathIn(Offset.zero & size);

  @override
  bool shouldReclip(_PartClip old) => old.shape != shape;
}

/// Draws a [ScreenMove] at a moment.
class _MovePainter extends CustomPainter {
  final ScreenMove move;
  final MoveTarget target;
  final Duration t;

  const _MovePainter(this.move, this.target, this.t);

  @override
  void paint(Canvas canvas, Size size) => move.paint(canvas, size, t, target);

  @override
  bool shouldRepaint(_MovePainter old) =>
      old.t != t || old.move != move || old.target != target;
}

/// Draws a [TypeBox] at a moment: the box, the words said so far, and a
/// caret after them until the last.
class _TypeBoxPainter extends CustomPainter {
  final TypeBox box;
  final Duration t;

  const _TypeBoxPainter(this.box, this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final r = Rect.fromLTWH(
      box.box.left * size.width,
      box.box.top * size.height,
      box.box.width * size.width,
      box.box.height * size.height,
    );
    canvas.drawRSuperellipse(
      RSuperellipse.fromRectAndRadius(r, Radius.circular(box.radius)),
      Paint()..color = box.background,
    );
    final pad = EdgeInsets.symmetric(
      horizontal: r.height * 0.16 + 4,
      vertical: r.height * 0.12 + 2,
    );
    final inner = pad.deflateRect(r);
    final all = [for (final (_, w) in box.words) w];
    final shown = box.shownAt(t);
    final done = shown.length == all.length;
    String text(List<String> ws, {bool end = false}) {
      final s = ws.join(' ');
      if (!box.quotes) return s;
      return '\u201c$s${end ? '\u201d' : ''}';
    }

    // The size the whole of it fits at, so the type holds still as it goes.
    TextPainter laid(String s, double fontSize) => TextPainter(
      text: TextSpan(
        text: s,
        style: box.style.copyWith(color: box.color, fontSize: fontSize),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: inner.width);
    var fontSize = box.size;
    while (fontSize > 7 &&
        laid(text(all, end: true), fontSize).height > inner.height) {
      fontSize -= 0.5;
    }
    final p = laid(text(shown, end: done), fontSize);
    canvas.save();
    canvas.clipRect(r);
    p.paint(canvas, inner.topLeft);
    if (!done && (secondsOf(t) * 2).floor().isEven) {
      final end = p.getOffsetForCaret(
        TextPosition(offset: p.plainText.length),
        Rect.zero,
      );
      final h = fontSize * 1.05;
      canvas.drawRect(
        Rect.fromLTWH(
          inner.left + end.dx + fontSize * 0.08,
          inner.top + end.dy + fontSize * 0.12,
          fontSize * 0.09,
          h,
        ),
        Paint()..color = box.caret,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TypeBoxPainter old) => old.t != t || old.box != box;
}
