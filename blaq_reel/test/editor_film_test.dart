// The film in the editor, without a window: scenes added, duplicated,
// reordered, renamed and removed; joins picked; the playhead on the film's
// clock choosing the scene edited; grounds per scene and for the film; a
// title on the film level stretched across a scene boundary; morphs
// paired, offered and taken apart; a second phone; and every edit in the
// script, one undo step each, putting the film back exactly.
import 'dart:io';

import 'package:blaq_reel/editor.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'film_test.dart' show promoReel;
import 'scene_script_test.dart' show sayItReel;

void main() {
  late Directory dir;
  late EditorController ctrl;

  EditorController open(String text, String name) {
    final path = '${dir.path}/$name';
    File(path).writeAsStringSync(text);
    return EditorController(path: path, film: FilmDoc.load(path));
  }

  setUp(() {
    dir = Directory.systemTemp.createTempSync('editor_film');
    ctrl = open(promoReel, 'promo.reel');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('Scenes', () {
    test('given a lone scene, when a scene is added, then the file is a '
        'film of two joined by a cut, and the new one is edited', () {
      ctrl = open(sayItReel, 'say_it.reel');
      expect(ctrl.film.isFilm, isFalse);
      ctrl.addScene('goals');
      expect(ctrl.film.isFilm, isTrue);
      expect(ctrl.film.scenes.map((s) => s.name), ['say-it-lift', 'goals']);
      expect(ctrl.film.joins.single.kind, JoinKind.cut);
      expect(ctrl.sceneIndex, 1);
      expect(ctrl.scriptText, startsWith('film "say-it-lift"\n'));
      expect(ctrl.scriptText, contains('\n  scene "goals" 5s\n'));
      expect(FilmDoc.fromScript(ctrl.scriptText).encode(), ctrl.film.encode());
    });

    test('given a scene, when duplicated, renamed, moved and removed, then '
        'the strip and the script follow, and undo puts each back', () {
      final before = ctrl.film.encode();
      ctrl.setScene(1);
      ctrl.duplicateScene();
      expect(ctrl.film.scenes.map((s) => s.name), [
        'invite',
        'say-it',
        'say-it-copy',
        'goals',
      ]);
      expect(ctrl.film.joins.length, 3);
      expect(
        ctrl.scene.parts.every((p) => p.morph == null),
        isTrue,
        reason: 'a copy morphs with nothing yet',
      );
      ctrl.renameScene('invite');
      expect(ctrl.scene.name, 'invite-2', reason: 'names stay unique');
      ctrl.moveScene(1);
      expect(ctrl.film.scenes.map((s) => s.name).last, 'invite-2');
      ctrl.removeScene();
      expect(ctrl.film.scenes.map((s) => s.name), [
        'invite',
        'say-it',
        'goals',
      ]);
      for (var i = 0; i < 4; i++) {
        ctrl.undo();
      }
      expect(ctrl.film.encode(), before);
    });

    test('given the film\'s playhead, when it moves across the scenes, then '
        'the scene edited follows, on its own clock, and through a join the '
        'one edited stays', () {
      ctrl.scrubFilm(5);
      expect((ctrl.sceneIndex, ctrl.localT), (0, 5.0));
      ctrl.scrubFilm(12);
      expect(ctrl.sceneIndex, 1);
      expect(ctrl.localT, closeTo(3.8, 1e-9));
      expect(ctrl.filmT, closeTo(12, 1e-9));
      ctrl.setScene(0, at: 8);
      ctrl.scrubFilm(8.5);
      expect(
        ctrl.sceneIndex,
        0,
        reason: 'scene 1 still shows through the join',
      );
      ctrl.scrubFilm(25);
      expect(ctrl.sceneIndex, 2);
    });

    test('given a join, when its kind, length, way and ease are set, then '
        'the film is timed by it, and a cut keeps no length', () {
      ctrl.setJoin(
        1,
        kind: JoinKind.zoomThrough,
        length: 1,
        ease: DocEase.spring,
      );
      expect(ctrl.film.joinFrames(1), 30);
      expect(ctrl.scriptText, contains('  zoom-through for 1s ease spring\n'));
      ctrl.setJoin(1, kind: JoinKind.push, way: PushWay.up);
      expect(ctrl.scriptText, contains('  push up for 1s ease spring\n'));
      ctrl.setJoin(0, kind: JoinKind.cut);
      expect(ctrl.film.joins[0].length, 0);
      expect(ctrl.film.morphsAt(0), isEmpty);
      expect(ctrl.scriptText, isNot(contains('crossfade')));
      ctrl.setJoin(0, kind: JoinKind.crossfade);
      expect(ctrl.film.joins[0].length, 0.8, reason: 'a cut given a kind');
    });
  });

  group('Grounds', () {
    test(
      'given grounds set for a scene and the film, when written, then '
      'each is its line, and the film\'s stands behind a scene with none',
      () {
        ctrl.setScene(2);
        ctrl.setGround(const Backdrop([Color(0xFFE6F4EC), Color(0xFFC5E4D3)]));
        ctrl.setFilmGround(const Backdrop([], image: 'media/wash.png'));
        expect(ctrl.scriptText, contains('  ground image "media/wash.png"\n'));
        expect(
          ctrl.scriptText,
          contains('  scene "goals" 8s\n    ground #E6F4EC #C5E4D3\n'),
        );
        ctrl.setGround(null);
        expect(evaluateFilm(ctrl.film, 25).ground.image, 'media/wash.png');
      },
    );
  });

  group('The film level', () {
    test('given a title added at the playhead, when its end is dragged '
        'across a scene boundary and it is moved, then it spans both scenes '
        'on the film\'s clock, its preset going with it', () {
      ctrl.scrubFilm(2);
      ctrl.addTitle('Across');
      final t = ctrl.film.titles.last;
      expect((t.id, t.from, t.to), ('title-1', 2.0, 6.0));
      expect(ctrl.filmSelected, isTrue);
      expect(ctrl.t, ctrl.filmT, reason: 'a title keys on the film\'s clock');
      ctrl.setTitleSpan(t.id, to: 11.5);
      expect(t.to, 11.5);
      ctrl.moveTitle(t.id, 3);
      expect((t.from, t.to), (3.0, 12.5));
      expect(t.presets.single.at, 3);
      expect(
        ctrl.scriptText,
        contains('  title "Across"\n    shows from 3s to 12.5s\n'),
      );
      expect(evaluateFilm(ctrl.film, 10).titles.last.visible, isTrue);
    });
  });

  group('Morphs', () {
    test('given a part in scene 1 and one in scene 2, when paired, then '
        'both take one morph name and the join flies one into the other; '
        'unpaired, both lose it', () {
      ctrl.setScene(0);
      final a = ctrl.scene.parts.single;
      final b = ctrl.film.scenes[1].parts.first;
      ctrl.pairMorph(0, a, b);
      expect(a.morph, 'appcard');
      expect(b.morph, 'appcard');
      expect(ctrl.film.morphsAt(0).single.to, b);
      expect(ctrl.morphsOf(a).single.join, 0);
      ctrl.unpair(a);
      expect(a.morph, isNull);
      expect(ctrl.film.scenes[1].parts.last.morph, isNull);
      expect(ctrl.film.morphsAt(0), isEmpty);
    });
  });

  group('Phones', () {
    test(
      'given a second phone, when a widget is detached from it, then the '
      'part is its, written under it, and the script reads back the same',
      () {
        ctrl.setScene(2);
        ctrl.addPhone('budgets');
        expect(ctrl.scene.phones.map((p) => p.id), ['phone', 'phone-1']);
        ctrl.detach('AppCard', phone: 'phone-1');
        final p = ctrl.scene.parts.single;
        expect(p.phone, 'phone-1');
        expect(
          ctrl.scriptText,
          contains('    phone budgets\n      part AppCard\n'),
        );
        expect(
          FilmDoc.fromScript(ctrl.scriptText).encode(),
          ctrl.film.encode(),
        );
      },
    );
  });

  group('The script', () {
    test('given a join\'s line, when clicked, then the join is selected; a '
        'title\'s, the title on the film\'s clock; a part\'s in scene 2, '
        'scene 2 is edited', () {
      int line(String s) => ctrl.script.lineAt(ctrl.scriptText.indexOf(s));
      ctrl.selectFromLine(line('push left'));
      expect(ctrl.selected, 'join-1');
      expect(ctrl.linesForSelection().layer, line('push left'));
      ctrl.selectFromLine(line('title "Bring'));
      expect(ctrl.selected, 'title-0');
      ctrl.selectFromLine(line('id hero-card'));
      expect((ctrl.sceneIndex, ctrl.selected), (1, 'hero-card'));
    });

    test('given the film\'s script typed into, when it reads, then the film '
        'becomes what it says, as one undo step', () {
      final before = ctrl.film.encode();
      expect(
        ctrl.editScript(
          ctrl.scriptText.replaceFirst(
            'crossfade for 0.8s',
            'crossfade for 1.2s',
          ),
        ),
        isTrue,
      );
      expect(ctrl.film.joins[0].length, 1.2);
      ctrl.undo();
      expect(ctrl.film.encode(), before);
    });
  });

  group('A join\'s move', () {
    test('given a push part of the way, when the scene is moved, then it '
        'moves by whole pixels of the render, so what it draws keeps the '
        'pixel grid it has when still', () {
      expect(onPixels(0.3), 0.5);
      expect(onPixels(-0.2), 0);
      expect(onPixels(270.26), 270.5);
      for (final v in [0.1, 13.37, -540.0, 99.99]) {
        expect(onPixels(v) * 2, (onPixels(v) * 2).roundToDouble());
      }
    });
  });

  group('The morph\'s corners', () {
    test('given a box and four corners in perspective, when laid on them, '
        'then each corner of the box lands on its corner exactly', () {
      const size = Size(353, 126);
      const quad = [
        Offset(34.9, 397.6),
        Offset(505.1, 401.2),
        Offset(497.3, 565.5),
        Offset(40.1, 560.0),
      ];
      final m = boxOntoQuad(size, quad);
      final corners = [
        Offset.zero,
        Offset(size.width, 0),
        Offset(size.width, size.height),
        Offset(0, size.height),
      ];
      for (var k = 0; k < 4; k++) {
        final p = MatrixUtils.transformPoint(m, corners[k]);
        expect((p - quad[k]).distance, lessThan(1e-9), reason: 'corner $k');
      }
      // A rectangle onto a rectangle is a plain scale and move.
      final flat = boxOntoQuad(size, const [
        Offset(10, 20),
        Offset(363, 20),
        Offset(363, 146),
        Offset(10, 146),
      ]);
      expect(flat.isIdentity(), isFalse);
      expect(
        MatrixUtils.transformPoint(flat, const Offset(100, 50)),
        const Offset(110, 70),
      );
    });
  });
}
