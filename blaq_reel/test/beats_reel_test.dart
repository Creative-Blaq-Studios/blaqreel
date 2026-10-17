import 'dart:io';
import 'dart:ui' show Color;

import 'package:flutter/widgets.dart' show TextEditingController;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'beats_synth.dart';
import 'narrated_test.dart' show exampleSpec, narratedConfig, narratedKit;

const _backdrop = Backdrop(top: Color(0xFF000000), bottom: Color(0xFF000000));

Scene _scene(String name, double seconds) => Scene(
  name: name,
  length: seconds.s,
  camera: Camera.still(const CameraPose()),
);

/// Four scenes of [lengths] (seconds) with 0.9 s swings between: the changes
/// fall at the end of each scene but the last.
Reel _reel(
  List<double> lengths, {
  double pace = 1,
  Set<String> steady = const {},
  Music? music = const Music('bed.mp3'),
}) => Reel(
  name: 'r',
  backdrop: _backdrop,
  scenes: [
    for (final (i, l) in lengths.indexed) _scene(i == 0 ? 'open' : 'beat$i', l),
  ],
  transitions: const [Transition.swing()],
  soundtrack: Soundtrack(music: music),
  pace: pace,
  steady: steady,
);

/// Where the scene changes of [reel] fall in the video, as the moment at
/// [frac] of the way through each transition (1 is its start).
List<double> _changes(Reel reel, {double frac = 0}) => [
  for (var i = 0; i + 1 < reel.scenes.length; i++)
    secondsOf(
      reel.played(reel.timeline[i].end - reel.timeline[i].exit!.length * frac),
    ),
];

void main() {
  // Beats every half second, a bar every two, from 0.
  final grid = regularGrid(120, 90);

  group('Given scene changes near the beats', () {
    test('when snapped, then each moves onto the nearest beat within the '
        'tolerance and no more', () {
      // Given changes at 3.0, 5.1 and 7.2 s (a beat every 0.5 s)
      final reel = _reel([3, 3, 3, 3]);
      expect(_changes(reel), [3.0, 5.1, 7.2]);
      // When snapped to the beat within 0.15 s
      final out = beatSynced(reel, const BeatSetup(snap: BeatUnit.beat), grid);
      // Then 5.1 moves to 5.0; 3.0 is on a beat; 7.2 is 0.2 s from one
      final at = _changes(out);
      expect(at[0], closeTo(3.0, 1e-3));
      expect(at[1], closeTo(5.0, 1e-3));
      expect(at[2], closeTo(7.2, 1e-3));
      // And the reel is as long as it was, the scenes only trading time
      expect(out.length, reel.length);
      expect(out.scenes.map((s) => s.name), reel.scenes.map((s) => s.name));
      expect(out.transitions, reel.transitions);
    });

    test('when the tolerance is wider, then more move', () {
      final out = beatSynced(
        _reel([3, 3, 3, 3]),
        const BeatSetup(snap: BeatUnit.beat, within: 0.25),
        grid,
      );
      expect(_changes(out), [
        closeTo(3.0, 1e-3),
        closeTo(5.0, 1e-3),
        closeTo(7.0, 1e-3),
      ]);
    });

    test('when snapped to bars, then only a bar start will do', () {
      // Given changes at 3.0, 5.1 and 7.2 s, and bars every two seconds
      final out = beatSynced(
        _reel([3, 3, 3, 3]),
        const BeatSetup(snap: BeatUnit.bar, within: 0.25),
        grid,
      );
      // Then none of them is within 0.25 s of an even second but 5.1
      // (4.0 and 6.0 are further): nothing moves
      expect(_changes(out), [
        closeTo(3.0, 1e-3),
        closeTo(5.1, 1e-3),
        closeTo(7.2, 1e-3),
      ]);
      final near = beatSynced(
        _reel([3.9, 3, 3, 3]),
        const BeatSetup(snap: BeatUnit.bar, within: 0.25),
        grid,
      );
      // But 3.9 is 0.1 s from 4.0
      expect(_changes(near).first, closeTo(4.0, 1e-3));
    });

    test('when the start of the transition is the moment, then it is the '
        'start that lands', () {
      // Given the swings starting at 2.1, 4.2 and 6.3 s
      final reel = _reel([3, 3, 3, 3]);
      expect(_changes(reel, frac: 1), [
        closeTo(2.1, 1e-3),
        closeTo(4.2, 1e-3),
        closeTo(6.3, 1e-3),
      ]);
      // When the starts are snapped to the beat
      final out = beatSynced(
        reel,
        const BeatSetup(snap: BeatUnit.beat, at: BeatAt.start),
        grid,
      );
      // Then the first moves to 2.0; the others are 0.2 s off a beat
      expect(_changes(out, frac: 1).first, closeTo(2.0, 1e-3));
      expect(_changes(out, frac: 1)[1], closeTo(4.2, 1e-3));
      expect(out.length, reel.length);
    });

    test('when the middle is the moment, then it is the middle that '
        'lands', () {
      final out = beatSynced(
        _reel([3, 3, 3, 3]),
        const BeatSetup(snap: BeatUnit.beat, at: BeatAt.middle, within: 0.3),
        grid,
      );
      // Middles were 2.55, 4.65, 6.75: 2.5, 4.5 and 6.5 are near
      expect(_changes(out, frac: 0.5), [
        closeTo(2.5, 1e-3),
        closeTo(4.5, 1e-3),
        closeTo(6.5, 1e-3),
      ]);
    });

    test('when a scene would be left no time of its own, then its changes '
        'stay', () {
      // Given a middle scene with 0.2 s to itself between its swings
      final reel = _reel([3, 2, 3, 3]);
      final out = beatSynced(
        reel,
        const BeatSetup(snap: BeatUnit.beat, within: 0.3),
        grid,
      );
      // Then moving its changes would crush it, so it is not moved
      final alone = secondsOf(
        out.scenes[1].length - const Transition.swing().length * 2,
      );
      expect(alone, closeTo(0.2, 1e-3));
      expect(out.scenes[1].length, reel.scenes[1].length);
    });
  });

  group('Given a reel that is paced', () {
    test('when snapped, then it is the video\'s clock the beats are on', () {
      // Given a quarter faster: the changes at 3.0, 5.1 and 7.2 s of the
      // reel come at 2.4, 4.08 and 5.76 s of the video
      final reel = _reel([3, 3, 3, 3], pace: 1.25);
      expect(_changes(reel), [
        closeTo(2.4, 1e-3),
        closeTo(4.08, 1e-3),
        closeTo(5.76, 1e-3),
      ]);
      // When snapped within 0.15 s
      final out = beatSynced(reel, const BeatSetup(snap: BeatUnit.beat), grid);
      // Then 4.08 moves to 4.0, 2.4 to 2.5, and 5.76 to 5.5? No: 0.26 off
      final at = _changes(out);
      expect(at[0], closeTo(2.5, 1e-3));
      expect(at[1], closeTo(4.0, 1e-3));
      expect(at[2], closeTo(5.76, 1e-3));
      expect(out.playedLength, reel.playedLength);
    });

    test('when an opening and an end card keep their own speed, then the '
        'changes beside them still land', () {
      // Given steady scenes at both ends, which keep their length at pace
      final reel = _reel(
        [3, 3, 3, 3],
        pace: 1.25,
        steady: const {'open', 'beat3'},
      );
      final out = beatSynced(
        reel,
        const BeatSetup(snap: BeatUnit.beat, within: 0.2),
        grid,
      );
      for (final t in _changes(out)) {
        expect(
          grid.beats.any((b) => (b - t).abs() < 2e-3),
          isTrue,
          reason: 'change at $t',
        );
      }
      expect(
        secondsOf(out.playedLength),
        closeTo(secondsOf(reel.playedLength), 1e-3),
      );
    });
  });

  group('Given music that starts so a bar lands on the first change', () {
    test('when offset is auto, then the music starts at the first bar at or '
        'after it', () {
      // Given the first change at 3.0 s and bars from 0.3 s every 2 s
      final bars = regularGrid(120, 90, first: 0.3);
      final out = beatSynced(
        _reel([3, 3, 3, 3]),
        const BeatSetup(autoOffset: true),
        bars,
      );
      // Then the music starts 1.3 s in: the bar at 4.3 s falls on 3.0 s
      expect(out.soundtrack.music!.offset, 1.3.s);
      expect(out.soundtrack.music!.path, 'bed.mp3');
      // And nothing else moved
      expect(_changes(out), [
        closeTo(3.0, 1e-3),
        closeTo(5.1, 1e-3),
        closeTo(7.2, 1e-3),
      ]);
    });

    test('when it is set with snapping, then the rest snap to the shifted '
        'beats', () {
      final bars = regularGrid(120, 90, first: 0.3);
      final out = beatSynced(
        _reel([3, 3, 3, 3]),
        const BeatSetup(snap: BeatUnit.beat, autoOffset: true, within: 0.2),
        bars,
      );
      final shifted = bars.shifted(1.3);
      for (final t in _changes(out)) {
        expect(
          shifted.beats.any((b) => (b - t).abs() < 2e-3),
          isTrue,
          reason: 'change at $t',
        );
      }
    });

    test('when a number of seconds is given, then the music starts there and '
        'the beats are read from there', () {
      // Given the music 0.3 s in, so its beats fall on 0.2, 0.7, …
      final out = beatSynced(
        _reel([3, 3, 3, 3]),
        const BeatSetup(snap: BeatUnit.beat, offset: 0.3, within: 0.2),
        grid,
      );
      expect(out.soundtrack.music!.offset, 0.3.s);
      expect(_changes(out)[0], closeTo(3.2, 1e-3));
    });

    test('when the reel has one scene, then there is nothing to place on', () {
      final reel = Reel(
        name: 'one',
        backdrop: _backdrop,
        scenes: [_scene('a', 5)],
        soundtrack: const Soundtrack(music: Music('bed.mp3')),
      );
      final out = beatSynced(reel, const BeatSetup(autoOffset: true), grid);
      expect(out.soundtrack.music!.offset, Duration.zero);
      expect(out.length, reel.length);
    });

    test('when the reel has no music or the music no beats, then it is left '
        'alone', () {
      final bare = _reel([3, 3, 3, 3], music: null);
      expect(
        beatSynced(bare, const BeatSetup(snap: BeatUnit.beat), grid),
        same(bare),
      );
      final reel = _reel([3, 3, 3, 3]);
      expect(
        beatSynced(
          reel,
          const BeatSetup(snap: BeatUnit.beat),
          const BeatGrid.none(),
        ),
        same(reel),
      );
    });
  });

  group('Given a reel mixed with FFmpeg, heard', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('blaq_reel_heard'));

    tearDown(() => dir.deleteSync(recursive: true));

    test('when the music is placed and the scene changes snapped, then the '
        'mix has a bar on the first change and a beat on the next', () {
      // Given a track with an accented kick, bars 2 s apart from 0.337 s
      final track = '${dir.path}/bed.wav';
      final kit = kitTrack(120, 60, start: 0.337, accent: true);
      File(track).writeAsBytesSync(wavBytes(kit.samples));
      final heard = loadBeatsSync(track);
      expect(heard.barsTrusted, isTrue);
      // And a reel of four 8 s scenes: its changes at 8.0, 15.1 and 22.2 s
      final reel = Reel(
        name: 'r',
        backdrop: _backdrop,
        scenes: [for (var i = 0; i < 4; i++) _scene('s$i', 8)],
        transitions: const [Transition.swing()],
        soundtrack: Soundtrack(
          music: Music(track, gain: 0, fadeIn: Duration.zero),
          cues: false,
        ),
      );
      // When the first is put on a bar and the rest snapped to the beat
      final out = beatSynced(
        reel,
        const BeatSetup(snap: BeatUnit.beat, autoOffset: true),
        heard,
      );
      expect(out.soundtrack.music!.offset, const Duration(milliseconds: 337));
      // And mixed, as the renderer does, over a silent picture
      final video = '${dir.path}/v.mp4';
      expect(
        Process.runSync('ffmpeg', [
          '-y', '-loglevel', 'error', //
          '-f', 'lavfi', '-i', 'color=c=black:s=64x64:d=30:r=10',
          '-pix_fmt', 'yuv420p', video,
        ]).exitCode,
        0,
      );
      final mix = '${dir.path}/mix.mp4';
      final args = mixArgs(
        video: video,
        out: mix,
        length: out.playedLength,
        soundtrack: out.soundtrack,
        cues: const [],
        resolve: (s) => s,
      )!;
      expect(Process.runSync('ffmpeg', args).exitCode, 0);
      // Then what is heard in the mix: a bar of the music at 8.0 s, a beat
      // at 15.0 s (moved from 15.1), and 22.2 s where it was (0.2 s off)
      final mixed = loadBeatsSync(mix, cacheDir: '${dir.path}/out');
      bool near(List<double> ts, double t) =>
          ts.any((x) => (x - t).abs() < 0.03);
      expect(near(mixed.downbeats, 8.0), isTrue, reason: 'a bar at 8.0 s');
      expect(near(mixed.beats, 15.0), isTrue, reason: 'a beat at 15.0 s');
      final at = _changes(out);
      expect(at[0], closeTo(8.0, 1e-3));
      expect(at[1], closeTo(15.0, 1e-3));
      expect(at[2], closeTo(22.2, 1e-3));
    }, skip: hasFfmpeg ? false : 'FFmpeg is not installed');
  });

  group('Given a spec that syncs to its music', () {
    late Directory dir;
    late String track;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('blaq_reel_pack');
      track = '${dir.path}/bed.wav';
      File(track).writeAsBytesSync(wavBytes(kitTrack(120, 60).samples));
      // The beats as the command line keeps them for the engine
      loadBeatsSync(
        track,
        cacheDir: '${dir.path}/out/beats',
        decode: (t) => kitTrack(120, 60, start: 0).samples,
      );
    });

    tearDown(() => dir.deleteSync(recursive: true));

    Reel build(Map<String, Object?> extra) =>
        ReelSpec({
          'pack': 'glass',
          'music': track,
          'beats': [
            {'screen': 'home', 'word': 'One'},
            {'screen': 'say', 'word': 'Two'},
            {'screen': 'draft', 'word': 'Three'},
          ],
          'end': {'line': 'Done.'},
          ...extra,
        }).build(
          name: 'promo',
          kit: narratedKit(TextEditingController()),
          config: ReelConfig(
            name: 'test',
            out: '${dir.path}/out',
            colors: narratedConfig.colors,
            fonts: narratedConfig.fonts,
          ),
          format: Format.vertical,
        );

    test('when asked, then the pack\'s changes land on the beat; the beats '
        'list is still the scenes', () {
      // Given the scenes' changes at 5.6 s, and 10.3 s and 15.0 s...
      final plain = build({});
      final synced = build({'beatSync': true});
      // Then the beats list built three beat scenes and an end card
      expect(synced.scenes, hasLength(plain.scenes.length));
      expect(synced.length, plain.length);
      // And the changes moved onto beats of the music (a beat every 0.5 s)
      final moved = _changes(synced);
      expect(moved, isNot(_changes(plain)));
      for (final (i, t) in moved.indexed) {
        final was = _changes(plain)[i];
        expect((t - was).abs(), lessThanOrEqualTo(0.15 + 1e-3));
        if (t != was) {
          expect(t % 0.5, anyOf(closeTo(0, 2e-3), closeTo(0.5, 2e-3)));
        }
      }
    });

    test('when not asked, then a pack\'s scenes are as they were, and its '
        'beats list is not taken for the option', () {
      final plain = build({});
      expect(_changes(build({'beatSync': false})), _changes(plain));
      expect(plain.soundtrack.music!.offset, Duration.zero);
    });

    test('when a narrated spec asks, then its plan and its music follow the '
        'beats', () {
      // Given the Say it spec, its end card to land on a bar
      final reel =
          ReelSpec({
            ...exampleSpec(),
            'beats': true,
            'music': {'file': track, 'endOnBeat': true},
          }).build(
            name: 'no-such-reel',
            kit: narratedKit(TextEditingController()),
            config: ReelConfig(
              name: 'test',
              out: '${dir.path}/out',
              colors: narratedConfig.colors,
              fonts: narratedConfig.fonts,
            ),
            format: Format.wide,
          );
      // Then the music starts into its file by the offset the plan chose...
      final offset = secondsOf(reel.soundtrack.music!.offset);
      expect(offset, inInclusiveRange(0, 2));
      // ...and a bar of it is playing as the end card arrives
      final grid = loadBeatsSync(track, cacheDir: '${dir.path}/out/beats');
      final arrival = secondsOf(reel.timeline.last.start);
      expect(
        grid.downbeats.any((b) => (b - (arrival + offset)).abs() < 2e-3),
        isTrue,
        reason: 'end card at $arrival, music from $offset',
      );
    });

    test('when offset is auto, then the music starts so a bar lands on the '
        'first change', () {
      final reel = build({
        'music': {'file': track, 'offset': 'auto'},
      });
      final first = _changes(reel).first;
      final offset = secondsOf(reel.soundtrack.music!.offset);
      // The music is on a bar of its own as the first change comes
      final grid = loadBeatsSync(track, cacheDir: '${dir.path}/out/beats');
      expect(offset, inInclusiveRange(0, 2));
      expect(
        grid.downbeats.any((b) => (b - (first + offset)).abs() < 2e-3),
        isTrue,
        reason: 'first change at $first, music from $offset',
      );
    });
  });

  group('Given a spec that names its music as a map', () {
    test('when built, then ReelSpec reads its file and offset', () {
      final reel =
          ReelSpec({
            ...exampleSpec(),
            'music': {'file': 'app_reels/music/bed.mp3', 'offset': 2.5},
          }).build(
            name: 'no-such-reel',
            kit: narratedKit(TextEditingController()),
            config: narratedConfig,
            format: Format.vertical,
          );
      expect(reel.soundtrack.music!.path, 'app_reels/music/bed.mp3');
      expect(reel.soundtrack.music!.offset, 2.5.s);
      // And "none" is still no music
      final none = ReelSpec({...exampleSpec(), 'music': 'none'}).build(
        name: 'no-such-reel',
        kit: narratedKit(TextEditingController()),
        config: narratedConfig,
        format: Format.vertical,
      );
      expect(none.soundtrack.music, isNull);
    });
  });

  group('Given the music a reel plays', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('blaq_reel_sync'));

    tearDown(() => dir.deleteSync(recursive: true));

    ReelConfig config() => ReelConfig(name: 'test', out: '${dir.path}/out');

    test('when it is the placeholder pad or missing, then there is no grid '
        'and no error', () {
      expect(beatGridFor(const Music(Music.pad), config()), isNull);
      expect(beatGridFor(null, config()), isNull);
      expect(beatGridFor(Music('${dir.path}/gone.mp3'), config()), isNull);
    });

    test('when the track was heard before, then its beats come from the '
        'out folder\'s cache', () {
      // Given a track and its cache in <out>/beats, as the command line
      // and the studio write it
      final track = '${dir.path}/bed.wav';
      File(track).writeAsBytesSync(wavBytes(kitTrack(120, 12).samples));
      loadBeatsSync(
        track,
        cacheDir: '${dir.path}/out/beats',
        decode: (t) => kitTrack(120, 12).samples,
      );
      // When the engine asks, with no FFmpeg to be had
      final heard = beatGridFor(
        Music(track),
        ReelConfig(name: 'test', out: '${dir.path}/out', ffmpeg: 'no-ffmpeg'),
      );
      // Then it reads the cache
      expect(heard!.bpm, closeTo(120, 1));
    });
  });
}
