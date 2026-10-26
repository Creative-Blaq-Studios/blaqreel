// A scene and its script: writing a scene and reading it back gives the
// very same scene (parse(format(scene)) == scene), canonical text reads and
// writes back unchanged (format(parse(text)) == text), across the Say it
// shot and hundreds of random scenes; and the `.reel` file is the project.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Color;

import 'package:blaq_reel/blaq_reel.dart' show Sfx;
import 'package:blaq_reel/doc.dart';
import 'package:blaq_reel/reel_script.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// Step 1's Say it shot, as `say_it.json` holds it.
const sayItJson = '''{
  "name": "say-it-lift",
  "screen": "say-it-live",
  "size": [1080, 1920],
  "fps": 30,
  "duration": 5.0,
  "background": ["#E9ECF1", "#CDD2DB"],
  "camera": [
    {"t": 0.0, "yaw": -40, "pitch": 24, "distance": 30, "targetY": 0.6},
    {"t": 1.2, "yaw": -22, "pitch": 8, "distance": 22.5, "targetX": 0.15, "targetY": 0.9, "ease": "cinematic"}
  ],
  "typing": {
    "cue": "speech",
    "text": "Fynbos Market R842 for groceries, Kloof Street Café R186, and Sipho's salary came in, R28,500",
    "from": 1.8,
    "to": 3.6
  },
  "parts": [
    {
      "type": "SayItTranscript",
      "lift": 1.2,
      "shadow": 0.18,
      "ghost": {"opacity": 0.28, "blur": 1.5, "saturation": 0.15},
      "path": [
        {"t": 1.2, "at": [0, 0, 0], "out": [0, -10, 120]},
        {"t": 2.8, "at": [-40, -110, 170], "handle": [70, -60, 40]},
        {"t": 4.4, "at": [30, -200, 230], "in": [-40, 30, -20]}
      ]
    }
  ]
}''';

/// What Say it's script is, written from the JSON.
const sayItReel = '''scene "say-it-lift" 5s
  size 1080×1920
  fps 30
  ground #E9ECF1 #CDD2DB

  camera
    at 0s turn -40° tilt 24° distance 30 fov 35° aim x 0 aim y 0.6 ease cinematic
    at 1.2s turn -22° tilt 8° distance 22.5 fov 35° aim x 0.15 aim y 0.9 ease cinematic

  phone say-it-live
    part SayItTranscript
      lift at 1.2s
      ghost 28% blur 1.5 saturation 15%
      at 1.2s move 0 0 0 out 0 -10 120
      at 2.8s move -40 -110 170 bend 70 -60 40
      at 4.4s move 30 -200 230 in -40 30 -20
      type "Fynbos Market R842 for groceries, Kloof Street Café R186, and Sipho's salary came in, R28,500" at 1.8s for 1.8s
''';

SceneDoc fromJson(String s) =>
    SceneDoc.fromJson((jsonDecode(s) as Map).cast<String, Object?>());

/// Everything [evaluate] gives at [t], with every number written exactly
/// (a double's shortest round-trip text), so two equal strings are the
/// same doubles.
String stateAt(SceneDoc scene, double t) {
  final s = evaluate(scene, t);
  String pose(Pose p) =>
      '${p.x},${p.y},${p.z},${p.rotateX},${p.rotateY},${p.rotateZ},'
      '${p.scale},${p.opacity},${p.tint.toARGB32()},${p.blur},${p.radius}';
  final c = s.camera;
  return [
    '${c.yaw},${c.pitch},${c.distance},${c.fov},${c.targetX},${c.targetY}',
    pose(s.phone),
    '${s.phoneVisible} ${s.focus} ${s.focusAmount} ${s.body} ${s.screenIn} '
        '${s.screenFit} ${s.lens.from} ${s.lens.to} ${s.lens.blur} '
        '${s.follow} ${s.intoPart}',
    for (final p in s.parts)
      '${p.id} ${p.visible} ${p.lifted} ${pose(p.pose)} ${p.leave} '
          '${p.shadow} ${p.ghost.opacity} ${p.ghost.blur} ${p.alone} '
          '${p.centring} ${p.becoming} ${p.become} ${p.arrivingFrom} '
          '${p.arriving} ${p.flip} ${p.copies}',
    for (final x in s.texts)
      '${x.id} ${x.text} ${x.visible} ${pose(x.pose)} ${x.color.toARGB32()} '
          '${x.font} ${x.behind}',
    for (final a in s.actions) '${a.layerId} ${a.progress} ${a.active}',
    jsonEncode(s.cues),
  ].join('\n');
}

void main() {
  group('Say it', () {
    test('given say_it.json, when written as a script, then it is the '
        'expected plain words', () {
      expect(fromJson(sayItJson).toScript(), sayItReel);
    });

    test('given its script, when read, then the scene is the JSON\'s, the '
        'same at every frame to the last bit', () {
      final json = fromJson(sayItJson);
      final reel = SceneDoc.fromScript(sayItReel);
      expect(reel.encode(), json.encode());
      for (var n = 0; n <= json.frames; n++) {
        final t = json.frameTime(n);
        expect(stateAt(reel, t), stateAt(json, t), reason: 'frame $n');
      }
      // And the path keys hold the very same doubles.
      for (var i = 0; i < json.parts.first.path.length; i++) {
        final a = json.parts.first.path[i], b = reel.parts.first.path[i];
        expect(b.t, a.t);
        expect(b.at.storage, a.at.storage);
      }
    });

    test('given its script, when written again, then it is unchanged', () {
      expect(SceneDoc.fromScript(sayItReel).toScript(), sayItReel);
    });
  });

  group('Round trips across random scenes', () {
    test('given 300 random scenes, when each is written and read back, '
        'then it is the same scene, and its text writes back unchanged', () {
      for (var seed = 0; seed < 300; seed++) {
        // The scene as a file holds it (every number to a millionth).
        final scene = fromJson(randomScene(math.Random(seed)).encode());
        final text = scene.toScript();
        final doc = parseScript(text);
        expect(
          doc.errors,
          isEmpty,
          reason:
              'seed $seed: ${doc.errors.map((e) => '${doc.where(e.span.start)} ${e.message}')}\n$text',
        );
        final back = SceneDoc.fromScript(text);
        expect(back.encode(), scene.encode(), reason: 'seed $seed\n$text');
        expect(back.toScript(), text, reason: 'seed $seed');
        expect(writeScript(doc.root!), text, reason: 'seed $seed');
        // The same moment, to the last bit, at a few times.
        for (final t in [0.0, scene.duration / 3, scene.duration * 0.8]) {
          expect(
            stateAt(back, t),
            stateAt(scene, t),
            reason: 'seed $seed at $t',
          );
        }
      }
    });

    test('given random scenes, when read from their JSON and from their '
        'script, then both are the same scene', () {
      for (var seed = 1000; seed < 1100; seed++) {
        final scene = randomScene(math.Random(seed));
        final viaJson = fromJson(scene.encode());
        final viaReel = SceneDoc.fromScript(viaJson.toScript());
        expect(viaReel.encode(), viaJson.encode(), reason: 'seed $seed');
      }
    });
  });

  group('Files', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('reel_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('given a scene saved as .reel, when loaded, then it is the same '
        'scene, and the file is its script', () {
      final path = '${dir.path}/say_it.reel';
      final s = fromJson(sayItJson)..save(path);
      expect(File(path).readAsStringSync(), sayItReel);
      expect(SceneDoc.load(path).encode(), s.encode());
    });

    test('given a JSON scene, when imported, then the .reel beside it reads '
        'as the same scene', () {
      final json = '${dir.path}/say_it.json';
      final reel = '${dir.path}/say_it.reel';
      File(json).writeAsStringSync(sayItJson);
      final s = importSceneJson(json, reel);
      expect(SceneDoc.load(reel).encode(), s.encode());
    });

    test('given a .reel with notes, when the scene is changed and saved, '
        'then the notes stay', () {
      final path = '${dir.path}/say_it.reel';
      File(path).writeAsStringSync(
        sayItReel.replaceFirst(
          '      at 2.8s',
          '      // The high point.\n      at 2.8s',
        ),
      );
      final s = SceneDoc.load(path);
      s.parts.first.path[1].at = vm.Vector3(-40, -120, 170);
      s.save(path);
      final text = File(path).readAsStringSync();
      expect(
        text,
        contains('      // The high point.\n      at 2.8s move -40 -120 170'),
      );
    });

    test('given a .reel with a mistake, when loaded, then the error names '
        'the file, the place and the fix', () {
      final path = '${dir.path}/bad.reel';
      File(path).writeAsStringSync(
        sayItReel.replaceFirst('ease cinematic', 'ease smoth'),
      );
      expect(
        () => SceneDoc.load(path),
        throwsA(
          isA<ScriptException>().having(
            (e) => '$e',
            'message',
            '$path 7:73: Unknown ease “smoth”. Did you mean smooth?',
          ),
        ),
      );
    });
  });
}

// ── Random scenes ──────────────────────────────────────────────────────

/// A scene using every field the document holds, at random; with [film],
/// one of a film's too: several phones, morph names and picture grounds.
SceneDoc randomScene(math.Random r, {bool film = false, String? name}) {
  T pick<T>(List<T> l) => l[r.nextInt(l.length)];
  bool chance([double p = 0.5]) => r.nextDouble() < p;
  // Values as a file holds them: on the millionth grid, mostly short.
  double value([double range = 400]) {
    final digits = pick([0, 0, 1, 2, 3, 6]);
    final scale = math.pow(10, digits).toDouble();
    return ((r.nextDouble() * 2 - 1) * range * scale).round() / scale;
  }

  final fps = pick([24, 30, 60]);
  final duration = (r.nextInt(12 * fps) + fps) / fps;
  double time() => r.nextInt((duration * fps).round() + 1) / fps;
  String words() => pick([
    'Spend, say it, done.',
    'Quote "this" and \\ that',
    'Kloof Street Café — R186',
    'Two\nlines',
    'plain',
  ]);
  int colour() => r.nextInt(1 << 32);
  DocEase ease() => pick(DocEase.values);

  Map<Prop, PropTrack> tracks(List<Prop> props, {bool unit = false}) {
    final out = <Prop, PropTrack>{};
    for (final p in props) {
      if (!chance(0.3)) continue;
      final keys = <DocKey>[];
      final times = <double>{};
      for (var k = 0; k < 1 + r.nextInt(3); k++) {
        final t = unit ? r.nextInt(11) / 10 : time();
        if (!times.add(t)) continue;
        final v = p.isColor
            ? colour().toDouble()
            : (p == Prop.scale || p == Prop.opacity ? value(2) : value());
        keys.add(DocKey(t, v, ease: ease()));
      }
      out[p] = PropTrack(p, keys);
    }
    return out;
  }

  List<PresetUse> presets() => [
    for (var i = 0; i < r.nextInt(3); i++)
      () {
        final kind = r.nextInt(4);
        if (kind == 0) return PresetUse.of(pick(Presets.all), time());
        if (kind == 1) {
          final p = PresetUse.of(pick(Presets.all), time(), length: 0.4);
          p.keys
            ..clear()
            ..addAll({
              for (final e in tracks(Prop.layer, unit: true).entries)
                e.key: e.value.keys,
            });
          return p;
        }
        return PresetUse(
          name: pick(['Wobble', 'My bounce']),
          at: time(),
          length: 0.5,
          keys: kind == 2
              ? {}
              : {
                  for (final e in tracks(Prop.layer, unit: true).entries)
                    e.key: e.value.keys,
                },
        );
      }(),
  ];

  List<ActionClip> actions() => [
    for (var i = 0; i < r.nextInt(3); i++)
      switch (pick(ActionKind.values)) {
        ActionKind.type => ActionClip(
          kind: ActionKind.type,
          at: time(),
          length: 1 + r.nextInt(30) / 10,
          cue: pick(['speech', 'notes']),
          text: words(),
          target: pick(['', 'Field']),
        ),
        ActionKind.tap => ActionClip(
          kind: ActionKind.tap,
          at: time(),
          length: 0.15,
          target: pick(['', 'Done', 'AppBtn']),
        ),
        ActionKind.touch => ActionClip(
          kind: ActionKind.touch,
          at: time(),
          length: 0.15,
          target: pick(['', 'Save', 'AppBtn']),
        ),
        ActionKind.drag => ActionClip(
          kind: ActionKind.drag,
          at: time(),
          length: 0.8,
          target: pick(['', 'PlanCard']),
          right: chance() ? 0 : value(),
          by: chance() ? 0 : value(),
        ),
        ActionKind.point => ActionClip(
          kind: ActionKind.point,
          at: time(),
          length: 1.4,
          target: pick(['', 'BudgetRow']),
          style: pick(['', 'ring', 'brackets', 'spot']),
        ),
        ActionKind.count || ActionKind.badge => () {
          final k = pick([ActionKind.count, ActionKind.badge]);
          return ActionClip(
            kind: k,
            at: time(),
            length: 1,
            target: pick(['', 'AppAmount']),
            to: value(),
            from: chance() ? null : value(),
            format: k == ActionKind.count && chance() ? 'R#,##0.00' : '',
            colour: k == ActionKind.count && chance() ? colour() : null,
          );
        }(),
        ActionKind.pill || ActionKind.tip || ActionKind.mark => () {
          final k = pick([ActionKind.pill, ActionKind.tip, ActionKind.mark]);
          return ActionClip(
            kind: k,
            at: time(),
            length: 1.2,
            text: words(),
            target: pick(['', 'Save expense']),
            style: k == ActionKind.mark
                ? ''
                : pick(['', 'above', 'below', 'left', 'right']),
          );
        }(),
        ActionKind.clip => ActionClip(
          kind: ActionKind.clip,
          at: time(),
          length: 1.5,
          text: pick(['share', 'camera']),
          from: chance() ? null : value().abs(),
          by: chance() ? 0 : 1.5,
          style: chance() ? '' : 'frame',
        ),
        ActionKind.scan ||
        ActionKind.check ||
        ActionKind.pulse ||
        ActionKind.orbit ||
        ActionKind.burst => ActionClip(
          kind: pick([
            ActionKind.scan,
            ActionKind.check,
            ActionKind.pulse,
            ActionKind.orbit,
            ActionKind.burst,
          ]),
          at: time(),
          length: 1,
          target: pick(['', 'ScanPhoto']),
        ),
        ActionKind.scroll => ActionClip(
          kind: ActionKind.scroll,
          at: time(),
          length: 1.2,
          target: pick(['', 'Rows']),
          by: value(),
        ),
        ActionKind.select || ActionKind.redact => ActionClip(
          kind: pick([ActionKind.select, ActionKind.redact]),
          at: time(),
          length: 0.6,
          text: words(),
          target: pick(['', 'AppCard']),
        ),
        ActionKind.wave || ActionKind.timer => ActionClip(
          kind: pick([ActionKind.wave, ActionKind.timer]),
          at: time(),
          length: 2,
          target: pick(['', 'Listening…']),
          style: pick(['', 'above', 'below', 'left', 'right']),
        ),
        ActionKind.hover || ActionKind.glow => ActionClip(
          kind: pick([ActionKind.hover, ActionKind.glow]),
          at: time(),
          length: 0.4,
          target: pick(['', 'Overview']),
        ),
      },
  ];

  vm.Vector3 vec() => vm.Vector3(value(), value(), value());

  final parts = <PartLayer>[
    for (var i = 0; i < r.nextInt(4); i++)
      () {
        final n = 1 + r.nextInt(4);
        var t = time() / 2;
        final path = <PathKey>[];
        for (var k = 0; k < n; k++) {
          path.add(
            PathKey(
              t,
              vec(),
              handle: chance(0.3) ? vec() : null,
              inHandle: chance(0.2) ? vec() : null,
              outHandle: chance(0.2) ? vec() : null,
              ease: chance() ? ease() : null,
            ),
          );
          t += (1 + r.nextInt(fps)) / fps;
        }
        return PartLayer(
          id: chance(0.8) ? 'part-$i' : 'custom-$i',
          phone: film && chance()
              ? pick(['phone', 'phone-1', 'hero'])
              : 'phone',
          morph: film && chance() ? pick(['card', 'invite-card', 'row']) : null,
          copies: chance(0.2)
              ? CopiesClip(
                  count: 1 + r.nextInt(20),
                  at: time(),
                  length: chance()
                      ? CopiesClip.defaultLength
                      : 0.2 + r.nextInt(20) / 10,
                  seed: chance() ? 7 : r.nextInt(99),
                )
              : null,
          becomes: chance(0.25)
              ? BecomeClip(
                  into: pick(['part-0', 'part-1']),
                  style: pick(BecomeStyle.values),
                  at: time(),
                  length: chance()
                      ? BecomeClip.defaultLength
                      : 0.2 + r.nextInt(10) / 10,
                )
              : null,
          alone: chance(0.3)
              ? AloneClip(
                  at: time(),
                  length: chance()
                      ? AloneClip.defaultLength
                      : 0.2 + r.nextInt(10) / 10,
                  until: chance() ? null : time() + 1,
                  centre: chance(),
                )
              : null,
          stepIn: chance(0.2)
              ? StepIn(
                  side: pick(StepSide.values),
                  at: time(),
                  length: chance()
                      ? StepIn.defaultLength
                      : 0.2 + r.nextInt(10) / 10,
                  until: chance() ? null : time() + 1,
                )
              : null,
          converge: chance(0.15)
              ? TargetClip(
                  target: 'part-0',
                  at: time(),
                  length: pick([0.8, 1.1]),
                )
              : null,
          flowsInto: chance(0.15)
              ? TargetClip(
                  target: 'text-0',
                  at: time(),
                  length: pick([0.8, 0.6]),
                )
              : null,
          flowsOut: chance(0.15)
              ? TargetClip(
                  target: 'text-0',
                  at: time(),
                  length: pick([0.8, 0.6]),
                )
              : null,
          label: chance(0.2)
              ? PartLabel(
                  text: words(),
                  at: time(),
                  place: pick(['', 'below', 'left', 'right']),
                )
              : null,
          type: pick(['SayItTranscript', 'AppCard', 'TransactionRow']),
          name: chance(0.2) ? 'A part called “$i”' : null,
          index: chance(0.7) ? 0 : r.nextInt(3),
          partKind: chance() ? pick(PartKind.values) : null,
          lift: chance(0.8) ? time() : 0,
          leave: chance() ? pick(LeaveBehind.values) : null,
          ghost: chance(0.3)
              ? GhostLook(
                  opacity: value(1).abs(),
                  blur: value(5).abs(),
                  saturation: value(1).abs(),
                  patch: chance() ? Color(colour()) : null,
                )
              : null,
          shadow: chance(0.3) ? value(1).abs() : 0.18,
          path: path,
          visible: chance(0.85),
          tracks: tracks(ReelSchema.partProps),
          presets: presets(),
          actions: actions(),
        );
      }(),
  ];
  final logos = <String?>[
    for (var i = 0; i < 3; i++)
      chance(0.85) ? null : pick(['mark', 'wordmark']),
  ];
  // How each logo arrives: growing out of another layer names it.
  final appears = [
    for (var i = 0; i < 3; i++)
      logos[i] != null && chance(0.3)
          ? LogoAppear.from
          : pick([
              for (final a in LogoAppear.values)
                if (a != LogoAppear.from) a,
            ]),
  ];
  // Some layers draw a figure instead: icons, a clock, a curve.
  final figures = <FigureKind?>[
    for (var i = 0; i < 3; i++)
      logos[i] != null || chance(0.8) ? null : pick(FigureKind.values),
  ];
  String figureText(FigureKind k) => switch (k) {
    FigureKind.icon => <String>{
      for (var j = 0; j <= r.nextInt(3); j++) pick(['mic', 'spark', 'users']),
    }.join(' '),
    FigureKind.clock => 'clock',
    FigureKind.curve => pick(['Spend|Say it|Done', 'One|Two']),
    FigureKind.ribbon => 'ribbon',
  };
  FigurePlay? play({bool each = false, bool turns = false}) => chance(0.7)
      ? null
      : FigurePlay(
          at: time(),
          length: each ? 1 : 0.4 + r.nextInt(20) / 10,
          each: each ? 0.2 + r.nextInt(10) / 10 : 0,
          turns: turns && chance()
              ? 1.0 + r.nextInt(24)
              : FigurePlay.defaultTurns,
        );
  final texts = <TextLayer>[
    for (var i = 0; i < r.nextInt(3); i++)
      TextLayer(
        id: chance(0.8) ? 'text-$i' : 'title-$i',
        text:
            logos[i] ??
            (figures[i] == null ? words() : figureText(figures[i]!)),
        name: chance(0.2) ? 'Title $i' : null,
        size: chance() ? 44 : value(100).abs(),
        weight: chance() ? 800 : pick([100, 400, 600, 900]),
        font: chance()
            ? TextLayer.headline
            : pick([
                TextLayer.body,
                'packages/khumio_shared/Gabarito',
                'Serif',
              ]),
        color: chance() ? const Color(0xFF111114) : Color(colour()),
        words: chance(0.5)
            ? const WordsLook()
            : WordsLook(
                reveal: pick(WordReveal.values),
                revealAt: chance() ? null : time(),
                each: chance() ? null : 0.05 + r.nextInt(20) / 100,
                accent: [if (chance()) colour(), if (chance(0.3)) colour()],
                emphasis: pick(WordEmphasis.values),
                emphasisAt: chance() ? null : time(),
                swapEach: chance() ? 1.2 : 0.6 + r.nextInt(20) / 10,
                swapAt: chance() ? null : time(),
                swapOnce: chance(0.2),
                stretch: chance(0.7)
                    ? null
                    : StretchLook(
                        letter: pick(['o', 'e', 'Oo']),
                        to: 1 + r.nextInt(8),
                        at: chance() ? null : time(),
                        length: chance()
                            ? StretchLook.defaultLength
                            : 0.2 + r.nextInt(20) / 10,
                      ),
              ),
        behind: chance(0.2),
        push: chance(0.8) ? 0 : value(),
        logo: logos[i],
        figure: figures[i],
        working: play(),
        light: play(each: true),
        run: play(turns: true),
        draw: play(),
        callout: chance(0.8)
            ? null
            : TargetClip(
                target: pick(['part-0', 'phone', 'text-1']),
                at: time(),
                length: chance()
                    ? TargetClip.defaultLength
                    : 0.2 + r.nextInt(10) / 10,
              ),
        appear: appears[i],
        appearFrom: appears[i] == LogoAppear.from
            ? pick(['text-0', 'part-0'])
            : null,
        into: chance(0.85)
            ? null
            : TargetClip(
                target: 'part-0',
                at: time(),
                length: pick([0.8, 1.2]),
              ),
        dock: chance(0.85)
            ? null
            : TargetClip(
                target: 'part-0',
                at: time(),
                length: pick([0.8, 0.5]),
              ),
        appearAt: chance() ? null : time(),
        from: chance() ? 0 : time(),
        to: chance() ? double.infinity : duration,
        visible: chance(0.85),
        tracks: tracks(Prop.layer),
        presets: presets(),
        actions: actions(),
      ),
  ];
  final more = film
      ? [
          PhoneLayer(screen: pick(['invite', 'goals']), id: 'phone-1'),
          PhoneLayer(
            screen: 'say-it-live',
            id: 'hero',
            visible: chance(),
            tracks: tracks(Prop.layer),
            presets: presets(),
          ),
        ].sublist(0, r.nextInt(3))
      : <PhoneLayer>[];
  // Parts on phones the scene does not have go on its first.
  for (final p in parts) {
    if (p.phone != 'phone' && !more.any((m) => m.id == p.phone)) {
      p.phone = 'phone';
    }
  }
  return SceneDoc(
    name: name ?? pick(['say-it-lift', 'A "quoted" name', 'scène']),
    width: pick([1080, 1920, 1080]),
    height: pick([1920, 1080, 1350]),
    fps: fps,
    duration: duration,
    ground: film && chance(0.2)
        ? Backdrop(const [], image: pick(['media/wash.png', 'a "b".png']))
        : chance()
        ? null
        : chance(0.3)
        ? () {
            // A moving ground: a gradient of one or two colours (two when
            // colours move), the pattern and its settings.
            final moving = [
              for (var i = 0; i < r.nextInt(4); i++) Color(colour()),
            ];
            final pattern = pick(GroundPattern.values);
            return Backdrop(
              [
                Color(colour()),
                if (moving.isNotEmpty || chance()) Color(colour()),
              ],
              move: GroundMove(
                pattern,
                colours: moving,
                speed: chance() ? 1 : 0.2 + r.nextInt(30) / 10,
                grain: chance() ? 0 : r.nextInt(100) / 100,
                beat: chance() ? null : 60.0 + r.nextInt(100),
                seed: chance() ? 7 : r.nextInt(50),
                at: !pattern.timed || chance() ? null : time(),
                length: !pattern.timed || chance()
                    ? null
                    : 0.3 + r.nextInt(20) / 10,
              ),
            );
          }()
        : Backdrop([for (var i = 0; i < r.nextInt(3); i++) Color(colour())]),
    camera: CameraLayer(
      tracks: tracks(Prop.camera),
      screen: [
        for (var i = 0; i < r.nextInt(3); i++)
          ScreenMove(
            kind: i.isEven ? ScreenMoveKind.into : ScreenMoveKind.out,
            at: i * 2 + r.nextInt(10) / 10,
            length: 0.4 + r.nextInt(10) / 10,
            fit: i.isEven ? pick(ScreenFit.values) : ScreenFit.fill,
            target: chance(0.7) ? ScreenMove.screen : 'part-0',
            ease: chance() ? DocEase.cinematic : ease(),
          ),
      ],
      dolly: [
        if (chance(0.25))
          DollyMove(
            fov: 20 + r.nextInt(50).toDouble(),
            at: time(),
            length: 0.2 + r.nextInt(20) / 10,
            ease: chance() ? DocEase.cinematic : ease(),
          ),
      ],
      follow: [
        if (chance(0.25))
          FollowMove(
            part: 'part-0',
            at: time(),
            until: chance() ? null : duration,
          ),
      ],
      focus: [
        for (var i = 0; i < r.nextInt(3); i++)
          () {
            final on = chance(0.75)
                ? pick(['phone', 'part-0', 'text-0'])
                : null;
            return FocusMove(
              on: on,
              at: i * 1.5 + r.nextInt(10) / 10,
              length: chance()
                  ? FocusMove.defaultLength
                  : 0.1 + r.nextInt(12) / 10,
              blur: on == null || chance()
                  ? FocusMove.defaultBlur
                  : 2 + r.nextInt(20).toDouble(),
              ease: chance() ? DocEase.cinematic : ease(),
            );
          }(),
      ],
    ),
    phone: PhoneLayer(
      screen: pick(['say-it-live', 'home', 'odd screen']),
      name: chance(0.3) ? 'The phone' : null,
      focus: pick(ScreenFocus.values),
      touches: pick(TouchStyle.values),
      touchColour: chance() ? Color(colour()) : null,
      touchLabel: chance(0.8) ? null : pick(['You', 'A "you"']),
      framed: chance(0.8),
      wireframe: chance(0.8)
          ? null
          : WireClip(
              at: time(),
              length: chance() ? WireClip.defaultLength : 0.4,
              until: chance() ? null : time() + 1,
            ),
      wipeIn: chance(0.8)
          ? null
          : WipeIn(
              at: time(),
              length: chance() ? 1.2 : 0.3 + r.nextInt(20) / 10,
              fromRight: chance(),
            ),
      groups: [
        for (var i = 0; i < r.nextInt(3); i++)
          () {
            final kind = pick(GroupKind.values);
            return GroupMove(
              kind: kind,
              at: i * 2 + r.nextInt(10) / 10,
              length: chance()
                  ? GroupMove.defaultLength(kind)
                  : 0.3 + r.nextInt(20) / 10,
              amount: chance() ? null : 1 + r.nextInt(60).toDouble(),
            );
          }(),
      ],
      visible: chance(0.9),
      tracks: tracks(Prop.layer),
      presets: presets(),
      actions: actions(),
    ),
    morePhones: more,
    parts: parts,
    texts: texts,
    sound: randomSound(r, time),
    notes: randomNotes(r, time, [
      'camera',
      'phone',
      for (final p in parts) p.id,
      for (final t in texts) t.id,
    ]),
  );
}

/// Sound using every field, at random, at [time]s.
DocSound randomSound(math.Random r, double Function() time) {
  T pick<T>(List<T> l) => l[r.nextInt(l.length)];
  bool chance([double p = 0.5]) => r.nextDouble() < p;
  double level() => -(r.nextInt(240) / 10);
  return DocSound(
    music: [
      for (var i = 0; i < r.nextInt(3); i++)
        MusicClip(
          pick(['media/bed.m4a', 'a "quoted" track.wav']),
          from: chance() ? 0 : time(),
          to: chance() ? double.infinity : time() + 40,
          trimIn: chance() ? 0 : r.nextInt(300) / 10,
          trimOut: chance(0.3) ? 30 + r.nextInt(300) / 10 : null,
          gain: chance() ? MusicClip.defaultGain : level(),
          fadeIn: chance() ? MusicClip.defaultFadeIn : r.nextInt(30) / 10,
          fadeOut: chance() ? MusicClip.defaultFadeOut : r.nextInt(30) / 10,
          duck: chance(0.7),
        ),
    ],
    cues: [
      for (var i = 0; i < r.nextInt(4); i++)
        chance()
            ? CueClip(
                sound: pick(Sfx.sources.keys.toList()),
                at: time(),
                gain: chance() ? 0 : level(),
                origin: chance()
                    ? pick(['part-0.action-0', 'join-1', 'phone.action-2'])
                    : null,
              )
            : CueClip(
                file: pick(['media/whoosh.wav', 'sounds/a b.wav']),
                at: time(),
                gain: chance() ? 0 : level(),
                origin: chance(0.2) ? 'join-0' : null,
              ),
    ],
    voice: [
      for (var i = 0; i < r.nextInt(3); i++)
        VoiceClip(
          pick(['Share a wallet.', 'Say "it", then — done.', 'Two\nlines']),
          at: time(),
          voice: chance()
              ? VoiceClip.defaultVoice
              : pick(['kokoro:bm_george', 'elevenlabs:Rachel', 'say:Daniel']),
          take: chance() ? null : 'app_reels/voice/line $i.wav',
          gain: chance() ? 0 : level(),
          captions: chance(0.7),
        ),
    ],
  );
}

/// Notes using every field, at random, at [time]s, pinned to [layers].
List<NotePin> randomNotes(
  math.Random r,
  double Function() time,
  List<String> layers,
) {
  T pick<T>(List<T> l) => l[r.nextInt(l.length)];
  bool chance([double p = 0.5]) => r.nextDouble() < p;
  double px() => r.nextInt(10800) / 10;
  return [
    for (var i = 0; i < r.nextInt(3); i++)
      NotePin(
        id: chance(0.8) ? 'note-$i' : 'pin-$i',
        text: pick(['Softer landing.', 'Why "this"?', 'Line one\nline two']),
        author: pick(['', 'dan', 'claude', 'Dan M']),
        anchor: switch (r.nextInt(4)) {
          0 => null,
          1 when layers.isNotEmpty => NoteAnchor.layer(
            pick(layers),
            at: chance() ? time() : null,
          ),
          2 => NoteAnchor.region([px(), px(), 1 + px(), 1 + px()], at: time()),
          _ => NoteAnchor.moment(time()),
        },
        status: pick(NoteStatus.values),
        change: chance() ? null : 'c-${r.nextInt(999)}',
        replies: [
          for (var k = 0; k < r.nextInt(3); k++)
            NoteReply(
              pick(['Done.', 'Eased it with a "spring".']),
              author: pick(['', 'claude', 'dan']),
              change: chance() ? null : 'c-${r.nextInt(999)}',
            ),
        ],
      ),
  ];
}

/// An export using every field, at random, nudging [scenes].
ExportDoc randomExport(math.Random r, List<String> scenes) {
  T pick<T>(List<T> l) => l[r.nextInt(l.length)];
  bool chance([double p = 0.5]) => r.nextDouble() < p;
  final shapes = [...ExportAspect.values]..shuffle(r);
  return ExportDoc(
    quality: pick(ExportQuality.values),
    fps: chance() ? null : pick([24, 30, 60]),
    motionBlur: chance(0.7)
        ? null
        : MotionBlur(
            shutter: chance() ? 180 : 45 + r.nextInt(300).toDouble(),
            samples: chance() ? 8 : 2 + r.nextInt(30),
          ),
    formats: [
      for (final a in shapes.take(r.nextInt(5)))
        ExportFormat(
          a,
          size: chance(0.2) ? (2160, 3840) : null,
          nudges: [
            for (final sc in scenes)
              if (chance(0.4))
                FrameNudge(
                  sc,
                  x: chance() ? 0 : r.nextInt(400) - 200,
                  y: chance() ? 0 : r.nextInt(400) - 200,
                  scale: chance() ? 1 : (50 + r.nextInt(100)) / 100,
                ),
          ],
        ),
    ],
    outputs: [
      // Each kind once: the script writes each of them once.
      for (final k in ([...OutputKind.values]..shuffle(r)).take(r.nextInt(5)))
        switch (k.index) {
          0 => ExportOutput.film(),
          1 => ExportOutput.clips(handles: chance() ? 1 : r.nextInt(30) / 10),
          2 => ExportOutput.alpha(pick(AlphaCodec.values)),
          _ => ExportOutput.layers(
            ([...ExportLayer.values]..shuffle(r)).sublist(0, 1 + r.nextInt(4)),
            codec: pick(AlphaCodec.values),
            scene: scenes.isNotEmpty && chance(0.4) ? pick(scenes) : null,
          ),
        },
    ],
  );
}
