import 'dart:math' as math;

import 'package:blaq_reel/doc.dart';
import 'package:flutter_test/flutter_test.dart';

SceneDoc _scene({
  CameraLayer? camera,
  List<GroupMove> groups = const [],
  List<PartLayer> parts = const [],
  List<PhoneLayer> more = const [],
}) => SceneDoc(
  name: 'three-d',
  width: 1080,
  height: 1920,
  fps: 30,
  duration: 6,
  camera: camera ?? CameraLayer(),
  phone: PhoneLayer(screen: 'home', groups: [...groups]),
  morePhones: [...more],
  parts: [...parts],
);

double _ease(double x) => x;

void main() {
  group('the camera', () {
    test('given a dolly zoom to 70°, then the frame keeps its size at what '
        'the camera looks at, the camera nearer as the lens widens', () {
      final s = _scene(
        camera: CameraLayer(
          tracks: {
            Prop.distance: PropTrack(Prop.distance)..keys.add(DocKey(0, 20)),
            Prop.fov: PropTrack(Prop.fov)..keys.add(DocKey(0, 35)),
          },
          dolly: const [DollyMove(fov: 70, at: 1, length: 1)],
        ),
      );
      double held(CameraPose c) => c.distance * math.tan(c.fov * math.pi / 360);
      final before = evaluate(s, 0.5).camera, after = evaluate(s, 3).camera;
      expect(after.fov, 70);
      expect(after.distance, lessThan(before.distance));
      expect(held(after), closeTo(held(before), 1e-9));
      expect(held(evaluate(s, 1.4).camera), closeTo(held(before), 1e-9));
    });

    test('given a follow from 1s until 3s, then the aim comes onto the part '
        'and lets go', () {
      final s = _scene(
        camera: CameraLayer(
          follow: const [FollowMove(part: 'part-0', at: 1, until: 3)],
        ),
      );
      expect(evaluate(s, 0.9).follow, isNull);
      expect(evaluate(s, 2).follow?.weight, 1);
      expect(evaluate(s, 2).follow?.part, 'part-0');
      expect(evaluate(s, 3.2).follow?.weight, inExclusiveRange(0, 1));
      expect(evaluate(s, 3.5).follow, isNull);
    });
  });

  group('parts moving together', () {
    List<PartLayer> rows(int n) => [
      for (var i = 0; i < n; i++)
        PartLayer(id: 'part-$i', type: 'Row', lift: 5),
    ];

    test('given a fan, then the hand opens evenly about its middle, rises, '
        'and settles back', () {
      final s = _scene(
        groups: const [GroupMove(kind: GroupKind.fan, at: 1, length: 2)],
        parts: rows(3),
      );
      final open = evaluate(s, 2).parts;
      expect(open.first.lifted, isTrue, reason: 'off the glass for the fan');
      expect(open[0].pose.rotateZ, closeTo(-open[2].pose.rotateZ, 1e-9));
      expect(open[1].pose.rotateZ, closeTo(0, 1e-9));
      expect(open.every((p) => p.pose.z > 0), isTrue);
      final settled = evaluate(s, 3.5).parts;
      expect(
        settled.every((p) => p.pose.z == 0 && p.pose.rotateZ == 0),
        isTrue,
      );
    });

    test('given a deal, then the parts land in turn: none shows before its '
        'turn', () {
      final s = _scene(
        groups: const [GroupMove(kind: GroupKind.deal, at: 1, length: 0.6)],
        parts: rows(3),
      );
      final early = evaluate(s, 1.1).parts;
      expect(early[0].pose.opacity, greaterThan(0));
      expect(early[2].pose.opacity, 0);
      final landed = evaluate(s, 3).parts;
      expect(landed.every((p) => p.pose.z.abs() < 1e-6), isTrue);
      expect(landed.every((p) => p.pose.opacity == 1), isTrue);
    });

    test('given an explode, then each part stands a layer above the last', () {
      final s = _scene(
        groups: const [GroupMove(kind: GroupKind.explode, at: 0, length: 3)],
        parts: rows(3),
      );
      final z = [for (final p in evaluate(s, 1.5).parts) p.pose.z];
      expect(z, [90, 180, 270]);
    });

    test('given a part copying itself 12 times, then the copies arrive in '
        'turn, the same every time', () {
      final s = _scene(
        parts: [
          PartLayer(
            id: 'part-0',
            type: 'Card',
            copies: const CopiesClip(count: 12, at: 1),
          ),
        ],
      );
      final some = evaluate(s, 1.5).parts.first.copies;
      expect(some.length, 12);
      expect(some.where((c) => c.opacity > 0).length, inExclusiveRange(1, 12));
      final all = evaluate(s, 3).parts.first.copies;
      expect(all.every((c) => c.opacity == 1), isTrue);
      expect(
        evaluate(s, 3).parts.first.copies.map((c) => c.x),
        all.map((c) => c.x),
      );
      expect(const CopiesClip(count: 3, at: 0).copiesAt(1, _ease), isNotEmpty);
    });
  });

  group('becoming, across phones and by turning over', () {
    test('given a flip, then the first shows until it is edge on and the '
        'other after', () {
      final s = _scene(
        parts: [
          PartLayer(
            id: 'front',
            type: 'Card',
            becomes: const BecomeClip(
              into: 'back',
              at: 1,
              style: BecomeStyle.flip,
            ),
          ),
          PartLayer(id: 'back', type: 'Code'),
        ],
      );
      PartState p(String id, double t) => evaluate(s, t).part(id)!;
      expect(p('front', 1.2).pose.opacity, 1);
      expect(p('front', 1.2).flip, isTrue);
      expect(p('back', 1.2).pose.opacity, 0);
      expect(p('front', 1.7).pose.opacity, 0);
      expect(p('back', 1.7).pose.opacity, 1);
    });

    test('given a part of one phone becoming a part of another, then the '
        'other phone\'s view knows it is coming (a hand-off)', () {
      final s = _scene(
        more: [PhoneLayer(screen: 'goals', id: 'phone-1')],
        parts: [
          PartLayer(
            id: 'part-0',
            type: 'Row',
            becomes: const BecomeClip(into: 'part-1', at: 1),
          ),
          PartLayer(id: 'part-1', type: 'Row', phone: 'phone-1'),
        ],
      );
      final there = s.view(s.phones[1], words: false);
      final arriving = evaluate(there, 1.5).part('part-1')!;
      expect(arriving.arrivingFrom, 'part-0');
      expect(arriving.arriving, greaterThan(0));
    });
  });
}
