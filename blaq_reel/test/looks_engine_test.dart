import 'dart:ui' as ui;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart' show exampleSpec, exampleTake, narratedHost;

/// The colour of the pixel at [x], [y] of [image] (stage units at 1:1).
Future<Color> _pixel(WidgetTester tester, ui.Image image, int x, int y) async {
  final bytes = await tester.runAsync(
    () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
  );
  final i = (y * image.width + x) * 4;
  return Color.fromARGB(
    bytes!.getUint8(i + 3),
    bytes.getUint8(i),
    bytes.getUint8(i + 1),
    bytes.getUint8(i + 2),
  );
}

/// A screen of three bands: a red top, a green middle, a blue foot.
class _Bands extends StatelessWidget {
  const _Bands();

  @override
  Widget build(BuildContext context) => Column(
    children: const [
      Expanded(
        child: ColoredBox(color: Color(0xFFFF0000), child: SizedBox.expand()),
      ),
      Expanded(
        child: ColoredBox(color: Color(0xFF00FF00), child: SizedBox.expand()),
      ),
      Expanded(
        child: ColoredBox(color: Color(0xFF0000FF), child: SizedBox.expand()),
      ),
    ],
  );
}

/// A reel of one screen filling a wide frame (zoomed until it covers it),
/// with a spotlight on [box] at 1 s that pulls by [pull].
Reel _filling(Rect box, {double? pull, bool cover = true}) {
  const phone = Size(393, 852);
  final stage = Format.wide.logical;
  final zoom = stage.width / phone.width;
  return Reel(
    name: 'fill',
    format: Format.wide,
    backdrop: const Backdrop(
      top: Color(0xFFFFFFFF),
      bottom: Color(0xFFFFFFFF),
      vignette: 0,
    ),
    scenes: [
      Scene(
        name: 'a',
        length: 4.s,
        camera: Camera.still(CameraPose(zoom: zoom)),
        layers: [
          Layer.screen(
            const _Bands(),
            device: Device.iphone.shaped(radius: 0, edge: false),
            spotlights: [
              Spotlight(
                box: box,
                at: 1.s,
                until: 3.s,
                zoom: 1,
                dim: 0,
                ring: 0,
                pull: pull,
                keepCovered: cover,
              ),
            ],
          ),
        ],
      ),
    ],
  );
}

Future<Color> _centre(WidgetTester tester, Reel reel, Duration t) async {
  final r = ReelRenderer(tester, reel, host: narratedHost);
  await r.mount();
  await r.seek(t);
  final image = await r.capture(scale: 1 / reel.format.pixelRatio);
  final c = await _pixel(tester, image, image.width ~/ 2, image.height ~/ 2);
  image.dispose();
  await r.close();
  return c;
}

void main() {
  group('the beats of a reel', () {
    final plan = narrationPlan(exampleSpec(), exampleTake(), format: 'wide');
    final beats = LookBeats.fromPlan(plan);

    test('list the chapters, in order, each running to the next', () {
      expect([for (final s in beats.steps) s.n], [1, 2, 3]);
      expect(beats.steps.first.name, 'Say it');
      for (var i = 1; i < beats.steps.length; i++) {
        expect(beats.steps[i - 1].e, beats.steps[i].s);
      }
      expect(beats.steps.last.e, beats.end);
    });

    test('put the payoff at the last chapter when there are three', () {
      expect(beats.payoff, beats.steps.last.s);
      expect(beats.stepAt(beats.payoff + 1)!.n, 3);
      expect(beats.stepAt(-1), isNull);
    });

    test('with fewer chapters the payoff is the last couple of lines', () {
      final spec = exampleSpec();
      for (final l in (spec['lines']! as List).cast<Map<String, Object?>>()) {
        l.remove('chapter');
      }
      final plain = LookBeats.fromPlan(
        narrationPlan(spec, exampleTake(), format: 'wide'),
      );
      expect(plain.steps, isEmpty);
      final lines = plain.lines;
      expect(plain.payoff, lines[lines.length - 2].s);
    });

    test('know when the screen changes, not counting the end card', () {
      expect(beats.cuts, isNotEmpty);
      expect(beats.cuts, orderedEquals([...beats.cuts]..sort()));
      expect(beats.cuts.every((c) => c < beats.end + 1e-6), isTrue);
      final c = beats.cuts.first;
      expect(beats.sinceCut(c + 0.5), closeTo(0.5, 1e-9));
      expect(beats.sinceCut(c - 0.01), double.infinity);
      expect(beats.untilCut(c - 0.25), closeTo(0.25, 1e-9));
      expect(beats.cutsBy(c + 0.01), 1);
    });

    test('know the lines, the words and the anchors', () {
      expect(beats.lines, isNotEmpty);
      final line = beats.lines[2];
      expect(beats.lineAt(line.s + 0.01), same(line));
      expect(beats.lineIndexAt(line.s - 1e-3), 1);
      expect(beats.lineAt(-5), isNull);
      expect(beats.anchors, isNotEmpty);
      expect(beats.anchors, orderedEquals([...beats.anchors]..sort()));
      final a = beats.anchors[1];
      expect(beats.sinceAnchor(a + 0.2), closeTo(0.2, 1e-9));
      expect(beats.anchorsBy(a + 0.01), 2);
      final w = line.words[1];
      expect(beats.sinceWord(w.s + 0.1), closeTo(0.1, 1e-9));
      final before = beats.lines[0].words.length + beats.lines[1].words.length;
      expect(beats.wordsBy(w.s + 0.01), before + 2);
      expect(line.words.any((w) => w.anchor), isTrue);
    });

    test('say how far through the voice a moment is', () {
      expect(beats.progress(beats.intro), 0);
      expect(beats.progress(beats.end), 1);
      expect(beats.progress(beats.end + 50), 1);
    });

    test('are empty for a painter drawn without a plan', () {
      expect(LookBeats.none.steps, isEmpty);
      expect(LookBeats.none.sinceCut(3), double.infinity);
      expect(LookBeats.none.progress(3), 0);
    });
  });

  group('a track times another', () {
    test('multiplies the two at every moment', () {
      final a = Track.from(1).to(2.s, 0, Ease.linear);
      final b = Track.from(0).to(1.s, 1, Ease.linear);
      final both = a.times(b);
      expect(both.at(Duration.zero), 0);
      expect(both.at(500.ms), closeTo(0.75 * 0.5, 1e-9));
      expect(both.at(1.s), closeTo(0.5, 1e-9));
      expect(both.at(2.s), 0);
    });
  });

  group('a camera pose with a distance', () {
    test('has a deeper perspective than the camera\'s own', () {
      // Given a point toward the camera, and the same camera
      final camera = Camera.still(const CameraPose());
      const stage = Size(640, 360);
      Offset corner(CameraPose pose) {
        final m = camera.project(
          pose: pose,
          stage: stage,
          size: const Size(200, 200),
          motion: const MotionPose(z: 300),
        );
        return MatrixUtils.transformPoint(m, Offset.zero);
      }

      // When the eye is nearer than the camera's 1100
      final far = corner(const CameraPose());
      final near = corner(const CameraPose(distance: 700));
      // Then a point 300 units toward it lands further from the middle
      final middle = Offset(stage.width / 2, stage.height / 2);
      expect((near - middle).distance, greaterThan((far - middle).distance));
      // And the pose keeps its distance through a transition's nudge
      expect(const CameraPose(distance: 700).nudged(zoom: 1.1).distance, 700);
    });
  });

  group('a device', () {
    test('is reshaped without losing its size or padding', () {
      final square = Device.iphone.shaped(radius: 0, edge: false);
      expect(square.radius, 0);
      expect(square.edge, isFalse);
      expect(square.size, Device.iphone.size);
      expect(square.padding, Device.iphone.padding);
      expect(Device.iphone.unshadowed.edge, isTrue);
      expect(square.unshadowed.edge, isFalse);
    });
  });

  group('a spotlight with a pull', () {
    testWidgets('follows a part at zoom 1, and a screen filling the frame '
        'keeps filling it', (tester) async {
      // Given a screen of red, green and blue thirds, zoomed until it covers
      // a wide frame (the frame shows a band of the green middle)
      final before = await _centre(
        tester,
        _filling(const Rect.fromLTWH(0, 0.02, 1, 0.1), pull: 1),
        500.ms,
      );
      expect(before.g, greaterThan(0.9), reason: 'the middle at rest');
      // When a spotlight pulls toward the foot, then the top
      final foot = await _centre(
        tester,
        _filling(const Rect.fromLTWH(0, 0.9, 1, 0.08), pull: 1),
        2.s,
      );
      final top = await _centre(
        tester,
        _filling(const Rect.fromLTWH(0, 0.01, 1, 0.08), pull: 1),
        2.s,
      );
      // Then the frame has moved down the screen, and up it
      expect(foot.b, greaterThan(0.9), reason: 'the foot reached');
      expect(top.r, greaterThan(0.9), reason: 'the top reached');
    });

    testWidgets('without a pull a zoom of 1 does not move the camera', (
      tester,
    ) async {
      final c = await _centre(
        tester,
        _filling(const Rect.fromLTWH(0, 0.9, 1, 0.08)),
        2.s,
      );
      expect(c.g, greaterThan(0.9));
    });

    testWidgets('lets the part rest above or below the middle', (tester) async {
      // Given a spotlight on the line between the red and the green, which
      // a pull alone would bring to the middle of the frame
      Reel resting(Offset rest) {
        final reel = _filling(const Rect.fromLTWH(0, 0.33, 1, 0.01), pull: 1);
        final layer = reel.scenes.first.layers.first;
        final spot = layer.spotlights.first;
        return Reel(
          name: 'rest',
          format: Format.wide,
          backdrop: reel.backdrop,
          scenes: [
            Scene(
              name: 'a',
              length: 4.s,
              camera: reel.scenes.first.camera,
              layers: [
                Layer.screen(
                  const _Bands(),
                  device: layer.device!,
                  spotlights: [
                    Spotlight(
                      box: spot.box,
                      at: spot.at,
                      until: spot.until,
                      zoom: 1,
                      dim: 0,
                      ring: 0,
                      pull: 1,
                      keepCovered: true,
                      rest: rest,
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
      }

      // When it is asked to rest a fifth of the frame below the middle, then
      // above it
      final below = await _centre(tester, resting(const Offset(0, 0.2)), 2.s);
      final above = await _centre(tester, resting(const Offset(0, -0.2)), 2.s);
      // Then the middle of the frame is above the line (red) in the first,
      // and below it (green) in the second
      expect(below.r, greaterThan(0.9));
      expect(below.g, lessThan(0.2));
      expect(above.g, greaterThan(0.9));
    });

    testWidgets('stops at the screen edge, so no ground shows', (tester) async {
      // Given a pull toward the very top of a screen that fills the frame
      final reel = _filling(const Rect.fromLTWH(0, 0, 1, 0.01), pull: 1);
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      await r.seek(2.s);
      final image = await r.capture(scale: 1 / reel.format.pixelRatio);
      // Then the top row of the frame is the screen's red, not the white
      // ground
      final top = await _pixel(tester, image, image.width ~/ 2, 1);
      expect(top.r, greaterThan(0.9));
      expect(top.g, lessThan(0.2));
      image.dispose();
      await r.close();
    });
  });
}
