import 'dart:convert';
import 'dart:ui' show Color;

import 'package:blaq_reel/blaq_reel.dart' show Ease, Keyframe, Track;
import 'package:blaq_reel/doc.dart';
import 'package:flutter/animation.dart' show Curves;
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

/// The step-1 shot file, as it was written before this format existed.
const sayItV1 = '''
{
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
    "text": "Fynbos Market R842 for groceries",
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
}
''';

SceneDoc sayIt() =>
    SceneDoc.fromJson((jsonDecode(sayItV1) as Map).cast<String, Object?>());

SceneDoc empty() => SceneDoc(
  name: 'test',
  width: 1080,
  height: 1920,
  fps: 30,
  duration: 4,
  camera: CameraLayer(),
  phone: PhoneLayer(screen: 'home'),
);

void main() {
  group('eases', () {
    test(
      'given each ease, when it starts and ends, then it is 0 and 1 exactly',
      () {
        for (final e in DocEase.values) {
          expect(e.curve.transform(0), 0, reason: e.key);
          expect(e.curve.transform(1), 1, reason: e.key);
        }
      },
    );

    test('given Cinematic and Linear, when halfway, then they are at half', () {
      expect(DocEase.cinematic.curve.transform(0.5), closeTo(0.5, 1e-12));
      expect(DocEase.linear.curve.transform(0.25), closeTo(0.25, 1e-12));
    });

    test(
      'given Smooth, when a quarter in, then it is an ease-in-out cubic',
      () {
        expect(
          DocEase.smooth.curve.transform(0.25),
          closeTo(Curves.easeInOutCubic.transform(0.25), 1e-12),
        );
      },
    );

    test('given Cinematic, when it starts, then it leaves more gently than '
        'Smooth', () {
      expect(
        DocEase.cinematic.curve.transform(0.1),
        lessThan(DocEase.smooth.curve.transform(0.1)),
      );
    });

    test('given Spring, when it runs, then it overshoots by about a fifth and '
        'settles', () {
      var peak = 0.0;
      for (var i = 0; i <= 1000; i++) {
        final v = DocEase.spring.curve.transform(i / 1000);
        if (v > peak) peak = v;
      }
      expect(peak, inInclusiveRange(1.15, 1.25));
      expect(DocEase.spring.curve.transform(0.9), closeTo(1, 0.01));
    });

    test('given a name from the first shot format, when parsed, then it maps '
        'to one of the four', () {
      expect(DocEase.parse('cinematic'), DocEase.cinematic);
      expect(DocEase.parse('pop'), DocEase.spring);
      expect(DocEase.parse('out'), DocEase.smooth);
      expect(DocEase.parse(null, DocEase.linear), DocEase.linear);
    });
  });

  group('tracks', () {
    final track = PropTrack(Prop.opacity, [
      DocKey(2, 1, ease: DocEase.linear),
      DocKey(1, 0),
    ]);

    test('given keys out of order, when made, then they are sorted', () {
      expect([for (final k in track.keys) k.t], [1, 2]);
    });

    test('given two keys, when before the first and after the last, then the '
        'ends hold', () {
      expect(track.at(0), 0);
      expect(track.at(9), 1);
    });

    test(
      'given a linear key, when halfway to it, then the value is halfway',
      () {
        expect(track.at(1.5), closeTo(0.5, 1e-12));
      },
    );

    test(
      'given the later key eases, when between, then its ease shapes the way '
      'in',
      () {
        final t = PropTrack(Prop.x, [
          DocKey(0, 0),
          DocKey(1, 100, ease: DocEase.cinematic),
        ]);
        expect(t.at(0.2), closeTo(100 * Ease.cinematic.transform(0.2), 1e-9));
      },
    );

    test('given no keys, when read, then it is the property\'s identity', () {
      expect(PropTrack(Prop.scale).at(3), 1);
      expect(PropTrack(Prop.distance).at(3), 16);
    });

    test('given a value set at a new time, when read, then a key was made '
        'there; set again, the same key changes', () {
      final t = PropTrack(Prop.scale, [DocKey(0, 1), DocKey(2, 1)]);
      t.set(1, 1.5);
      expect(t.keys.length, 3);
      expect(t.at(1), 1.5);
      t.set(1, 2, ease: DocEase.spring);
      expect(t.keys.length, 3);
      expect(t.keyAt(1)!.value, 2);
      expect(t.keyAt(1)!.ease, DocEase.spring);
    });

    test(
      'given a key moved in time, when sorted, then the track follows it',
      () {
        final t = PropTrack(Prop.x, [
          DocKey(0, 0),
          DocKey(1, 10),
          DocKey(2, 20),
        ]);
        t.keys[1].t = 2.5;
        t.sort();
        expect(t.at(2), 20);
        expect(t.at(2.5), 10);
      },
    );

    test('given colour keys, when halfway, then each channel is mixed', () {
      final t = PropTrack(Prop.tint, [
        DocKey(0, packColor(const Color(0x00FF0000)), ease: DocEase.linear),
        DocKey(1, packColor(const Color(0xFF0000FF)), ease: DocEase.linear),
      ]);
      final c = unpackColor(t.at(0.5));
      expect((c.a * 255).round(), 128);
      expect((c.r * 255).round(), 128);
      expect((c.b * 255).round(), 128);
    });

    test(
      'given a colour, when written and read as hex, then it is the same',
      () {
        const c = Color(0x80FF6B00);
        expect(colorHex(c), '#FF6B0080');
        expect(parseColorHex(colorHex(c)), c);
        expect(parseColorHex('#E9ECF1'), const Color(0xFFE9ECF1));
      },
    );
  });

  group('presets', () {
    test('given Pop dropped at 1.2 s, when expanded, then its keys sit on the '
        'scene\'s clock', () {
      final use = PresetUse.of(Presets.pop, 1.2);
      final tracks = use.expand();
      expect(
        [for (final k in tracks[Prop.scale]!.keys) k.t],
        [1.2, closeTo(1.7, 1e-12)],
      );
      expect(
        [for (final k in tracks[Prop.opacity]!.keys) k.t],
        [1.2, closeTo(1.35, 1e-12)],
      );
      expect(tracks[Prop.scale]!.keys.last.ease, DocEase.spring);
    });

    test(
      'given Pop stretched to 1 s, when expanded, then its keys stretch',
      () {
        final use = PresetUse.of(Presets.pop, 2, length: 1);
        expect(use.expand()[Prop.opacity]!.keys.last.t, closeTo(2.3, 1e-12));
      },
    );

    test('given Rise in on words, when before, during and after it, then they '
        'are hidden low, on the way up, then in place', () {
      final scene = empty();
      final text = TextLayer(id: 'text-0', text: 'Spend, say it, done.')
        ..track(Prop.y).set(0, -300);
      text.presets.add(PresetUse.of(Presets.riseIn, 1));
      scene.texts.add(text);

      final before = evaluate(scene, 0.5).texts.single.pose;
      expect(before.opacity, 0);
      expect(before.y, -300 + 60);

      final mid = evaluate(scene, 1.3).texts.single.pose;
      final p = DocEase.smooth.curve.transform(0.5);
      expect(mid.opacity, closeTo(p, 1e-9));
      expect(mid.y, closeTo(-300 + 60 * (1 - p), 1e-9));

      final after = evaluate(scene, 2).texts.single.pose;
      expect(after.opacity, 1);
      expect(after.y, -300);
    });

    test(
      'given a layer at half opacity, when Fade out runs, then it multiplies '
      'down from half',
      () {
        final scene = empty();
        scene.phone.track(Prop.opacity).set(0, 0.5);
        scene.phone.presets.add(PresetUse.of(Presets.fadeOut, 1));
        expect(evaluate(scene, 0.5).phone.opacity, 0.5);
        expect(
          evaluate(scene, 1.25).phone.opacity,
          closeTo(0.5 * (1 - DocEase.smooth.curve.transform(0.5)), 1e-9),
        );
        expect(evaluate(scene, 2).phone.opacity, 0);
      },
    );

    test('given Rise in then Fade out on one layer, when each runs, then both '
        'act', () {
      final scene = empty();
      final text = TextLayer(id: 'text-0', text: 'Hi')
        ..presets.addAll([
          PresetUse.of(Presets.riseIn, 0),
          PresetUse.of(Presets.fadeOut, 3),
        ]);
      scene.texts.add(text);
      expect(evaluate(scene, 0).texts.single.pose.opacity, 0);
      expect(evaluate(scene, 2).texts.single.pose.opacity, 1);
      expect(evaluate(scene, 3.6).texts.single.pose.opacity, 0);
    });

    test('given Lift off on a part, when it runs, then it adds height to the '
        'path', () {
      final scene = sayIt();
      final part = scene.parts.single;
      part.presets.add(PresetUse.of(Presets.liftOff, 4.4));
      final route = part.route!;
      expect(
        evaluate(scene, 4).parts.single.pose.z,
        closeTo(route.at(4).z, 1e-9),
      );
      expect(
        evaluate(scene, 5.3).parts.single.pose.z,
        closeTo(route.at(5.3).z + 160, 1e-9),
      );
      expect(evaluate(scene, 5.3).parts.single.pose.scale, closeTo(1.06, 1e-9));
    });

    test(
      'given a dropped preset, when its copy of the keys is edited, then the '
      'saved preset is unchanged and the edit acts',
      () {
        final scene = empty();
        final use = PresetUse.of(Presets.slide, 0);
        use.keys[Prop.x]!.first.value = -300;
        scene.phone.presets.add(use);
        expect(Presets.slide.keys[Prop.x]!.first.value, -140);
        expect(evaluate(scene, 0).phone.x, -300);
        expect(use.isStock, isFalse);
        expect(PresetUse.of(Presets.slide, 0).isStock, isTrue);
      },
    );

    test('given the camera, when a preset is dropped on it, then it does not '
        'take presets', () {
      expect(CameraLayer().takesPresets, isFalse);
    });
  });

  group('the step-1 shot', () {
    test('given the first format, when read, then the camera matches the shot '
        'script\'s camera at every frame', () {
      // What step 1's ShotScript did: every key sets every value, eased in
      // along the key's ease (cinematic when none is named).
      final yaw = Track([
        Keyframe(Duration.zero, -40, ease: Ease.cinematic),
        Keyframe(const Duration(milliseconds: 1200), -22, ease: Ease.cinematic),
      ]);
      final fov = Track([
        Keyframe(Duration.zero, 35, ease: Ease.cinematic),
        Keyframe(const Duration(milliseconds: 1200), 35, ease: Ease.cinematic),
      ]);
      final targetX = Track([
        Keyframe(Duration.zero, 0, ease: Ease.cinematic),
        Keyframe(
          const Duration(milliseconds: 1200),
          0.15,
          ease: Ease.cinematic,
        ),
      ]);
      final scene = sayIt();
      for (var n = 0; n <= scene.frames; n++) {
        // A render reads each frame's time in whole microseconds, as the
        // shot did.
        final d = scene.frameAt(n);
        final c = cameraAt(scene, d.inMicroseconds / 1e6);
        expect(c.yaw, closeTo(yaw.at(d), 1e-12));
        expect(c.fov, closeTo(fov.at(d), 1e-12));
        expect(c.targetX, closeTo(targetX.at(d), 1e-12));
      }
    });

    test(
      'given the first format\'s typing, when read, then it is a clip on the '
      'part\'s row that types as the shot did',
      () {
        final scene = sayIt();
        final clip = scene.parts.single.actions.single;
        expect(clip.kind, ActionKind.type);
        expect(clip.at, 1.8);
        expect(clip.end, 3.6);
        expect(evaluate(scene, 1.7).cues['speech'], '');
        expect(evaluate(scene, 1.8).cues['speech'], 'F');
        // Halfway: 16.5 of 33 characters' worth of time, so 17 are out.
        expect(evaluate(scene, 2.7).cues['speech'], 'Fynbos Market R84');
        expect(
          evaluate(scene, 3.6).cues['speech'],
          'Fynbos Market R842 for groceries',
        );
      },
    );

    test('given the part, when before and after its lift, then it is on the '
        'glass, then off it along its path', () {
      final scene = sayIt();
      expect(evaluate(scene, 1.1).parts.single.lifted, isFalse);
      final at = evaluate(scene, 2.8).parts.single;
      expect(at.lifted, isTrue);
      expect(
        (at.pose.position - vm.Vector3(-40, -110, 170)).length,
        lessThan(0.05),
      );
      expect(at.leave, LeaveBehind.ghost);
    });

    test('given the shot, when saved and read back, then it is the same scene '
        'at every frame', () {
      final a = sayIt();
      final text = a.encode();
      final b = SceneDoc.fromJson(
        (jsonDecode(text) as Map).cast<String, Object?>(),
      );
      expect((jsonDecode(text) as Map)['format'], SceneDoc.format);
      expect(b.encode(), text);
      for (var n = 0; n <= a.frames; n++) {
        final t = a.frameTime(n);
        final sa = evaluate(a, t), sb = evaluate(b, t);
        expect(sb.camera.toString(), sa.camera.toString());
        expect(
          (sb.parts.single.pose.position - sa.parts.single.pose.position)
              .length,
          lessThan(1e-9),
        );
        expect(sb.cues, sa.cues);
      }
    });

    test('given the camera saved, when written, then it is still one key per '
        'time, as the first format had', () {
      final camera = sayIt().toJson()['camera']! as List;
      expect(camera.length, 2);
      expect((camera[1] as Map)['ease'], 'cinematic');
      expect((camera[1] as Map)['distance'], 22.5);
    });
  });

  group('paths', () {
    test('given a key with its own ease, when the part travels into it, then '
        'that ease sets its timing', () {
      final scene = sayIt();
      final part = scene.parts.single;
      final even = part.route!.distanceAt(2.0);
      part.path[1].ease = DocEase.linear;
      final linear = part.route!;
      // Linear in distance: halfway in time is halfway to the key.
      expect(linear.distanceAt(2.0), closeTo(linear.distanceAt(2.8) / 2, 1e-6));
      expect(linear.distanceAt(2.0), isNot(closeTo(even, 1e-3)));
    });

    test('given Spring into the last key, when a quarter of the way in, then '
        'the part has overshot past it, and it lands on it', () {
      final scene = sayIt();
      final part = scene.parts.single..path.last.ease = DocEase.spring;
      final route = part.route!;
      final end = vm.Vector3(30, -200, 230);
      // The way it arrives: from its in-handle to the key.
      final arriving = (end - (end + vm.Vector3(-40, 30, -20))).normalized();
      expect((route.at(2.8 + 1.6 * 0.26) - end).dot(arriving), greaterThan(5));
      expect((route.at(4.4) - end).length, lessThan(1e-9));
    });

    test('given a position typed at a time with no key, when set, then a path '
        'key is made there from where the part was', () {
      final scene = sayIt();
      final part = scene.parts.single;
      final was = part.positionAt(2.0);
      part.setPosition(Prop.x, 2.0, 99);
      expect(part.path.length, 4);
      expect(part.path[1].t, 2.0);
      final now = part.positionAt(2.0);
      expect(now.x, closeTo(99, 1e-9));
      expect(now.y, closeTo(was.y, 1e-9));
      expect(evaluate(scene, 2.0).parts.single.pose.x, closeTo(99, 1e-9));
    });

    test('given a path key moved later in time, when the path is read again, '
        'then the part reaches it then', () {
      final scene = sayIt();
      final part = scene.parts.single;
      part.path[1].t = 3.2;
      expect(
        (part.positionAt(3.2) - vm.Vector3(-40, -110, 170)).length,
        lessThan(0.05),
      );
    });
  });

  group('what a part leaves', () {
    test('given no choice, when the part\'s kind is known, then it leaves that '
        'kind\'s default', () {
      PartLayer part(PartKind? k) => PartLayer(id: 'p', type: 'X', partKind: k);
      expect(part(null).leaves, LeaveBehind.ghost);
      expect(part(PartKind.row).leaves, LeaveBehind.ghost);
      expect(part(PartKind.card).leaves, LeaveBehind.ghost);
      expect(part(PartKind.button).leaves, LeaveBehind.original);
      expect(part(PartKind.text).leaves, LeaveBehind.original);
      expect(part(PartKind.field).leaves, LeaveBehind.original);
      expect(part(PartKind.photo).leaves, LeaveBehind.gap);
    });

    test('given no choice, when a part moves off its slot, then it never '
        'leaves its original, so the screen does not show it twice', () {
      // Given parts of every kind whose path lifts them off the glass
      PartLayer part(PartKind? k) => PartLayer(
        id: 'p',
        type: 'X',
        partKind: k,
        path: [
          PathKey(0, vm.Vector3.zero()),
          PathKey(1, vm.Vector3(0, -10, 120)),
        ],
      );

      // When what each leaves is read
      // Then fields, buttons and words leave a ghost, photos still a gap
      expect(part(PartKind.field).moves, isTrue);
      expect(part(PartKind.field).leaves, LeaveBehind.ghost);
      expect(part(PartKind.button).leaves, LeaveBehind.ghost);
      expect(part(PartKind.text).leaves, LeaveBehind.ghost);
      expect(part(PartKind.row).leaves, LeaveBehind.ghost);
      expect(part(PartKind.photo).leaves, LeaveBehind.gap);
      // And a part whose keys all sit in its slot keeps its kind's default
      final still = PartLayer(
        id: 'p',
        type: 'X',
        partKind: PartKind.field,
        path: [PathKey(0, vm.Vector3.zero())],
      );
      expect(still.moves, isFalse);
      expect(still.leaves, LeaveBehind.original);
      // And a choice still wins
      expect(
        (part(PartKind.field)..leave = LeaveBehind.original).leaves,
        LeaveBehind.original,
      );
    });

    test(
      'given a choice, when evaluated, then the choice wins over the kind',
      () {
        final scene = sayIt();
        scene.parts.single
          ..partKind = PartKind.photo
          ..leave = LeaveBehind.skeleton;
        expect(evaluate(scene, 2).parts.single.leave, LeaveBehind.skeleton);
      },
    );

    test('given the screen left unchanged, when parts lift, then nothing '
        'focuses; given Focus blur, then it eases in after the lift', () {
      final scene = sayIt();
      expect(evaluate(scene, 3).focusAmount, 0);
      scene.phone.focus = ScreenFocus.blur;
      expect(evaluate(scene, 1.1).focusAmount, 0);
      expect(
        evaluate(scene, 1.4).focusAmount,
        closeTo(DocEase.smooth.curve.transform(0.5), 1e-9),
      );
      expect(evaluate(scene, 1.6).focusAmount, 1);
    });

    test('given a choice saved, when read back, then it is kept', () {
      final scene = sayIt();
      scene.parts.single
        ..partKind = PartKind.card
        ..leave = LeaveBehind.softWell;
      scene.phone.focus = ScreenFocus.dim;
      final b = scene.copy();
      expect(b.parts.single.leave, LeaveBehind.softWell);
      expect(b.parts.single.partKind, PartKind.card);
      expect(b.phone.focus, ScreenFocus.dim);
    });
  });

  group('actions', () {
    test('given clips, when evaluated, then each has its progress, in start '
        'order', () {
      final scene = sayIt();
      scene.phone.actions.add(
        ActionClip(kind: ActionKind.tap, at: 0.5, length: 0.2, target: 'Save'),
      );
      final s = evaluate(scene, 0.6);
      expect(
        [for (final a in s.actions) a.clip.kind],
        [ActionKind.tap, ActionKind.type],
      );
      expect(s.actions.first.progress, closeTo(0.5, 1e-9));
      expect(s.actions.first.active, isTrue);
      expect(s.actions.last.progress, 0);
      expect(s.actions.last.layerId, 'part-0');
    });

    test('given two typing clips on one seam, when the second starts, then the '
        'seam hears the second', () {
      final scene = sayIt();
      scene.parts.single.actions.add(
        ActionClip(kind: ActionKind.type, at: 4, length: 0.5, text: 'Again'),
      );
      expect(
        evaluate(scene, 3.9).cues['speech'],
        'Fynbos Market R842 for groceries',
      );
      expect(evaluate(scene, 4.6).cues['speech'], 'Again');
    });

    test('given a clip moved and trimmed, when saved and read back, then it '
        'keeps its place', () {
      final scene = sayIt();
      scene.parts.single.actions.single
        ..at = 2
        ..length = 1;
      final b = scene.copy();
      expect(b.parts.single.actions.single.at, 2);
      expect(b.parts.single.actions.single.length, 1);
      expect(evaluate(b, 3).cues['speech'], 'Fynbos Market R842 for groceries');
    });
  });

  group('the camera and words', () {
    test('given the camera keyed, when between keys, then it eases along the '
        'later key', () {
      final scene = empty();
      scene.camera.track(Prop.yaw)
        ..set(0, 0)
        ..set(2, 40, ease: DocEase.linear);
      expect(cameraAt(scene, 1).yaw, closeTo(20, 1e-9));
      expect(cameraAt(scene, 1).distance, 16);
    });

    test('given words on from 1 s to 3 s, when outside that, then they are '
        'hidden', () {
      final scene = empty()
        ..texts.add(TextLayer(id: 'text-0', text: 'Hi', from: 1, to: 3));
      expect(evaluate(scene, 0.5).texts.single.visible, isFalse);
      expect(evaluate(scene, 1).texts.single.visible, isTrue);
      expect(evaluate(scene, 3).texts.single.visible, isFalse);
    });

    test(
      'given words and presets saved, when read back, then they evaluate the '
      'same',
      () {
        final scene = empty();
        final text =
            TextLayer(id: 'text-0', text: 'Spend, say it, done.', from: 0.2)
              ..track(Prop.y).set(0, -320)
              ..track(Prop.tint).set(0, packColor(const Color(0x00FF6B00)))
              ..track(Prop.tint).set(
                1,
                packColor(const Color(0x80FF6B00)),
                ease: DocEase.linear,
              );
        final edited = PresetUse.of(Presets.pop, 0.4)
          ..keys[Prop.scale]!.first.value = 0.2;
        text.presets.add(edited);
        scene.texts.add(text);
        final b = scene.copy();
        for (final t in [0.0, 0.3, 0.5, 0.9, 2.0]) {
          final pa = evaluate(scene, t).texts.single.pose;
          final pb = evaluate(b, t).texts.single.pose;
          expect(pb.y, closeTo(pa.y, 1e-9));
          expect(pb.scale, closeTo(pa.scale, 1e-6));
          expect(pb.tint, pa.tint);
        }
      },
    );
  });
}
