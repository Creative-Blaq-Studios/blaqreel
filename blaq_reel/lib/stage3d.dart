/// The layered 3D stage: a real 3D phone, light and floor drawn by
/// flutter_scene behind live Flutter layers that are painted through the
/// same camera, plus "Make 3D" to bake a layer into the scene.
///
/// A library of its own so that `package:blaq_reel/blaq_reel.dart` does not
/// pull flutter_scene (and Flutter GPU) into every reel. An app that shows
/// it must turn Flutter GPU on (`FLTEnableFlutterGPU` on macOS and iOS).
library;

export 'src/stage3d/flat_transform.dart';
export 'src/stage3d/geometry.dart';
export 'src/stage3d/phone_model.dart';
export 'src/stage3d/stage.dart';
export 'src/stage3d/stage_camera.dart';
export 'src/stage3d/view_space.dart';
