// Rebuilding a shot by hand, scripted: from a scene with only the phone
// and its live screen, the camera's tilt-in is typed into the Inspector,
// the transcript is detached from the screen, its lift keys are set by
// dragging the 3-axis handle, its path is bent by dragging the bend
// handles (from the side and from the front), the Type clip is added, and
// the scene is saved and rendered. Every step is a real pointer event (or
// words typed into a field) on the editor's own widgets, and a picture of
// the window is kept for each. `BLAQ_REEL_REBUILD=<folder>` runs it.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:vector_math/vector_math.dart' as vm;

import '../../doc/evaluate.dart';
import '../../doc/layers.dart';
import '../../doc/prop.dart';
import '../../doc/scene.dart';
import '../../stage3d/view_space.dart';
import 'manipulate.dart';
import 'tour_driver.dart';

/// An empty scene like [shot]: its frame, clock, ground and screen, the
/// camera with no keys, the phone and nothing detached.
SceneDoc emptyLike(SceneDoc shot, {String? name}) => SceneDoc(
  name: name ?? '${shot.name}-rebuilt',
  width: shot.width,
  height: shot.height,
  fps: shot.fps,
  duration: shot.duration,
  background: [...shot.background],
  camera: CameraLayer(),
  phone: PhoneLayer(screen: shot.screen),
);

/// The rebuild, step by step.
class RebuildTour extends TourDriver {
  /// The rebuild in [app]'s window.
  RebuildTour(super.app);

  /// The words the Type clip types (the step-1 shot's).
  static const words =
      "Fynbos Market R842 for groceries, Kloof Street Café R186, and Sipho's "
      'salary came in, R28,500';

  /// Runs it, writes `rebuild.json`, and quits.
  Future<void> run() async {
    try {
      await frames(20);
      await shot('01-empty');

      // ── The camera's tilt-in, typed into the Inspector ──────────────
      await click((await box(const ValueKey('layer-camera'))).center);
      await idle();
      await type(const ValueKey('v-camera-yaw'), '-40');
      await type(const ValueKey('v-camera-pitch'), '24');
      await type(const ValueKey('v-camera-distance'), '30');
      await click((await box(const ValueKey('diamond-camera-Target'))).center);
      await type(const ValueKey('v-camera-targetY'), '0.6');
      await idle();
      await shot('02-camera-at-0');
      await scrubTo(1.2);
      await type(const ValueKey('v-camera-yaw'), '-22');
      await type(const ValueKey('v-camera-pitch'), '8');
      await type(const ValueKey('v-camera-distance'), '22.5');
      await type(const ValueKey('v-camera-targetX'), '0.15');
      await type(const ValueKey('v-camera-targetY'), '0.9');
      await click((await box(const ValueKey('ease-cinematic'))).center);
      await idle();
      log['camera'] = ctrl.scene.toJson()['camera'];
      await shot('03-camera-tilt-in');

      // ── Detach the transcript ───────────────────────────────────────
      await click((await box(const ValueKey('layer-phone'))).center);
      await click((await box(const ValueKey('detach'))).center);
      final card = _onScreen('SayItTranscript');
      await hover(card);
      await shot('04-detach-hover');
      await click(card);
      await frames(3);
      await shot('05-detach-offer');
      await click(
        (await box(const ValueKey('detach-SayItTranscript-0'))).center,
      );
      await idle();
      // Undo puts back a copy of the part, so it is read afresh after one.
      PartLayer part = ctrl.scene.parts.single;
      log['detached'] = {
        'type': part.type,
        'lift': part.lift,
        'kind': part.partKind?.key,
        'leaves': part.leaves.key,
      };
      await shot('06-detached');

      // ── Its lift keys, by the 3-axis handle ─────────────────────────
      await scrubTo(2.8);
      await dragArrow(part, 1, 110);
      await shot('07-y-arrow');
      await dragArrow(part, 0, -40);
      await dragArrow(part, 2, 170);
      await shot('08-key-at-2.8');
      await scrubTo(4.4);
      await dragArrow(part, 1, 90);
      await dragArrow(part, 0, 70);
      await dragArrow(part, 2, 60);
      await shot('09-key-at-4.4');
      log['keys'] = [for (final k in part.path) k.toJson()];

      // ── Bend the path: from the side for y and z, the front for x ───
      await scrubTo(0.6);
      await click((await box(const ValueKey('view-side'))).center);
      await frames(4);
      await shot('10-side-view');
      await dragBend(part, 0, true, (h) => vm.Vector3(h.x, -10, 120));
      await dragBend(part, 1, true, (h) => vm.Vector3(h.x, -60, 40));
      await shot('11-bent-from-the-side');
      await click((await box(const ValueKey('view-front'))).center);
      await frames(4);
      await dragBend(part, 0, true, (h) => vm.Vector3(0, h.y, h.z));
      await dragBend(part, 1, true, (h) => vm.Vector3(70, h.y, h.z));
      await dragBend(part, 2, false, (h) => vm.Vector3(-40, 30, h.z));
      await shot('12-bent-from-the-front');
      await click((await box(const ValueKey('view-shot'))).center);
      await scrubTo(3.2);
      log['bent'] = [for (final k in part.path) k.toJson()];
      await shot('13-path-bent');

      // ── The other handles, each undone ──────────────────────────────
      await click((await box(const ValueKey('onion'))).center);
      await idle();
      await shot('14-onion-skin');
      await click((await box(const ValueKey('onion'))).center);
      final before = ctrl.scene.encode();
      final undo = <String, Object?>{};
      // A key's diamond, dragged in the plane facing the camera.
      final mid = part.path[1];
      final at = _view.project(_space(part).world(mid.at))!;
      await drag(_window(at), _window(at + const Offset(60, 30)), steps: 10);
      undo['diamondMoved'] = mid.toJson();
      await shot('15-key-dragged');
      await click((await box(const ValueKey('undo'))).center);
      await frames(3);
      undo['afterUndo'] = ctrl.scene.encode() == before;
      part = ctrl.scene.parts.single;
      await shot('16-undone');
      // The Z ring, a quarter turn; the size square, half again.
      await dragRing(part, 2, math.pi / 4);
      undo['turned'] = part.baseAt(Prop.rotateZ, ctrl.t);
      await shot('17-turned');
      await click((await box(const ValueKey('undo'))).center);
      part = ctrl.scene.parts.single;
      await dragScale(part, 1.5);
      undo['sized'] = part.baseAt(Prop.scale, ctrl.t);
      await shot('18-sized');
      await click((await box(const ValueKey('undo'))).center);
      undo['afterBothUndone'] = ctrl.scene.encode() == before;
      await click((await box(const ValueKey('redo'))).center);
      undo['redoneSize'] = ctrl.scene.parts.single.baseAt(Prop.scale, ctrl.t);
      await click((await box(const ValueKey('undo'))).center);
      undo['undoneAgain'] = ctrl.scene.encode() == before;
      log['undo'] = undo;
      // Empty space orbits the view camera, not the shot's.
      final hb = _handlesBox();
      final empty = hb.localToGlobal(const Offset(30, 40));
      await drag(empty, empty + const Offset(-160, 30), steps: 12);
      part = ctrl.scene.parts.single;
      log['orbit'] = {
        'view': '${ctrl.view.value}',
        'shotCameraUnchanged': ctrl.scene.encode() == before,
      };
      await shot('19-orbited');
      await click((await box(const ValueKey('view-shot'))).center);

      // ── The Type clip ───────────────────────────────────────────────
      await scrubTo(1.8);
      await click((await box(const ValueKey('add-type'))).center);
      await idle();
      await type(ValueKey('action-text-${part.id}-0'), words, number: false);
      await idle();
      await type(ValueKey('action-length-${part.id}-0'), '1.8');
      await idle();
      log['type'] = part.actions.single.toJson();
      await scrubTo(3.2);
      await idle();
      await shot('20-type-clip');

      // ── Save, compare, render ───────────────────────────────────────
      await click((await box(const ValueKey('save'))).center);
      await idle();
      log['saved'] = ctrl.path;
      log['againstStep1'] = _compare();
      await shot('21-saved');
      final renderToo =
          const String.fromEnvironment('BLAQ_REEL_TOUR_RENDER') == '1' ||
          Platform.environment['BLAQ_REEL_TOUR_RENDER'] == '1';
      if (renderToo) {
        final watch = Stopwatch()..start();
        await click((await box(const ValueKey('render'))).center);
        await frames(3);
        while (app.rendering && watch.elapsed < const Duration(minutes: 8)) {
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        await frames(3);
        log['render'] = {
          'status': ctrl.status,
          'seconds': watch.elapsedMilliseconds / 1000,
        };
        await shot('22-rendered');
      }
      log['ok'] = true;
    } on Object catch (e, st) {
      log['error'] = '$e\n$st';
      try {
        await shot('zz-error');
      } on Object {
        // The picture is a courtesy.
      }
    }
    File(
      '$dir/rebuild.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(log));
    debugPrint('blaq_reel editor: rebuild done: ${jsonEncode(log)}');
    exit(log['ok'] == true ? 0 : 1);
  }

  List<Object?> _list(String key) =>
      (log[key] ??= <Object?>[]) as List<Object?>;

  /// Moves the playhead to [t] with a click on the ruler.
  Future<void> scrubTo(double t) async {
    final ruler = await box(const ValueKey('ruler'));
    await click(
      Offset(
        ruler.left + ruler.width * t / ctrl.scene.duration,
        ruler.center.dy,
      ),
    );
    await idle();
  }

  RenderBox _handlesBox() =>
      find(const ValueKey('handles'))!.findRenderObject()! as RenderBox;

  /// A stage point as a window point.
  Offset _window(Offset stage) => _handlesBox().localToGlobal(stage);

  ViewSpace get _view => app.stageHandle.view!;

  LayerSpace _space(DocLayer l) => app.stageHandle.space(l.id)!;

  Gizmo _gizmo(DocLayer l) {
    final p = poseAt(l, ctrl.t);
    return Gizmo(_view, _space(l), vm.Vector3(p.x, p.y, p.z));
  }

  /// The centre of the app's widget [type] on the screen, in the window.
  Offset _onScreen(String type) {
    final e = findType(type, within: app.stageKey.currentContext! as Element);
    final box = e!.findRenderObject()! as RenderBox;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  /// Presses arrow [axis] of the handle on [l] and drags it [by] points
  /// along that arrow: the pointer goes to where the arrow's line is drawn
  /// that far on, so the layer lands there exactly.
  Future<void> dragArrow(DocLayer l, int axis, double by) async {
    final g = _gizmo(l);
    final c = g.centreOnView!;
    final tip = g.tip(axis)!;
    final p0 = c + (tip - c) * 0.62;
    final dir = g.space.worldDelta(Gizmo.directions[axis]);
    final s0 = _view.alongLine(p0, g.centre, dir)!;
    final to = _view.project(g.centre + dir * (s0 + by))!;
    final before = ctrl.positionOf(l);
    await drag(_window(p0), _window(to), steps: 16);
    await frames(2);
    _list('arrows').add({
      'axis': 'xyz'[axis],
      'by': by,
      't': ctrl.t,
      'seenLength': g.seenLength(axis),
      'before': [before.x, before.y, before.z],
      'after': [
        ctrl.positionOf(l).x,
        ctrl.positionOf(l).y,
        ctrl.positionOf(l).z,
      ],
    });
  }

  /// Drags bend handle [key] ([out] or in) of [part] to the handle [want]
  /// makes of it, in the plane the view camera faces.
  Future<void> dragBend(
    PartLayer part,
    int key,
    bool out,
    vm.Vector3 Function(vm.Vector3 handle) want,
  ) async {
    final m = bendMarks(part).firstWhere((m) => m.key == key && m.out == out);
    final space = _space(part);
    final at = part.path[key].at;
    final from = _view.project(space.world(at + m.vector))!;
    final target = want(m.vector);
    final to = _view.project(space.world(at + target))!;
    await drag(_window(from), _window(to), steps: 14);
    await frames(2);
    final k = part.path[key];
    final now = out ? k.leaving : k.arriving;
    _list('bends').add({
      'key': key,
      'side': out ? 'out' : 'in',
      'wasGhost': m.ghost,
      'want': [target.x, target.y, target.z],
      'got': [now.x, now.y, now.z],
    });
  }

  /// Sweeps the pointer [angle] radians round ring [axis] of the handle on
  /// [l], from a point of the ring where nothing else is under it.
  Future<void> dragRing(DocLayer l, int axis, double angle) async {
    final g = _gizmo(l);
    const n = 72;
    final ring = g.ring(axis, n: n);
    final part = GizmoPart.values[3 + axis];
    final start = [
      for (var i = 0; i < n; i++)
        if (g.hit(ring[i]) == part) i,
    ].first;
    final steps = (angle.abs() / (2 * math.pi) * n).round();
    final dir = angle >= 0 ? 1 : -1;
    await dragThrough([
      for (var i = 0; i <= steps; i++) _window(ring[(start + dir * i) % n]),
    ]);
    await frames(2);
  }

  /// Drags the size square so the layer grows [factor] times.
  Future<void> dragScale(DocLayer l, double factor) async {
    final g = _gizmo(l);
    final c = g.centreOnView!;
    final sq = g.scaleCorner!;
    await drag(_window(sq), _window(c + (sq - c) * factor), steps: 10);
    await frames(2);
  }

  /// How the scene now compares with the step-1 shot, key by key.
  Map<String, Object?> _compare() {
    final file = File('app_reels/shots/say_it.json');
    if (!file.existsSync()) return {'step1': 'not found'};
    final step1 = SceneDoc.load(file.path);
    final mine = ctrl.scene;
    final out = <String, Object?>{};
    double gap(List<double> a, List<double> b) {
      var g = 0.0;
      for (var i = 0; i < a.length; i++) {
        g = math.max(g, (a[i] - b[i]).abs());
      }
      return g;
    }

    var camera = 0.0;
    var path = 0.0;
    for (var f = 0; f <= step1.frames; f++) {
      final t = step1.frameTime(f);
      final a = cameraAt(step1, t), b = cameraAt(mine, t);
      camera = math.max(
        camera,
        gap(
          [a.yaw, a.pitch, a.distance, a.fov, a.targetX, a.targetY],
          [b.yaw, b.pitch, b.distance, b.fov, b.targetX, b.targetY],
        ),
      );
      final p = step1.parts.first.positionAt(t);
      final q = mine.parts.first.positionAt(t);
      path = math.max(path, (p - q).length);
    }
    out['cameraMostApart'] = camera;
    out['pathMostApartPoints'] = path;
    out['step1Path'] = [for (final k in step1.parts.first.path) k.toJson()];
    out['rebuiltPath'] = [for (final k in mine.parts.first.path) k.toJson()];
    out['step1Typing'] = step1.parts.first.actions.first.toJson();
    out['rebuiltTyping'] = mine.parts.first.actions.first.toJson();
    return out;
  }
}
