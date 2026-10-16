import 'dart:math' as math;
import 'dart:typed_data';

import 'package:blaq_reel/cli/voice/onsets.dart';
import 'package:blaq_reel/cli/voice/wav.dart';
import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// [seconds] of a 220 Hz tone at [amp] (fraction of full scale), at 16 kHz.
Int16List tone(double seconds, double amp, {int rate = 16000}) {
  final out = Int16List((seconds * rate).round());
  for (var i = 0; i < out.length; i++) {
    out[i] = (amp * 32767 * math.sin(2 * math.pi * 220 * i / rate)).round();
  }
  return out;
}

Pcm silenceThen(List<(double, double, double)> bursts, double total) {
  // Each burst is (start, length, amplitude).
  final out = Int16List((total * 16000).round());
  for (final (start, length, amp) in bursts) {
    out.setAll((start * 16000).round(), tone(length, amp));
  }
  return Pcm(16000, out);
}

void main() {
  group('Pcm', () {
    test('Given samples, when written and read back, then they match', () {
      final pcm = Pcm(24000, Int16List.fromList([0, 1, -1, 32767, -32768]));
      final back = Pcm.parse(pcm.toWav());
      expect(back.rate, 24000);
      expect(back.samples, pcm.samples);
    });

    test('Given a stereo file, when read, then the channels are averaged', () {
      // A 16-bit stereo header followed by two frames.
      final b = ByteData(44 + 8)
        ..setUint32(0, 0x46464952, Endian.little) // RIFF
        ..setUint32(8, 0x45564157, Endian.little) // WAVE
        ..setUint32(12, 0x20746d66, Endian.little) // fmt
        ..setUint32(16, 16, Endian.little)
        ..setUint16(20, 1, Endian.little)
        ..setUint16(22, 2, Endian.little)
        ..setUint32(24, 8000, Endian.little)
        ..setUint16(34, 16, Endian.little)
        ..setUint32(36, 0x61746164, Endian.little) // data
        ..setUint32(40, 8, Endian.little)
        ..setInt16(44, 100, Endian.little)
        ..setInt16(46, 300, Endian.little)
        ..setInt16(48, -50, Endian.little)
        ..setInt16(50, -150, Endian.little);
      final pcm = Pcm.parse(b.buffer.asUint8List());
      expect(pcm.rate, 8000);
      expect(pcm.samples, [200, -100]);
    });

    test('Given a chunk before the data, when read, then it is skipped', () {
      final wav = Pcm(8000, Int16List.fromList([5, 6, 7])).toWav();
      // Slip a LIST chunk of 4 bytes between fmt and data.
      final list = Uint8List.fromList([
        ...wav.sublist(0, 36),
        0x4c, 0x49, 0x53, 0x54, 4, 0, 0, 0, 1, 2, 3, 4, //
        ...wav.sublist(36),
      ]);
      expect(Pcm.parse(list).samples, [5, 6, 7]);
    });

    test('Given something that is not a WAV, then it is refused', () {
      expect(
        () => Pcm.parse(Uint8List.fromList(List.filled(60, 7))),
        throwsFormatException,
      );
    });

    test('Given loud sound, when normalised, then its peak is the target', () {
      final pcm = Pcm(8000, Int16List.fromList([0, 1000, -2000, 500]));
      final n = pcm.normalised(peak: 0.5);
      expect(n.samples.map((s) => s.abs()).reduce(math.max), closeTo(16383, 2));
      expect(n.samples[1], closeTo(8192, 2));
    });
  });

  group('trimming a line', () {
    test('Given silence around speech, when trimmed, then a margin stays', () {
      // 1 s of nothing, 0.5 s of tone, 1 s of nothing, at 16 kHz.
      final pcm = silenceThen([(1.0, 0.5, 0.5)], 2.5);
      final t = pcm.trimmed(head: 0.01, tail: 0.1);
      // 0.01 s before, 0.5 s of tone, 0.1 s after.
      expect(t.pcm.seconds, closeTo(0.61, 0.01));
      expect(t.removed, closeTo(0.99 * 16000, 20));
    });

    test('Given only silence, when trimmed, then it is left whole', () {
      final pcm = Pcm(16000, Int16List(16000));
      final t = pcm.trimmed();
      expect(t.pcm.samples.length, 16000);
      expect(t.removed, 0);
    });
  });

  group('joining a take', () {
    test(
      'Given lines and holds, then each starts after lead, gaps and holds',
      () {
        // Lines of 1 s, 2 s and 0.5 s at 1000 Hz, with holds 0, 0.4, 0.
        final plan = planTake([1000, 2000, 500], [0, 0.4, 0], 1000);
        // Lead 0.35 s; then 1 s + 0.18; then 2 s + 0.18 + 0.4; then 0.5 + 0.18.
        expect(plan.starts, [350, 350 + 1000 + 180, 350 + 1180 + 2000 + 580]);
        expect(plan.total, 350 + 1180 + 2580 + 680);
        expect(plan.startOf(1), closeTo(1.53, 1e-9));
        expect(plan.seconds, closeTo(4.79, 1e-9));
      },
    );

    test('Given lines, when joined, then each sits at its planned start', () {
      final a = Pcm(1000, Int16List.fromList(List.filled(100, 7)));
      final b = Pcm(1000, Int16List.fromList(List.filled(50, 9)));
      final take = joinTake([a, b], [0, 0.1]);
      final plan = planTake([100, 50], [0, 0.1], 1000);
      expect(take.samples.length, plan.total);
      expect(take.samples[plan.starts[0] - 1], 0);
      expect(take.samples[plan.starts[0]], 7);
      expect(take.samples[plan.starts[1]], 9);
      expect(take.samples[plan.starts[1] + 49], 9);
      expect(take.samples[plan.starts[1] + 50], 0);
    });

    test('Given lines at different rates, then joining refuses', () {
      expect(
        () => joinTake(
          [Pcm(1000, Int16List(1)), Pcm(2000, Int16List(1))],
          [0, 0],
        ),
        throwsStateError,
      );
    });
  });

  group('fitting words to the sound', () {
    test(
      'Given times that run late, when snapped, then starts find the sound',
      () {
        // Tone 0.50-0.90 ("one") and 1.30-1.70 ("two"), silence between.
        final pcm = silenceThen([(0.5, 0.4, 0.5), (1.3, 0.4, 0.5)], 2.0);
        final snapped = snapToSound(const [
          HeardWord('one', 0.62, 1.30),
          HeardWord('two', 1.42, 2.0),
        ], pcm);
        expect(snapped[0].s, closeTo(0.5, 0.04));
        expect(snapped[1].s, closeTo(1.3, 0.04));
        // And each word ends where its sound does, not at the next word.
        expect(snapped[0].e, closeTo(0.9, 0.05));
        expect(snapped[1].e, closeTo(1.7, 0.05));
      },
    );

    test('Given no rise near a start, then the model\'s time stays', () {
      // Steady tone all through: nothing to snap to.
      final pcm = Pcm(16000, tone(2, 0.5));
      final snapped = snapToSound(const [HeardWord('a', 1.0, 1.5)], pcm);
      expect(snapped.single.s, 1.0);
    });

    test('Given two words late in one burst, then they keep their order', () {
      final pcm = silenceThen([(0.5, 0.8, 0.5)], 2.0);
      final snapped = snapToSound(const [
        HeardWord('a', 0.6, 0.9),
        HeardWord('b', 0.9, 1.3),
      ], pcm);
      expect(snapped[1].s, greaterThan(snapped[0].s));
      expect(snapped[0].e, greaterThanOrEqualTo(snapped[0].s));
    });

    test('Given nothing heard, then there is nothing to move', () {
      expect(snapToSound(const [], Pcm(16000, tone(1, 0.5))), isEmpty);
    });
  });
}
