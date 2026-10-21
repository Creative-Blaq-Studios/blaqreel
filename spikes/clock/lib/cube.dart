import 'package:blaq_reel/clock.dart';
import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Loads flutter_scene's shaders and static resources: off the clock, so
/// it is done before the clock is held.
Future<void> loadCube() => Scene.initializeStaticResources();

/// A lit cube (PBR material, the default studio light plus a directional
/// one) turning on the clock, through SceneView's own ticker.
class SpinningCube extends StatefulWidget {
  const SpinningCube({super.key, required this.time});

  final ValueNotifier<Duration> time;

  @override
  State<SpinningCube> createState() => _SpinningCubeState();
}

class _SpinningCubeState extends State<SpinningCube> {
  final scene = Scene();
  late final Node node;

  @override
  void initState() {
    super.initState();
    // flutter_scene re-presents its last image when the GPU is a frame
    // behind ("pacing"): a held clock steps faster than real time, so that
    // would drop frames at random. Always encode.
    scene.maxGpuFramesInFlight = 0;
    scene.directionalLight = DirectionalLight(
      direction: vm.Vector3(-0.4, -1, 0.3),
      intensity: 4,
    );
    final material = PhysicallyBasedMaterial()
      ..baseColorFactor = vm.Vector4(1.0, 0.42, 0.0, 1)
      ..roughnessFactor = 0.35
      ..metallicFactor = 0.1;
    node = Node(mesh: Mesh(CuboidGeometry(vm.Vector3(1, 1, 1)), material));
    scene.add(node);
  }

  @override
  void dispose() {
    scene.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SceneView(
    scene,
    // Pinned, not the window's: the window's pixel ratio depends on the
    // display it is on, and the render target is sized from it.
    pixelRatio: 2,
    // Its tick deltas read this clock, so they are the frame clock's.
    clock: Clock(
      () => DateTime.fromMicrosecondsSinceEpoch(
        FrameClock.instance.now.inMicroseconds,
        isUtc: true,
      ),
    ),
    onTick: (elapsed, dt) {
      final s = elapsed.inMicroseconds / 1e6;
      node.rotation =
          vm.Quaternion.axisAngle(vm.Vector3(0, 1, 0), s * 1.2) *
          vm.Quaternion.axisAngle(vm.Vector3(1, 0, 0), 0.5);
      // A fixed step, not the wall clock's.
      scene.update(1 / 30);
    },
    camera: PerspectiveCamera(
      position: vm.Vector3(0, 1.2, -3.2),
      target: vm.Vector3.zero(),
    ),
  );
}
