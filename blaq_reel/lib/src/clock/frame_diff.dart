import 'dart:typed_data';

/// How many values of [a] differ from [b]'s by more than [by] (of 255): two
/// pictures of one frame, as RGBA bytes. Pictures of different lengths
/// differ in every value.
///
/// For checking one way of taking a frame against another (a browser's
/// canvas against the frame read back): the same frame drawn twice by one
/// GPU differs by a level or two at a few edges, and a part missing from
/// one differs by far more over the whole of the part.
int valuesApart(Uint8List a, Uint8List b, {int by = 16}) {
  if (a.length != b.length) return a.length > b.length ? a.length : b.length;
  var apart = 0;
  final whole = a.length - a.length % 4;
  // Four values at a time where the bytes allow it: most pixels are the
  // same in both, and one comparison settles each of those.
  if (a.offsetInBytes % 4 == 0 && b.offsetInBytes % 4 == 0) {
    final wa = a.buffer.asUint32List(a.offsetInBytes, whole ~/ 4);
    final wb = b.buffer.asUint32List(b.offsetInBytes, whole ~/ 4);
    for (var i = 0; i < wa.length; i++) {
      if (wa[i] == wb[i]) continue;
      for (var k = i * 4; k < i * 4 + 4; k++) {
        if ((a[k] - b[k]).abs() > by) apart++;
      }
    }
  } else {
    for (var k = 0; k < whole; k++) {
      if ((a[k] - b[k]).abs() > by) apart++;
    }
  }
  for (var k = whole; k < a.length; k++) {
    if ((a[k] - b[k]).abs() > by) apart++;
  }
  return apart;
}
