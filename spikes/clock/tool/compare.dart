// Compares two runs' raw frames byte for byte.
//
//   dart tool/compare.dart <raw dir A> <raw dir B> [width] [height]
//
// Prints how many frames are identical, and for each that is not: how many
// pixels differ, by how much at most, and where (the box around them).
import 'dart:io';
import 'dart:typed_data';

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('usage: compare.dart <dir A> <dir B> [width] [height]');
    exit(2);
  }
  final a = Directory(args[0]), b = Directory(args[1]);
  final width = args.length > 2 ? int.parse(args[2]) : 1280;
  List<String> names(Directory d) =>
      d
          .listSync()
          .whereType<File>()
          .map((f) => f.uri.pathSegments.last)
          .where((n) => n.endsWith('.rgba'))
          .toList()
        ..sort();
  final na = names(a), nb = names(b);
  final shared = na.where(nb.contains).toList();
  var same = 0;
  final diffs = <String>[];
  for (final n in shared) {
    final x = File('${a.path}/$n').readAsBytesSync();
    final y = File('${b.path}/$n').readAsBytesSync();
    if (x.length == y.length && _equal(x, y)) {
      same++;
      continue;
    }
    diffs.add('$n: ${_describe(x, y, width)}');
  }
  stdout.writeln('A: ${a.path} (${na.length} frames)');
  stdout.writeln('B: ${b.path} (${nb.length} frames)');
  stdout.writeln(
    'compared ${shared.length} frames: $same byte-identical, '
    '${diffs.length} differ',
  );
  for (final d in diffs) {
    stdout.writeln('  $d');
  }
}

bool _equal(Uint8List x, Uint8List y) {
  // Compare eight bytes at a time.
  final n = x.length ~/ 8;
  final xa = x.buffer.asUint64List(x.offsetInBytes, n);
  final ya = y.buffer.asUint64List(y.offsetInBytes, n);
  for (var i = 0; i < n; i++) {
    if (xa[i] != ya[i]) return false;
  }
  for (var i = n * 8; i < x.length; i++) {
    if (x[i] != y[i]) return false;
  }
  return true;
}

String _describe(Uint8List x, Uint8List y, int width) {
  if (x.length != y.length) return 'sizes differ (${x.length} vs ${y.length})';
  var pixels = 0, maxDelta = 0;
  var x0 = 1 << 30, y0 = 1 << 30, x1 = -1, y1 = -1;
  for (var p = 0; p < x.length; p += 4) {
    var d = 0;
    for (var c = 0; c < 4; c++) {
      final v = (x[p + c] - y[p + c]).abs();
      if (v > d) d = v;
    }
    if (d == 0) continue;
    pixels++;
    if (d > maxDelta) maxDelta = d;
    final i = p ~/ 4, px = i % width, py = i ~/ width;
    if (px < x0) x0 = px;
    if (px > x1) x1 = px;
    if (py < y0) y0 = py;
    if (py > y1) y1 = py;
  }
  return '$pixels pixels differ, max channel delta $maxDelta, '
      'within x $x0–$x1, y $y0–$y1';
}
