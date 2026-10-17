import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart'
    show exampleSpec, exampleTake, narratedConfig, narratedKit;

/// The Say it example as a reel, for [format], drawn as a video or as the
/// frame of a poster image ([poster]).
Reel _reel(Format format, {PosterStyle? poster}) => NarratedReel(
  spec: exampleSpec(),
  kit: narratedKit(TextEditingController()),
  brand: Brand.from(narratedConfig),
  format: format,
  timing: exampleTake(),
  poster: poster,
).build('say-it');

/// The scene the voice plays in.
Scene _body(Reel r) => r.scenes.first;

void main() {
  group('which side a title takes', () {
    test('Given a wide or square format, then the title is on the left', () {
      expect(posterSide(1920, 1080), PosterSide.left);
      expect(posterSide(1080, 1080), PosterSide.left);
    });

    test('Given a tall or portrait format, then the title is on top', () {
      expect(posterSide(1080, 1920), PosterSide.top);
      expect(posterSide(1080, 1350), PosterSide.top);
    });
  });

  group('a narrated reel drawn as a poster image', () {
    test('Given the video, then it has the spoken line of every line and a '
        'step label for each chapter', () {
      // Seven lines, three of them start a chapter.
      expect(_body(_reel(Format.wide)).words, hasLength(7 + 3));
    });

    test('Given a poster image with no title, then the spoken line is gone '
        'and the step label stays', () {
      final r = _reel(Format.wide, poster: const PosterStyle(titled: false));
      expect(_body(r).words, hasLength(3));
    });

    test('Given a poster image with a title, then neither is there', () {
      for (final f in [Format.wide, Format.vertical, Format.square]) {
        final r = _reel(f, poster: const PosterStyle(titled: true));
        expect(_body(r).words, isEmpty, reason: f.name);
      }
    });

    test('Given a poster image with a title, then it is the same reel: the '
        'same length, scenes, screens and actions', () {
      final video = _reel(Format.wide),
          poster = _reel(Format.wide, poster: const PosterStyle(titled: true));
      expect(poster.length, video.length);
      expect(
        [for (final s in poster.scenes) s.name],
        [for (final s in video.scenes) s.name],
      );
      expect(_body(poster).layers, hasLength(_body(video).layers.length));
      expect(
        _body(poster).layers.last.spotlights.length,
        _body(video).layers.last.spotlights.length,
      );
    });

    test('Given a poster image with no title, then the phone is where the '
        'video has it', () {
      final at = 8.s;
      for (final f in [Format.wide, Format.vertical]) {
        final video = _body(_reel(f)).camera.at(at);
        final poster = _body(
          _reel(f, poster: const PosterStyle(titled: false)),
        ).camera.at(at);
        expect(poster.zoom, video.zoom, reason: f.name);
        expect(poster.pan, video.pan, reason: f.name);
      }
    });

    test('Given a wide poster image with a title, then the phone is larger '
        'and further right, leaving the left to the title', () {
      final at = 8.s;
      final video = _body(_reel(Format.wide)).camera.at(at);
      final poster = _body(
        _reel(Format.wide, poster: const PosterStyle(titled: true)),
      ).camera.at(at);
      expect(poster.zoom, greaterThan(video.zoom));
      expect(poster.zoom, lessThan(video.zoom * 1.25), reason: 'a little');
      expect(poster.pan.dx, greaterThan(video.pan.dx));
      expect(poster.pan.dy, 0);
    });

    test('Given a tall poster image with a title, then the phone is larger '
        'and lower, leaving the top to the title', () {
      final at = 8.s;
      for (final f in [Format.vertical, Format.portrait]) {
        final video = _body(_reel(f)).camera.at(at);
        final poster = _body(
          _reel(f, poster: const PosterStyle(titled: true)),
        ).camera.at(at);
        expect(poster.zoom, greaterThan(video.zoom), reason: f.name);
        expect(poster.zoom, lessThan(video.zoom * 1.3), reason: 'a little');
        // The phone's centre is below the middle of the frame, the title's
        // upper third left clear above it.
        expect(poster.pan.dy, greaterThan(0), reason: f.name);
        expect(poster.pan.dy, greaterThan(video.pan.dy), reason: f.name);
        expect(poster.pan.dx, 0);
      }
    });

    test('Given a spec that is not narrated, then there is nothing to draw '
        'otherwise', () {
      // A poster style is only read by a narrated reel; a spec with beats is
      // built as it always was.
      const spec = ReelSpec({
        'beats': [
          {'screen': 'home'},
        ],
      });
      final kit = narratedKit(TextEditingController());
      Reel build(PosterStyle? p) => spec.build(
        name: 'beats',
        kit: kit,
        config: narratedConfig,
        format: Format.wide,
        poster: p,
      );
      expect(build(const PosterStyle(titled: true)).length, build(null).length);
    });
  });
}
