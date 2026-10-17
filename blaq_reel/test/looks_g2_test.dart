import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart' show narratedConfig, narratedHost, narratedKit;

final _brand = Brand.from(narratedConfig);

List<Map<String, Object?>> _list(Map<String, Object?> plan, String key) =>
    (plan[key]! as List).cast<Map<String, Object?>>();

double _n(Object? x) => (x! as num).toDouble();

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// Three chapters on three screens, a pill, then the end card.
Map<String, Object?> _spec([Map<String, Object?> extra = const {}]) => {
  'format': 'wide',
  'lines': <Map<String, Object?>>[
    {
      'screen': 'home',
      'say': 'This is [home], with the total.',
      'chapter': 'Start',
      'do': {
        'home': {'go': 'draft'},
      },
    },
    {
      'screen': 'draft',
      'say': 'Check the [draft] row by row.',
      'chapter': 'Check',
      'do': {
        'draft': {
          'pill': {
            'text': 'Saved',
            'at': [0.5, 0.5],
            'tick': true,
          },
          'go': 'wallet',
        },
      },
    },
    {
      'screen': 'wallet',
      'say': 'Then it is [shared] with everyone.',
      'chapter': 'Share',
      'do': {
        'shared': {'go': 'end'},
      },
    },
  ],
  'end': {'logo': 'wordmark', 'line': 'Spend, say it, done.'},
  ...extra,
};

NarratedReel _reel(Map<String, Object?> spec, {Format format = Format.wide}) =>
    NarratedReel(
      spec: spec,
      kit: narratedKit(TextEditingController()),
      brand: _brand,
      format: format,
      end: GlassEnd(
        logo: (t) => const Text('Khumio'),
        logoSize: const Size(340, 110),
        line: 'Spend, say it, done.',
      ),
    );

/// [backdrop] painted at [t] into a [size] picture, read back as pixels.
Future<ui.Image> _paint(Backdrop backdrop, Duration t, Size size) {
  final recorder = ui.PictureRecorder();
  BackdropPainter(backdrop, t).paint(Canvas(recorder), size);
  return recorder.endRecording().toImage(
    size.width.round(),
    size.height.round(),
  );
}

Future<Color> _pixel(ui.Image image, int x, int y) async {
  final data = (await image.toByteData())!;
  final i = (y * image.width + x) * 4;
  return Color.fromARGB(
    data.getUint8(i + 3),
    data.getUint8(i),
    data.getUint8(i + 1),
    data.getUint8(i + 2),
  );
}

void main() {
  group('a change of ground', () {
    const light = Backdrop(
      top: Color(0xFFF7F5F0),
      bottom: Color(0xFFEDE9E0),
      vignette: 0,
      light: true,
    );
    const dark = Backdrop(
      top: Color(0xFF15111F),
      bottom: Color(0xFF0A0810),
      vignette: 0,
      light: false,
    );
    const pale = Backdrop(
      top: Color(0xFFE9EDFF),
      bottom: Color(0xFFF8F4FF),
      vignette: 0,
      light: true,
    );

    test('between alike grounds is a crossfade, between unlike a wipe', () {
      // Given a light ground handing to a dark one, then to a pale one
      final b = Backdrop.sequence(light, [
        (2.s, dark),
        (4.s, pale),
      ], wipeFrom: const Offset(0.7, 0.5));
      // Then both changes cross lightness, so both wipe from the phone
      expect(b.changes.map((c) => c.wipeFrom), [
        const Offset(0.7, 0.5),
        const Offset(0.7, 0.5),
      ]);
      // And alike grounds still crossfade
      final alike = Backdrop.sequence(light, [
        (2.s, pale),
      ], wipeFrom: const Offset(0.7, 0.5));
      expect(alike.changes.single.wipeFrom, isNull);
      expect(Backdrop.unlike(light, pale), isFalse);
      expect(Backdrop.unlike(light, dark), isTrue);
    });

    test('with no point to wipe from, every change crossfades', () {
      final b = Backdrop.sequence(light, [(2.s, dark)]);
      expect(b.changes.single.wipeFrom, isNull);
    });

    test('a wipe grows from its point in the new ground, never grey', () async {
      // Given a light ground wiping to a dark one from the right of centre
      const size = Size(160, 90);
      final b = Backdrop.sequence(light, [
        (2.s, dark),
      ], wipeFrom: const Offset(0.7, 0.5));
      final half = b.changes.single.fade ~/ 2;
      // When it is part way
      final image = await _paint(b, 2.s - half ~/ 3, size);
      // Then the point it grows from is already the dark ground
      final at = await _pixel(image, 112, 45);
      expect(_contrast(at, dark.mid), lessThan(1.2));
      // And the far corner is still the light one
      final corner = await _pixel(image, 1, 1);
      expect(_contrast(corner, light.top), lessThan(1.2));
      // And when it is done, the whole frame is dark
      final done = await _paint(b, 2.s + half, size);
      expect(_contrast(await _pixel(done, 1, 1), dark.top), lessThan(1.2));
    });

    test('a reel hands a light look to a dark one by a wipe', () {
      // Given Clean Studio, then Violet Glow for the second chapter
      final spec = _spec({
        'chapters': {
          'check': {'look': 'violet'},
          'share': {'look': 'clean'},
        },
      });
      final reel = _reel(spec).build('wipe');
      // Then every change of ground wipes: light, dark, light, then the
      // end card in Clean Studio's own ground stays light
      final changes = reel.backdrop.changes;
      expect(changes.length, greaterThanOrEqualTo(2));
      expect(changes.take(2).every((c) => c.wipeFrom != null), isTrue);
      // From the phone: right of centre in a wide frame
      expect(changes.first.wipeFrom!.dx, greaterThan(0.6));
    });
  });

  group('a look change snapped to a later beat', () {
    test('leaves the line that brings it in that line\'s look', () {
      // Given Clean Studio with Violet Glow for the second chapter, and a
      // beat a tenth of a second after that chapter's line comes on
      final spec = _spec({
        'chapters': {
          'check': {'look': 'violet'},
        },
        'beats': true,
      });
      final plain = narrationPlan(spec, null);
      final show = _n((_list(plain, 'lines')[1]['show']! as Map)['s']);
      final on = show + 0.1;
      final grid = BeatGrid(
        bpm: 120,
        confidence: 0.9,
        barConfidence: 0.9,
        length: 60,
        beats: [for (var i = 0; i < 80; i++) on - 10 + i * 0.5],
        downbeats: [for (var i = 0; i < 20; i++) on - 10 + i * 2],
      );
      final synced = withBeatGrid(spec, grid);
      final band = _list(
        narrationPlan(synced, null),
        'looks',
      ).firstWhere((b) => b['look'] == 'violet');
      expect(_n(band['s']), closeTo(on, 1e-3));
      // Then the line is still drawn in Violet Glow's ink, not Clean
      // Studio's
      final violet = buildLook(
        'violet',
        _brand,
        const LookContext(format: Format.wide),
      );
      final line = _reel(synced)
          .build('beat')
          .scenes[0]
          .words
          .firstWhere((w) => w.plain.startsWith('Check the'));
      expect(line.style.color, violet.tokens.ink);
    });
  });

  group('Violet Glow', () {
    test('types its lines and morphs its screens, folding into the end', () {
      final plan = narrationPlan(_spec({'look': 'violet'}), null);
      expect(
        _list(plan, 'lines').map((l) => l['reveal']),
        everyElement('type'),
      );
      final vias = [
        for (final s in _list(plan, 'scenes'))
          if (s['i'] != 0) s['via'],
      ];
      expect(vias, ['morph', 'morph', 'morph']);
      expect((plan['end']! as Map)['morph'], isTrue);
    });

    test('a spec and a line still choose their own', () {
      final spec = _spec({
        'look': 'violet',
        'reveal': 'swap',
        'end': {'logo': 'wordmark', 'morph': false},
      });
      (spec['lines']! as List<Map<String, Object?>>)[1]['reveal'] = 'mask';
      final plan = narrationPlan(spec, null);
      expect(_list(plan, 'lines').map((l) => l['reveal']), [
        'swap',
        'mask',
        'swap',
      ]);
      expect((plan['end']! as Map)['morph'], isFalse);
      expect(_list(plan, 'scenes').last['via'], isNull);
    });

    test('ends on white, its line reading on it', () {
      final look = buildLook(
        'violet',
        _brand,
        const LookContext(format: Format.wide),
      );
      expect(look.light, isFalse);
      expect(look.device.body, isNotNull);
      expect(look.device.morph, MorphForm.star);
      final end = look.ending;
      expect(end.light, isTrue);
      for (final g in [end.tokens.ground.top, end.tokens.ground.bottom]) {
        expect(_contrast(end.tokens.ink, g), greaterThanOrEqualTo(4.5));
      }
      // A ground borrowed from it brings its end colours too
      final clean = buildLook(
        'clean',
        _brand,
        const LookContext(format: Format.wide),
      );
      expect(clean.borrow('ground', look).ending.light, isTrue);
      expect(look.borrow('ground', clean).endTokens, isNull);
    });

    test('a reel in it builds its end card on the white ground', () {
      final reel = _reel(_spec({'look': 'violet'})).build('violet');
      final last = reel.backdrop.changes.last;
      expect(last.to.light, isTrue);
      expect(last.wipeFrom, isNotNull);
      // And its step numbers read on their boxes
      final labels = [
        for (final w in reel.scenes[0].words)
          if (w.text.startsWith('{STEP')) w,
      ];
      expect(labels, isNotEmpty);
      for (final w in labels) {
        expect(_contrast(w.accent!, w.markerColor!), greaterThanOrEqualTo(3));
      }
      // And its pill is a dark box with light words
      final pills = [
        for (final l in reel.scenes[0].layers)
          for (final m in l.moves)
            if (m is PillPop) m,
      ];
      expect(pills.single.fill.computeLuminance(), lessThan(0.1));
      expect(_contrast(pills.single.ink, pills.single.fill), greaterThan(7));
    });

    test('the star forms in the middle of a morph and is gone after', () async {
      const m = PhoneMorph(
        at: Duration.zero,
        length: Duration(milliseconds: 700),
        form: MorphForm.star,
        color: Color(0xFFC4B5FD),
      );
      for (final t in [0.0, 0.2, 0.35, 0.5, 0.69]) {
        final recorder = ui.PictureRecorder();
        MorphPainter(
          const [m],
          t.s,
          const Color(0xFF000000),
          40,
        ).paint(Canvas(recorder), const Size(410, 870));
        recorder.endRecording().dispose();
      }
      final star = MorphPainter.starPath(Offset.zero, 100);
      expect(star.getBounds().width, closeTo(200, 1));
      expect(star.contains(Offset.zero), isTrue);
      expect(star.contains(const Offset(60, 60)), isFalse);
    });
  });

  group('SaaS Motion', () {
    test('clicks with a pointer, brackets its focus, raises its words', () {
      final plan = narrationPlan(_spec({'look': 'saas'}), null);
      expect(plan['pointer'], 'cursor');
      expect(
        _list(plan, 'lines').map((l) => l['reveal']),
        everyElement('mask'),
      );
      final spec = _spec({'look': 'saas'});
      (spec['lines']! as List<Map<String, Object?>>)[0]['do'] = {
        'home': {
          'focus': {'type': 'DraftRow', 'text': 'Total'},
        },
      };
      final focus = _list(
        narrationPlan(spec, null),
        'actions',
      ).firstWhere((a) => a['kind'] == 'focus');
      expect(focus['style'], 'brackets');
    });
  });

  group('Type Wall', () {
    test('pulls back on a grid of phones as it comes in and at chapters', () {
      // Given a reel in Type Wall
      final spec = _spec({'look': 'wall'});
      final narrated = _reel(spec);
      final plan = narrated.plan('wall');
      final reel = narrated.build('wall');
      final voice = reel.scenes.first;
      final screens = [
        for (final l in voice.layers)
          if (l.isScreen) l,
      ];
      // Then there are the grid's other phones besides the reel's screens
      final scenes = _list(plan, 'scenes').where((s) => s['screen'] != 'end');
      const grid = LookGrid();
      expect(screens.length, scenes.length + grid.columns * grid.rows - 1);
      // And the camera starts pulled back on them, then closes in
      final start = voice.camera.at(Duration.zero).zoom;
      final settled = voice.camera.at(1.6.s).zoom;
      expect(start / settled, closeTo(grid.zoom, 0.05));
      final copy = screens.first;
      expect(copy.motion.at(100.ms).opacity, greaterThan(0));
      expect(copy.motion.at(1.6.s).opacity, 0);
      // And pulls back again as the second chapter starts
      final chapter = _n(_list(plan, 'chapters')[1]['t']) - _n(plan['intro']);
      final back = (chapter + grid.travel + grid.hold / 2).s;
      expect(voice.camera.at(back).zoom, lessThan(settled * 0.6));
      expect(copy.motion.at(back).opacity, 1);
      // And screens cut, the line rises through masks
      expect(
        _list(plan, 'scenes').where((s) => s['via'] == 'cut'),
        hasLength(2),
      );
      expect(
        _list(plan, 'lines').map((l) => l['reveal']),
        everyElement('mask'),
      );
    });

    testWidgets('draws its wall and its grid in both frames', (tester) async {
      for (final format in [Format.wide, Format.vertical]) {
        final reel = _reel(_spec({'look': 'wall'}), format: format).build('w');
        final r = ReelRenderer(tester, reel, host: narratedHost);
        await r.mount();
        for (final t in [0.1, 0.6, 1.5, 4.0, 8.0, 12.0]) {
          await r.seek(t.s);
        }
        final image = await r.capture(scale: 0.1);
        expect(image.width, closeTo(format.pixels.width * 0.1, 1));
        await r.close();
      }
    });
  });
}
