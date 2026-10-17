import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/cli/hero.dart';
import 'package:blaq_reel/src/hero/hash.dart';
import 'package:blaq_reel/src/hero/scene.dart';
import 'package:flutter_test/flutter_test.dart';

/// A small preset, as `lib/hero/presets/*.json` writes one.
final _preset = <String, Object?>{
  'length': 4,
  'world': {'kind': 'floor'},
  'camera': {
    'keys': [
      {
        'at': 0,
        'pos': [0, 0, 6],
        'look': [0, 0, 0],
        'fov': 25,
      },
    ],
  },
  'focus': {'target': 'card', 'aperture': 0.08},
  'objects': [
    {
      'id': 'phone',
      'kind': 'phone',
      'size': 1.56,
      'keys': [
        {
          'at': 0,
          'pos': [1, 0, 0],
        },
      ],
    },
    {
      'id': 'card',
      'kind': 'card',
      'size': 1.2,
      'material': {'glow': 0.4},
      'keys': [
        {
          'at': 0,
          'pos': [-1, 0, 0],
        },
      ],
    },
    {
      'id': 'card2',
      'kind': 'card',
      'size': 1.2,
      'keys': [
        {
          'at': 0,
          'pos': [-1, 1, 0],
        },
      ],
    },
    {
      'id': 'ring',
      'kind': 'ring',
      'size': 2,
      'keys': [
        {
          'at': 0,
          'pos': [0, 0, 0],
        },
      ],
    },
  ],
  'tall': {
    'objects': [
      {
        'id': 'phone',
        'keys': [
          {
            'at': 0,
            'pos': [0, 1, 0],
          },
        ],
      },
    ],
  },
};

final _presets = {'orbit': _preset};

HeroScene _parse(Map<String, Object?> json, {String? format}) =>
    HeroScene.parse(json, name: 'test', presets: _presets, format: format);

List<String> _problems(Map<String, Object?> json) {
  try {
    _parse(json);
  } on HeroSceneError catch (e) {
    return e.problems;
  }
  fail('expected the scene to be refused');
}

/// A file that starts like a PNG of [w]×[h]: enough for [pngSize].
File _pngHeader(String path, int w, int h) {
  List<int> u32(int v) => [v >> 24 & 255, v >> 16 & 255, v >> 8 & 255, v & 255];
  return File(path)..writeAsBytesSync([
    0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, //
    0, 0, 0, 13, 0x49, 0x48, 0x44, 0x52, ...u32(w), ...u32(h),
  ]);
}

void main() {
  group('a scene file', () {
    test('merges with its preset: faces given, the rest left out', () {
      // Given a scene that names faces for the phone and the card only
      final s = _parse({
        'mood': 'orbit',
        'objects': [
          {'id': 'phone', 'face': 'home'},
          {
            'id': 'card',
            'face': 'home/WalletSummaryCard',
            'material': {'depth': 0.08},
          },
        ],
      });
      // Then the preset's objects take the faces, card2 is left out, the
      // ring (which needs none) stays, and materials merge
      expect(s.objects.map((o) => o['id']), ['phone', 'card', 'ring']);
      expect(s.leftOut, ['card2']);
      expect(s.objects[1]['material'], {'glow': 0.4, 'depth': 0.08});
      expect(s.frames, 120);
      expect(s.format, 'wide');
      expect(s.spp, heroSpp);
    });

    test('takes the preset\'s tall layout in a tall frame', () {
      // Given the same scene rendered vertical
      final s = _parse({
        'mood': 'orbit',
        'objects': [
          {'id': 'phone', 'face': 'home'},
          {'id': 'card', 'face': 'home/WalletSummaryCard'},
        ],
      }, format: 'vertical');
      // Then the phone has the tall keys
      expect(s.pixels, (1080, 1920));
      expect((s.objects.first['keys']! as List).first, {
        'at': 0,
        'pos': [0, 1, 0],
      });
    });

    test('lets an object be switched off', () {
      final s = _parse({
        'mood': 'orbit',
        'objects': [
          {'id': 'phone', 'face': 'home'},
          {'id': 'card', 'face': 'home/A'},
          {'id': 'ring', 'off': true},
        ],
      });
      expect(s.objects.map((o) => o['id']), ['phone', 'card']);
    });

    test('says what is wrong, with paths', () {
      // Given a scene with a typo, a bad colour, keys out of order, an
      // unknown ease and a mood that does not exist
      final p = _problems({
        'mood': 'disco',
        'lenght': 3,
        'objects': [
          {
            'id': 'coin',
            'kind': 'coin',
            'size': 0.5,
            'keys': [
              {'at': 2},
              {'at': 1, 'ease': 'bouncy'},
            ],
          },
        ],
        'world': {'color': 'mauve'},
      });
      // Then each is named where it is
      expect(p, contains(startsWith('lenght: not a key here')));
      expect(p, contains(startsWith('mood: "disco" is not a mood')));
      expect(
        p,
        contains(startsWith('objects[0].keys[1].at: keys go in time order')),
      );
      expect(p, contains(startsWith('objects[0].keys[1].ease: one of out')));
      expect(p, contains(startsWith('world.color: a colour')));
    });

    test('checks materials against the kind once merged', () {
      final p = _problems({
        'mood': 'orbit',
        'objects': [
          {'id': 'phone', 'face': 'home'},
          {
            'id': 'card',
            'face': 'home/A',
            'material': {
              'relief': 2,
              'edge': ['accent', 'nope'],
            },
          },
        ],
      });
      expect(
        p,
        contains(startsWith('objects: "card".material.relief: not a key here')),
      );
      expect(
        p,
        contains(startsWith('objects: "card".material.edge: two colours')),
      );
    });

    test('needs a face on an object it adds, and a real focus target', () {
      final p = _problems({
        'mood': 'orbit',
        'objects': [
          {'id': 'phone', 'face': 'home'},
          {
            'id': 'extra',
            'kind': 'card',
            'size': 1,
            'keys': [
              {'at': 0},
            ],
          },
        ],
      });
      expect(p, contains(startsWith('objects: "extra" (a card) needs a face')));
      // The preset's card was left out: its focus moves to the phone.
      expect(p, isNot(contains(startsWith('focus.target'))));
    });

    test('moves the preset\'s focus to the phone when its object is left '
        'out', () {
      // Given an app with no parts yet: only the phone has a picture
      final s = _parse({
        'mood': 'orbit',
        'objects': [
          {'id': 'phone', 'face': 'home'},
        ],
      });
      // Then the scene renders, focused on the phone
      expect(s.leftOut, contains('card'));
      expect(s.focus['target'], 'phone');
    });

    test('keeps a focus the scene names itself, and says it is missing', () {
      final p = _problems({
        'mood': 'orbit',
        'objects': [
          {'id': 'phone', 'face': 'home'},
        ],
        'focus': {'target': 'card'},
      });
      expect(
        p,
        contains(contains('focus.target: no object "card" (it was left out')),
      );
    });

    test('reads colours by name, hex or mix', () {
      expect(isHeroColour('#FFD97A'), isTrue);
      expect(isHeroColour('accent-deep'), isTrue);
      expect(isHeroColour('mix(ink, #000000, 0.7)'), isTrue);
      expect(isHeroColour('mix(ink, #000000, 1.7)'), isFalse);
      expect(isHeroColour('teal'), isFalse);
    });

    test('every shipped preset reads, in every format', () {
      // Given the presets in lib/hero/presets
      final presets = loadHeroPresets(heroRendererDir());
      expect(presets.keys.toSet(), heroMoods.toSet());
      for (final MapEntry(:key, :value) in presets.entries) {
        expect(HeroScene.checkPreset(value), isEmpty, reason: key);
        // When each is given faces for all its objects
        final faces = [
          for (final o in value['objects']! as List)
            {'id': (o as Map)['id'], 'face': 'home/A'},
        ];
        for (final f in heroSizes.keys) {
          final s = HeroScene.parse(
            {'mood': key, 'objects': faces},
            name: key,
            presets: presets,
            format: f,
          );
          // Then nothing is left out
          expect(s.leftOut, isEmpty, reason: '$key $f');
        }
      }
    });
  });

  group('parts from the catalogue', () {
    late Directory dir;
    late HeroCatalogue cat;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('hero_cat');
      _pngHeader('${dir.path}/screen-1-0.png', 786, 1704);
      _pngHeader('${dir.path}/screen-2-0.png', 640, 160);
      cat = HeroCatalogue(dir.path, {
        'screens': [
          {
            'id': 'home',
            'image': 'screen-1-0.png',
            'width': 393.0,
            'height': 852.0,
            'parts': [
              {
                'name': 'WalletSummaryCard',
                'rect': [18.0, 174.0, 274.0, 199.0],
              },
              {
                'name': 'WalletSummaryCard',
                'rect': [304.0, 174.0, 89.0, 199.0],
              },
            ],
          },
          {
            'id': 'button',
            'kind': 'component',
            'image': 'screen-2-0.png',
            'width': 320.0,
            'height': 80.0,
            'parts': <Object?>[],
          },
        ],
        'logos': {'mark': <String, Object?>{}},
      });
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('crops a part by its rect at the picture\'s own scale', () {
      // Given a 2× catalogue (786 pixels for 393 logical)
      final f = cat.resolve('home/WalletSummaryCard', kind: 'card');
      // Then the rect is doubled
      expect(f.kind, 'part');
      expect(f.crop, [36, 348, 548, 398]);
      // And the second of that name is "#2"
      expect(cat.resolve('home/WalletSummaryCard#2', kind: 'card').crop, [
        608,
        348,
        178,
        398,
      ]);
    });

    test('crop math rounds edges and stays in the picture', () {
      expect(
        cropRect(
          [10.4, 0, 400, 20.2],
          logical: (393, 852),
          pixels: (1572, 3408),
        ),
        [42, 0, 1530, 81],
      );
    });

    test('a screen goes on a phone, a logo on a coin', () {
      expect(cat.resolve('home', kind: 'phone').kind, 'screen');
      expect(
        cat.resolve('logo/mark', kind: 'coin').file,
        endsWith('logo-mark-ink.png'),
      );
      expect(cat.resolve('button', kind: 'card').kind, 'part');
    });

    test('says what is there when a face is not', () {
      expect(
        () => cat.resolve('home/Nope', kind: 'card'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('its parts are WalletSummaryCard'),
          ),
        ),
      );
      expect(
        () => cat.resolve('settings', kind: 'phone'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('it has home, button'),
          ),
        ),
      );
      expect(
        () => cat.resolve('home/WalletSummaryCard', kind: 'phone'),
        throwsA(isA<FormatException>()),
      );
      expect(
        () => cat.resolve('home/WalletSummaryCard#3', kind: 'card'),
        throwsA(isA<FormatException>()),
      );
    });

    test('the job lists each picture once, with its crop', () {
      final s = _parse({
        'mood': 'orbit',
        'objects': [
          {'id': 'phone', 'face': 'home'},
          {'id': 'card', 'face': 'home/WalletSummaryCard'},
          {'id': 'card2', 'face': 'home/WalletSummaryCard'},
        ],
      });
      final built = heroJob(s, cat, brand: {'accent': '#FFD97A'}, draft: true);
      final job = built.job;
      expect(job['spp'], heroDraftSpp);
      expect(job['size'], [1920, 1080]);
      final textures = (job['textures']! as List).cast<Map<String, Object?>>();
      expect(textures.map((t) => t['kind']), ['screen', 'part']);
      expect(textures[1]['crop'], [36, 348, 548, 398]);
      expect(built.textures.length, 2);
      final objects = (job['objects']! as List).cast<Map<String, Object?>>();
      expect(objects[1]['face'], objects[2]['face']);
    });

    test('a card rising out of the phone starts on its slot, which the '
        'phone leaves empty', () {
      // Given a card that rises out of the phone, and the phone's hole
      final s = _parse({
        'mood': 'orbit',
        'objects': [
          {
            'id': 'phone',
            'face': 'home',
            'holes': ['home/WalletSummaryCard'],
          },
          {'id': 'card', 'face': 'home/WalletSummaryCard', 'from': 'phone'},
        ],
      });

      // When the job is built
      final job = heroJob(s, cat, brand: {'accent': '#FFD97A'}).job;
      final objects = (job['objects']! as List).cast<Map<String, Object?>>();
      final textures = (job['textures']! as List).cast<Map<String, Object?>>();

      // Then the card's slot is its part's place, as fractions of the screen
      final slot = (objects[1]['slot']! as List).cast<double>();
      expect(slot[0], closeTo((36 + 548 / 2) / 786, 1e-9));
      expect(slot[1], closeTo((348 + 398 / 2) / 1704, 1e-9));
      expect(slot[2], closeTo(548 / 786, 1e-9));
      // And the phone's screen leaves that part's box empty
      final screen = textures.firstWhere((t) => t['id'] == objects[0]['face']);
      expect(screen['holes'], [
        [36, 348, 548, 398],
      ]);
    });

    test('the 3D phone is built to the device the pictures were drawn for, '
        'and a picture that does not fit it is refused', () {
      HeroScene scene() => _parse({
        'mood': 'orbit',
        'objects': [
          {'id': 'phone', 'face': 'home'},
        ],
      });
      // Given a catalogue drawn for a 393×852 phone with a 12-unit bezel
      cat.map['device'] = {
        'width': 393.0,
        'height': 852.0,
        'radius': 55.0,
        'bezel': 12.0,
      };
      // Then the job's phone is that phone, its corner as a superellipse
      final dv = heroJob(scene(), cat, brand: {}).job['device']! as Map;
      expect(dv['screen'], [393.0, 852.0]);
      expect(dv['bezel'], 12.0);
      expect(dv['radius'], closeTo(78, 0.01));

      // Given a device whose screen the 786×1704 picture does not fit
      cat.map['device'] = {'width': 430.0, 'height': 932.0 * 1.1};
      // Then the job is refused, naming the sizes
      expect(
        () => heroJob(scene(), cat, brand: {}),
        throwsA(isA<HeroSceneError>()),
      );
      cat.map.remove('device');
    });

    test('a hole from another screen is a problem', () {
      final s = _parse({
        'mood': 'orbit',
        'objects': [
          {
            'id': 'phone',
            'face': 'home',
            'holes': ['button/X'],
          },
        ],
      });
      expect(
        () => heroJob(s, cat, brand: {'accent': '#FFD97A'}),
        throwsA(isA<HeroSceneError>()),
      );
    });
  });

  group('the cache key', () {
    test('is 64-bit FNV-1a, stable across runs', () {
      expect((HeroHash()..bytes([0x61])).hex, 'af63dc4c8601ec8c');
      expect(hashString('scene'), hashString('scene'));
      expect(hashString('ab'), isNot(hashString('a')));
    });

    test('changes with the job, a picture, the renderer or the GPU', () {
      final dir = Directory.systemTemp.createTempSync('hero_key');
      addTearDown(() => dir.deleteSync(recursive: true));
      final pic = File('${dir.path}/a.png')..writeAsStringSync('one');
      final job = {'spp': 128};
      final base = heroInputsKey(job, [pic.path], 'r1');
      expect(heroInputsKey({'spp': 128}, [pic.path], 'r1'), base);
      expect(heroInputsKey({'spp': 16}, [pic.path], 'r1'), isNot(base));
      expect(heroInputsKey(job, [pic.path], 'r2'), isNot(base));
      pic.writeAsStringSync('two');
      expect(heroInputsKey(job, [pic.path], 'r1'), isNot(base));
      expect(heroKey(base, 'Apple M4'), isNot(heroKey(base, 'SwiftShader')));
      expect(heroKey(base, 'Apple M4'), heroKey(base, 'Apple M4'));
    });

    test('covers every file of the renderer', () {
      final dir = Directory.systemTemp.createTempSync('hero_r');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/hero.js').writeAsStringSync('a');
      final a = heroRendererHash(dir.path);
      Directory('${dir.path}/presets').createSync();
      File('${dir.path}/presets/x.json').writeAsStringSync(jsonEncode({}));
      expect(heroRendererHash(dir.path), isNot(a));
    });
  });
}
