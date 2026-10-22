import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'narrated_test.dart'
    show exampleSpec, exampleTake, narratedConfig, narratedHost, narratedKit;

/// A walkthrough in three chapters, six lines, with an end card.
Map<String, Object?> _spec([Map<String, Object?> extra = const {}]) => {
  'format': 'wide',
  'lines': <Map<String, Object?>>[
    {'screen': 'home', 'say': 'This is home.', 'chapter': 'Start'},
    {'screen': 'home', 'say': 'It shows the total.'},
    {'screen': 'draft', 'say': 'Check the draft.', 'chapter': 'Check it'},
    {'screen': 'draft', 'say': 'Every row is right.'},
    {'screen': 'wallet', 'say': 'Then it is shared.', 'chapter': 'Share'},
    {
      'screen': 'wallet',
      'say': 'Done.',
      'do': {
        'Done.': {'go': 'end'},
      },
    },
  ],
  'end': {'logo': 'wordmark', 'line': 'Spend, say it, done.'},
  ...extra,
};

List<String> _looks(LookMix m) => [for (final p in m.lines) p.look];

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

final _brand = Brand.from(narratedConfig);

void main() {
  group('which look is in force', () {
    test('no look named is Clean Studio throughout', () {
      final m = LookMix.of(_spec());
      expect(_looks(m), everyElement('clean'));
      expect(m.intro.look, 'clean');
      expect(m.end.look, 'clean');
    });

    test("the reel's look, then the format's over it", () {
      final spec = _spec({
        'look': 'glow',
        'formats': {
          'vertical': {'look': 'story'},
        },
      });
      expect(_looks(LookMix.of(spec, format: 'wide')), everyElement('glow'));
      final tall = LookMix.of(spec, format: 'vertical');
      expect(_looks(tall), everyElement('story'));
      expect(tall.end.look, 'story');
      expect(tall.reel.look, 'story');
    });

    test('a chapter by its name, in any case, over the format', () {
      final m = LookMix.of(
        _spec({
          'look': 'clean',
          'formats': {
            'wide': {'look': 'glow'},
          },
          'chapters': {
            'check-IT': {'look': 'kinetic'},
          },
        }),
        format: 'wide',
      );
      expect(_looks(m), ['glow', 'glow', 'kinetic', 'kinetic', 'glow', 'glow']);
    });

    test('a chapter by its part: hook, steps, payoff, intro and end', () {
      final m = LookMix.of(
        _spec({
          'chapters': {
            'hook': {'look': 'kinetic'},
            'steps': {'look': 'glass'},
            'payoff': {'look': 'glow'},
            'intro': {'look': 'story'},
            'end': {'look': 'glow'},
          },
        }),
      );
      expect(_looks(m), [
        'kinetic',
        'kinetic',
        'glass',
        'glass',
        'glow',
        'glow',
      ]);
      expect(m.intro.look, 'story');
      expect(m.end.look, 'glow');
    });

    test('a name beats a part', () {
      final m = LookMix.of(
        _spec({
          'chapters': {
            'hook': {'look': 'kinetic'},
            'start': {'look': 'glow'},
          },
        }),
      );
      expect(_looks(m).first, 'glow');
    });

    test('two chapters are a hook and steps; one is all steps', () {
      Map<String, Object?> two() => {
        'lines': [
          {'screen': 'home', 'say': 'One.'},
          {'screen': 'home', 'say': 'Two.', 'chapter': 'B'},
        ],
        'chapters': {
          'hook': {'look': 'kinetic'},
          'steps': {'look': 'glass'},
          'payoff': {'look': 'glow'},
        },
      };
      expect(_looks(LookMix.of(two())), ['kinetic', 'glass']);
      final one = two()
        ..['lines'] = [
          {'screen': 'home', 'say': 'Only.'},
        ];
      expect(_looks(LookMix.of(one)), ['glass']);
    });

    test("a line's look beats its chapter's and holds until the next "
        'chapter or line look', () {
      final spec = _spec({
        'chapters': {
          'check it': {'look': 'glass'},
        },
      });
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      lines[1] = {...lines[1], 'look': 'kinetic'};
      lines[3] = {...lines[3], 'look': 'glow'};
      expect(_looks(LookMix.of(spec)), [
        'clean',
        'kinetic', // from line 1…
        'glass', // …until the next chapter, which has its own
        'glow',
        'clean', // a new chapter: the reel's again
        'clean',
      ]);
    });

    test("the end card: end.look, else chapters.end, else the reel's", () {
      expect(
        LookMix.of(
          _spec({
            'look': 'kinetic',
            'end': {'look': 'glow'},
            'chapters': {
              'end': {'look': 'story'},
            },
          }),
        ).end.look,
        'glow',
      );
      expect(
        LookMix.of(
          _spec({
            'look': 'kinetic',
            'chapters': {
              'end': {'look': 'story'},
            },
          }),
        ).end.look,
        'story',
      );
      // Not the look in force on the last line
      final spec = _spec({'look': 'kinetic'});
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      lines[5] = {...lines[5], 'look': 'glass'};
      expect(LookMix.of(spec).end.look, 'kinetic');
    });
  });

  group('borrow', () {
    test('each slot, from the reel, the format, a chapter and a line', () {
      final spec = _spec({
        'look': 'clean',
        'borrow': {'camera': 'glow', 'type': 'kinetic'},
        'formats': {
          'wide': {
            'borrow': {'type': 'story'},
          },
        },
        'chapters': {
          'check it': {
            'borrow': {'ground': 'glass', 'transition': 'story'},
          },
        },
      });
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      lines[3] = {
        ...lines[3],
        'borrow': {'device': 'glow', 'camera': 'kinetic'},
      };
      final m = LookMix.of(spec, format: 'wide');
      expect(m.lines[0].borrow, {'camera': 'glow', 'type': 'story'});
      expect(m.lines[2].borrow, {
        'camera': 'glow',
        'type': 'story',
        'ground': 'glass',
        'transition': 'story',
      });
      expect(m.lines[3].borrow, {
        'camera': 'kinetic',
        'type': 'story',
        'ground': 'glass',
        'transition': 'story',
        'device': 'glow',
      });
      // A new chapter drops the line's and the last chapter's
      expect(m.lines[4].borrow, {'camera': 'glow', 'type': 'story'});
      // In the vertical frame the format's borrow does not apply
      expect(LookMix.of(spec).lines[0].borrow, {
        'camera': 'glow',
        'type': 'kinetic',
      });
    });

    test("a line's borrow holds through its chapter; {} clears it", () {
      final spec = _spec();
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      lines[2] = {
        ...lines[2],
        'borrow': {'camera': 'glass'},
      };
      lines[4] = {
        ...lines[4],
        'borrow': {'hand': 'glow'},
      };
      lines[5] = {...lines[5], 'borrow': <String, Object?>{}};
      final m = LookMix.of(spec);
      expect(
        [for (final p in m.lines) p.key],
        [
          'clean',
          'clean',
          'clean+camera:glass',
          'clean+camera:glass',
          'clean+hand:glow',
          'clean',
        ],
      );
      expect(m.lines[2].of('camera'), 'glass');
      expect(m.lines[2].of('type'), 'clean');
    });

    test('a borrow from the look itself is no borrow', () {
      final m = LookMix.of(
        _spec({
          'look': 'glow',
          'borrow': {'camera': 'glow'},
        }),
      );
      expect(m.lines.first.borrow, isEmpty);
      expect(m.lines.first.key, 'glow');
    });

    test('an unknown slot fails, naming the slots', () {
      expect(
        () => LookMix.of(
          _spec({
            'borrow': {'colour': 'glow'},
          }),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('camera, reveal, transition'),
          ),
        ),
      );
    });

    test('every slot takes only its part of the other look', () {
      final ctx = LookContext(format: Format.wide);
      final clean = buildLook('clean', _brand, ctx);
      final glow = buildLook('glow', _brand, ctx);
      final story = buildLook('story', _brand, ctx);
      expect(clean.borrow('camera', glow).camera, same(glow.camera));
      expect(clean.borrow('camera', glow).tokens, same(clean.tokens));
      expect(clean.borrow('ground', glow).tokens, same(glow.tokens));
      expect(clean.borrow('ground', glow).type, same(clean.type));
      expect(clean.borrow('type', glow).type, same(glow.type));
      expect(clean.borrow('device', glow).device, same(glow.device));
      expect(clean.borrow('captions', story).moves.captions, CaptionMove.cards);
      expect(
        clean.borrow('transition', story).moves.transition,
        TransitionMove.cut,
      );
      expect(
        clean.borrow('transition', story).moves.captions,
        CaptionMove.beside,
      );
      for (final slot in ['reveal', 'focus', 'hand']) {
        expect(clean.borrow(slot, glow).id, 'clean');
      }
      // The pick builds the same way
      final picked = buildPick(
        LookPick('clean', {'camera': 'glow'}),
        _brand,
        ctx,
      );
      expect(picked.camera.aperture, glow.camera.aperture);
      expect(picked.tokens.ink, clean.tokens.ink);
    });
  });

  group('unknown looks', () {
    test('fail with where they are named and every known look', () {
      final spec = _spec({
        'end': {'look': 'sepia'},
        'borrow': {'camera': 'nowhere'},
      });
      final m = LookMix.of(spec);
      expect(m.unknown(lookRegistry.keys), [
        '"nowhere" (borrow.camera)',
        '"sepia" (end.look)',
      ]);
      expect(
        () => m.check(lookRegistry.keys),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            allOf(contains('sepia'), contains('clean, glass, kinetic')),
          ),
        ),
      );
      // And the engine refuses to draw one
      expect(
        () => NarratedReel(
          spec: spec,
          kit: narratedKit(TextEditingController()),
          brand: _brand,
        ).build('x'),
        throwsFormatException,
      );
    });
  });

  group("the plan's looks bands", () {
    test('one band per run of a look and its borrows, from where its first '
        'line shows', () {
      final spec = _spec({
        'chapters': {
          'check it': {'look': 'kinetic'},
          'share': {
            'look': 'kinetic',
            'borrow': {'camera': 'glow'},
          },
        },
        'end': {'logo': 'wordmark', 'look': 'glow'},
      });
      final plan = narrationPlan(spec, null, format: 'wide');
      final bands = (plan['looks']! as List).cast<Map<String, Object?>>();
      expect(bands.map((b) => b['look']), [
        'clean',
        'kinetic',
        'kinetic',
        'glow',
      ]);
      expect(bands[2]['borrow'], {'camera': 'glow'});
      expect(bands[1].containsKey('borrow'), isFalse);
      expect(bands.last['part'], 'End card');
      final lines = (plan['lines']! as List).cast<Map<String, Object?>>();
      double showOf(int l) =>
          ((lines[l]['show']! as Map)['s']! as num).toDouble();
      expect((bands[1]['s']! as num).toDouble(), closeTo(showOf(2), 1e-3));
      expect((bands[2]['s']! as num).toDouble(), closeTo(showOf(4), 1e-3));
      // Bands run end to end, over the whole reel
      for (var i = 1; i < bands.length; i++) {
        expect(bands[i]['s'], bands[i - 1]['e']);
      }
      expect(bands.last['e'], plan['length']);
    });

    test('a format override changes the bands for that format only', () {
      final spec = _spec({
        'formats': {
          'vertical': {'look': 'story'},
        },
      });
      List<Object?> looks(String f) => [
        for (final b
            in (narrationPlan(spec, null, format: f)['looks']! as List)
                .cast<Map<String, Object?>>())
          b['look'],
      ];
      expect(looks('wide'), ['clean', 'clean']);
      expect(looks('vertical'), ['story', 'story']);
    });

    test('an intro band takes chapters.intro', () {
      final plan = narrationPlan(
        _spec({
          'open': {'logo': 'wordmark', 'length': 2.0},
          'chapters': {
            'intro': {'look': 'glow'},
          },
        }),
        null,
      );
      final first = (plan['looks']! as List).first as Map;
      expect(first['part'], 'Intro');
      expect(first['look'], 'glow');
    });
  });

  group('moves', () {
    List<Object?> styles(Map<String, Object?> spec) => [
      for (final a
          in (narrationPlan(spec, null)['actions']! as List)
              .cast<Map<String, Object?>>())
        if (a['kind'] == 'focus') a['style'],
    ];
    Map<String, Object?> focusing(Map<String, Object?> extra) => {
      'lines': [
        {
          'screen': 'draft',
          'say': 'Check the [shop] and the [wallet].',
          'do': {
            'shop': {
              'focus': {'type': 'DraftRow', 'text': 'Shop'},
            },
            'wallet': {
              'focus': {
                'type': 'DraftRow',
                'text': 'Wallet',
                'style': 'brackets',
              },
            },
          },
        },
      ],
      ...extra,
    };

    test("a focus is the look's unless the spec or the action says", () {
      expect(styles(focusing({})), ['ring', 'brackets']);
      expect(styles(focusing({'look': 'glow'})), ['spot', 'brackets']);
      expect(
        styles(
          focusing({
            'borrow': {'focus': 'glow'},
          }),
        ),
        ['spot', 'brackets'],
      );
      expect(styles(focusing({'look': 'glow', 'focusStyle': 'ring'})), [
        'ring',
        'brackets',
      ]);
    });

    test("what taps is the reel look's unless the spec says", () {
      String pointer(Map<String, Object?> extra) =>
          '${narrationPlan(focusing(extra), null)['pointer']}';
      expect(pointer({}), 'finger');
      expect(pointer({'hand': 'cursor'}), 'cursor');
      expect(
        pointer({
          'hand': {'image': 'app_reels/media/hand.png'},
        }),
        'hand',
      );
    });
  });

  group('comparing looks', () {
    test('a spec worn in one look names no other', () {
      final spec = exampleSpec()
        ..['borrow'] = {'camera': 'glass'}
        ..['chapters'] = {
          'hook': {'look': 'kinetic'},
        }
        ..['formats'] = {
          'vertical': {'look': 'story', 'format': 'x'},
        };
      final worn = NarratedReel.wearing(spec, 'glow');
      final m = LookMix.of(worn, format: 'vertical');
      expect(m.named.map((n) => n.id), ['glow']);
      expect([for (final p in m.lines) p.key], everyElement('glow'));
      expect(m.end.look, 'glow');
      // Everything else stays
      expect(worn['lines'], hasLength((spec['lines']! as List).length));
      expect((worn['formats']! as Map)['vertical'], {'format': 'x'});
    });

    test('blaq_reel looks --narrated --json lists the catalogue', () async {
      final r = await Process.run('dart', [
        'run',
        'bin/blaq_reel.dart',
        'looks',
        '--narrated',
        '--json',
      ]);
      expect(r.exitCode, 0, reason: '${r.stderr}');
      final list = jsonDecode('${r.stdout}') as List;
      expect(
        [for (final l in list) (l as Map)['id']],
        [for (final l in lookCatalogue) l.id],
      );
      // `dart run` compiles the whole command line first, which takes more
      // than the default 30 s while the rest of the suite loads the machine.
    }, timeout: const Timeout(Duration(minutes: 2)));
  });

  group('the registry', () {
    test('lists every look the catalogue does, and only those', () {
      expect(lookRegistry.keys.toSet(), {for (final l in lookCatalogue) l.id});
      expect(lookCatalogue.first.id, defaultLook);
      for (final l in lookCatalogue) {
        expect(l.name, isNotEmpty);
        expect(l.about, isNotEmpty);
        expect(l.suits, isNotEmpty);
        expect(
          l.suits.every(
            (f) => ['wide', 'vertical', 'square', 'portrait'].contains(f),
          ),
          isTrue,
        );
        expect(l.toJson()['moves'], isA<Map<String, String>>());
      }
    });

    test('every look reads at 4.5:1 where its spoken line sits', () {
      for (final format in [Format.wide, Format.vertical]) {
        for (final id in lookRegistry.keys) {
          final look = buildLook(id, _brand, LookContext(format: format));
          final t = look.tokens;
          String why(String on) => '$id, ${format.name}: the line on $on';
          switch (look.moves.captions) {
            case CaptionMove.beside || CaptionMove.plate:
              if (format.isTall || look.moves.captions == CaptionMove.plate) {
                final plate = Color.alphaBlend(t.plate, t.ground.bottom);
                expect(
                  _contrast(t.ink, plate),
                  greaterThanOrEqualTo(4.5),
                  reason: why('its plate'),
                );
              } else {
                for (final g in [t.ground.top, t.ground.bottom]) {
                  expect(
                    _contrast(t.ink, g),
                    greaterThanOrEqualTo(4.5),
                    reason: why('its ground'),
                  );
                }
              }
            case CaptionMove.over:
              // Over a scrim the look paints as dark (or light) as its ground
              for (final g in [t.ground.top, t.ground.bottom]) {
                expect(
                  _contrast(t.ink, g),
                  greaterThanOrEqualTo(4.5),
                  reason: why('its scrim'),
                );
              }
            case CaptionMove.pill || CaptionMove.cards:
              final on = t.onAccent ?? _brand.ink;
              expect(
                _contrast(on, t.accent),
                greaterThanOrEqualTo(4.5),
                reason: why('the accent'),
              );
              final best = math.max(
                _contrast(_brand.ink, t.plate),
                _contrast(_brand.paper, t.plate),
              );
              expect(best, greaterThanOrEqualTo(4.5), reason: why('a card'));
          }
        }
      }
    });
  });

  group('every look draws', () {
    for (final id in lookRegistry.keys) {
      testWidgets('$id, wide and vertical, at every kind of moment', (
        tester,
      ) async {
        for (final format in [Format.wide, Format.vertical]) {
          // Given the Say it reel in this look alone
          final spec = exampleSpec()
            ..['look'] = id
            ..['open'] = {'logo': 'wordmark', 'length': 1.6};
          for (final l
              in (spec['lines']! as List).cast<Map<String, Object?>>()) {
            l.remove('look');
          }
          (spec['end']! as Map).remove('look');
          final reel = NarratedReel(
            spec: spec,
            kit: narratedKit(TextEditingController()),
            brand: _brand,
            format: format,
            timing: exampleTake(),
            end: GlassEnd(
              logo: (t) => const Text('Khumio'),
              logoSize: const Size(340, 110),
              line: 'Spend, say it, done.',
            ),
          ).build('look-$id');
          final r = ReelRenderer(tester, reel, host: narratedHost);
          await r.mount();
          // When it is drawn: the intro, a line, a tap, a change of screen,
          // typing, focus, a lift, the end card
          for (final t in [0.5, 3.6, 6.1, 6.55, 10.6, 16.3, 23.9, 28.4]) {
            await r.seek(t.s);
          }
          // Then nothing throws, and the frame is the format's size
          final image = await r.capture(scale: 0.1);
          expect(image.width, closeTo(format.pixels.width * 0.1, 1));
          await r.close();
        }
      });
    }

    testWidgets('a mix of looks hands over smoothly', (tester) async {
      // Given the Say it reel, which changes look from line to line, with a
      // borrow and a vertical override
      final spec = exampleSpec()
        ..['borrow'] = {'camera': 'glass'}
        ..['formats'] = {
          'vertical': {'look': 'story'},
        };
      for (final format in [Format.wide, Format.vertical]) {
        final reel = NarratedReel(
          spec: spec,
          kit: narratedKit(TextEditingController()),
          brand: _brand,
          format: format,
          timing: exampleTake(),
        ).build('mix');
        // Then the ground hands over at each band
        final bands =
            (narrationPlan(spec, exampleTake(), format: format.name)['looks']!
                    as List)
                .length;
        if (format == Format.wide) {
          expect(reel.backdrop.changes, hasLength(bands - 1));
        }
        final r = ReelRenderer(tester, reel, host: narratedHost);
        await r.mount();
        // When it is drawn across each change of look
        for (var t = 3.2; t < 4.4; t += 0.1) {
          await r.seek(t.s);
        }
        for (var t = 20.3; t < 21.1; t += 0.1) {
          await r.seek(t.s);
        }
        await r.close();
      }
    });
  });
}
