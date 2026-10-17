import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/narration.dart';
import 'package:flutter_test/flutter_test.dart';

/// A reel's languages and hooks, in the pure core: their names, a language
/// laid over its reel, a hook in place of the first line, and the times of
/// the reel after a hook.
void main() {
  Map<String, Object?> reel() => {
    'format': 'wide',
    'look': 'clean',
    'voice': {'provider': 'kokoro', 'voice': 'af_heart', 'pace': 150},
    'end': {'logo': 'wordmark', 'line': 'Money, said.', 'look': 'glow'},
    'lines': [
      {'screen': 'home', 'say': 'Ever lose a receipt?', 'chapter': 'Start'},
      {
        'screen': 'home',
        'say': 'Tap the [mic].',
        'do': {
          'mic': {
            'tap': {'type': 'FootButton', 'text': 'Mic'},
            'go': 'say',
          },
        },
      },
      {'screen': 'say', 'say': 'And say it.', 'hold': 0.4},
    ],
    'hooks': [
      {'say': 'One sentence, three records.'},
      {
        'lines': [
          {'say': 'Receipts pile up.', 'screen': 'say'},
          {'say': 'Not any more.'},
        ],
        'replaces': 1,
      },
    ],
  };

  group('naming a variant', () {
    test('Given a reel, a language, a hook and both, then each reads back', () {
      expect(ReelVariant.parse('promo').isVariant, isFalse);
      final fr = ReelVariant.parse('promo.fr');
      expect((fr.reel, fr.lang, fr.hook), ('promo', 'fr', null));
      final h = ReelVariant.parse('promo.hook2');
      expect((h.reel, h.lang, h.hook), ('promo', null, 2));
      final both = ReelVariant.parse('promo.pt-br.hook1');
      expect((both.reel, both.lang, both.hook), ('promo', 'pt-br', 1));
      expect(both.id, 'promo.pt-br.hook1');
      expect(both.withoutHook.id, 'promo.pt-br');
      expect(fr.withHook(3).id, 'promo.fr.hook3');
    });

    test('Given tags out of order or not tags, then the name is a reel', () {
      for (final n in ['promo.hook1.fr', 'promo.french', 'promo.x.y.z']) {
        expect(ReelVariant.parse(n).isVariant, isFalse, reason: n);
      }
    });

    test('Given a variant, then its files carry the hook after the format '
        'and the language last', () {
      const v = ReelVariant('promo', lang: 'fr', hook: 2);
      expect(v.stem(), 'promo-hook2.fr');
      expect(v.stem(format: 'wide'), 'promo-wide-hook2.fr');
      expect(v.stem(format: 'wide', fourK: true), 'promo-wide-hook2-4k.fr');
      expect(const ReelVariant('promo').stem(format: 'wide'), 'promo-wide');
      expect(
        const ReelVariant('promo', lang: 'fr').stem(format: 'wide'),
        'promo-wide.fr',
      );
    });

    test('Given a language final, then its loop keeps the language last and '
        'loses the 4K', () {
      expect(
        loopPath('out/promo-wide.fr.mp4', 'gif'),
        'out/promo-wide-loop.fr.gif',
      );
      expect(
        loopPath('out/promo-wide-4k.fr.mp4', 'webp'),
        'out/promo-wide-loop.fr.webp',
      );
      expect(
        loopPath('out/promo-wide-4k.mp4', 'gif'),
        'out/promo-wide-loop.gif',
      );
      expect(thumbnailPath('out/promo-wide.fr.mp4'), 'out/promo-wide.fr.jpg');
      expect(
        chaptersPath('out/promo-wide.fr.mp4'),
        'out/promo-wide.fr.chapters.txt',
      );
    });
  });

  group('a language laid over its reel', () {
    test('Given a language file, then maps merge, lists replace and the '
        'reel\'s hooks stay behind', () {
      final merged = mergeVariant(reel(), {
        'variantOf': 'promo',
        'language': 'fr',
        'source': 'abc',
        'voice': {'voice': 'ff_siwis'},
        'end': {'line': 'L\'argent, dit.'},
        'lines': [
          {'screen': 'home', 'say': 'Un reçu perdu ?'},
        ],
      });
      expect(merged['language'], 'fr');
      expect(merged.containsKey('variantOf'), isFalse);
      expect(merged.containsKey('source'), isFalse);
      expect(merged['voice'], {
        'provider': 'kokoro',
        'voice': 'ff_siwis',
        'pace': 150,
      });
      expect(merged['end'], {
        'logo': 'wordmark',
        'line': 'L\'argent, dit.',
        'look': 'glow',
      });
      expect((merged['lines']! as List).length, 1);
      expect(merged.containsKey('hooks'), isFalse);
      expect(merged['look'], 'clean');
    });

    test('Given a variant edited in the studio, then only what it changes '
        'is kept', () {
      final base = reel();
      final edited = mergeVariant(base, {
        'language': 'fr',
        'lines': [
          {'screen': 'home', 'say': 'Bonjour.'},
        ],
        'voice': {'voice': 'ff_siwis'},
      });
      (edited['end']! as Map)['line'] = 'Fin.';
      final overlay = overlayOf(base, edited, keep: {'variantOf': 'promo'});
      expect(overlay['variantOf'], 'promo');
      expect(overlay['language'], 'fr');
      expect(overlay['voice'], {'voice': 'ff_siwis'});
      expect(overlay['end'], {'line': 'Fin.'});
      expect(overlay.containsKey('look'), isFalse);
      expect(overlay.containsKey('format'), isFalse);
      expect(mergeVariant(base, overlay)['lines'], edited['lines']);
    });

    test('Given a reel whose words change, then its translation source '
        'changes; a look does not change it', () {
      final a = reel(), b = reel(), c = reel();
      ((b['lines']! as List)[1] as Map)['say'] = 'Tap the [mic] now.';
      c['look'] = 'glass';
      expect(translationSource(a), isNot(translationSource(b)));
      expect(translationSource(a), translationSource(c));
    });

    test('Given the specs folder, then languages are found and a variant '
        'reads as the reel with its language and hook', () {
      final dir = Directory.systemTemp.createTempSync('blaq_reel_variants');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/promo.json').writeAsStringSync(jsonEncode(reel()));
      File('${dir.path}/promo.fr.json').writeAsStringSync(
        jsonEncode({
          'language': 'fr',
          'source': translationSource(reel()),
          'lines': [
            {'screen': 'home', 'say': 'Un reçu perdu ?'},
            {'screen': 'home', 'say': 'Touchez le [micro].'},
            {'screen': 'say', 'say': 'Et dites-le.'},
          ],
          'hooks': [
            {'say': 'Une phrase, trois dépenses.'},
          ],
        }),
      );
      File('${dir.path}/other.json').writeAsStringSync('{}');
      expect(languagesOf(dir.path, 'promo'), ['fr']);
      expect(translationIsCurrent(dir.path, 'promo', 'fr'), isTrue);
      final fr = readVariantSpec(dir.path, 'promo.fr')!;
      expect(specLanguage(fr), 'fr');
      expect(((fr['lines']! as List)[1] as Map)['say'], 'Touchez le [micro].');
      final h = readVariantSpec(dir.path, 'promo.fr.hook1')!;
      expect(((h['lines']! as List).first as Map)['say'], startsWith('Une'));
      expect(
        () => readVariantSpec(dir.path, 'promo.de'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('translate promo --to de'),
          ),
        ),
      );
      expect(readVariantSpec(dir.path, 'nothing.fr'), isNull);
      // The reel changes: the translation is no longer current.
      File('${dir.path}/promo.json').writeAsStringSync(
        jsonEncode({
          ...reel(),
          'lines': [
            {'screen': 'home', 'say': 'Something new.'},
          ],
        }),
      );
      expect(translationIsCurrent(dir.path, 'promo', 'fr'), isFalse);
    });
  });

  group('hooks', () {
    test('Given a hook of one line, then it replaces the first line and '
        'keeps its screen and chapter', () {
      final s = withHook(reel(), 1);
      final lines = (s['lines']! as List).cast<Map<String, Object?>>();
      expect(lines.length, 3);
      expect(lines.first, {
        'say': 'One sentence, three records.',
        'screen': 'home',
        'chapter': 'Start',
      });
      expect(lines[1]['say'], 'Tap the [mic].');
      expect(s['hook'], 1);
      expect(s.containsKey('hooks'), isFalse);
    });

    test('Given a hook of two lines, then both open the reel', () {
      final lines = (withHook(reel(), 2)['lines']! as List)
          .cast<Map<String, Object?>>();
      expect(lines.map((l) => l['say']), [
        'Receipts pile up.',
        'Not any more.',
        'Tap the [mic].',
        'And say it.',
      ]);
      expect(lines[0]['screen'], 'say');
      expect(lines[1]['screen'], 'home');
    });

    test('Given no such hook, or one that leaves the reel no line, then it '
        'says so', () {
      expect(() => withHook(reel(), 3), throwsFormatException);
      expect(
        () => withHook({
          ...reel(),
          'hooks': [
            {'say': 'All of it.', 'replaces': 3},
          ],
        }, 1),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('at least one line'),
          ),
        ),
      );
    });

    test('Given a reel\'s times and a longer hook, then the rest of the reel '
        'moves later by exactly what the hook added', () {
      // The reel: three lines at 0.35, 2.0 and 4.0 s.
      final base = Timing(
        source: 'kokoro:af_heart',
        length: 6,
        matched: 9,
        words: const [
          WordTime('Ever', 0.35, 0.6, 0, 0),
          WordTime('lose', 0.6, 0.8, 0, 1),
          WordTime('a', 0.8, 0.9, 0, 2),
          WordTime('receipt?', 0.9, 1.4, 0, 3),
          WordTime('Tap', 2.0, 2.2, 1, 0),
          WordTime('the', 2.2, 2.3, 1, 1),
          WordTime('mic.', 2.3, 2.7, 1, 2),
          WordTime('And', 4.0, 4.2, 2, 0),
          WordTime('say', 4.2, 4.4, 2, 1),
          WordTime('it.', 4.4, 4.8, 2, 2),
        ],
      );
      // The hook's line runs 1.5 s longer, so the rest starts 1.5 s later.
      final hook = Timing(
        source: 'kokoro:af_heart',
        length: 7.5,
        matched: 4,
        words: const [
          WordTime('One', 0.35, 0.7, 0, 0),
          WordTime('sentence,', 0.7, 1.4, 0, 1),
          WordTime('three', 1.6, 2.2, 0, 2),
          WordTime('records.', 2.2, 2.9, 0, 3),
        ],
      );
      final t = hookTiming(
        base: base,
        baseStarts: const [0.35, 2.0, 4.0],
        replaced: 1,
        hook: hook,
        starts: const [0.35, 3.5, 5.5],
        source: 'kokoro:af_heart',
        length: 7.5,
        audio: 'app_reels/voice/promo.hook1/take.wav',
      );
      expect(t.words.map((w) => w.w).take(5), [
        'One',
        'sentence,',
        'three',
        'records.',
        'Tap',
      ]);
      final rest = t.words.skip(4).toList();
      for (final (i, w) in rest.indexed) {
        final was = base.words[4 + i];
        expect(w.s - was.s, closeTo(1.5, 1e-9), reason: w.w);
        expect(w.e - was.e, closeTo(1.5, 1e-9), reason: w.w);
        expect(w.line, was.line);
        expect(w.index, was.index);
      }
      expect(t.matched, 4 + 5);
      expect(t.length, 7.5);
      // It fits the reel opened with the hook.
      expect(t.fits(NarrationScript.fromSpec(withHook(reel(), 1))!), isTrue);
    });

    test('Given a two-line hook replacing one line, then the rest moves '
        'down a line too', () {
      final base = Timing(
        source: 's',
        length: 4,
        words: const [
          WordTime('a', 0.35, 0.5, 0, 0),
          WordTime('b', 2.0, 2.2, 1, 0),
        ],
      );
      final hook = Timing(
        source: 's',
        length: 5,
        words: const [
          WordTime('x', 0.35, 0.5, 0, 0),
          WordTime('y', 1.2, 1.4, 1, 0),
        ],
      );
      final t = hookTiming(
        base: base,
        baseStarts: const [0.35, 2.0],
        replaced: 1,
        hook: hook,
        starts: const [0.35, 1.2, 2.6],
        source: 's',
        length: 5,
      );
      expect(t.words.map((w) => (w.w, w.line)), [('x', 0), ('y', 1), ('b', 2)]);
      expect(t.words.last.s, closeTo(2.6, 1e-9));
    });
  });

  group('languages and voices', () {
    test('Given a Kokoro reel, then a language Kokoro speaks takes its voice '
        'and one it cannot moves to Azure, with a note', () {
      const base = {'provider': 'kokoro', 'voice': 'af_heart', 'pace': 150};
      final fr = translatedVoice('fr', base);
      expect(fr.voice, {
        'provider': 'kokoro',
        'voice': 'ff_siwis',
        'pace': 150,
      });
      expect(fr.note, isNull);
      expect(translatedVoice('pt', base).voice['voice'], 'pf_dora');
      final de = translatedVoice('de', base);
      expect(de.voice['provider'], 'azure');
      expect(de.voice['voice'], 'de-DE-KatjaNeural');
      expect(de.note, contains('Kokoro cannot speak German'));
    });

    test('Given hosted voices, then Azure takes a native voice and OpenAI '
        'keeps its own', () {
      expect(
        translatedVoice('fr', {
          'provider': 'azure',
          'voice': 'en-US-AvaMultilingualNeural',
        }).voice['voice'],
        'fr-FR-DeniseNeural',
      );
      expect(
        translatedVoice('fr', {'provider': 'openai', 'voice': 'marin'}).voice,
        {'provider': 'openai', 'voice': 'marin'},
      );
    });

    test('Kokoro speaks eight languages, and not German', () {
      expect(kokoroLanguages, containsAll(['French', 'Spanish', 'Japanese']));
      expect(kokoroLanguages, isNot(contains('German')));
      expect(localeParts('pt-br'), (
        language: 'pt',
        script: null,
        country: 'BR',
      ));
      expect(localeParts('zh-hant').script, 'Hant');
    });

    test('Given a language, then the step label is in it', () {
      expect(stepWord('en'), 'STEP');
      expect(stepWord('fr'), 'ÉTAPE');
      expect(stepWord('pt-br'), 'PASSO');
      expect(stepWord('de'), 'SCHRITT');
      expect(stepWord('xx'), 'STEP');
    });

    test('Given accented words, then they match as the model hears them', () {
      expect(normWord('Créez'), 'creez');
      expect(normWord('à'), 'a');
      expect(normWord('Ação.'), 'acao');
      expect(normWord('Straße'), 'strasse');
      expect(normWord("don't,"), "don't");
      expect(normWord('760'), '760');
    });
  });
}
