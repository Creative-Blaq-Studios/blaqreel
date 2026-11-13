// A film of scenes: each scene on its own clock, the joins between them,
// the film level above them, and morphs. Its timing, what shows at every
// moment, its script and JSON read back to the very same film (and the
// same moments, to the last bit) across the promo and hundreds of random
// films, and what the script says when a film is written wrong.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/reel_script.dart';
import 'package:flutter_test/flutter_test.dart';

import 'scene_script_test.dart'
    show
        randomExport,
        randomNotes,
        randomScene,
        randomSound,
        sayItReel,
        stateAt;

/// A short film like the promo: three scenes, a crossfade with a morph,
/// a push, a title across the first two, a ground of its own.
const promoReel = '''film "khumio-promo"
  size 1080×1920
  fps 30
  ground #FFF8E7 #FFE9B0

  title "Bring them in. Then just say it."
    shows from 0.6s to 15s
    at 0s y -360
    rise in at 0.6s for 0.6s

  music "media/promo-bed.m4a"

  scene "invite" 9s
    ground #F3F5F8 #D9DEE6

    camera
      at 0s turn -18° tilt 6° distance 24 fov 35° aim x 0 aim y 0.2

    phone invite
      part AppCard
        morph invite-card

  crossfade for 0.8s

  scene "say-it" 11s
    ground image "media/wash.png"

    camera
      at 0s turn -30° tilt 10° distance 26 fov 35°

    phone say-it-live
      part SayItTranscript
        lift at 1.2s
        at 1.2s move 0 0 0 out 0 -10 120
        at 2.8s move -40 -110 170 bend 70 -60 40

    phone invite
      id hero
      hidden
      at 0s x 600

      part AppCard
        id hero-card
        morph invite-card
        at 0s move 0 -120 200

  push left for 0.6s ease cinematic

  scene "goals" 8s
    camera
      at 0s turn 20° tilt 8° distance 24 fov 35°

    phone goals
''';

FilmDoc film(String s) => FilmDoc.fromScript(s);

/// Everything [evaluateFilm] gives at [t], and every shown scene's own
/// moment, with each number exactly.
String filmStateAt(FilmDoc f, double t) {
  final s = evaluateFilm(f, t);
  return [
    '${s.frame} ${s.join} ${s.progress} ${s.ground}',
    for (final x in s.scenes)
      '${x.index} ${x.local} ${x.opacity} ${x.dx} ${x.dy} ${x.scale} '
          '${(x.carried.toList()..sort()).join(',')}\n'
          '${stateAt(f.scenes[x.index], x.local)}',
    for (final x in s.titles)
      '${x.id} ${x.text} ${x.visible} ${x.pose.x},${x.pose.y},${x.pose.opacity} '
          '${x.font}',
    for (final m in s.morphs)
      '${m.pair} ${m.progress} ${m.fromLocal} ${m.toLocal}',
  ].join('\n');
}

void main() {
  group('Timing', () {
    late FilmDoc f;
    setUp(() => f = film(promoReel));

    test('given three scenes joined by a 0.8 s crossfade and a 0.6 s push, '
        'when timed, then each starts where the one before overlaps it', () {
      expect(f.scenes.map((s) => s.frames), [270, 330, 240]);
      expect(f.joinFrames(0), 24);
      expect(f.joinFrames(1), 18);
      expect(f.startFrame(1), 246);
      expect(f.startFrame(2), 558);
      expect(f.frames, 798);
      expect(f.duration, closeTo(26.6, 1e-12));
      // Every scene keeps its own clock: its start is its 0 s.
      expect(f.start(1), 8.2);
      expect(f.sceneAt(245 / 30), 0);
      expect(f.sceneAt(8.2), 1);
      expect(f.sceneAt(8.9), 1, reason: 'the incoming scene, through a join');
    });

    test('given a join longer than a scene, when timed, then it is held to '
        'what the scenes can give', () {
      f.joins[0].length = 100;
      expect(f.joinFrames(0), 269);
      expect(f.startFrame(1), 1);
    });

    test('given a cut, when timed, then the next scene starts on the frame '
        'after the last', () {
      f.joins[0] = SceneJoin();
      expect(f.joinFrames(0), 0);
      expect(f.startFrame(1), 270);
      expect(f.morphsAt(0), isEmpty, reason: 'a cut does not morph');
    });
  });

  group('What shows', () {
    late FilmDoc f;
    setUp(() => f = film(promoReel));

    test('given the frame before a crossfade, when evaluated, then only the '
        'first scene shows, as drawn', () {
      final s = evaluateFilm(f, 245 / 30);
      expect(s.scenes, hasLength(1));
      expect(s.scenes.single.index, 0);
      expect(s.scenes.single.local, 245 / 30);
      expect(s.scenes.single.still, isTrue);
      expect(s.morphs, isEmpty);
    });

    test('given the crossfade\'s first frame, when evaluated, then the next '
        'scene is underneath at its own 0 s, this one fully over it, and the '
        'invite card sits exactly on its spot in the first scene', () {
      final s = evaluateFilm(f, 246 / 30);
      expect(s.join, 0);
      expect([for (final x in s.scenes) x.index], [1, 0]);
      expect(s.show(1)!.local, 0);
      expect(s.show(0)!.local, 246 / 30);
      expect(s.show(0)!.opacity, 1);
      expect(s.morphs.single.progress, 0);
      expect(s.morphs.single.pair.from.id, 'part-0');
      expect(s.morphs.single.pair.to.id, 'hero-card');
      // Both partners are the morph's to draw while it flies.
      expect(s.show(0)!.carried, {'part-0'});
      expect(s.show(1)!.carried, {'hero-card'});
    });

    test('given the crossfade\'s last frame, when evaluated, then the first '
        'scene has faded away and the card sits exactly on its partner\'s '
        'spot', () {
      final s = evaluateFilm(f, 269 / 30);
      expect(s.progress, 1);
      expect(s.show(0)!.opacity, 0);
      expect(s.morphs.single.progress, 1);
      expect(s.morphs.single.toLocal, 23 / 30);
      final after = evaluateFilm(f, 270 / 30);
      expect(after.scenes.single.index, 1);
      expect(after.scenes.single.carried, isEmpty);
    });

    test('given a crossfade, when evaluated, then both scenes are seen '
        'through one camera, carried from the first framing to the next', () {
      // Given the crossfade between invite (distance 24, turn -18°) and
      // say-it (distance 26, turn -30°)
      CameraPose own(int i, double local) => cameraAt(f.scenes[i], local);

      // When its first, middle and last frames are evaluated
      final first = evaluateFilm(f, 246 / 30);
      final mid = evaluateFilm(f, (246 + 12) / 30);
      final last = evaluateFilm(f, 269 / 30);

      // Then on each, the two scenes share one camera
      for (final s in [first, mid, last]) {
        expect(s.show(0)!.camera, isNotNull);
        expect(s.show(0)!.camera.toString(), s.show(1)!.camera.toString());
      }
      // It starts as the first scene's own and ends as the next's own
      expect(
        first.show(0)!.camera.toString(),
        own(0, first.show(0)!.local).toString(),
      );
      expect(
        last.show(1)!.camera.toString(),
        own(1, last.show(1)!.local).toString(),
      );
      // And between, it is eased part of the way
      final e = DocEase.smooth.curve.transform(12 / 23);
      expect(mid.show(1)!.camera!.distance, closeTo(24 + 2 * e, 1e-9));
      expect(mid.show(1)!.camera!.yaw, closeTo(-18 - 12 * e, 1e-9));
      // A push leaves each scene its own camera
      final push = evaluateFilm(f, (558 + 9) / 30);
      expect(push.show(1)!.camera, isNull);
      expect(push.show(2)!.camera, isNull);
      // And a scene alone is drawn through its own
      expect(evaluateFilm(f, 100 / 30).scenes.single.camera, isNull);
    });

    test('given the push, when evaluated mid-way, then both scenes travel '
        'left by the same eased amount, a frame apart', () {
      final s = evaluateFilm(f, (558 + 9) / 30);
      final a = s.show(1)!, b = s.show(2)!;
      final e = DocEase.cinematic.curve.transform(9 / 17);
      expect(a.dx, closeTo(-e, 1e-12));
      expect(b.dx, closeTo(1 - e, 1e-12));
      expect(b.dx - a.dx, closeTo(1, 1e-12));
      expect(a.opacity, 1);
      expect(b.opacity, 1);
    });

    test('given a zoom-through, when evaluated, then the scene flies on '
        'and fades while the next comes up to meet it', () {
      f.joins[1].kind = JoinKind.zoomThrough;
      final start = evaluateFilm(f, 558 / 30), end = evaluateFilm(f, 575 / 30);
      expect(start.show(1)!.scale, 1);
      expect(start.show(1)!.opacity, 1);
      expect(start.show(2)!.opacity, 0);
      expect(end.show(1)!.opacity, 0);
      expect(end.show(1)!.scale, greaterThan(1.8));
      expect(end.show(2)!.scale, 1);
      expect(end.show(2)!.opacity, 1);
    });

    test('given the title across the first two scenes, when evaluated, then '
        'it is on through the crossfade on the film\'s own clock', () {
      for (final (t, on) in [
        (0.5, false),
        (0.6, true),
        (8.5, true),
        (15.0, false),
      ]) {
        expect(evaluateFilm(f, t).titles.single.visible, on, reason: '$t');
      }
      // Once Rise in has played, it rests where its key puts it.
      expect(evaluateFilm(f, 1.5).titles.single.pose.y, -360);
    });

    test('given grounds, when evaluated, then the film\'s is behind every '
        'moment, and a swap at render time replaces it or a scene\'s', () {
      expect(
        evaluateFilm(f, 0).ground,
        const Backdrop([Color(0xFFFFF8E7), Color(0xFFFFE9B0)]),
      );
      f.swapGrounds({
        'film': const Backdrop([Color(0xFF111114)]),
        'goals': const Backdrop([], image: 'media/other.png'),
      });
      expect(evaluateFilm(f, 0).ground, const Backdrop([Color(0xFF111114)]));
      expect(f.scene('goals')!.ground!.image, 'media/other.png');
      expect(() => f.swapGrounds({'nope': Backdrop.none}), throwsArgumentError);
    });
  });

  group('Morphs', () {
    test('given the same part on the same screen in two neighbouring scenes, '
        'when asked what could pair, then it offers that pair, and pairing by '
        'one name morphs them', () {
      final f = film(promoReel);
      f.scenes[0].parts.single.morph = null;
      f.scenes[1].parts.last.morph = null;
      expect(f.morphsAt(0), isEmpty);
      final offer = f.pairable(0);
      expect(offer.single.$1.id, 'part-0');
      expect(offer.single.$2.id, 'hero-card');
      offer.single.$1.morph = 'card';
      offer.single.$2.morph = 'card';
      expect(f.morphsAt(0).single.name, 'card');
    });
  });

  group('The script', () {
    test('given the promo\'s script, when read and written, then it is '
        'unchanged, and its JSON reads back as the same film', () {
      final f = film(promoReel);
      expect(f.toScript(), promoReel);
      final viaJson = FilmDoc.fromJson(
        (jsonDecode(f.encode()) as Map).cast<String, Object?>(),
      );
      expect(viaJson.encode(), f.encode());
      expect(viaJson.toScript(), promoReel);
      for (var n = 0; n < f.frames; n += 7) {
        expect(
          filmStateAt(viaJson, n / 30),
          filmStateAt(f, n / 30),
          reason: '$n',
        );
      }
    });

    test('given the promo, when read, then its scenes hold their phones, '
        'grounds and parts as written', () {
      final f = film(promoReel);
      expect(f.isFilm, isTrue);
      expect(f.scenes.map((s) => s.name), ['invite', 'say-it', 'goals']);
      final say = f.scenes[1];
      expect(say.phones.map((p) => p.id), ['phone', 'hero']);
      expect(say.phones.last.visible, isFalse);
      expect(say.parts.map((p) => '${p.id}@${p.phone}'), [
        'part-0@phone',
        'hero-card@hero',
      ]);
      expect(say.ground!.image, 'media/wash.png');
      expect(f.scenes[2].ground, isNull);
      expect(f.joins.map((j) => j.kind), [JoinKind.crossfade, JoinKind.push]);
      expect(f.joins[1].ease, DocEase.cinematic);
      expect(f.music.single.file, 'media/promo-bed.m4a');
      expect(f.titles.single.id, 'title-0');
    });

    test('given a lone scene, when read as a film, then it is a film of one '
        'that writes back as the scene', () {
      final f = film(sayItReel);
      expect(f.isFilm, isFalse);
      expect(f.scenes.single.name, 'say-it-lift');
      expect(f.toScript(), sayItReel);
    });

    test('given a film\'s script, when read as a lone scene, then it says to '
        'open it as a film', () {
      expect(() => SceneDoc.fromScript(promoReel), throwsFormatException);
    });

    test('given a film saved as .reel with notes, when changed and saved, '
        'then the notes stay', () {
      final dir = Directory.systemTemp.createTempSync('film_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final path = '${dir.path}/promo.reel';
      File(path).writeAsStringSync(
        promoReel.replaceFirst('  push', '  // Into goals.\n  push'),
      );
      final f = FilmDoc.load(path);
      f.joins[1].length = 0.5;
      f.save(path);
      expect(
        File(path).readAsStringSync(),
        contains('  // Into goals.\n  push left for 0.5s ease cinematic'),
      );
      expect(FilmDoc.load(path).encode(), f.encode());
    });
  });

  group('What the script says', () {
    List<String> problems(String s) => [
      for (final d in parseScript(s).diagnostics)
        '${d.severity.name}: ${d.message}',
    ];

    test('given a join before the first scene, two in a row, or after the '
        'last, when read, then each is placed and said plainly', () {
      final p = problems('''film "f"
  crossfade for 1s
  scene "a" 2s
    phone home
  push left for 1s
  crossfade for 1s
  scene "b" 2s
    phone home
  cut
''');
      expect(p, [
        'error: A join goes between two scenes: there is no scene before this one.',
        'error: Two joins in a row (the other is on line 5): a join goes between two scenes.',
        'error: A join goes between two scenes: there is no scene after this one.',
      ]);
    });

    test('given two scenes of one name, a scene\'s own size, two grounds '
        'and a morph with no partner, when read, then each is said', () {
      final p = problems('''film "f"
  scene "a" 2s
    size 1080×1920
    ground #FFFFFF
    ground image "x.png"
    phone home
      part AppCard
        morph lonely
  scene "a" 2s
    phone home
''');
      expect(
        p,
        unorderedEquals([
          'error: Two scenes are called “a” (the other is on line 2): give each its own name.',
          'error: In a film every scene has the film\'s size: write it under film, not here.',
          'error: There is a “ground” line here already (line 4): a scene stands on one ground.',
          'warning: No part in the scene before or after morphs as “lonely”: give its partner the same morph name.',
        ]),
      );
    });

    test('given a mistyped join, when read, then it offers the join meant', () {
      final d = parseScript('''film "f"
  scene "a" 2s
    phone home
  crosfade for 1s
  scene "b" 2s
    phone home
''').diagnostics.single;
      expect(
        d.message,
        'Unknown “crosfade” in the film. Did you mean crossfade?',
      );
      expect(d.fix!.text, 'crossfade');
    });

    test('given a film, when typing a line under it or after push, then '
        'autocomplete offers its lines and the ways a push goes', () {
      const src = 'film "f"\n  \n';
      final lines = complete(
        src,
        src.indexOf('\n  ') + 3,
      ).items.map((s) => s.label);
      expect(
        lines,
        containsAll([
          'scene',
          'title',
          'music',
          'crossfade',
          'push',
          'zoom-through',
          'cut',
          'ground',
          'ground image',
        ]),
      );
      const push = 'film "f"\n  scene "a" 1s\n    phone home\n  push \n';
      final ways = complete(
        push,
        push.indexOf('push ') + 5,
      ).items.map((s) => s.label);
      expect(ways, ['left', 'right', 'up', 'down']);
      const part = 'scene "a" 1s\n  phone home\n    part AppCard\n      mor';
      expect(complete(part, part.length).items.map((s) => s.label), ['morph']);
    });

    test('given a film\'s lines, when read, then each points at its scene, '
        'its join or the film level', () {
      final doc = parseScript(promoReel);
      ScriptTarget? at(String words) => doc
          .lines[promoReel.split('\n').indexWhere((l) => l.trim() == words)]
          ?.target;
      expect(at('crossfade for 0.8s')!.kind, TargetKind.join);
      expect(at('crossfade for 0.8s')!.index, 0);
      expect(at('push left for 0.6s ease cinematic')!.index, 1);
      expect(at('title "Bring them in. Then just say it."')!.layer, 'title-0');
      expect(at('title "Bring them in. Then just say it."')!.scene, -1);
      expect(at('morph invite-card')!.scene, 0);
      expect(at('id hero-card')!.layer, 'hero-card');
      expect(at('id hero-card')!.scene, 1);
      expect(at('phone goals')!.scene, 2);
      expect(at('music "media/promo-bed.m4a"')!.kind, TargetKind.sound);
    });
  });

  group('Round trips across random films', () {
    FilmDoc randomFilm(math.Random r) {
      T pick<T>(List<T> l) => l[r.nextInt(l.length)];
      final n = 1 + r.nextInt(3);
      final scenes = [
        for (var i = 0; i < n; i++)
          randomScene(r, film: true, name: 'scene $i'),
      ];
      final fps = scenes.first.fps;
      double time() => r.nextInt(20 * fps) / fps;
      final f = FilmDoc(
        name: pick(['khumio-promo', 'A "film"']),
        width: 1080,
        height: 1920,
        fps: fps,
        scenes: scenes,
        joins: [
          for (var i = 0; i < n - 1; i++)
            () {
              final kind = pick(JoinKind.values);
              return SceneJoin(
                kind: kind,
                length: (1 + r.nextInt(fps)) / fps,
                way: pick(PushWay.values),
                ease: pick(DocEase.values),
                shape: kind == JoinKind.wipe
                    ? pick(WipeShape.values)
                    : WipeShape.circle,
                part: kind == JoinKind.iris
                    ? 'part-0'
                    : kind == JoinKind.wipe && r.nextBool()
                    ? 'part-0'
                    : null,
                colours: kind == JoinKind.pour && r.nextBool()
                    ? [
                        for (var c = 0; c <= r.nextInt(3); c++)
                          0xFF000000 | r.nextInt(0xFFFFFF),
                      ]
                    : [],
              );
            }(),
        ],
        titles: [
          for (var i = 0; i < r.nextInt(3); i++)
            TextLayer(
              id: r.nextBool() ? 'title-$i' : 'big-$i',
              text: pick(['Bring them in.', 'Say it.']),
              from: time(),
              to: r.nextBool() ? double.infinity : 30,
            )..track(Prop.y).set(0, -300),
        ],
        grounds: [
          for (var i = 0; i < r.nextInt(3); i++)
            FilmGround(
              r.nextBool()
                  ? const Backdrop([Color(0xFFFFF8E7), Color(0xFFFFE9B0)])
                  : const Backdrop([], image: 'media/wash.png'),
              from: r.nextBool() ? 0 : time(),
              to: r.nextBool() ? double.infinity : 40,
            ),
        ],
        music: [if (r.nextBool()) MusicClip('media/bed.m4a', from: time())],
        sound: randomSound(r, time),
        export: r.nextBool()
            ? randomExport(r, [for (final s in scenes) s.name])
            : null,
        notes: randomNotes(r, time, ['title-0', 'title-1']),
      );
      // A cut is written by leaving it out, so it has no length to keep.
      for (final j in f.joins) {
        if (j.kind == JoinKind.cut) {
          j
            ..length = 0
            ..ease = DocEase.smooth;
        }
        if (j.kind != JoinKind.push) j.way = PushWay.left;
      }
      return FilmDoc.fromJson(
        (jsonDecode(f.encode()) as Map).cast<String, Object?>(),
      );
    }

    test('given 200 random films, when each is written and read back, then '
        'it is the same film, its text writes back unchanged, and every '
        'moment is the same to the last bit', () {
      for (var seed = 0; seed < 200; seed++) {
        final f = randomFilm(math.Random(seed));
        final text = f.toScript();
        final doc = parseScript(text);
        expect(
          doc.errors,
          isEmpty,
          reason:
              'seed $seed: ${doc.errors.map((e) => '${doc.where(e.span.start)} ${e.message}')}\n$text',
        );
        final back = FilmDoc.fromScript(text);
        expect(back.encode(), f.encode(), reason: 'seed $seed\n$text');
        expect(back.toScript(), text, reason: 'seed $seed');
        expect(writeScript(doc.root!), text, reason: 'seed $seed');
        for (final t in [0.0, f.duration / 3, f.duration * 0.7]) {
          expect(
            filmStateAt(back, t),
            filmStateAt(f, t),
            reason: 'seed $seed at $t',
          );
        }
        // Every join's first and last shared frame.
        for (var j = 0; j < f.joins.length; j++) {
          final s = f.startFrame(j + 1), k = f.joinFrames(j);
          for (final m in {s, s + k - 1}) {
            expect(filmStateAt(back, m / f.fps), filmStateAt(f, m / f.fps));
          }
        }
      }
    });
  });

  group('a draft\'s copy of the film', () {
    // A draft draws a 30 fps film at 15 fps from a copy made through
    // JSON. The first phone's own id was dropped there: its parts named a
    // phone that was no longer in the scene, and were never drawn.
    const source = '''
film "copy"
  size 1080×1920
  fps 30
  scene "help" 6s
    camera
      at 0s turn 0° distance 20
    phone request-detail
      id track
      hidden
      part AppBrandedPanel
        id status
        alone at 2s for 0s
    phone new-request
      id ask
''';

    test('given a first phone with an id of its own, when the film is '
        'copied at 15 fps, then the phone keeps its id and its parts', () {
      final film = FilmDoc.fromScript(source);
      final copy = film.copy()
        ..fps = 15
        ..tidy();
      final scene = copy.scenes.single;

      expect(scene.phones.map((p) => p.id), ['track', 'ask']);
      expect(scene.view(scene.phones.first).parts.map((p) => p.id), ['status']);
    });

    test('given a first phone left with the default id, when the film is '
        'copied, then no id is written for it', () {
      final film = FilmDoc.fromScript(
        source
            .replaceFirst('      id track\n', '')
            .replaceAll('phone=track', ''),
      );
      final json = film.scenes.single.toJson();

      expect((json['phone'] as Map?)?.containsKey('id') ?? false, isFalse);
      expect(film.copy().scenes.single.phones.first.id, 'phone');
    });
  });
}
