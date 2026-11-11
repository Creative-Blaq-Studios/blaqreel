// A film's export: the files its export block makes (the film in every
// shape, scene clips with handles, see-through films, layers apart), the
// frame each shape is drawn in, a job as the render's launch reads it, the
// script's `output layers … scene`, a scene drawn alone, and the check a
// written file must pass.
import 'dart:io';

import 'package:blaq_reel/export.dart';
import 'package:blaq_reel/reel_script.dart';
import 'package:blaq_reel/shot.dart';
import 'package:blaq_reel/src/clock/frame_encoder.dart';
import 'package:blaq_reel/src/stage3d/paint_hidden.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'film_test.dart' show promoReel;

/// The test promo with an export block like the real promo's.
final exportReel = promoReel.replaceFirst(
  '''  music "media/promo-bed.m4a"
''',
  '''  music "media/promo-bed.m4a"

  export
    format 9:16
    format 16:9
      scene "say-it" x 40 y -20 scale 110%
    format 1:1
    format 4:5
    output film
    output clips
    output alpha prores
    output alpha webm
    output layers ground phone app text scene "say-it"
''',
);

void main() {
  group('a draft', () {
    test('Given a 1080x1920 film at 30 fps, when its draft is planned, then '
        'it is the whole film at 540x960 and 15 fps, quick and unblurred, '
        'in the folder given', () {
      final film = FilmDoc.fromScript(promoReel);
      final j = draftJob(film, out: '/out/drafts/promo');
      expect((j.fit.width, j.fit.height), (film.width ~/ 2, film.height ~/ 2));
      expect(j.fps, 15);
      expect(j.from, 0);
      expect(j.to, (film.frames * 15 / film.fps).round());
      expect(j.kind, OutputKind.film);
      expect(j.quality, ExportQuality.draft);
      expect(j.file, '/out/drafts/promo/${film.name}.mp4');
      expect(ExportJob.fromJson(j.toJson()).fit.width, j.fit.width);
    });
  });

  group('The frame of each shape', () {
    test('given the film\'s own size, when fitted, then it is drawn as it '
        'always was: half its pixels, at two to a point', () {
      final f = FrameFit.of(1080, 1920, 1080, 1920);
      expect(
        [f.pointsWidth, f.pointsHeight, f.ratio, f.fovScale],
        [540, 960, 2, 1],
      );
    });

    for (final (w, h, ratio) in [
      (1920, 1080, 1.125),
      (1080, 1080, 1.125),
      (1080, 1350, 1.40625),
    ]) {
      test('given a 9:16 film in $w×$h, when fitted, then the film\'s 960 '
          'points stay the frame\'s height (nothing cut, nothing smaller), '
          'and the capture is exactly the frame', () {
        final f = FrameFit.of(1080, 1920, w, h);
        expect(f.ratio, ratio);
        expect(f.pointsHeight, closeTo(960, 1e-6));
        expect(f.pointsWidth, greaterThanOrEqualTo(540));
        expect(f.fovScale, closeTo(1, 1e-9));
        // toImage rounds its pixels up.
        expect((f.pointsWidth * f.ratio).ceil(), w);
        expect((f.pointsHeight * f.ratio).ceil(), h);
        expect(f.pointsWidth * f.ratio, closeTo(w, 1e-6));
      });
    }

    test('given a 16:9 film in 9:16, when fitted, then its whole width fits '
        'and the camera widens to keep the 3D the film\'s size', () {
      final f = FrameFit.of(1920, 1080, 1080, 1920);
      expect(f.pointsWidth, closeTo(960, 1e-6));
      expect(f.pointsHeight, closeTo(1706.667, 1e-3));
      expect(f.fovScale, closeTo(1706.667 / 540, 1e-3));
    });

    test('given a nudge in a frame\'s points (half its pixels), when put on '
        'the stage, then it moves the same share of the frame', () {
      final f = FrameFit.of(1080, 1920, 1920, 1080);
      final n = SceneFraming.of(FrameNudge('a', x: 90, y: -45, scale: 1.1), f);
      expect(n.dx * f.ratio, closeTo(180, 1e-9)); // 90 points = 180 px
      expect(n.dy * f.ratio, closeTo(-90, 1e-9));
      expect(n.scale, 1.1);
    });
  });

  group('The plan', () {
    late FilmDoc film;
    late List<ExportJob> jobs;
    setUp(() {
      film = FilmDoc.fromScript(exportReel);
      jobs = planExport(film, out: '/out');
    });

    test('given the promo\'s export, when planned, then it makes the film in '
        'four shapes, three clips, two see-through films and four layers', () {
      expect(
        [for (final j in jobs) j.id],
        [
          'film-9x16',
          'film-16x9',
          'film-1x1',
          'film-4x5',
          'clip-01-9x16',
          'clip-02-9x16',
          'clip-03-9x16',
          'alpha-prores-9x16',
          'alpha-webm-9x16',
          'layer-02-ground-9x16',
          'layer-02-phone-9x16',
          'layer-02-app-9x16',
          'layer-02-text-9x16',
        ],
      );
      expect(jobs.map((j) => j.file).toSet().length, jobs.length);
      expect(jobs[1].file, '/out/khumio-promo-16x9.mp4');
      expect(jobs[4].file, '/out/clips/khumio-promo-01-invite-9x16.mp4');
      expect(jobs[7].file, '/out/khumio-promo-9x16-alpha.mov');
      expect(jobs[8].file, '/out/khumio-promo-9x16-alpha.webm');
      expect(jobs[10].file, '/out/layers/khumio-promo-say-it-9x16-phone.mov');
    });

    test('given the film in four shapes, when planned, then each is every '
        'frame of the film at its own size, as an MP4', () {
      for (final j in jobs.take(4)) {
        expect(
          [j.from, j.to, j.head, j.frames],
          [0, film.frames, 0, film.frames],
        );
        expect(j.codec, ClipFormat.h264);
        expect(j.scene, isNull);
      }
      expect(
        [for (final j in jobs.take(4)) '${j.fit.width}x${j.fit.height}'],
        ['1080x1920', '1920x1080', '1080x1080', '1080x1350'],
      );
    });

    test('given the 16:9 nudge on say-it, when planned, then only that shape '
        'frames only that scene, in the stage\'s points', () {
      expect(jobs[0].framing, isEmpty);
      final wide = jobs[1];
      expect(wide.framing.keys, [1]);
      expect(wide.framing[1]!.dx, closeTo(40 * 2 / 1.125, 1e-9));
      expect(wide.framing[1]!.dy, closeTo(-20 * 2 / 1.125, 1e-9));
      expect(wide.framing[1]!.scale, 1.1);
    });

    test(
      'given clips with 1 s handles, when planned, then each is its scene '
      'alone: its first frame held a second, its own frames, a second more',
      () {
        for (var i = 0; i < 3; i++) {
          final j = jobs[4 + i];
          expect(j.scene, i);
          expect(j.head, 30);
          expect(j.from, film.startFrame(i));
          expect(j.to, film.endFrame(i) + 30);
          expect(j.frames, film.scenes[i].frames + 60);
          expect(j.seconds, film.scenes[i].duration + 2);
        }
      },
    );

    test('given see-through films, when planned, then they are the whole film '
        'as ProRes 4444 and VP9 alpha, on no ground', () {
      expect(jobs[7].codec, ClipFormat.proRes4444);
      expect(jobs[8].codec, ClipFormat.vp9Alpha);
      expect(
        [jobs[7].seeThrough, jobs[7].layers, jobs[7].frames],
        [true, null, film.frames],
      );
    });

    test('given layers of say-it, when planned, then each is one layer over '
        'that scene\'s clip, frame for frame', () {
      final clip = jobs[5];
      for (final (k, l) in ExportLayer.values.indexed) {
        final j = jobs[9 + k];
        expect(j.layers, {l});
        expect(j.seeThrough, isTrue);
        expect(j.codec, ClipFormat.proRes4444);
        expect(
          [j.scene, j.from, j.to, j.head],
          [clip.scene, clip.from, clip.to, clip.head],
        );
      }
    });

    test('given no export block, when planned, then it is the film alone, '
        'at its own frame, named as a render has always named it', () {
      final f = FilmDoc.fromScript(promoReel);
      final only = planExport(f, out: '/out');
      expect(only.single.id, 'film-1080x1920');
      expect(only.single.file, '/out/khumio-promo.mp4');
      expect(only.single.fit.ratio, 2);
      expect(only.single.frames, f.frames);
    });

    test('given an export at 60 fps, when planned, then the frames are the '
        'film\'s at that rate', () {
      final f = FilmDoc.fromScript(
        exportReel.replaceFirst('  export\n', '  export\n    fps 60\n'),
      );
      final j = planExport(f, out: '/o').first;
      expect(j.fps, 60);
      expect(j.frames, closeTo(f.frames * 2, 2));
    });

    test('given a draft, when planned, then it encodes fast', () {
      final f = FilmDoc.fromScript(
        exportReel.replaceFirst('  export\n', '  export\n    quality draft\n'),
      );
      expect(planExport(f, out: '/o').first.preset, 'veryfast');
      expect(jobs.first.preset, 'medium');
    });

    test('given any job, when written for the launch and read back, then it '
        'is the same job', () {
      for (final j in jobs) {
        final back = ExportJob.fromJson(j.toJson());
        expect(back.toJson(), j.toJson());
      }
      expect(jobs[3].writingTo('/x.mp4').file, '/x.mp4');
    });
  });

  group('The script', () {
    test('given layers of one scene, when read and written, then the scene '
        'is kept, and the text writes back unchanged', () {
      final f = FilmDoc.fromScript(exportReel);
      final layers = f.export.outputs.last;
      expect(layers.scene, 'say-it');
      expect(f.toScript(), contains('text scene say-it\n'));
      final again = FilmDoc.fromScript(f.toScript());
      expect(again.toScript(), f.toScript());
      expect(
        ExportDoc.fromJson(again.export.toJson()).outputs.last.scene,
        'say-it',
      );
    });

    test('given an output layers line, when typing after a layer, then '
        'autocomplete offers the other layers, the codec and the scene', () {
      const src = 'film "f"\n  export\n    output layers ground \n';
      final at = src.indexOf('ground ') + 'ground '.length;
      expect(
        [for (final s in complete(src, at).items) s.label],
        ['phone', 'app', 'text', 'as', 'scene'],
      );
    });

    test('given layers of a scene the film does not have, when read, then '
        'the script warns', () {
      final doc = parseScript(
        exportReel.replaceFirst('text scene "say-it"', 'text scene "nope"'),
      );
      expect(
        [for (final d in doc.diagnostics) d.message],
        contains(
          'No scene is called “nope”: layers are of one of the film\'s '
          'scenes, or of the whole film.',
        ),
      );
    });
  });

  group('A framing on the stage', () {
    test('given a nudge, when the stages are placed, then their box is moved '
        'by it on whole pixels and grown to still cover the frame', () {
      const f = SceneFraming(dx: -60.3, dy: 20, scale: 1.2);
      final b = framingBox(f, const Size(1706, 960), 1.125);
      final dx = (-60.3 * 1.125).round() / 1.125;
      expect(b.center.dx, closeTo(853 + dx, 1e-9));
      final dy = (20 * 1.125).round() / 1.125; // 23 px
      expect(b.center.dy, closeTo(480 + dy, 1e-9));
      expect(b.left <= 0 && b.top <= 0, isTrue);
      expect(b.right >= 1706 && b.bottom >= 960, isTrue);
    });
  });

  group('A scene alone', () {
    test('given a scene drawn alone, when its film\'s time runs past its end '
        'and into a join, then it alone shows, unmoved, on its own clock, '
        'under the film\'s titles', () {
      final f = FilmDoc.fromScript(promoReel);
      final end = f.end(0);
      final s = filmStateAt(f, end + 0.5, solo: 0);
      expect(s.scenes.single.index, 0);
      expect(s.scenes.single.still, isTrue);
      expect(s.scenes.single.local, closeTo(f.scenes[0].duration + 0.5, 1e-9));
      expect(s.morphs, isEmpty);
      expect(s.titles.single.visible, isTrue);
      // Mid-join, the film itself shows two scenes.
      expect(evaluateFilm(f, end - 0.3).scenes, hasLength(2));
      expect(filmStateAt(f, end - 0.3, solo: 1).scenes.single.local, 0.5);
    });
  });

  group('A layer alone', () {
    testWidgets('given a child painted hidden, when the frame is drawn, then '
        'none of its pixels show, yet its own boundary paints and reads back', (
      tester,
    ) async {
      final outer = GlobalKey(), inner = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: outer,
              child: SizedBox(
                width: 20,
                height: 20,
                child: PaintHidden(
                  child: RepaintBoundary(
                    key: inner,
                    child: const ColoredBox(color: Color(0xFFFF0000)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      Future<List<int>> pixels(GlobalKey k) async {
        final ro =
            k.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        expect(ro.debugNeedsPaint, isFalse);
        final image = await ro.toImage();
        final bytes = await image.toByteData();
        image.dispose();
        return bytes!.buffer.asUint8List().sublist(0, 4);
      }

      await tester.runAsync(() async {
        expect(await pixels(inner), [255, 0, 0, 255]);
        expect(await pixels(outer), [0, 0, 0, 0]);
      });
    });
  });

  group('Taking turns', () {
    test('given the render lock held by another renderer, when a queue runs, '
        'then it waits, and starts only once the lock is let go', () async {
      final tmp = Directory.systemTemp.createTempSync('lock');
      final lock = '${tmp.path}/lock';
      Directory(lock).createSync();
      final q = ExportQueue(
        app: '/usr/bin/true',
        root: tmp.path,
        script: '${tmp.path}/f.reel',
        lock: lock,
      );
      const job = ExportJob(
        id: 'j',
        kind: OutputKind.film,
        label: 'j',
        file: '/nonexistent-dir-for-test/j.mp4',
        fit: FrameFit(
          width: 2,
          height: 2,
          pointsWidth: 1,
          pointsHeight: 1,
          ratio: 2,
          fovScale: 1,
        ),
        fps: 30,
        from: 0,
        to: 1,
        codec: ClipFormat.h264,
      );
      final run = q.run([job.writingTo('${tmp.path}/j.mp4')]);
      await Future<void>.delayed(const Duration(seconds: 2));
      expect(q.runs.single.message, 'waiting for its turn');
      Directory(lock).deleteSync();
      final runs = await run;
      // /usr/bin/true writes nothing: the run fails, after its turn.
      expect(runs.single.state, JobState.failed);
      expect(Directory(lock).existsSync(), isFalse);
      tmp.deleteSync(recursive: true);
    }, timeout: const Timeout(Duration(minutes: 1)));
  });

  group('The check', () {
    const job = ExportJob(
      id: 'x',
      kind: OutputKind.alpha,
      label: 'x',
      file: '/x.webm',
      fit: FrameFit(
        width: 1080,
        height: 1920,
        pointsWidth: 540,
        pointsHeight: 960,
        ratio: 2,
        fovScale: 1,
      ),
      fps: 30,
      from: 0,
      to: 90,
      codec: ClipFormat.vp9Alpha,
    );
    ClipProbe probe({int frames = 90, bool alpha = true, int w = 1080}) =>
        ClipProbe(
          path: '/x.webm',
          codec: 'vp9',
          width: w,
          height: 1920,
          frames: frames,
          seconds: frames / 30,
          pixelFormat: 'yuv420p',
          alpha: alpha,
          bytes: 1,
        );

    test('given a file like its job, when checked, then nothing is wrong', () {
      expect(probe().problems(job), isEmpty);
    });

    test('given a file short of frames, without alpha, the wrong size, '
        'when checked, then each is named', () {
      expect(probe(frames: 89, alpha: false, w: 1920).problems(job), [
        '1920×1920, not 1080×1920',
        '89 frames, not 90',
        'no alpha channel',
      ]);
    });
  });
}
