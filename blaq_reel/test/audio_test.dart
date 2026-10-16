import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Span = ({Duration start, Duration end});

_Span _span(num start, num end) => (start: start.s, end: end.s);

String _graph(List<String> args) => args[args.indexOf('-filter_complex') + 1];

void main() {
  String resolve(String s) => '/sfx/$s.wav';

  group('mixArgs', () {
    test('Given nothing to hear, then there is no mix', () {
      expect(
        mixArgs(
          video: 'v.mp4',
          out: 'o.mp4',
          length: 5.s,
          soundtrack: const Soundtrack(),
          cues: const [],
          resolve: resolve,
        ),
        isNull,
      );
    });

    test('Given cues, then each is delayed to its moment', () {
      final args = mixArgs(
        video: 'v.mp4',
        out: 'o.mp4',
        length: 5.s,
        soundtrack: const Soundtrack(cueGain: -6),
        cues: [Cue(1.s, 'tap'), Cue(2500.ms, 'whoosh', gain: 3)],
        resolve: resolve,
      )!;
      final graph = args[args.indexOf('-filter_complex') + 1];
      expect(args, containsAllInOrder(['-i', '/sfx/tap.wav']));
      expect(graph, contains('adelay=1000|1000,volume=-6.0dB'));
      expect(graph, contains('adelay=2500|2500,volume=-3.0dB'));
      expect(graph, contains('loudnorm=I=-16'));
      expect(graph, contains('apad=whole_dur=5.000,atrim=0:5.000'));
      expect(args.last, 'o.mp4');
    });

    test('Given music and voice, then the music ducks under the voice', () {
      final args = mixArgs(
        video: 'v.mp4',
        out: 'o.mp4',
        length: 10.s,
        soundtrack: const Soundtrack(
          music: Music('m.m4a'),
          voice: [VoiceLine(Duration(seconds: 2), 'v1.m4a', 'Hello')],
          cues: false,
        ),
        cues: [Cue(1.s, 'tap')],
        resolve: resolve,
      )!;
      final graph = args[args.indexOf('-filter_complex') + 1];
      expect(graph, contains('sidechaincompress'));
      expect(graph, contains('afade=t=out:st=8.000'));
      expect(graph, isNot(contains('/sfx/tap.wav')));
      expect(args, isNot(contains('/sfx/tap.wav')));
    });
  });

  group('duckStretches', () {
    List<DuckStretch> stretches(
      List<_Span> speech, {
      Duration? length,
      Duration minRise = const Duration(milliseconds: 250),
    }) => duckStretches(speech, length: length ?? 60.s, minRise: minRise);

    test('Given one span, then the music falls 0.2 s before it and is back '
        '0.6 s after it', () {
      expect(stretches([_span(3, 5)]), [const DuckStretch(2.8, 3, 5, 5.6)]);
    });

    test('Given a span at the very start, then the fall cannot begin before '
        'the reel does', () {
      expect(stretches([_span(0.1, 2)]).single.downAt, 0);
      expect(stretches([_span(0, 2)]).single.lowAt, 0);
    });

    test('Given two spans whose padding overlaps, then they are one stretch '
        'held down throughout', () {
      // 5 -> 5.6 release meets 5.3 - 0.2 = 5.1 fall.
      expect(stretches([_span(3, 5), _span(5.3, 7)]), [
        const DuckStretch(2.8, 3, 7, 7.6),
      ]);
    });

    test('Given a gap that would let the music up for less than a quarter '
        'second, then the stretches are one; given a longer gap, two', () {
      // The padding leaves 1.05 s of gap to spare: 0.2 + 0.6 + 0.25.
      expect(stretches([_span(3, 5), _span(5.9, 7)]), hasLength(1));
      expect(stretches([_span(3, 5), _span(6.2, 7)]), hasLength(2));
      expect(
        stretches([_span(3, 5), _span(6.2, 7)], minRise: 1.s),
        hasLength(1),
      );
    });

    test('Given spans far apart, then they stay separate', () {
      expect(stretches([_span(3, 5), _span(10, 12)]), [
        const DuckStretch(2.8, 3, 5, 5.6),
        const DuckStretch(9.8, 10, 12, 12.6),
      ]);
    });

    test('Given spans out of order, then they are sorted first', () {
      expect(stretches([_span(10, 12), _span(3, 5)]).map((d) => d.lowAt), [
        3,
        10,
      ]);
    });

    test('Given a span inside another, then the longer one wins', () {
      expect(stretches([_span(3, 9), _span(4, 5)]), [
        const DuckStretch(2.8, 3, 9, 9.6),
      ]);
    });

    test('Given spans with no length or outside the reel, then they are '
        'dropped or cut to it', () {
      expect(
        stretches([_span(2, 2), _span(8, 7), _span(70, 75)], length: 10.s),
        isEmpty,
      );
      expect(stretches([_span(8, 14)], length: 10.s), [
        const DuckStretch(7.8, 8, 10, 10.6),
      ]);
      expect(stretches([_span(-2, 1)]).single.lowAt, 0);
    });

    test('Given a different lead and release, then the stretch uses them', () {
      final d = duckStretches(
        [_span(3, 5)],
        length: 60.s,
        lead: 500.ms,
        release: 1.s,
      ).single;
      expect([d.downAt, d.lowAt, d.lowUntil, d.upAt], [2.5, 3, 5, 6]);
    });
  });

  group('duckVolumeExpression', () {
    test('Given a depth, then the gain is 10^(-depth/20) at the foot of the '
        'trapezoid', () {
      final e = duckVolumeExpression([const DuckStretch(2.8, 3, 5, 5.6)], 14);
      expect(e, startsWith('pow(10,-0.7*('));
      expect(e, contains('(t-3.000)/0.200+1'));
      expect(e, contains('(5.000-t)/0.600+1'));
      expect(e, contains(',0,1)'));
    });

    test('Given several stretches, then each adds one trapezoid term', () {
      final e = duckVolumeExpression([
        const DuckStretch(2.8, 3, 5, 5.6),
        const DuckStretch(9.8, 10, 12, 12.6),
        const DuckStretch(20, 21, 22, 23),
      ], 12);
      expect(RegExp(r'clip\(').allMatches(e), hasLength(3));
      expect(e, startsWith('pow(10,-0.6*('));
    });

    test('Given a stretch with no fall, then it divides by a millisecond, '
        'never by zero', () {
      final e = duckVolumeExpression([const DuckStretch(0, 0, 2, 2.6)], 14);
      expect(e, contains('(t-0.000)/0.001+1'));
    });
  });

  group('mixArgs with speech', () {
    List<String> mix(
      Soundtrack soundtrack, {
      Duration length = const Duration(seconds: 20),
    }) => mixArgs(
      video: 'v.mp4',
      out: 'o.mp4',
      length: length,
      soundtrack: soundtrack,
      cues: const [],
      resolve: resolve,
    )!;

    final voice = [VoiceLine(Duration.zero, 'take.wav', 'Hello')];

    test('Given music, voice and speech, then the music is keyframed under '
        'exactly those stretches and the compressor is gone', () {
      final graph = _graph(
        mix(
          Soundtrack(
            music: const Music('m.m4a'),
            voice: voice,
            speech: [_span(3, 5), _span(10, 12)],
          ),
        ),
      );
      expect(graph, isNot(contains('sidechaincompress')));
      expect(graph, isNot(contains('asplit')));
      expect(graph, contains("volume='if(isnan(t),1,pow(10,-0.7*("));
      expect(graph, contains(':eval=frame[music]'));
      expect(RegExp(r'clip\(').allMatches(graph), hasLength(2));
      expect(graph, contains('(t-3.000)/0.200+1'));
      expect(graph, contains('(t-10.000)/0.200+1'));
      // Small frames, so the fall is smooth.
      expect(graph, contains('asetnsamples=n=480:p=0'));
      // Music and voice both reach the mix.
      expect(graph, contains('[music][voice]amix=inputs=2'));
    });

    test('Given a duck depth, lead and release, then the expression uses '
        'them', () {
      final graph = _graph(
        mix(
          Soundtrack(
            music: const Music('m.m4a'),
            voice: voice,
            speech: [_span(5, 7)],
            duckDepth: 18,
            duckLead: 400.ms,
            duckRelease: 1.s,
          ),
        ),
      );
      expect(graph, contains('pow(10,-0.9*('));
      expect(graph, contains('(t-5.000)/0.400+1'));
      expect(graph, contains('(7.000-t)/1.000+1'));
    });

    test('Given speech but no voice file, then the music still ducks (the '
        'take is mixed elsewhere)', () {
      final graph = _graph(
        mix(
          Soundtrack(
            music: const Music('m.m4a'),
            cues: false,
            speech: [_span(3, 5)],
          ),
        ),
      );
      expect(graph, contains('eval=frame[music]'));
      expect(graph, isNot(contains('sidechaincompress')));
    });

    test('Given voice and music with no speech, then the compressor ducks as '
        'before', () {
      final graph = _graph(
        mix(Soundtrack(music: const Music('m.m4a'), voice: voice)),
      );
      expect(graph, contains('sidechaincompress'));
      expect(graph, isNot(contains('eval=frame')));
    });

    test('Given ducking switched off, then neither way ducks', () {
      final graph = _graph(
        mix(
          Soundtrack(
            music: const Music('m.m4a'),
            voice: voice,
            speech: [_span(3, 5)],
            duck: false,
          ),
        ),
      );
      expect(graph, isNot(contains('sidechaincompress')));
      expect(graph, isNot(contains('eval=frame')));
    });

    test('Given a depth of zero, then the music is left alone', () {
      final graph = _graph(
        mix(
          Soundtrack(
            music: const Music('m.m4a'),
            voice: voice,
            speech: [_span(3, 5)],
            duckDepth: 0,
          ),
        ),
      );
      expect(graph, isNot(contains('eval=frame')));
    });

    test('Given speech but no music, then there is nothing to duck', () {
      final graph = _graph(
        mix(Soundtrack(voice: voice, speech: [_span(3, 5)])),
      );
      expect(graph, isNot(contains('eval=frame')));
    });

    test(
      'Given speech wholly past the end of the reel, then nothing ducks',
      () {
        final graph = _graph(
          mix(
            Soundtrack(
              music: const Music('m.m4a'),
              voice: voice,
              speech: [_span(40, 50)],
            ),
            length: 10.s,
          ),
        );
        expect(graph, isNot(contains('eval=frame')));
      },
    );

    test('Given speech, then the music file is still faded and trimmed', () {
      final graph = _graph(
        mix(
          Soundtrack(
            music: const Music('m.m4a'),
            voice: voice,
            speech: [_span(3, 5)],
          ),
        ),
      );
      expect(graph, contains('afade=t=out:st=18.000'));
      expect(graph, contains('volume=-6.0dB,aresample=48000'));
    });
  });

  group('loudness', () {
    List<String> mix({double? loudness, LoudnessStats? measured}) => mixArgs(
      video: 'v.mp4',
      out: 'o.mp4',
      length: 10.s,
      soundtrack: Soundtrack(music: const Music('m.m4a'), loudness: loudness),
      cues: const [],
      resolve: resolve,
      measured: measured,
    )!;

    test('Given no setting and no measurement, then the master is loudnorm '
        'at -16 LUFS, as it always was', () {
      expect(
        _graph(mix()),
        contains('loudnorm=I=-16.0:TP=-1.5:LRA=11,alimiter=limit=0.9'),
      );
    });

    test('Given social loudness and no measurement, then loudnorm is at '
        '-14 LUFS', () {
      final graph = _graph(mix(loudness: socialLoudness));
      expect(graph, contains('loudnorm=I=-14.0:TP=-1.5:LRA=11'));
      expect(graph, isNot(contains('I=-16')));
    });

    test('Given a measured mix, then one steady gain brings it to the '
        'target, ahead of a limiter at -1 dB', () {
      const stats = LoudnessStats(integrated: -20, truePeak: -8);
      final social = _graph(mix(loudness: -14, measured: stats));
      expect(social, contains('volume=6.00dB,alimiter=limit=0.891:level='));
      expect(social, contains('level=disabled,apad=whole_dur=10.000'));
      expect(social, isNot(contains('loudnorm')));
      final standard = _graph(mix(measured: stats));
      expect(standard, contains('volume=4.00dB,alimiter'));
    });

    test('Given a mix that is louder than the target, then it is turned '
        'down', () {
      const stats = LoudnessStats(integrated: -10, truePeak: -3);
      expect(_graph(mix(measured: stats)), contains('volume=-6.00dB'));
    });

    test('Given a peaky mix, then the gain stops where the limiter would '
        'have to take back more than 6 dB', () {
      // Needs +10 dB for -14, but its peaks are already at -2: +1 dB of
      // headroom to the -1 dB ceiling, plus the 6 dB the limiter may take.
      const stats = LoudnessStats(integrated: -24, truePeak: -2);
      expect(stats.gainTo(-14), 7);
      expect(_graph(mix(loudness: -14, measured: stats)), contains('7.00dB'));
    });

    test('Given a soundtrack, then the first pass is the same mix to '
        'nowhere, listened to by ebur128', () {
      final soundtrack = Soundtrack(
        music: const Music('m.m4a'),
        voice: [VoiceLine(Duration.zero, 'take.wav', 'Hi')],
        speech: [_span(1, 3)],
        loudness: -14,
      );
      final first = measureArgs(
        video: 'v.mp4',
        length: 10.s,
        soundtrack: soundtrack,
        cues: const [],
        resolve: resolve,
      )!;
      final second = mixArgs(
        video: 'v.mp4',
        out: 'o.mp4',
        length: 10.s,
        soundtrack: soundtrack,
        cues: const [],
        resolve: resolve,
        measured: const LoudnessStats(integrated: -20, truePeak: -6),
      )!;
      final g1 = _graph(first), g2 = _graph(second);
      expect(g1, contains('ebur128=peak=true'));
      // Everything before the master is identical, ducking included.
      expect(
        g1.substring(0, g1.indexOf(',ebur128')),
        g2.substring(0, g2.indexOf(',volume=6.00dB')),
      );
      expect(first, containsAll(['-f', 'null', '-']));
      expect(first, isNot(contains('-c:v')));
      expect(g1, isNot(contains('alimiter')));
    });

    test('Given nothing to hear, then there is nothing to measure', () {
      expect(
        measureArgs(
          video: 'v.mp4',
          length: 5.s,
          soundtrack: const Soundtrack(),
          cues: const [],
          resolve: resolve,
        ),
        isNull,
      );
    });

    test('Given ebur128\'s summary in FFmpeg\'s output, then the loudness and '
        'peak are read', () {
      const output = '''
[Parsed_ebur128_6 @ 0x600001c78000] Summary:

  Integrated loudness:
    I:         -17.5 LUFS
    Threshold: -27.5 LUFS

  Loudness range:
    LRA:         7.2 LU
    Threshold: -37.5 LUFS
    LRA low:   -22.1 LUFS
    LRA high:  -15.0 LUFS

  True peak:
    Peak:       -2.1 dBFS
''';
      final s = LoudnessStats.parse(output)!;
      expect(s.integrated, -17.5);
      expect(s.truePeak, -2.1);
    });

    test('Given a silent mix or no summary, then there are no stats', () {
      expect(LoudnessStats.parse('size=N/A time=00:00:01'), isNull);
      expect(
        LoudnessStats.parse(
          'Summary:\n  I:         -70.0 LUFS\n  Peak:       -inf dBFS',
        ),
        isNull,
      );
      expect(
        LoudnessStats.parse(
          'Summary:\n  I:         -70.0 LUFS\n  Peak:      -60.0 dBFS',
        ),
        isNull,
      );
    });
  });

  group('parseLoudness', () {
    test('Given the words and numbers people write, then they are read', () {
      expect(parseLoudness('social'), -14);
      expect(parseLoudness('Social'), -14);
      expect(parseLoudness('standard'), -16);
      expect(parseLoudness('default'), -16);
      expect(parseLoudness('-14'), -14);
      expect(parseLoudness('-16.5 LUFS'), -16.5);
      expect(parseLoudness(-18), -18);
      expect(parseLoudness(-14.0), -14);
    });

    test('Given nonsense or a level no one means, then it says what is '
        'accepted', () {
      for (final bad in ['loud', '', '14', -5, -40, 'nan']) {
        expect(
          () => parseLoudness(bad),
          throwsA(
            isA<FormatException>().having(
              (e) => e.message,
              'message',
              contains('social'),
            ),
          ),
          reason: '$bad',
        );
      }
    });
  });

  group('Soundtrack', () {
    test('Given a default soundtrack, then it ducks 14 dB, from 0.2 s before '
        'to 0.6 s after, and leaves the master to the render', () {
      const s = Soundtrack();
      expect(s.duckDepth, 14);
      expect(s.duckLead, 200.ms);
      expect(s.duckRelease, 600.ms);
      expect(s.speech, isEmpty);
      expect(s.loudness, isNull);
    });

    test('Given copyWith, then what is not changed carries over', () {
      final s = Soundtrack(
        music: const Music('m.m4a'),
        cueGain: -9,
        speech: [_span(1, 2)],
        duckDepth: 12,
        loudness: -14,
      );
      final c = s.copyWith(duck: false, cues: false);
      expect(c.music?.path, 'm.m4a');
      expect(c.cueGain, -9);
      expect(c.speech, hasLength(1));
      expect(c.duckDepth, 12);
      expect(c.loudness, -14);
      expect(c.duck, isFalse);
      expect(c.cues, isFalse);
    });
  });

  group('Sfx', () {
    test('Given a path that exists, then it is used as it is', () {
      expect(
        Sfx.resolve('pubspec.yaml', '/tmp/none', 'ffmpeg'),
        'pubspec.yaml',
      );
    });

    test('Given neither a name nor a file, then it fails loudly', () {
      expect(
        () => Sfx.resolve('no-such-sound', '/tmp/none', 'ffmpeg'),
        throwsArgumentError,
      );
    });
  });
}
