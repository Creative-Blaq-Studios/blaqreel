import 'package:blaq_reel/shot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

void main() {
  // The Say it shot's own course: off the glass, up-left, then up-right.
  final path = ShotPath.fromJson([
    {
      't': 1.2,
      'at': [0, 0, 0],
      'out': [0, -10, 120],
    },
    {
      't': 2.8,
      'at': [-40, -110, 170],
      'handle': [70, -60, 40],
    },
    {
      't': 4.4,
      'at': [60, -190, 240],
      'in': [-40, 30, -20],
    },
  ]);

  double gap(vm.Vector3 a, List<double> b) =>
      (a - vm.Vector3(b[0], b[1], b[2])).length;

  test(
    'given the keys, when the clock reaches each, then the part is there',
    () {
      expect(gap(path.at(0), [0, 0, 0]), lessThan(1e-9));
      expect(gap(path.at(1.2), [0, 0, 0]), lessThan(1e-9));
      expect(gap(path.at(2.8), [-40, -110, 170]), lessThan(0.05));
      expect(gap(path.at(4.4), [60, -190, 240]), lessThan(1e-9));
      expect(gap(path.at(5), [60, -190, 240]), lessThan(1e-9));
    },
  );

  test('given the path, when time runs on, then distance never goes back', () {
    var last = -1.0;
    for (var i = 0; i <= 1000; i++) {
      final d = path.distanceAt(1.2 + 3.2 * i / 1000);
      expect(d, greaterThanOrEqualTo(last - 1e-9));
      last = d;
    }
    expect(last, closeTo(path.length, 1e-9));
  });

  test('given a smooth middle key, when the part passes it, then its speed '
      'does not jump', () {
    const h = 1e-4;
    double speed(double t) => (path.distanceAt(t + h) - path.distanceAt(t)) / h;
    final before = speed(2.8 - 2 * h), after = speed(2.8 + h);
    expect((before - after).abs() / after, lessThan(0.01));
    // And it eases from rest and to rest.
    expect(speed(1.2), lessThan(1));
    expect(speed(4.4 - 2 * h), lessThan(1));
  });

  test('given a smooth middle key, when the part passes it, then the path '
      'has no corner', () {
    const h = 1e-3;
    final a = (path.at(2.8) - path.at(2.8 - h))..normalize();
    final b = (path.at(2.8 + h) - path.at(2.8))..normalize();
    expect(a.dot(b), greaterThan(0.999));
  });
}
