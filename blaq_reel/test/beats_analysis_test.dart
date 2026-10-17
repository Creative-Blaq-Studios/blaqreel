import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:blaq_reel/beats.dart';
import 'package:flutter_test/flutter_test.dart';

import 'beats_synth.dart';

/// How many of the true [beats] have a found beat within [within] seconds.
int _found(BeatGrid grid, List<double> beats, {double within = 0.025}) =>
    beats.where((t) => grid.beats.any((b) => (b - t).abs() <= within)).length;

void main() {
  group('Given a click or a kick drum on every beat', () {
    for (final bpm in [90.0, 120.0, 128.0]) {
      for (final kind in ['click', 'kick']) {
        test('when heard at $bpm BPM ($kind), then the tempo is within 1 BPM '
            'and every beat within 25 ms', () {
          // Given the track, with its first beat off the frame grid
          final track = kind == 'click'
              ? clickTrack(bpm, 30, start: 0.337)
              : kitTrack(bpm, 30, start: 0.337);
          // When analysed
          final grid = analyzeBeats(track.samples);
          // Then the tempo and the beats are those it was made with
          expect(grid.bpm, closeTo(bpm, 1));
          expect(_found(grid, track.beats), track.beats.length);
          expect(grid.isConfident, isTrue);
          // And it names the other readings, not the one it chose
          expect(grid.alternatives, isNot(contains(closeTo(bpm, 1))));
        });
      }
    }

    test('when a drum kit plays hats between the kicks, then the beats are '
        'the kicks', () {
      // Given hats as loud as the kicks in the spectrogram
      final track = kitTrack(100, 40, start: 0.337, hats: true);
      // When analysed
      final grid = analyzeBeats(track.samples);
      // Then the beats are on the kicks and not half a beat off
      expect(grid.bpm, closeTo(100, 1));
      expect(_found(grid, track.beats), greaterThan(track.beats.length - 3));
    });
  });

  group('Given a tempo outside 70 to 180', () {
    test('when slower, then the double is named and the clicks are beats', () {
      // Given 60 BPM
      final track = clickTrack(60, 40);
      // When analysed
      final grid = analyzeBeats(track.samples);
      // Then it reads 120 BPM, with every click one of its beats
      expect(grid.bpm, closeTo(120, 1));
      expect(grid.alternatives, contains(closeTo(60, 1)));
      expect(_found(grid, track.beats), track.beats.length);
    });

    test('when faster, then the half is named and every other click is a '
        'beat', () {
      // Given 200 BPM
      final track = clickTrack(200, 40);
      // When analysed
      final grid = analyzeBeats(track.samples);
      // Then it reads 100 BPM, with the doubled reading as an alternative
      expect(grid.bpm, closeTo(100, 1));
      expect(grid.alternatives, contains(closeTo(200, 1)));
      expect(_found(grid, track.beats) * 2, closeTo(track.beats.length, 3));
    });

    test('when the hats double the pulse, then the slower reading is '
        'listed', () {
      // Given a kick on every beat of 70 and hats between
      final grid = analyzeBeats(kitTrack(70, 40, hats: true).samples);
      // Then 140 and 70 are both named, whichever it leads with
      expect([grid.bpm, ...grid.alternatives], contains(closeTo(70, 1)));
      expect([grid.bpm, ...grid.alternatives], contains(closeTo(140, 1)));
    });
  });

  group('Given a track that does not keep time at first', () {
    test('when it starts with a pad and stray hits, then the beats begin '
        'where the pulse does', () {
      // Given 8 s of a swelling pad and hits off the grid, then 120 BPM
      final x = silence(40);
      final noise = Noise(3);
      for (var i = 0; i < 8 * synthRate; i++) {
        final t = i / synthRate;
        x[i] +=
            0.2 *
                math.sin(2 * math.pi * 110 * t) *
                (0.5 + 0.5 * math.sin(2 * math.pi * 0.2 * t)) +
            0.1 * math.sin(2 * math.pi * 165 * t);
      }
      for (final t in [1.3, 2.9, 3.4, 5.7, 6.1, 7.4]) {
        addClick(x, t, 0.7);
      }
      final truth = <double>[];
      for (var t = 8.25; t < 39.5; t += 0.5) {
        addKick(x, t, 0.8);
        addNoise(x, t + 0.25, 0.25, 0.02, noise);
        truth.add(t);
      }
      // When analysed
      final grid = analyzeBeats(x);
      // Then the tempo is the pulse's, not the intro's
      expect(grid.bpm, closeTo(120, 1));
      // And no beat is laid over the intro
      expect(grid.beats.first, closeTo(8.25, 0.025));
      expect(_found(grid, truth), truth.length);
    });
  });

  group('Given a pulse with some life in it', () {
    test('when the hits wander by 12 ms, then each beat sits on its hit', () {
      // Given kicks played a little early or late
      final x = silence(60);
      final noise = Noise(11);
      final truth = <double>[];
      var i = 0;
      for (var t = 0.4; t < 59.5; t += 0.5, i++) {
        final hit = t + noise.next() * 0.012;
        addKick(x, hit, i % 4 == 0 ? 0.9 : 0.6);
        truth.add(hit);
      }
      // When analysed
      final grid = analyzeBeats(x);
      // Then the tempo is the average and every beat is on its hit
      expect(grid.bpm, closeTo(120, 1));
      expect(_found(grid, truth), truth.length);
    });

    test('when the tempo drifts from 118 to 124, then the beats follow', () {
      // Given a pulse that speeds up
      final x = silence(60);
      final truth = <double>[];
      var t = 0.3;
      while (t < 59.5) {
        addKick(x, t, 0.8);
        truth.add(t);
        t += 60 / (118 + 6 * t / 60);
      }
      // When analysed
      final grid = analyzeBeats(x);
      // Then the tempo is in the range and the beats are the hits
      expect(grid.bpm, inInclusiveRange(118, 124));
      expect(_found(grid, truth), greaterThan(truth.length - 3));
    });

    test('when the first seconds fade in, then those beats are left out', () {
      // Given a fade-in over 15 s
      final track = kitTrack(100, 60, accent: true, hats: true);
      for (var i = 0; i < 15 * synthRate; i++) {
        track.samples[i] *= i / (15 * synthRate);
      }
      // When analysed
      final grid = analyzeBeats(track.samples);
      // Then what is found is on the beat
      expect(grid.bpm, closeTo(100, 1));
      expect(_found(grid, track.beats), grid.beats.length);
      expect(grid.beats.length, greaterThan(track.beats.length * 0.7));
    });

    test('when the pad under it is louder than the kick, then the beats are '
        'within 30 ms', () {
      // Given a kick under a loud chord
      final track = kitTrack(105, 60, accent: true);
      for (var i = 0; i < track.samples.length; i++) {
        final t = i / synthRate;
        track.samples[i] +=
            0.12 * math.sin(2 * math.pi * 220 * t) +
            0.08 * math.sin(2 * math.pi * 277 * t);
      }
      // When analysed
      final grid = analyzeBeats(track.samples);
      // Then they are close to their hits
      expect(grid.bpm, closeTo(105, 1));
      expect(
        _found(grid, track.beats, within: 0.03),
        greaterThan(track.beats.length - 3),
      );
    });
  });

  group('Given bars', () {
    test('when the first beat of each bar is accented, then the bar starts '
        'are those beats and the reading is trusted', () {
      // Given a louder, lower kick on one in four
      final track = kitTrack(120, 40, accent: true, hats: true);
      // When analysed
      final grid = analyzeBeats(track.samples);
      // Then every bar start is a true one
      expect(grid.beatsPerBar, 4);
      expect(grid.downbeats, isNotEmpty);
      for (final d in grid.downbeats) {
        expect(
          track.bars.any((b) => (b - d).abs() < 0.03),
          isTrue,
          reason: 'bar start at $d',
        );
      }
      expect(grid.downbeats.length, greaterThan(track.bars.length - 3));
      expect(grid.barsTrusted, isTrue);
    });

    test('when the accent is on a later beat of the first bar, then the bar '
        'phase follows the accent, not the first beat', () {
      // Given a first bar that is a pickup of two beats
      final track = kitTrack(110, 40, start: 0.3 + 2 * 60 / 110, accent: true);
      // When analysed
      final grid = analyzeBeats(track.samples);
      // Then the bar starts are the accented kicks
      for (final d in grid.downbeats) {
        expect(track.bars.any((b) => (b - d).abs() < 0.03), isTrue);
      }
    });

    test('when the accent comes every third beat, then the bars are in '
        'three', () {
      // Given a waltz: a louder, lower kick on one in three
      final track = kitTrack(108, 40, accent: true, perBar: 3);
      // When analysed
      final grid = analyzeBeats(track.samples);
      // Then the bars are three beats long and start on the accents
      expect(grid.beatsPerBar, 3);
      expect(grid.barsTrusted, isTrue);
      for (final d in grid.downbeats) {
        expect(track.bars.any((b) => (b - d).abs() < 0.03), isTrue);
      }
      expect(grid.downbeats.length, greaterThan(track.bars.length - 3));
    });

    test('when every beat is the same, then it says bar starts are a '
        'guess', () {
      // Given an even kick
      final grid = analyzeBeats(kitTrack(128, 60).samples);
      // Then the beats are found but the bars are not trusted
      expect(grid.isConfident, isTrue);
      expect(grid.barsTrusted, isFalse);
      expect(grid.notes.join(' '), contains('Bar starts are a guess'));
    });

    test('when a snare answers a kick on two and four, then the bars are not '
        'trusted either', () {
      // Given a back beat: no one beat of the bar is the accented one
      final grid = analyzeBeats(
        kitTrack(120, 60, hats: true, snare: true).samples,
      );
      // Then it does not claim a bar start
      expect(grid.barsTrusted, isFalse);
    });
  });

  group('Given sound with no beat in it', () {
    test('when it is silent, then no beats are found, and why', () {
      final grid = analyzeBeats(silence(20));
      expect(grid.hasBeats, isFalse);
      expect(grid.notes.single, contains('silent'));
    });

    test('when it is under four seconds, then it is too short', () {
      final grid = analyzeBeats(clickTrack(120, 3).samples);
      expect(grid.hasBeats, isFalse);
      expect(grid.notes.single, contains('too short'));
    });

    test('when it is noise or a held chord, then there is no steady pulse', () {
      // Given noise
      final noise = Noise(5);
      final hiss = silence(30);
      for (var i = 0; i < hiss.length; i++) {
        hiss[i] = 0.3 * noise.next();
      }
      // And a pad that swells slowly
      final pad = silence(30);
      for (var i = 0; i < pad.length; i++) {
        final t = i / synthRate;
        pad[i] =
            0.3 *
            math.sin(2 * math.pi * 220 * t) *
            (0.6 + 0.4 * math.sin(2 * math.pi * 0.13 * t));
      }
      // Then neither has a beat
      for (final x in [hiss, pad]) {
        final grid = analyzeBeats(x);
        expect(grid.hasBeats, isFalse);
        expect(grid.confidence, 0);
        expect(grid.notes.single, contains('No steady pulse'));
      }
    });
  });

  group('Given the grid', () {
    test('when written and read, then nothing changes', () {
      final grid = analyzeBeats(
        kitTrack(120, 20, accent: true).samples,
      ).forFile('bed.wav', 'abc');
      final back = BeatGrid.fromJson(
        (jsonDecode(jsonEncode(grid.toJson())) as Map).cast<String, Object?>(),
      );
      // Times are kept to the millisecond: what is read is what was written
      expect(back.toJson(), grid.toJson());
      expect(back.beats.length, grid.beats.length);
      expect(back.file, 'bed.wav');
      expect(back.hash, 'abc');
    });

    test('when asked for the nearest, then the earlier of two ties wins', () {
      final grid = regularGrid(120, 10);
      expect(grid.nearestBeat(0.74), 0.5);
      expect(grid.nearestBeat(0.76), 1.0);
      expect(grid.nearestBeat(0.75), 0.5);
      expect(grid.nearestBar(2.9), 2.0);
      expect(grid.barAtOrAfter(2.1), 4.0);
      expect(grid.barAtOrAfter(2.0), 2.0);
      expect(grid.nearestWithin(0.9, 1.0, 1.4), 1.0);
      expect(grid.nearestWithin(0.9, 0.55, 0.9), isNull);
    });

    test('when shifted by the music offset, then times fall earlier', () {
      final shifted = regularGrid(120, 10).shifted(1.25);
      expect(shifted.beats.first, closeTo(0.25, 1e-9));
      expect(shifted.downbeats.first, closeTo(0.75, 1e-9));
      expect(shifted.length, closeTo(8.75, 1e-9));
    });
  });

  group('Given a track file', () {
    late Directory dir;
    late String track;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('blaq_reel_beats');
      track = '${dir.path}/bed.wav';
      File(track).writeAsBytesSync(wavBytes(kitTrack(120, 12).samples));
    });

    tearDown(() => dir.deleteSync(recursive: true));

    test('when listened to twice, then the second time reads the cache', () {
      // Given a decoder that counts its calls
      var heard = 0;
      Float32List decode(String t) {
        heard++;
        return kitTrack(120, 12).samples;
      }

      // When asked twice
      final first = loadBeatsSync(track, decode: decode);
      final second = loadBeatsSync(track, decode: decode);
      // Then it listened once and wrote the cache beside the track
      expect(heard, 1);
      expect(second.bpm, first.bpm);
      expect(File('$track.beats.json').existsSync(), isTrue);
      expect(first.file, 'bed.wav');
    });

    test('when the file changes, then it listens again', () {
      var heard = 0;
      Float32List decode(String t) {
        heard++;
        return kitTrack(100, 12).samples;
      }

      loadBeatsSync(track, decode: decode);
      File(track).writeAsBytesSync(wavBytes(kitTrack(100, 12).samples));
      final grid = loadBeatsSync(track, decode: decode);
      expect(heard, 2);
      expect(grid.bpm, closeTo(100, 1));
    });

    test('when forced, a cache from another version or a broken one is no '
        'obstacle', () {
      var heard = 0;
      Float32List decode(String t) {
        heard++;
        return kitTrack(120, 12).samples;
      }

      loadBeatsSync(track, decode: decode);
      loadBeatsSync(track, decode: decode, force: true);
      expect(heard, 2);
      File('$track.beats.json').writeAsStringSync('{"version": 0}');
      loadBeatsSync(track, decode: decode);
      expect(heard, 3);
      File('$track.beats.json').writeAsStringSync('not json');
      loadBeatsSync(track, decode: decode);
      expect(heard, 4);
    });

    test('when a cache folder is named, then the cache goes there', () {
      final grid = loadBeatsSync(
        track,
        cacheDir: '${dir.path}/out/beats',
        decode: (t) => kitTrack(120, 12).samples,
      );
      expect(grid.hasBeats, isTrue);
      expect(
        File('${dir.path}/out/beats/bed.wav.beats.json').existsSync(),
        isTrue,
      );
      expect(File('$track.beats.json').existsSync(), isFalse);
    });

    test('when there is no such track, then it says so', () {
      expect(
        () => loadBeatsSync('${dir.path}/gone.wav'),
        throwsA(isA<BeatsException>()),
      );
    });

    test('when FFmpeg reads it, then the beats are the real ones', () {
      // Given a track FFmpeg decodes (a WAV, and an MP3 made from it)
      final kit = kitTrack(124, 30, start: 0.337, accent: true, hats: true);
      File(track).writeAsBytesSync(wavBytes(kit.samples));
      final mp3 = '${dir.path}/bed.mp3';
      expect(
        Process.runSync('ffmpeg', [
          '-y', '-loglevel', 'error', '-i', track, //
          '-c:a', 'libmp3lame', '-b:a', '128k', mp3,
        ]).exitCode,
        0,
      );
      // When listened to
      for (final file in [track, mp3]) {
        final grid = loadBeatsSync(file);
        // Then the tempo and the beats survive the codec
        expect(grid.bpm, closeTo(124, 1), reason: file);
        expect(_found(grid, kit.beats), kit.beats.length, reason: file);
      }
    }, skip: hasFfmpeg ? false : 'FFmpeg is not installed');
  });
}
