import 'dart:math' as math;
import 'dart:ui';

import 'package:blaq_reel/editor.dart';
import 'package:blaq_reel/stage3d.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

const viewport = Size(540, 960);
const slot = Rect.fromLTWH(18, 120, 357, 98);

/// The step-1 shot's camera after its tilt-in.
final camera = StageCamera(
  yaw: -22 * math.pi / 180,
  pitch: 8 * math.pi / 180,
  distance: 22.5,
  targetX: 0.15,
  targetY: 0.9,
);
final view = ViewSpace(camera, viewport);
final space = LayerSpace.part(
  phone: vm.Matrix4.identity(),
  spec: const PhoneSpec(),
  slot: slot,
);

/// A scene with the transcript detached at 1.2 s and nothing else.
EditorController editor() {
  final scene = SceneDoc(
    name: 'test',
    width: 1080,
    height: 1920,
    fps: 30,
    duration: 5,
    camera: CameraLayer(),
    phone: PhoneLayer(screen: 'say-it-live'),
  );
  final ctrl = EditorController(path: '/dev/null', scene: scene)
    ..scrub(1.2)
    ..detach('SayItTranscript', kind: PartKind.card);
  return ctrl;
}

PartLayer partOf(EditorController c) => c.scene.parts.single;

/// The handle on the part at the playhead, as the viewport builds it.
Gizmo gizmoOf(EditorController c) {
  final p = poseAt(partOf(c), c.t);
  return Gizmo(view, space, vm.Vector3(p.x, p.y, p.z));
}

/// Drags arrow [axis] from the handle's centre to where position [to] is
/// drawn, in [steps] moves, as a hand would.
void dragArrow(EditorController c, int axis, vm.Vector3 to, {int steps = 6}) {
  final g = gizmoOf(c);
  final from = g.centreOnView!;
  final target = view.project(space.world(to))!;
  final d = MoveAlong(c, partOf(c), g, axis, from);
  for (var s = 1; s <= steps; s++) {
    d.update(Offset.lerp(from, target, s / steps)!);
  }
  d.end();
}

void main() {
  test('given a part just detached, then it lifts at the playhead from one '
      'key where it sat, and leaves its kind\'s look', () {
    final c = editor();
    final part = partOf(c);
    expect(part.lift, closeTo(1.2, 1e-9));
    expect(part.path, hasLength(1));
    expect(part.path.single.at, vm.Vector3.zero());
    expect(part.leaves, LeaveBehind.ghost);
    expect(c.selected, part.id);
  });

  test('given the playhead at 2.8 s, when the Y, X and Z arrows are dragged '
      'to a point, then a key is made there with exactly that position', () {
    final c = editor()..scrub(2.8);
    dragArrow(c, 1, vm.Vector3(0, -110, 0));
    dragArrow(c, 0, vm.Vector3(-40, -110, 0));
    dragArrow(c, 2, vm.Vector3(-40, -110, 170));
    final keys = partOf(c).path;
    expect(keys, hasLength(2));
    expect(keys.last.t, closeTo(2.8, 1e-9));
    expect(keys.last.at, vm.Vector3(-40, -110, 170));
    // The first key is untouched.
    expect(keys.first.at, vm.Vector3.zero());
  });

  test('given an arrow, when the pointer wanders off its line, then only '
      'that axis changes', () {
    final c = editor()..scrub(2.0);
    final g = gizmoOf(c);
    final from = g.centreOnView!;
    final along = view.project(space.world(vm.Vector3(0, -80, 0)))!;
    final d = MoveAlong(c, partOf(c), g, 1, from)
      ..update(along + const Offset(45, 0));
    d.end();
    final at = partOf(c).path.last.at;
    expect(at.x, 0);
    expect(at.z, 0);
    expect(at.y, lessThan(-60));
  });

  test('given the part at the playhead, when its body is dragged, then the '
      'key there moves in the plane facing the camera', () {
    final c = editor()..scrub(3.0);
    final g = gizmoOf(c);
    final from = g.centreOnView!;
    // A world move across the view, square to the camera's line of sight.
    final across = view.forward.cross(vm.Vector3(0, 1, 0)).normalized() * 0.6;
    final to = view.project(g.centre + across)!;
    final d = MoveFacing.layer(c, partOf(c), g, from)..update(to);
    d.end();
    final want = space.localDelta(across);
    final at = partOf(c).path.last.at;
    expect(partOf(c).path.last.t, closeTo(3.0, 1e-9));
    expect(at.x, closeTo(want.x, 1.01));
    expect(at.y, closeTo(want.y, 1.01));
    expect(at.z, closeTo(want.z, 1.01));
  });

  test('given a key away from the playhead, when its diamond is dragged, '
      'then it moves in 3D and keeps its time', () {
    final c = editor()..scrub(2.8);
    dragArrow(c, 1, vm.Vector3(0, -110, 0));
    c.scrub(0.5);
    final key = partOf(c).path.last;
    final from = view.project(space.world(key.at))!;
    final to = view.project(space.world(vm.Vector3(-40, -110, 0)))!;
    final d = MoveFacing.key(c, partOf(c), key, view, space, from)..update(to);
    d.end();
    expect(key.t, closeTo(2.8, 1e-9));
    expect(key.at.x, closeTo(-40, 6));
    expect(key.at.y, closeTo(-110, 6));
    expect(c.t, closeTo(0.5, 1e-9));
  });

  test('given a path of three keys, when the middle key\'s ghost handle is '
      'dragged, then it becomes a smooth handle mirrored either side', () {
    final c = editor()..scrub(2.8);
    dragArrow(c, 1, vm.Vector3(0, -110, 0));
    c.scrub(4.4);
    dragArrow(c, 1, vm.Vector3(0, -200, 0));
    final part = partOf(c);
    final mark = bendMarks(part).firstWhere((m) => m.key == 1 && m.out);
    expect(mark.ghost, isTrue);
    final at = part.path[1].at;
    final from = view.project(space.world(at + mark.vector))!;
    final to = view.project(
      space.world(at + mark.vector + vm.Vector3(70, 0, 0)),
    )!;
    final d = MoveFacing.bend(c, part, mark, view, space, from)..update(to);
    d.end();
    final k = part.path[1];
    expect(k.handle, isNotNull);
    expect(k.handle!.x, greaterThan(50));
    expect(k.arriving, -k.handle!);
    // The path now bends past the middle key.
    final mid = part.positionAt(3.6);
    expect(mid.x, greaterThan(5));
  });

  test('given a smooth key, when its handle is dragged with Alt, then the '
      'two sides part and only the dragged one moves', () {
    final c = editor()..scrub(2.8);
    dragArrow(c, 1, vm.Vector3(0, -110, 0));
    c.scrub(4.4);
    dragArrow(c, 1, vm.Vector3(0, -200, 0));
    final part = partOf(c);
    c.bend(part, 1, out: true, handle: vm.Vector3(60, 0, 0));
    c.bend(part, 1, out: false, handle: vm.Vector3(0, 30, 0), split: true);
    final k = part.path[1];
    expect(k.handle, isNull);
    expect(k.outHandle, vm.Vector3(60, 0, 0));
    expect(k.inHandle, vm.Vector3(0, 30, 0));
  });

  test('given the first and last keys, when their handles are bent, then '
      'the first gets a handle out and the last a handle in', () {
    final c = editor()..scrub(2.8);
    dragArrow(c, 2, vm.Vector3(0, 0, 100));
    final part = partOf(c);
    final marks = bendMarks(part);
    expect(marks.map((m) => (m.key, m.out)), [(0, true), (1, false)]);
    c
      ..bend(part, 0, out: true, handle: vm.Vector3(0, -10, 120))
      ..bend(part, 1, out: false, handle: vm.Vector3(-40, 30, -20));
    expect(part.path.first.outHandle, vm.Vector3(0, -10, 120));
    expect(part.path.last.inHandle, vm.Vector3(-40, 30, -20));
    expect(part.path.first.handle, isNull);
  });

  test('given the Z ring, when the pointer sweeps a quarter turn round it, '
      'then the part is keyed turned 90 degrees, its x along the pointer', () {
    final c = editor()..scrub(2.0);
    final g = gizmoOf(c);
    final n = space.turnAxes[2];
    final u = n.cross(vm.Vector3(1, 0, 0)).normalized();
    final v = n.cross(u).normalized();
    final r = g.length * 0.72;
    Offset at(double a) =>
        view.project(g.centre + (u * math.cos(a) + v * math.sin(a)) * r)!;
    final d = TurnAbout(c, partOf(c), g, 2, at(0));
    for (var s = 1; s <= 9; s++) {
      d.update(at(math.pi / 2 * s / 9));
    }
    d.end();
    final turned = partOf(c).baseAt(Prop.rotateZ, 2.0);
    expect(turned.abs(), closeTo(90, 1));
    // As the stage turns it: the rect's x axis after the turn.
    final frame = vm.Matrix3(1, 0, 0, 0, -1, 0, 0, 0, 1);
    final x = frame.transformed(
      vm.Matrix3.rotationZ(
        turned * math.pi / 180,
      ).transformed(vm.Vector3(1, 0, 0)),
    );
    final before = frame.transformed(vm.Vector3(1, 0, 0));
    // A quarter turn the way the pointer went: from u's side toward v's.
    final swept = math.atan2(before.cross(x).dot(n), before.dot(x));
    expect(swept, closeTo(math.pi / 2, 0.03));
  });

  test('given the size square, when it is dragged twice as far from the '
      'centre, then the part is keyed at twice its size', () {
    final c = editor()..scrub(2.0);
    final g = gizmoOf(c);
    final c0 = g.centreOnView!;
    final from = g.scaleCorner!;
    final d = ScaleBy(c, partOf(c), g, from)..update(c0 + (from - c0) * 2);
    d.end();
    expect(partOf(c).baseAt(Prop.scale, 2.0), closeTo(2, 0.011));
  });

  test('given three drags, when undone and redone, then each drag is one '
      'step, however many moves it made', () {
    final c = editor()..scrub(2.8);
    final start = c.undoDepth;
    dragArrow(c, 1, vm.Vector3(0, -110, 0), steps: 20);
    dragArrow(c, 0, vm.Vector3(-40, -110, 0), steps: 20);
    expect(c.undoDepth, start + 2);
    final part = partOf(c);
    c.undo();
    expect(partOf(c).path.last.at, vm.Vector3(0, -110, 0));
    c.undo();
    expect(partOf(c).path, hasLength(1));
    c.redo();
    c.redo();
    expect(partOf(c).path.last.at, vm.Vector3(-40, -110, 0));
    // The scene object stays the one the stage holds.
    expect(identical(c.scene.parts.single, part), isFalse);
    expect(c.scene.layer(part.id), isNotNull);
  });

  test('given a key at the playhead, when a drag ends where it began, then '
      'it leaves no undo step', () {
    final c = editor();
    final start = c.undoDepth;
    final g = gizmoOf(c);
    final from = g.centreOnView!;
    MoveAlong(c, partOf(c), g, 0, from)
      ..update(from)
      ..end();
    expect(c.undoDepth, start);
  });

  test('given the detach, when undone, then the part is gone', () {
    final c = editor();
    c.undo();
    expect(c.scene.parts, isEmpty);
    expect(c.selected, c.scene.phone.id);
  });

  test('given empty space dragged, then the view camera orbits and the '
      'shot camera is not keyed, until it is keyed to the view', () {
    final c = editor();
    final d = OrbitView(c, Offset.zero)..update(const Offset(-100, 40));
    d.end();
    expect(c.view.value, isNotNull);
    expect(c.view.value!.yaw, closeTo(35, 1e-9));
    expect(c.view.value!.pitch, closeTo(14, 1e-9));
    expect(c.scene.camera.tracks.values.every((t) => t.isEmpty), isTrue);
    c.keyShotToView();
    expect(c.view.value, isNull);
    expect(c.scene.camera.baseAt(Prop.yaw, c.t), closeTo(35, 1e-9));
    c.undo();
    expect(c.scene.camera.tracks.values.every((t) => t.isEmpty), isTrue);
  });

  test('given the phone, when its X arrow is dragged, then its own X is '
      'keyed and nothing else', () {
    final c = editor()
      ..select('phone')
      ..scrub(1.0);
    final phoneSpace = LayerSpace.phone();
    final g = Gizmo(view, phoneSpace, vm.Vector3.zero());
    final to = view.project(phoneSpace.world(vm.Vector3(50, 0, 0)))!;
    MoveAlong(c, c.scene.phone, g, 0, g.centreOnView!)
      ..update(to)
      ..end();
    expect(c.scene.phone.baseAt(Prop.x, 1.0), 50);
    expect(c.scene.phone.animates(Prop.y), isFalse);
    expect(c.scene.phone.animates(Prop.z), isFalse);
  });
}
