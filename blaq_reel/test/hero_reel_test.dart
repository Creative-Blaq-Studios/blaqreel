import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/narration.dart';
import 'package:blaq_reel/src/hero/clip.dart';
import 'package:blaq_reel/src/hero/hash.dart';
import 'package:flutter_test/flutter_test.dart';

/// A narrated spec that opens on a hero clip and plays another on a word.
Map<String, Object?> _spec() => {
  'open': {'hero': 'orbit'},
  'lines': [
    {
      'screen': 'home',
      'say': 'Everything you share, [in one place].',
      'do': {
        'in one place': {
          'hero': {'scene': 'studio', 'box': 'full', 'behind': true},
        },
      },
    },
    {
      'screen': 'home',
      'say': 'Then [this].',
      'do': {
        'this': {'hero': 'desk'},
      },
    },
  ],
};

void main() {
  group('the hero action', () {
    test('reads from a line, short or long, and writes back', () {
      // Given the two forms
      final short = NarrationAction.fromJson('hero', 'desk');
      final long = NarrationAction.fromJson('hero', {
        'scene': 'studio',
        'box': [0.1, 0.1, 0.5, 0.5],
        'behind': true,
      });
      // Then each keeps its scene and settings, and writes as it was read
      expect(short.kind, ActionKind.hero);
      expect(short.options, {'scene': 'desk'});
      expect(short.toJson(), 'desk');
      expect(long.options['behind'], true);
      expect(long.toJson(), {
        'scene': 'studio',
        'box': [0.1, 0.1, 0.5, 0.5],
        'behind': true,
      });
    });

    test('plans from its word for the clip\'s length', () {
      // Given the spec with its clips found (4.5 s each, 30 fps)
      final spec = resolveHeroes(
        _spec(),
        format: 'wide',
        clip: (n) => HeroClip('out/hero/$n/wide', 30, 135),
      );
      final plan = narrationPlan(spec, null, format: 'wide');
      // Then the intro is the opening clip's length
      expect(plan['intro'], 4.5);
      final heroes = [
        for (final a in (plan['actions']! as List).cast<Map<String, Object?>>())
          if (a['kind'] == 'hero') a,
      ];
      expect(heroes.map((a) => a['scene']), ['studio', 'desk']);
      final first = heroes.first;
      expect(first['box'], 'full');
      expect(first['behind'], true);
      expect(first['frames'], 'out/hero/studio/wide');
      expect(first['fps'], 30);
      expect((first['e']! as num) - (first['t']! as num), closeTo(4.5, 0.002));
      expect(heroes.last['behind'], false);
    });

    test('plans before it is rendered, for the scene\'s default length', () {
      final plan = narrationPlan(_spec(), null, format: 'wide');
      expect(plan['intro'], heroLength);
      final a = (plan['actions']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((a) => a['kind'] == 'hero');
      expect((a['e']! as num) - (a['t']! as num), closeTo(heroLength, 0.002));
      expect(a.containsKey('frames'), isFalse);
    });
  });

  group('finding clips for a reel', () {
    test('open.hero becomes a full-frame clip with no logo', () {
      final spec = resolveHeroes(
        _spec(),
        format: 'vertical',
        clip: (n) => HeroClip('out/hero/$n/vertical', 30, 90),
      );
      final open = (spec['open']! as Map).cast<String, Object?>();
      expect(open['length'], 3.0);
      expect(open.containsKey('logo'), isTrue);
      expect(open['logo'], isNull);
      expect((open['media']! as List).first, {
        'frames': 'out/hero/orbit/vertical',
        'fps': 30,
        'box': [0, 0, 100, 100],
        'fit': 'cover',
        'loop': false,
      });
    });

    test('a media entry plays once, from its time for its length', () {
      final spec = resolveHeroes(
        {
          'media': [
            {
              'hero': 'orbit',
              'at': 1.5,
              'box': [50, 0, 50, 50],
            },
            {'image': 'a.png'},
          ],
        },
        format: 'wide',
        clip: (n) => HeroClip('d/$n', 25, 100),
      );
      final m = (spec['media']! as List).cast<Map<String, Object?>>();
      expect(m.first, {
        'at': 1.5,
        'box': [50, 0, 50, 50],
        'frames': 'd/orbit',
        'fps': 25,
        'until': 5.5,
        'loop': false,
        'fit': 'cover',
      });
      expect(m.last, {'image': 'a.png'});
      expect(usesHeroes({'media': m}), isFalse);
      expect(usesHeroes(_spec()), isTrue);
    });

    group('on disk', () {
      late Directory root;
      late File scene;
      setUp(() {
        root = Directory.systemTemp.createTempSync('hero_clip');
        Directory('${root.path}/app_reels/hero').createSync(recursive: true);
        File('${root.path}/app_reels/reel.yaml').writeAsStringSync(
          'brand:\n  ink: "#111111"\n  accent: "#FFD97A"\n  paper: "#F5F5F5"\n',
        );
        scene = File('${root.path}/app_reels/hero/orbit.json')
          ..writeAsStringSync(jsonEncode({'mood': 'orbit'}));
      });
      tearDown(() => root.deleteSync(recursive: true));

      void render(String dir, {bool complete = true}) {
        Directory(dir).createSync(recursive: true);
        for (var i = 0; i < 3; i++) {
          File('$dir/${heroFrameName(i)}').writeAsStringSync('png');
        }
        HeroManifest(
          key: 'k',
          inputsKey: 'i',
          inputs: heroInputs(
            scene: scene,
            brand: heroBrand('${root.path}/app_reels'),
            textures: const [],
          ),
          gpu: 'test',
          host: 'here',
          fps: 30,
          frames: 3,
          spp: 4,
          size: const [96, 54],
          complete: complete,
        ).write(dir);
      }

      HeroClip find() => findHeroClip(
        root: root.path,
        out: '${root.path}/out',
        name: 'orbit',
        format: 'wide',
      );

      test('names the command when the clip is missing', () {
        expect(
          find,
          throwsA(
            isA<HeroClipError>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('it has not been rendered'),
                contains('dart run blaq_reel hero render orbit --format wide'),
              ),
            ),
          ),
        );
      });

      test('finds a current render, and notices when the scene changes', () {
        render(heroFramesDir('${root.path}/out', 'orbit', 'wide'));
        final c = find();
        expect(c.frames, 3);
        expect(c.draft, isFalse);
        expect(c.length, closeTo(0.1, 1e-9));
        scene.writeAsStringSync(jsonEncode({'mood': 'studio'}));
        expect(
          find,
          throwsA(
            isA<HeroClipError>().having(
              (e) => e.message,
              'message',
              contains('the scene file changed'),
            ),
          ),
        );
      });

      test('falls back to a current draft', () {
        render(
          heroFramesDir('${root.path}/out', 'orbit', 'wide'),
          complete: false,
        );
        render(heroFramesDir('${root.path}/out', 'orbit', 'wide', draft: true));
        final c = find();
        expect(c.draft, isTrue);
        expect(c.dir, endsWith('wide-draft'));
      });

      test('notices a changed picture or brand', () {
        final pic = File('${root.path}/pic.png')..writeAsStringSync('a');
        final dir = heroFramesDir('${root.path}/out', 'orbit', 'wide');
        render(dir);
        HeroManifest(
          key: 'k',
          inputsKey: 'i',
          inputs: heroInputs(
            scene: scene,
            brand: heroBrand('${root.path}/app_reels'),
            textures: [pic.path],
          ),
          gpu: 'test',
          host: 'here',
          fps: 30,
          frames: 3,
          spp: 4,
          size: const [96, 54],
          complete: true,
        ).write(dir);
        expect(
          heroStale(dir, scene, heroBrand('${root.path}/app_reels')),
          isNull,
        );
        pic.writeAsStringSync('b');
        expect(
          heroStale(dir, scene, heroBrand('${root.path}/app_reels')),
          contains('pic.png'),
        );
        expect(
          heroStale(dir, scene, const {'accent': '#000000'}),
          'the brand colours changed',
        );
      });

      test('reads lengths from scene files for planning', () {
        scene.writeAsStringSync(jsonEncode({'mood': 'orbit', 'length': 2.5}));
        expect(heroLengths(_spec(), root.path), {'orbit': 2.5});
        expect(hashFile(scene), isNotEmpty);
      });
    });
  });
}
