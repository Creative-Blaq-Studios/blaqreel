import 'package:blaq_reel/beats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Given a spec, what it asks of the beats', () {
    test('when beats is true, then scene changes snap to the beat', () {
      final narrated = BeatSetup.fromSpec({'beats': true}, narrated: true);
      expect(narrated.snap, BeatUnit.beat);
      expect(narrated.within, narratedWithin);
      expect(narrated.at, BeatAt.end);
      expect(BeatSetup.fromSpec({'beats': true}).within, packWithin);
    });

    test('when beats is a map, then its snap, tolerance and moment are '
        'read', () {
      final s = BeatSetup.fromSpec({
        'beats': {'snap': 'bar', 'within': 0.2, 'at': 'middle'},
      });
      expect(s.snap, BeatUnit.bar);
      expect(s.within, 0.2);
      expect(s.at, BeatAt.middle);
      // An empty map is on, with the defaults
      expect(
        BeatSetup.fromSpec({'beats': <String, Object?>{}}).snap,
        isNotNull,
      );
      // A tolerance is held to half a second
      expect(
        BeatSetup.fromSpec({
          'beats': {'within': 9},
        }).within,
        widestWithin,
      );
    });

    test('when beats is absent or false, then nothing is asked', () {
      expect(BeatSetup.fromSpec({}).wantsGrid, isFalse);
      expect(BeatSetup.fromSpec({'beats': false}).wantsGrid, isFalse);
      expect(BeatSetup.fromSpec({'music': 'bed.mp3'}).wantsGrid, isFalse);
    });

    test('when the music is a map, then its offset and endOnBeat are '
        'read', () {
      final auto = BeatSetup.fromSpec({
        'music': {'file': 'bed.mp3', 'offset': 'auto', 'endOnBeat': true},
      });
      expect(auto.autoOffset, isTrue);
      expect(auto.endOnBeat, isTrue);
      expect(auto.wantsGrid, isTrue);
      final fixed = BeatSetup.fromSpec({
        'music': {'offset': 2.5},
      });
      expect(fixed.offset, 2.5);
      expect(fixed.wantsGrid, isFalse);
    });

    test('when it asks for something else, then it says what is accepted', () {
      for (final bad in [
        {'beats': 'yes'},
        {
          'beats': {'snap': 'half'},
        },
        {
          'beats': {'within': 'wide'},
        },
        {
          'beats': {'at': 'later'},
        },
        {
          'music': {'offset': 'soon'},
        },
      ]) {
        expect(
          () => BeatSetup.fromSpec(bad),
          throwsA(isA<FormatException>()),
          reason: '$bad',
        );
      }
    });

    test('when the music is named, then the file is found either way', () {
      expect(specMusicFile({'music': 'a/bed.mp3'}), 'a/bed.mp3');
      expect(
        specMusicFile({
          'music': {'file': 'a/bed.mp3'},
        }),
        'a/bed.mp3',
      );
      expect(specMusicFile({'music': 'none'}), isNull);
      expect(specMusicFile({}), isNull);
      expect(specMusicOff({'music': 'none'}), isTrue);
      expect(specMusicOff({'music': 'bed.mp3'}), isFalse);
    });
    test('when the spec is a pack, whose beats are its scenes, then the option '
        'is beatSync and the list is left alone', () {
      // Given a pack's scene list under beats
      final pack = {
        'beats': [
          {'screen': 'home', 'word': 'One'},
        ],
      };
      // Then it is not an option
      expect(BeatSetup.fromSpec(pack).wantsGrid, isFalse);
      // And beatSync is
      expect(
        BeatSetup.fromSpec({...pack, 'beatSync': true}).snap,
        BeatUnit.beat,
      );
      expect(
        BeatSetup.fromSpec({
          ...pack,
          'beatSync': {'snap': 'bar', 'within': 0.1},
        }).within,
        0.1,
      );
      // And it wins over a beats that is a switch
      expect(
        BeatSetup.fromSpec({'beats': true, 'beatSync': false}).wantsGrid,
        isFalse,
      );
      // And its errors name the key that was used
      expect(
        () => BeatSetup.fromSpec({'beatSync': 'maybe'}),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('"beatSync"'),
          ),
        ),
      );
    });
  });
}
