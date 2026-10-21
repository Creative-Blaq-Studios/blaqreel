// The 3D phone: a generic slab with squircle corners, a graphite rim, a
// black glass front and an optional screen cap (prototype P4's model), sized
// from BlaqReel's Device geometry.
import 'dart:ui' as ui;

import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'geometry.dart';

/// The phone's measurements, in logical points.
class PhoneSpec {
  /// The default: BlaqReel's 393 x 852 screen with a 12 pt bezel.
  const PhoneSpec({
    this.screen = const ui.Size(393, 852),
    this.bezel = 12,
    this.depth = 30,
    this.cornerExtent = 97,
    this.cornerExponent = 3.9,
  });

  /// The screen, in points (BlaqReel's `Device.size`).
  final ui.Size screen;

  /// The bezel round the screen (BlaqReel's `Device.bezel`).
  final double bezel;

  /// The slab's thickness: 30 pt is a real phone's proportion.
  final double depth;

  /// How far a corner's curve runs along each edge. A superellipse of
  /// exponent [cornerExponent] that runs 97 pt matches the look of
  /// BlaqReel's 55 pt continuous corner (fitted to the screen's alpha in P4).
  final double cornerExtent;

  /// The superellipse exponent of the corners (2 is circular).
  final double cornerExponent;

  /// The body: the screen grown by the bezel on every side.
  ui.Size get body =>
      ui.Size(screen.width + 2 * bezel, screen.height + 2 * bezel);

  /// The screen's outline as a Flutter path in screen points (origin
  /// top-left, y down), for clipping a live layer to the glass.
  ui.Path screenPath() =>
      squirclePath(screen.width, screen.height, cornerExtent, cornerExponent);
}

/// The phone as a node tree, with the transforms that put a live layer on
/// its glass.
///
/// Phone-local space: x right, y up, the glass at z = 0 facing -z (toward a
/// camera on the -z side), the back at z = depth. World units, 1 = 100 pt.
class PhoneModel {
  PhoneModel._(this.spec, this.node, this.screenNode, this.screenMaterial);

  /// Builds the phone. The screen cap is hidden until [setScreen] gives it a
  /// texture; with no screen the glass reads as a switched-off display, which
  /// is what a live layer drawn in front of it needs.
  factory PhoneModel.build([PhoneSpec spec = const PhoneSpec()]) {
    const u = stageUnitsPerPoint;
    final sw = spec.screen.width * u, sh = spec.screen.height * u;
    final bw = spec.body.width * u, bh = spec.body.height * u;
    final e = spec.cornerExtent * u, n = spec.cornerExponent;
    final screenOutline = squircle(sw, sh, e, n);
    final bodyOutline = squircle(bw, bh, e + spec.bezel * u, n);
    final depth = spec.depth * u;
    const rf = 0.035, rk = 0.12;

    final graphite = PhysicallyBasedMaterial()
      ..baseColorFactor = linearColor(0x5E6168)
      ..metallicFactor = 0.9
      ..roughnessFactor = 0.30;
    final glass = PhysicallyBasedMaterial()
      ..baseColorFactor = linearColor(0x050506)
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.06;
    // Part lit, part emissive: UI colours hold, and a shadow still shows.
    final screenMat = PhysicallyBasedMaterial()
      ..metallicFactor = 0.0
      ..roughnessFactor = 0.22
      ..baseColorFactor = vm.Vector4(0.8, 0.8, 0.8, 1)
      ..emissiveFactor = vm.Vector4(1, 1, 1, 1)
      ..emissiveStrength = 0.32;

    final phone = Node(name: 'phone');
    phone.add(
      Node(
        name: 'rim',
        mesh: Mesh(rimGeometry(bodyOutline, depth, rf, rk), graphite),
      ),
    );
    phone.add(
      Node(
        name: 'back',
        mesh: Mesh(
          capGeometry(inset(bodyOutline, rk), depth, 1, bw, bh),
          graphite,
        ),
      ),
    );
    phone.add(
      Node(
        name: 'glass',
        mesh: Mesh(capGeometry(inset(bodyOutline, rf), 0, -1, bw, bh), glass),
      ),
    );
    final screen = Node(
      name: 'screen',
      mesh: Mesh(capGeometry(screenOutline, -0.002, -1, sw, sh), screenMat),
    )..visible = false;
    phone.add(screen);
    return PhoneModel._(spec, phone, screen, screenMat);
  }

  /// The measurements it was built from.
  final PhoneSpec spec;

  /// The root node: place the phone with its `localTransform`.
  final Node node;

  /// The screen cap, 0.2 pt above the glass.
  final Node screenNode;

  /// The screen cap's material.
  final PhysicallyBasedMaterial screenMaterial;

  /// Shows [texture] on the 3D screen (a baked screen), or hides the screen
  /// cap with null (the screen is a live layer drawn in front).
  void setScreen(TextureSource? texture) {
    screenMaterial
      ..baseColorTexture = texture
      ..emissiveTexture = texture;
    screenNode.visible = texture != null;
  }

  /// Screen points (origin top-left of the screen, y down) to phone-local
  /// world units, [lift] points off the glass toward the viewer.
  ///
  /// The default lift of 0.2 pt is where the 3D screen cap sits.
  vm.Matrix4 screenToPhone({double lift = 0.2}) {
    const u = stageUnitsPerPoint;
    final m = vm.Matrix4.identity();
    m.setTranslationRaw(
      -spec.screen.width / 2 * u,
      spec.screen.height / 2 * u,
      -lift * u,
    );
    return m..scaleByVector3(vm.Vector3(u, -u, u));
  }

  /// Screen points to world units, through wherever the phone is now.
  vm.Matrix4 screenToWorld({double lift = 0.2}) =>
      mul([node.globalTransform, screenToPhone(lift: lift)]);

  /// A rectangle given in screen points ([rect], y down), lifted [lift]
  /// points off the glass, to world units: the placement of a detached
  /// widget layer over part of the screen. Its own points (origin top-left)
  /// map onto [rect].
  vm.Matrix4 rectToWorld(ui.Rect rect, {double lift = 0.2}) => mul([
    screenToWorld(lift: lift),
    vm.Matrix4.translationValues(rect.left, rect.top, 0),
  ]);
}
