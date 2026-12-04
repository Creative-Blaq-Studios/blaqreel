import 'dart:math' as math;

import 'package:blaq_reel/stage3d.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// A homography like the camera's: a tilt with perspective.
Matrix4 _tilted() => Matrix4.identity()
  ..setEntry(3, 0, 0.0004)
  ..setEntry(3, 1, -0.0006)
  ..translateByDouble(40, 30, 0, 1)
  ..rotateZ(0.2)
  ..scaleByDouble(1.3, 1.1, 1, 1);

void main() {
  group('FlatTransform.oversample', () {
    test('a layer at its own size is drawn at its own size', () {
      // Given no transform but a move
      final m = Matrix4.translationValues(12.5, 7, 0);

      // When the oversample is worked out
      final k = FlatTransform.oversample(m, const Size(393, 852));

      // Then the picture is drawn once over
      expect(k, 1);
    });

    test('a layer the camera brings close is drawn larger', () {
      // Given a layer shown at 2.4 times its size
      final m = Matrix4.diagonal3Values(2.4, 2.4, 1);

      // When the oversample is worked out
      final k = FlatTransform.oversample(m, const Size(100, 40));

      // Then the picture is drawn three times over, the next whole number
      expect(k, 3);
    });

    test('perspective counts the part shown largest', () {
      // Given a perspective that enlarges the far corner most
      final m = Matrix4.identity()..setEntry(3, 0, -0.004);

      // When the oversample is worked out
      final k = FlatTransform.oversample(m, const Size(200, 100));

      // Then the corner at x = 200 (w = 0.2, about ×5) sets it, capped at 3
      expect(k, FlatTransform.maxOversample);
    });

    test('a picture is never drawn larger than the clip above keeps', () {
      // Given a phone screen brought close, inside a 540 × 960 frame
      final m = Matrix4.diagonal3Values(2.4, 2.4, 1);

      // When the oversample is worked out with the frame's room
      final k = FlatTransform.oversample(
        m,
        const Size(393, 852),
        room: const Size(540, 960),
      );

      // Then it is drawn once over: twice over would run past the frame,
      // and the engine would cull everything beyond it
      expect(k, 1);
    });

    test('a small part still draws larger when the room allows', () {
      // Given a 100 × 40 part shown at 2.4 times its size in the frame
      final m = Matrix4.diagonal3Values(2.4, 2.4, 1);

      // When the oversample is worked out with the frame's room
      final k = FlatTransform.oversample(
        m,
        const Size(100, 40),
        room: const Size(540, 960),
      );

      // Then it is drawn three times over, as without a room
      expect(k, 3);
    });
  });

  group('FlatTransform', () {
    Future<(Matrix4, Matrix4)> place(
      WidgetTester tester,
      AlignmentGeometry? alignment,
    ) async {
      final flatKey = GlobalKey(), plainKey = GlobalKey();
      Widget box(Key key) => SizedBox(key: key, width: 120, height: 60);
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              Positioned(
                left: 10,
                top: 20,
                child: FlatTransform(
                  transform: _tilted(),
                  alignment: alignment,
                  child: box(flatKey),
                ),
              ),
              Positioned(
                left: 10,
                top: 20,
                child: Transform(
                  transform: _tilted(),
                  alignment: alignment,
                  child: box(plainKey),
                ),
              ),
            ],
          ),
        ),
      );
      Matrix4 of(GlobalKey k) =>
          (k.currentContext!.findRenderObject()! as RenderBox).getTransformTo(
            null,
          );
      return (of(flatKey), of(plainKey));
    }

    testWidgets('places its child exactly where Transform does', (
      tester,
    ) async {
      // Given the same tilt through FlatTransform and through Transform,
      // about the top left and about the centre
      for (final alignment in [null, Alignment.center]) {
        // When both are laid out
        final (flat, plain) = await place(tester, alignment);

        // Then the child's transform to the screen is the same
        for (var i = 0; i < 16; i++) {
          expect(flat.storage[i], closeTo(plain.storage[i], 1e-9));
        }
      }
    });

    testWidgets('paints its child flat, then through the transform', (
      tester,
    ) async {
      // Given a FlatTransform shown at 2.4 times its size
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: FlatTransform(
              key: key,
              transform: Matrix4.diagonal3Values(2.4, 2.4, 1),
              child: const SizedBox(width: 50, height: 20),
            ),
          ),
        ),
      );

      // When its layers are read
      final r = key.currentContext!.findRenderObject()! as RenderFlatTransform;
      final filter = r.debugLayer! as ImageFilterLayer;
      final open = filter.firstChild! as ClipRectLayer;
      final scale = open.firstChild! as TransformLayer;

      // Then the child is drawn three times larger by a pure scale inside
      // an image filter that lays the picture on the transform
      expect(scale.transform!.storage[0], 3);
      expect(scale.transform!.storage[5], 3);
      expect(filter.imageFilter, isNotNull);
      // under a clip that cuts nothing but makes the engine apply the
      // filter before it culls the picture's parts
      expect(open.clipRect!.contains(const Offset(-1e5, 1e5)), isTrue);
    });

    testWidgets('draws a screen taller than a wide stage small enough to fit', (
      tester,
    ) async {
      // Given a 393 × 852 screen facing the camera on a 960 × 540 stage
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                child: FlatTransform(
                  key: key,
                  transform: Matrix4.translationValues(300, 45, 0)
                    ..scaleByDouble(0.53, 0.53, 1, 1),
                  child: const SizedBox(width: 393, height: 852),
                ),
              ),
            ],
          ),
        ),
      );

      // When its layers are read
      final r = key.currentContext!.findRenderObject()! as RenderFlatTransform;
      final filter = r.debugLayer! as ImageFilterLayer;
      final open = filter.firstChild! as ClipRectLayer;
      final scale = open.firstChild! as TransformLayer;

      // Then its flat picture is drawn smaller than its points, by a whole
      // number of 200ths, so all of it lies inside the stage
      final k = scale.transform!.storage[0];
      expect(k, lessThan(1));
      expect(
        k * FlatPlacement.steps,
        closeTo((k * FlatPlacement.steps).roundToDouble(), 1e-9),
      );
      expect(852 * k, lessThanOrEqualTo(540));
    });
  });

  group('FlatPlacement', () {
    const screen = Size(393, 852);
    const wide = Rect.fromLTWH(0, 0, 960, 540);

    // Where [place] puts the child's point [p].
    Offset at(FlatPlacement place, Offset p) => p * place.scale + place.offset;

    // Checks that every point of [screen] that [m] shows on [clip] is drawn
    // inside [clip] where [place] puts it.
    void keepsShown(FlatPlacement place, Matrix4 m, Rect clip) {
      for (var y = 0.0; y <= screen.height; y += screen.height / 40) {
        for (var x = 0.0; x <= screen.width; x += screen.width / 20) {
          final p = Offset(x, y);
          if (!clip.contains(MatrixUtils.transformPoint(m, p))) continue;
          expect(
            clip.contains(at(place, p)),
            isTrue,
            reason: '$p drawn at ${at(place, p)}',
          );
        }
      }
    }

    test('a layer that fits its room is drawn as it always was', () {
      // Given a screen in a 540 × 960 frame
      final m = Matrix4.diagonal3Values(0.6, 0.6, 1);

      // When it is placed
      final place = FlatPlacement.of(
        m,
        screen,
        room: const Size(540, 960),
        clip: const Rect.fromLTWH(0, 0, 540, 960),
      );

      // Then it is drawn at its top left, at its own size
      expect(place.scale, 1);
      expect(place.offset, Offset.zero);
    });

    test('a whole screen on a wide stage is drawn small enough to fit', () {
      // Given a screen facing the camera, all of it on a 960 × 540 stage
      final m = Matrix4.translationValues(200, 20, 0)
        ..scaleByDouble(0.55, 0.55, 1, 1);

      // When it is placed
      final place = FlatPlacement.of(m, screen, room: wide.size, clip: wide);

      // Then it is drawn smaller than its points, by a whole number of
      // 200ths, moved by whole points, and all of it lies on the stage
      expect(place.scale, lessThan(1));
      expect(place.scale, greaterThanOrEqualTo(0.55));
      expect(
        place.scale * FlatPlacement.steps,
        closeTo((place.scale * FlatPlacement.steps).roundToDouble(), 1e-9),
      );
      expect(place.offset.dx, place.offset.dx.roundToDouble());
      expect(place.offset.dy, place.offset.dy.roundToDouble());
      expect(wide.inflate(1e-9).contains(place.rectOf(screen).topLeft), isTrue);
      expect(
        wide.inflate(1e-9).contains(place.rectOf(screen).bottomRight),
        isTrue,
      );
    });

    test('a screen brought close keeps its detail for the part shown', () {
      // Given a screen at twice its size, its lower rows shown on the stage
      final m = Matrix4.translationValues(100, -900, 0)
        ..scaleByDouble(2, 2, 1, 1);

      // When it is placed
      final place = FlatPlacement.of(m, screen, room: wide.size, clip: wide);

      // Then the part shown is drawn at full size or more, moved up by
      // whole points onto the stage
      expect(place.scale, greaterThanOrEqualTo(1));
      expect(place.offset.dy, lessThan(0));
      expect(place.offset.dy, place.offset.dy.roundToDouble());
      keepsShown(place, m, wide);
    });

    test('a tilted screen keeps all it shows on the stage', () {
      // Given a screen turned and seen in perspective on a wide stage
      final m = Matrix4.identity()
        ..setEntry(3, 0, 0.0004)
        ..setEntry(3, 1, -0.0003)
        ..translateByDouble(250, 10, 0, 1)
        ..rotateZ(0.15)
        ..scaleByDouble(0.6, 0.6, 1, 1);

      // When it is placed
      final place = FlatPlacement.of(m, screen, room: wide.size, clip: wide);

      // Then every point the stage shows is drawn inside it
      keepsShown(place, m, wide);
    });
  });

  group('HorizonPlan', () {
    const screen = Size(393, 852);
    const wide = Rect.fromLTWH(0, 0, 960, 540);
    Matrix4 m(List<double> s) => Matrix4.fromList(s);
    // Camera homographies of a phone screen hinged 68° (a test reel) and of
    // the four walls of a tunnel (hinged 87–90°), on a 960 × 540 stage.
    final hinged68 = m([
      -0.1343553268310164, 1.0205300986386427, 0, 0, //
      -0.9172593295975342, -0.35124649274338987, 0, -0.0011145041045508997,
      0, 0, 1, 0, //
      435.37644293906015, 158.18505417358242, 0, 1.4747787485386832,
    ]);
    final walls = [
      m([
        -0.18340227345783824, 1.0083378827975318, 0, -0.00001062360704549078,
        -0.5827695030713339, -0.3375077839476674, 0, -0.0012173449040498638,
        0, 0, 1, 0, //
        478.4509498711095, 168.88078018736667, 0, 1.520676467909681,
      ]),
      m([
        -1.0239564550250286, -0.13238589181597712, 0, -0.000031553833412751335,
        -0.5519796565860955, -0.3221043609862344, 0, -0.00120499230876564,
        0, 0, 1, 0, //
        955.5363764801066, 226.4376473038385, 0, 1.5195270517997683,
      ]),
      m([
        0.16624366762369938, -1.0271534897836894, 0, -0.000010744544491654166,
        -0.5924731984843848, -0.3234862898920905, 0, -0.0012312029430207355,
        0, 0, 1, 0, //
        994.2125289781966, 653.36204436104, 0, 1.5266037567194435,
      ]),
      m([
        1.1066527665974841, 0.18297707554793524, 0, -0.000011667685833764084,
        -0.6603076961391942, -0.30390009053894085, 0, -0.0013351520625050543,
        0, 0, 1, 0, //
        505.6574487805486, 605.6133674080002, 0, 1.5710674788934877,
      ]),
    ];

    // The w the engine finds at [q] mapping it back through [h] (signed
    // so the layer's own points are positive): what must not go negative.
    double backW(Matrix4 h, Offset q) {
      final s = h.storage;
      final n0 = s[1] * s[7] - s[5] * s[3];
      final n1 = s[4] * s[3] - s[0] * s[7];
      final n2 = s[0] * s[5] - s[4] * s[1];
      final c = MatrixUtils.transformPoint(h, screen.center(Offset.zero));
      final sign = (n0 * c.dx + n1 * c.dy + n2).sign;
      return sign * (n0 * q.dx + n1 * q.dy + n2);
    }

    List<Offset> corners(Rect r) => [
      r.topLeft,
      r.topRight,
      r.bottomLeft,
      r.bottomRight,
    ];

    // Checks [plan] for a [screen] layer drawn through [h] under [clip],
    // its flat picture drawn over [flat] (at the top left by default).
    void holds(HorizonPlan plan, Matrix4 h, Rect clip, {Rect? flat}) {
      final turn = plan.turn ?? Matrix4.identity();
      final onto = turn.clone()..multiply(h);
      // Every corner of its clip maps back in front of the eye.
      for (final q in corners(plan.clip)) {
        expect(backW(onto, q), greaterThan(0), reason: 'corner $q');
      }
      // It overlaps the flat picture.
      expect(plan.clip.overlaps(flat ?? Offset.zero & screen), isTrue);
      // And every point of the layer the stage shows, but for a hair at
      // the horizon.
      for (var y = 0.0; y <= screen.height; y += screen.height / 40) {
        for (var x = 0.0; x <= screen.width; x += screen.width / 20) {
          final p = Offset(x, y);
          final seen = MatrixUtils.transformPoint(h, p);
          if (!clip.contains(seen)) continue;
          if (backW(h, seen) < 2e-3) continue;
          final laid = MatrixUtils.transformPoint(onto, p);
          expect(
            plan.clip.inflate(1e-6).contains(laid),
            isTrue,
            reason: '$p laid at $laid, outside ${plan.clip}',
          );
          // and, laid into a pass of its own, inside the stage's rect
          if (plan.turn != null) {
            expect(clip.inflate(1).contains(laid), isTrue, reason: '$laid');
          }
        }
      }
    }

    test('a layer whose horizon is off the stage needs nothing', () {
      // Given a phone tilted gently back (its horizon far above the stage)
      final h = Matrix4.identity()
        ..setEntry(3, 1, -0.0002)
        ..translateByDouble(280, 40, 0, 1);

      // When it is planned
      final plan = HorizonPlan.of(h, screen, wide);

      // Then it is drawn as before
      expect(plan, isNull);
    });

    test('a screen hinged 68° is clipped clear of its horizon', () {
      // Given the stage's corners past the screen's horizon
      expect(corners(wide).where((q) => backW(hinged68, q) <= 0), isNotEmpty);

      // When it is planned
      final plan = HorizonPlan.of(hinged68, screen, wide)!;

      // Then the engine's clip is clear of it, and holds all it shows
      holds(plan, hinged68, wide);
    });

    test('the walls of a tunnel are clipped straight or moved whole', () {
      for (final h in walls) {
        // Given a wall seen almost edge on
        // When it is planned
        final plan = HorizonPlan.of(h, screen, wide)!;

        // Then it is laid straight, or moved by whole points (so its
        // pass maps pixels one to one)
        if (plan.turn case final turn?) {
          final s = turn.storage;
          expect([s[0], s[1], s[4], s[5]], [1, 0, 0, 1]);
          expect(s[12], s[12].roundToDouble());
          expect(s[13], s[13].roundToDouble());
        }
        holds(plan, h, wide);
      }
    });

    test('the walls of a tunnel hold where their picture is placed', () {
      for (final h in [hinged68, ...walls]) {
        // Given a wall whose flat picture is placed to fit the wide stage
        final place = FlatPlacement.of(h, screen, room: wide.size, clip: wide);
        final flat = place.rectOf(screen);
        expect(wide.inflate(1e-9).contains(flat.topLeft), isTrue);

        // When it is planned round that picture
        final plan = HorizonPlan.of(h, screen, wide, flat: flat)!;

        // Then it holds
        holds(plan, h, wide, flat: flat);
      }
    });

    test('a wall seen slanted is turned until its horizon is level', () {
      // Given a phone on a tunnel wall turned 30° about the view, its
      // horizon slanting across the stage close to its far end
      final h = _wall(30, 150);

      // When it is planned
      final plan = HorizonPlan.of(h, screen, wide)!;

      // Then it is turned by other than a quarter, and still holds
      final s = plan.turn!.storage;
      expect(s[1], isNot(s[1].roundToDouble()));
      holds(plan, h, wide);
    });

    test('any steep wall the camera can see is planned to hold', () {
      for (final turn in <double>[0, 10, 30, 45, 60, 80, 120, 200, 300]) {
        for (final away in <double>[150, 300, 600]) {
          for (final near in <double>[300, 800]) {
            // Given a wall at that turn, distance and depth
            final h = _wall(turn, away, near: near);
            // When it is planned
            final plan = HorizonPlan.of(h, screen, wide);
            // Then nothing needs doing, or the plan holds
            if (plan == null) {
              for (final q in corners(wide)) {
                expect(backW(h, q), greaterThan(0));
              }
            } else if (plan.clip.isEmpty) {
              // (none of it on the stage: nothing to draw)
              for (var y = 0.0; y <= 852; y += 21.3) {
                for (var x = 0.0; x <= 393; x += 19.65) {
                  final seen = MatrixUtils.transformPoint(h, Offset(x, y));
                  final w = h.storage[3] * x + h.storage[7] * y + h.storage[15];
                  expect(w > 0 && wide.contains(seen), isFalse);
                }
              }
            } else {
              holds(plan, h, wide);
            }
          }
        }
      }
    });
  });
  group('RenderFlatTransform on a browser\'s canvas', () {
    // Each point of [target] taken back through [m], as the engine does
    // when it clips what is under the filter.
    List<Offset> back(Matrix4 m, Rect target) {
      final inv = Matrix4.inverted(m);
      return [
        for (final q in [
          target.topLeft,
          target.topRight,
          target.bottomLeft,
          target.bottomRight,
          target.center,
        ])
          MatrixUtils.transformPoint(inv, q),
      ];
    }

    test('Given no transform, then the room is the target, a point wider', () {
      // When
      final room = RenderFlatTransform.canvasRoom(
        Matrix4.identity(),
        const Rect.fromLTWH(10, 20, 100, 50),
      );

      // Then
      expect(room, const Rect.fromLTRB(9, 19, 111, 71));
    });

    test('Given a tilt with perspective, then the room holds every point '
        'the filter brings onto the target', () {
      // Given
      final m = _tilted();
      const target = Rect.fromLTWH(0, 0, 393, 852);

      // When
      final room = RenderFlatTransform.canvasRoom(m, target);

      // Then
      expect(room, isNotNull);
      for (final p in back(m, target)) {
        expect(room!.contains(p), isTrue, reason: '$p in $room');
      }
      // Whole points, so the drawing under the filter stays on the grid.
      for (final v in [room!.left, room.top, room.right, room.bottom]) {
        expect(v, v.roundToDouble());
      }
    });

    test('Given a target reaching the horizon, or a room past the most, '
        'then there is none: the frame is read back instead', () {
      // Given a plane running off to the distance (however far along it,
      // it lands left of x = 100, so a target past that is its horizon), and
      // one shrunk a hundred times (its room would be 10,000 points across)
      final edgeOn = Matrix4.identity()..setEntry(3, 0, 0.01);
      final shrunk = Matrix4.diagonal3Values(0.01, 0.01, 1);

      // Then
      expect(
        RenderFlatTransform.canvasRoom(
          edgeOn,
          const Rect.fromLTWH(0, 0, 200, 50),
        ),
        isNull,
      );
      expect(
        RenderFlatTransform.canvasRoom(
          shrunk,
          const Rect.fromLTWH(0, 0, 100, 100),
        ),
        isNull,
      );
    });

    testWidgets('Given a tilted layer on the canvas, then it is drawn with '
        'room, sure; off the canvas, exactly as before', (tester) async {
      Future<int> pictures() async {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: ClipRect(
              child: Align(
                alignment: Alignment.topLeft,
                child: FlatTransform(
                  transform: _tilted(),
                  child: const SizedBox(
                    width: 120,
                    height: 60,
                    child: ColoredBox(color: Color(0xFF3366FF)),
                  ),
                ),
              ),
            ),
          ),
        );
        final layer = tester.binding.renderViews.first.debugLayer!;
        var n = 0;
        void walk(Layer l) {
          if (l is PictureLayer) n++;
          if (l is ContainerLayer) {
            for (Layer? c = l.firstChild; c != null; c = c.nextSibling) {
              walk(c);
            }
          }
        }

        walk(layer);
        await tester.pumpWidget(const SizedBox());
        return n;
      }

      // When drawn off the canvas, then on it
      final before = await pictures();
      RenderFlatTransform.onCanvas = true;
      addTearDown(() => RenderFlatTransform.onCanvas = false);
      final onCanvas = await pictures();

      // Then one more picture (the room under the filter), and nothing
      // left unsure once the layer is gone
      expect(onCanvas, before + 1);
      expect(RenderFlatTransform.canvasUnsure, isFalse);
    });
  });
}

/// The homography of a 393 × 852 screen lying along a tunnel wall [away]
/// points from the view axis, turned [degrees] about it, its near end
/// [near] points from the eye, on a 960 × 540 stage with a 35° lens.
Matrix4 _wall(double degrees, double away, {double near = 300}) {
  final t = degrees * math.pi / 180;
  final f = 270 / math.tan(35 * math.pi / 360);
  // In the eye's space (x right, y down, z ahead): the wall's normal,
  // the screen's across (x) and its length (y, straight ahead).
  final nx = math.cos(t), ny = math.sin(t);
  final ax = -ny, ay = nx;
  final ox = nx * away - ax * 196.5, oy = ny * away - ay * 196.5;
  // Columns: across, along, origin; rows x, y, w of the projection.
  List<double> project(double x, double y, double z) => [
    f * x + 480 * z,
    f * y + 270 * z,
    z,
  ];
  final a = project(ax, ay, 0);
  final b = project(0, 0, 1);
  final o = project(ox, oy, near);
  // Normalised so w is 1 at the screen's centre.
  final wc = a[2] * 196.5 + b[2] * 426 + o[2];
  return Matrix4.fromList([
    a[0] / wc, a[1] / wc, 0, a[2] / wc, //
    b[0] / wc, b[1] / wc, 0, b[2] / wc,
    0, 0, 1, 0, //
    o[0] / wc, o[1] / wc, 0, o[2] / wc,
  ]);
}
