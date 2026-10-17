import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/src/narration/journey.dart';
import 'package:flutter_test/flutter_test.dart';

const _path = LookPath(
  across: 400,
  down: 50,
  depth: 700,
  wind: true,
  ahead: 2,
  flight: 1.2,
  lead: 0.3,
);

void main() {
  group('a journey', () {
    test('has none when nothing flies, or there is one screen', () {
      expect(Journey.plan([0.s, 4.s], [null, null]), isNull);
      expect(Journey.plan([0.s], [null]), isNull);
    });

    test('flies to each screen a path is given for, ahead of its arrival', () {
      // Given three screens, the second and third arriving by a flight
      final j = Journey.plan([0.s, 4.s, 9.s], [null, _path, _path])!;
      // Then each flight sets off a little before its screen is due and
      // lands by the time its words have begun
      expect(j.flights, hasLength(2));
      final first = j.flights.first;
      expect(first.to, 1);
      expect(first.start, 4.s - 360.ms);
      expect(first.end, 4.8.s);
      expect(j.flights.last.start, greaterThan(first.end));
      // And the screens sit one step apart, the path zigzagging
      expect(j.spot, [0, 1, 2]);
      expect(j.spots[1].x, 400);
      expect(j.spots[2].x, closeTo(0, 1e-9));
      expect(j.spots[2].z, -1400);
    });

    test('a screen a push brings shares the one before it', () {
      final j = Journey.plan([0.s, 3.s, 6.s], [null, null, _path])!;
      expect(j.spot, [0, 0, 1]);
      expect(j.arrivesFlying(1), isFalse);
      expect(j.arrivesFlying(2), isTrue);
      expect(j.leavesFlying(1), isTrue);
      expect(j.leavesFlying(0), isFalse);
    });

    test('flights never overlap, and are never over in a blink', () {
      // Given two screens due half a second apart
      final j = Journey.plan([0.s, 4.s, 4.5.s], [null, _path, _path])!;
      final (a, b) = (j.flights[0], j.flights[1]);
      expect(b.start, greaterThanOrEqualTo(a.end));
      expect(a.end - a.start, greaterThanOrEqualTo(450.ms));
      expect(b.end - b.start, greaterThanOrEqualTo(450.ms));
    });

    test('travel runs from spot to spot, and rests between flights', () {
      final j = Journey.plan([0.s, 4.s, 9.s], [null, _path, _path])!;
      expect(j.travel(1.s), 0);
      final f = j.flights.first;
      expect(j.travel(f.start + 600.ms), allOf(greaterThan(0), lessThan(1)));
      expect(j.travel(f.end + 1.s), 1);
      expect(j.travel(20.s), 2);
      expect(j.at(0.5).z, closeTo(-350, 1e-9));
    });

    test('the camera surges and banks only while it flies', () {
      final j = Journey.plan([0.s, 4.s], [null, _path])!;
      final f = j.flights.first;
      expect(j.surge(1.s), 1);
      expect(j.bank(1.s), 0);
      expect(j.surge(8.s), 1);
      // At its fastest it has surged and banked as far as the path says
      var most = 1.0, lean = 0.0;
      for (var i = 0; i < 100; i++) {
        final t = f.start + (f.end - f.start) * (i / 100);
        most = most < j.surge(t) ? j.surge(t) : most;
        lean = lean < j.bank(t) ? j.bank(t) : lean;
      }
      expect(most, closeTo(1 + _path.surge, 0.005));
      expect(lean, closeTo(_path.bank, 0.05));
    });

    test('what is ahead is dim, what is under the camera shows, what it has '
        'passed is gone', () {
      final j = Journey.plan([0.s, 4.s, 9.s], [null, _path, _path])!;
      expect(j.visible(0, 0, 2), 1);
      final next = j.visible(1, 0, 2);
      expect(next, allOf(greaterThan(0.2), lessThan(0.9)));
      expect(j.visible(2, 0, 2), lessThan(next));
      expect(j.visible(3, 0, 2), 0);
      expect(j.visible(0, 1, 2), 0);
      expect(j.visible(0, 0.5, 2), closeTo(1 - 0.5 / 0.55, 1e-9));
    });

    test('a screen sits where its spot is and moves with the camera', () {
      final j = Journey.plan([0.s, 4.s], [null, _path])!;
      final first = j.motion(0), second = j.motion(1);
      // At rest the first is on the camera, the second ahead of it
      expect(first.z.at(Duration.zero), 0);
      expect(second.z.at(Duration.zero), -700);
      expect(second.x.at(Duration.zero), 400);
      // Once the camera has flown, the second is there and the first is
      // behind it, past the camera
      final done = j.flights.first.end + 100.ms;
      expect(second.z.at(done), closeTo(0, 1e-9));
      expect(second.x.at(done), closeTo(0, 1e-9));
      expect(first.z.at(done), closeTo(700, 1e-9));
      // And the first fades as it passes, the second is whole
      expect(first.opacity.at(done), 0);
      expect(second.opacity.at(done), 1);
      // With a little blur at the height of the flight
      expect(second.blur.at(j.flights.first.middle), greaterThan(0));
      expect(second.blur.at(done), 0);
    });

    test('two tracks multiplied are sampled, not eased', () {
      final a = Track.from(1).hold(2.s).to(4.s, 0);
      final b = Track.from(0.5);
      final p = product(a, b, 4.s);
      expect(p.at(1.s), closeTo(0.5, 1e-9));
      expect(p.at(4.s), closeTo(0, 1e-9));
      expect(p.at(3.s), closeTo(a.at(3.s) * 0.5, 0.02));
    });
  });
}
