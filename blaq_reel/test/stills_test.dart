import 'dart:typed_data';

import 'package:blaq_reel/src/export/stills.dart';
import 'package:blaq_reel/src/shot/contact_sheet.dart';
import 'package:flutter_test/flutter_test.dart';

// The promo's shape: three scenes, a 0.8 s crossfade and a 0.6 s push.
const promo = [
  SceneSpan('invite', 0, 300),
  SceneSpan('say-it', 276, 636),
  SceneSpan('goals', 618, 900),
];

void main() {
  group('moments', () {
    test('read as seconds, milliseconds or frames', () {
      expect(Moment.parse('2s').frameAt(30), 60);
      expect(Moment.parse('2.5').frameAt(30), 75);
      expect(Moment.parse('500ms').frameAt(30), 15);
      expect(Moment.parse('45f').frameAt(30), 45);
      expect(() => Moment.parse('soon'), throwsFormatException);
      expect(() => Moment.parse('-1s'), throwsFormatException);
      expect(() => Moment.parse('1.5f'), throwsFormatException);
    });

    test('a pick travels to the app as words and back', () {
      for (final p in [
        StillsPick.parse(),
        StillsPick.parse(at: '0.5s, 2s,45f'),
        StillsPick.parse(every: '1s'),
        StillsPick.parse(also: '4.3s,45f'),
      ]) {
        expect(StillsPick.fromWords(p.words).words, p.words);
      }
      expect(StillsPick.parse(at: '0.5s,2s').words, 'at:0.5s,2s');
      expect(
        () => StillsPick.parse(at: '1s', every: '1s'),
        throwsFormatException,
      );
      expect(() => StillsPick.parse(every: '0s'), throwsFormatException);
      expect(
        () => StillsPick.parse(at: '1s', also: '2s'),
        throwsFormatException,
      );
    });
  });

  group('which stills', () {
    test('by default, four a scene and the middle of each join', () {
      // Given the promo
      // When the default stills are picked
      final s = stillsOf(const StillsPick.auto(), promo, 30);

      // Then each scene has four, spread inside it, plus the joins' middles
      expect(s.length, 14);
      for (final span in promo) {
        final inScene = s.where((x) => x.scenes.first == span.name).toList();
        expect(inScene.length, greaterThanOrEqualTo(3));
      }
      expect(s.map((x) => x.frame), containsAll([287, 626]));
      final join = s.firstWhere((x) => x.frame == 287);
      expect(join.scenes, ['invite', 'say-it']);
      expect(join.label, 'invite → say-it · 9.57s · f287');
      expect(join.fileName, 'f0287-9.57s.png');
      // In frame order, each frame once
      final frames = s.map((x) => x.frame).toList();
      expect(frames, [...frames]..sort());
      expect(frames.toSet().length, frames.length);
    });

    test('given --also, then the default sheet and those moments, in one '
        'list, each frame once', () {
      final plain = stillsOf(const StillsPick.auto(), promo, 30);
      final s = stillsOf(StillsPick.parse(also: '4.3s,287f'), promo, 30);
      // 287 is a join's middle already: drawn once.
      expect(s.length, plain.length + 1);
      expect(s.map((x) => x.frame), containsAll([129, 287]));
    });

    test('a join is drawn once, at its middle, not by its scenes too', () {
      // Given the rehearsal's film: three 7.2 s scenes, 0.8 s crossfades
      const film = [
        SceneSpan('say-it', 0, 216),
        SceneSpan('wallet', 192, 408),
        SceneSpan('goals', 384, 600),
      ];

      // When the default stills are picked
      final s = stillsOf(const StillsPick.auto(), film, 30);

      // Then exactly one still falls in each join, its middle
      final inJoins = s.where((x) => x.scenes.length > 1).map((x) => x.frame);
      expect(inJoins, [203, 395]);
      // and each scene's four sit where it shows alone
      expect(s.length, 14);
    });

    test('every second, from the start, never past the end', () {
      final s = stillsOf(StillsPick.parse(every: '1s'), promo, 30);
      expect(s.length, 30);
      expect(s.first.frame, 0);
      expect(s.last.frame, 870);
    });

    test('moments past the end land on the last frame', () {
      final s = stillsOf(StillsPick.parse(at: '1s,40s'), promo, 30);
      expect(s.map((x) => x.frame), [30, 899]);
    });
  });

  group('drawing as few frames as it takes', () {
    test('a still replays from the mount of the earliest scene showing', () {
      expect(replayFrom(100, promo), 0);
      expect(replayFrom(450, promo), 276);
      expect(replayFrom(287, promo), 0); // through the join: invite shows
      expect(replayFrom(700, promo), 618);
    });

    test('runs carry on to later stills, or jump when that draws less', () {
      // Given stills early in say-it and late in goals
      final runs = stillRuns([300, 450, 800], promo);

      // Then say-it is replayed from its mount, goals from its own
      expect(runs.map((r) => r.from), [276, 618]);
      expect(runs.first.capture, [300, 450]);
      expect(runs.last.capture, [800]);
      expect(runs.fold(0, (a, r) => a + r.frames), (451 - 276) + (801 - 618));
    });

    test('stills in every scene draw the film once, up to the last', () {
      final s = stillsOf(const StillsPick.auto(), promo, 30);
      final runs = stillRuns([for (final x in s) x.frame], promo);
      expect(runs.length, 1);
      expect(runs.single.from, 0);
      expect(runs.single.to, s.last.frame + 1);
    });
  });

  group('the contact sheet', () {
    test('lays fourteen tall stills out in a wide grid within its width', () {
      final l = ContactSheetLayout(14, frameWidth: 1080, frameHeight: 1920);
      expect(l.cells.length, 14);
      expect(l.cells.first.w, 225);
      expect(l.cells.first.h, 400);
      expect(l.width, lessThanOrEqualTo(2000));
      expect(l.columns * l.rows, greaterThanOrEqualTo(14));
      expect(l.width / l.height, inInclusiveRange(1.0, 2.4));
      // Cells never overlap, and each label sits under its cell
      for (var i = 0; i < 14; i++) {
        expect(l.labels[i].y, l.cells[i].y + l.cells[i].h);
        expect(l.cells[i].x + l.cells[i].w, lessThanOrEqualTo(l.width));
        expect(l.labels[i].y + l.labels[i].h, lessThanOrEqualTo(l.height));
      }
    });

    test('a wide film gets wide cells; one still is one cell', () {
      final wide = ContactSheetLayout(6, frameWidth: 1920, frameHeight: 1080);
      expect(wide.cells.first.w, 400);
      expect(wide.cells.first.h, 225);
      final one = ContactSheetLayout(1, frameWidth: 1080, frameHeight: 1920);
      expect(one.columns, 1);
      expect(one.rows, 1);
      expect(one.width, 10 + 225 + 10);
    });

    testWidgets('draws as a PNG of the layout\'s size', (tester) async {
      // Given three small stills
      const w = 54, h = 96;
      final stills = [
        for (var k = 0; k < 3; k++)
          Uint8List.fromList([
            for (var i = 0; i < w * h; i++) ...[40 * k, 120, 200, 255],
          ]),
      ];
      final layout = ContactSheetLayout(3, frameWidth: w, frameHeight: h);

      // When the sheet is drawn
      final png = await tester.runAsync(
        () => drawContactSheet(
          layout: layout,
          stills: stills,
          labels: const [
            'a · 0.00s · f0',
            'b · 1.00s · f30',
            'c · 2.00s · f60',
          ],
          frameWidth: w,
          frameHeight: h,
          title: 'test',
        ),
      );

      // Then it is a PNG as wide as the layout and as tall plus its title
      expect(png!.sublist(1, 4), 'PNG'.codeUnits);
      final bytes = ByteData.sublistView(png);
      expect(bytes.getUint32(16), layout.width);
      expect(bytes.getUint32(20), layout.height + 40);
    });
  });
}
