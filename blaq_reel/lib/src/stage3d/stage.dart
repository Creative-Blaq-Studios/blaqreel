// The layered 3D stage: flutter_scene draws the phone, light, floor and
// soft shadows behind; the app's screen and any detached widget stay live
// Flutter layers in front, painted through the same camera. A layer marked
// make3d is baked into the scene instead (flutter_scene's WidgetComponent),
// for shots where it must cast a real shadow or pass behind something.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:clock/clock.dart' show Clock;
import 'package:flutter/widgets.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'flat_transform.dart';
import 'paint_hidden.dart';
import 'geometry.dart';
import 'phone_model.dart';
import 'stage_camera.dart';

/// The 3D half of the stage: a scene holding the phone, a key light with
/// soft shadows, a fill light and a floor that only takes shadows.
class Stage3DScene {
  Stage3DScene._(this.scene, this.phone, this.floor, this.keyLight);

  /// Builds the stage once flutter_scene's shaders are up.
  static Future<Stage3DScene> create({
    PhoneSpec spec = const PhoneSpec(),
  }) async {
    await Scene.initializeStaticResources();
    return build(spec: spec);
  }

  /// Builds a stage at once: after [create] has brought flutter_scene's
  /// shaders up (a film makes one stage per phone of each scene).
  static Stage3DScene build({PhoneSpec spec = const PhoneSpec()}) {
    final scene = Scene()
      // UI pixels on the screen stay exact under a linear curve.
      ..toneMapping = ToneMappingMode.linear
      ..exposure = 1.0
      ..environmentIntensity = 0.75
      // MSAA, not TAA: TAA jitters the projection by sub-pixels each frame,
      // which a live layer painted through the unjittered camera would not
      // follow.
      ..antiAliasingMode = AntiAliasingMode.msaa
      // Never re-present an old 3D frame while the live layers move on:
      // the lock needs both halves of every frame from the same camera.
      ..maxGpuFramesInFlight = 0;
    final keyLight = vm.Vector3(0.38, -0.62, 0.70)..normalize();
    scene.directionalLight = DirectionalLight(
      direction: keyLight,
      color: vm.Vector3(1.0, 0.98, 0.95),
      intensity: 2.8,
      castsShadow: true,
      shadowSoftness: 0.035,
      // The shadow is soft, so a map of 1024 draws it as 2048 did (60 dB
      // apart over a whole film), at less of each frame's GPU time.
      shadowMapResolution: 1024,
      shadowMaxDistance: 30,
      // No contact shadows: they shade where surfaces nearly touch, and the
      // phone stands well clear of its floor (60 dB apart over a whole
      // film without them), but were a tenth of a browser frame.
      contactShadows: false,
    );
    final phone = PhoneModel.build(spec);
    // Fill from the right and front, no shadow.
    final fill = Node(name: 'fill')
      ..addComponent(
        DirectionalLightComponent.aimed(
          DirectionalLight(color: vm.Vector3(0.92, 0.95, 1.0), intensity: 0.9),
          vm.Vector3(-0.55, -0.2, 0.8),
        ),
      );
    // A floor that is invisible except for the phone's soft shadow.
    final floorY = -(spec.body.height / 2 + 40) * stageUnitsPerPoint;
    final floor = Node(
      name: 'floor',
      mesh: Mesh(
        PlaneGeometry(width: 60, depth: 60),
        ShadowCatcherMaterial(
          shadowColor: const Color(0xFF2A2D3A),
          shadowIntensity: 0.42,
          aoStrength: 0.0,
          softness: 1.0,
          fadeStart: 3.0,
          fadeEnd: 9.0,
        ),
      ),
      localTransform: vm.Matrix4.translationValues(0, floorY, 2.0),
    );
    scene
      ..add(phone.node)
      ..add(fill)
      ..add(floor);
    return Stage3DScene._(scene, phone, floor, keyLight);
  }

  /// The flutter_scene scene.
  final Scene scene;

  /// The phone in it.
  final PhoneModel phone;

  /// The shadow-catching floor.
  final Node floor;

  /// The way the key light travels, in world space (unit length): what a
  /// shadow drawn by hand on a live layer follows.
  final vm.Vector3 keyLight;

  /// Whatever draws on this stage now (a ShotStage): when a stage is
  /// handed from one to the next, the one letting go leaves the phone as
  /// the new one placed it.
  Object? owner;
}

/// One widget on the stage: live in front of the 3D layer, or baked into it.
@immutable
class StageLayer {
  /// A layer of [size] logical points placed by [placement].
  const StageLayer({
    required this.id,
    required this.size,
    required this.placement,
    required this.child,
    this.clip,
    this.make3d = false,
    this.pixelRatio = 3,
    this.update = WidgetUpdatePolicy.everyFrame,
    this.cornerRadius = 0,
  });

  /// Names the layer across rebuilds.
  final String id;

  /// The widget's logical size.
  final Size size;

  /// The layer's points (origin top-left, y down) to world units, read every
  /// frame. [PhoneModel.screenToWorld] and [PhoneModel.rectToWorld] build it.
  final vm.Matrix4 Function() placement;

  /// The widget.
  final Widget child;

  /// A clip in the layer's points, such as [PhoneSpec.screenPath].
  final ui.Path? clip;

  /// Bake into the 3D scene: it then casts and takes real shadows and is
  /// hidden by geometry in front of it, at the cost of a capture per update.
  final bool make3d;

  /// Texels per point when baked.
  final double pixelRatio;

  /// When a baked layer is re-captured.
  final WidgetUpdatePolicy update;

  /// The corner radius of a baked layer's surface, in points.
  final double cornerRadius;
}

/// Draws [stage] through [camera] with [layers] on it: the 3D scene behind,
/// live layers in front, both moved by the same camera.
class Stage3D extends StatefulWidget {
  /// A stage.
  const Stage3D({
    super.key,
    required this.stage,
    required this.camera,
    this.layers = const [],
    this.background,
    this.onBakedCapture,
    this.pixelRatio,
    this.clock,
    this.onTick,
    this.hideScene = false,
    this.hideLive = false,
    this.sceneOpacity = 1,
    this.sceneBlur = 0,
    this.drawScene = true,
  });

  /// Whether the 3D scene is rendered at all. False keeps it laid out and
  /// ticking but renders nothing: a render's warm-up pass, which needs what
  /// the app's screens go through and not the phone's pixels. On a machine
  /// with no GPU, rendering the phone was nearly all of the pass's time.
  final bool drawScene;

  /// How out of focus the 3D scene is: a blur's sigma in the view's points
  /// (the lens focused nearer or further than the phone).
  final double sceneBlur;

  /// How much of the 3D scene shows, 0 to 1: the phone's body fading as a
  /// whole picture, so nothing inside it shows through (a frameless
  /// screen, a part going on alone, the camera going into the screen).
  final double sceneOpacity;

  /// The 3D scene's pixels left out (it still renders): an export's layer
  /// without the phone.
  final bool hideScene;

  /// The live layers' pixels left out (they still lay out, run and
  /// paint): an export's layer without the app.
  final bool hideLive;

  /// The 3D scene.
  final Stage3DScene stage;

  /// The camera, read every frame by both renderers.
  final ValueListenable<StageCamera> camera;

  /// The widgets on the stage, back to front.
  final List<StageLayer> layers;

  /// Painted under everything (the scene's clear is transparent).
  final Widget? background;

  /// Called after each capture of a baked layer, with its id and the
  /// capture's wall-clock duration.
  final void Function(String id, Duration capture)? onBakedCapture;

  /// The 3D layer's pixels per logical pixel; null takes the window's. Pin
  /// it for a render, whose frames must not depend on the display the
  /// window is on.
  final double? pixelRatio;

  /// The clock the 3D layer's tick deltas read (a render's frame clock);
  /// null is the wall clock.
  final Clock? clock;

  /// Called on each of the 3D layer's ticks, before it draws: a render
  /// advances the scene here by a fixed step (`scene.update`), so nothing
  /// in it reads the wall clock.
  final void Function(Duration elapsed, double deltaSeconds)? onTick;

  @override
  State<Stage3D> createState() => _Stage3DState();
}

class _Baked {
  _Baked(this.node, this.component, this.layer);
  final Node node;
  final WidgetComponent component;
  StageLayer layer;
}

class _Stage3DState extends State<Stage3D> {
  final Map<String, _Baked> _baked = {};

  @override
  void initState() {
    super.initState();
    _syncBaked();
  }

  @override
  void didUpdateWidget(Stage3D oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncBaked();
  }

  @override
  void dispose() {
    for (final b in _baked.values) {
      widget.stage.scene.remove(b.node);
    }
    _baked.clear();
    super.dispose();
  }

  // Adds a scene node for every make3d layer and removes the rest. A baked
  // layer is rebuilt when its widget or capture settings change.
  void _syncBaked() {
    final want = {
      for (final l in widget.layers)
        if (l.make3d) l.id: l,
    };
    for (final id in _baked.keys.toList()) {
      final l = want[id];
      final b = _baked[id]!;
      if (l == null ||
          l.child != b.layer.child ||
          l.size != b.layer.size ||
          l.pixelRatio != b.layer.pixelRatio ||
          l.update != b.layer.update) {
        widget.stage.scene.remove(b.node);
        _baked.remove(id);
      } else {
        b.layer = l;
      }
    }
    for (final l in want.values) {
      if (_baked.containsKey(l.id)) continue;
      _baked[l.id] = _bake(l);
    }
  }

  _Baked _bake(StageLayer l) {
    const u = stageUnitsPerPoint;
    final w = l.size.width * u, h = l.size.height * u;
    final outline = l.cornerRadius > 0
        ? squircle(w, h, l.cornerRadius * u, 2, perCorner: 16)
        : [
            vm.Vector2(w / 2, -h / 2),
            vm.Vector2(w / 2, h / 2),
            vm.Vector2(-w / 2, h / 2),
            vm.Vector2(-w / 2, -h / 2),
          ];
    // Lit and emissive in the same proportions as P4's card, so it takes
    // the key light's shadow and still reads as UI.
    final material = PhysicallyBasedMaterial()
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.5
      ..baseColorFactor = vm.Vector4(0.30, 0.30, 0.30, 1)
      ..emissiveFactor = vm.Vector4(1, 1, 1, 1)
      ..emissiveStrength = 0.80;
    late final WidgetComponent component;
    component = WidgetComponent(
      child: l.child,
      size: l.size,
      pixelRatio: l.pixelRatio,
      update: l.update,
      input: WidgetInput.manual,
      geometry: capGeometry(outline, 0, -1, w, h),
      material: material,
      bind: (texture) {
        final source = GpuTextureSource(texture);
        material
          ..baseColorTexture = source
          ..emissiveTexture = source;
        widget.onBakedCapture?.call(
          l.id,
          component.controller.lastCaptureDuration,
        );
      },
    );
    final node = Node(name: 'baked:${l.id}')..addComponent(component);
    node.localTransform = _bakedTransform(l);
    widget.stage.scene.add(node);
    if (l.update == WidgetUpdatePolicy.manual) _firstCapture(component);
    return _Baked(node, component, l);
  }

  // A manual layer is captured once, as soon as SceneView hosts it.
  void _firstCapture(WidgetComponent c) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!mounted || c.controller.texture != null) return;
      c.controller.requestCapture();
      _firstCapture(c);
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  // A baked surface is built centred, y up, in world units; this places it
  // where the layer's own points would be.
  static vm.Matrix4 _bakedTransform(StageLayer l) {
    const u = stageUnitsPerPoint;
    return mul([
      l.placement(),
      vm.Matrix4.translationValues(l.size.width / 2, l.size.height / 2, 0),
      vm.Matrix4.diagonal3Values(1 / u, -1 / u, 1 / u),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        return Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.hardEdge,
          children: [
            if (widget.background != null) widget.background!,
            _hidden(
              widget.hideScene,
              // Always wrapped, so the view is never mounted afresh; at 1 an
              // Opacity paints its child as it is.
              Opacity(
                opacity: widget.sceneOpacity.clamp(0.0, 1.0),
                child: ImageFiltered(
                  enabled: widget.sceneBlur > 0,
                  imageFilter: ui.ImageFilter.blur(
                    sigmaX: widget.sceneBlur,
                    sigmaY: widget.sceneBlur,
                    tileMode: TileMode.decal,
                  ),
                  // flutter_scene renders when it paints: unpainted,
                  // nothing is rendered.
                  child: PaintSkipped(
                    skip: !widget.drawScene,
                    child: SceneView(
                      widget.stage.scene,
                      cameraBuilder: (_) => widget.camera.value.sceneCamera,
                      pixelRatio: widget.pixelRatio,
                      clock: widget.clock,
                      onTick: widget.onTick,
                    ),
                  ),
                ),
              ),
            ),
            _hidden(
              widget.hideLive,
              ValueListenableBuilder<StageCamera>(
                valueListenable: widget.camera,
                builder: (context, camera, _) {
                  for (final b in _baked.values) {
                    b.node.localTransform = _bakedTransform(b.layer);
                  }
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final l in widget.layers)
                        if (!l.make3d) _live(l, camera, size),
                    ],
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  // Hidden, the child is wrapped (and so mounted afresh); shown, it is
  // left exactly as it always was.
  static Widget _hidden(bool hide, Widget child) =>
      hide ? PaintHidden(child: SizedBox.expand(child: child)) : child;

  Widget _live(StageLayer l, StageCamera camera, Size viewport) {
    final placement = l.placement();
    final visible = camera.facesEye(placement);
    Widget child = SizedBox.fromSize(size: l.size, child: l.child);
    if (l.clip != null) {
      child = ClipPath(clipper: _PathClip(l.clip!), child: child);
    }
    return Positioned(
      key: ValueKey(l.id),
      left: 0,
      top: 0,
      child: Visibility(
        visible: visible,
        maintainState: true,
        maintainAnimation: true,
        // Drawn flat and then laid on the camera's homography, so its text
        // renders the same on every launch (see FlatTransform).
        child: FlatTransform(
          transform: camera.layerTransform(
            viewport,
            placement,
            centre: l.size.center(Offset.zero),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _PathClip extends CustomClipper<ui.Path> {
  _PathClip(this.path);
  final ui.Path path;
  @override
  ui.Path getClip(Size size) => path;
  @override
  bool shouldReclip(_PathClip old) => old.path != path;
}
