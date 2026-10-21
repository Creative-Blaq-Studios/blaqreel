// The editor's script and its two-way link with the canvas, without a
// window: a canvas edit rewrites the script's line and lights it; typing a
// change into the script changes the scene; undo takes back either; a
// script line selects its layer and key, and the selection finds its
// lines; the timeline snaps and moves several keys at once; the viewport
// zooms about a point; and the .reel file is saved, read and watched.
import 'dart:io';

import 'package:blaq_reel/editor.dart';
import 'package:blaq_reel/reel_script.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart' as vm;

import 'scene_script_test.dart' show sayItReel;

void main() {
  late Directory dir;
  late String path;
  late EditorController ctrl;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('editor_script');
    path = '${dir.path}/say_it.reel';
    File(path).writeAsStringSync(sayItReel);
    ctrl = EditorController(path: path, scene: SceneDoc.load(path));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  int lineOf(String s) => ctrl.script.lineAt(ctrl.scriptText.indexOf(s));

  group('Canvas to script', () {
    test('given the transcript dragged at 2.8 s, when the key moves, then '
        'its line in the script says where, and only that line is lit', () {
      ctrl.select('part-0');
      ctrl.scrub(2.8);
      final part = ctrl.scene.parts.first;
      ctrl
        ..beginEdit()
        ..placeAt(part, vm.Vector3(-30, -120, 170))
        ..endEdit();
      expect(
        ctrl.scriptText,
        contains('      at 2.8s move -30 -120 170 bend 70 -60 40\n'),
      );
      expect(ctrl.litLines, {lineOf('at 2.8s move')});
      expect(ctrl.scriptVersion.value, 1);
    });

    test('given notes in the file, when the canvas changes the scene, then '
        'the notes stay', () {
      File(path).writeAsStringSync(
        sayItReel.replaceFirst('    part', '    // The card.\n    part'),
      );
      ctrl = EditorController(path: path, scene: SceneDoc.load(path));
      ctrl.select('part-0');
      ctrl.setLeave(LeaveBehind.gap);
      expect(ctrl.scriptText, contains('    // The card.\n    part'));
      expect(ctrl.scriptText, contains('      leave gap\n'));
    });
  });

  group('Script to canvas', () {
    test('given a typed change, when it reads, then the scene follows and '
        'the text stays as typed', () {
      final typed = ctrl.scriptText.replaceFirst(
        'at 2.8s move -40 -110 170',
        'at 2.8s move -40 -150 170',
      );
      expect(ctrl.editScript(typed), true);
      expect(ctrl.scene.parts.first.path[1].at.y, -150);
      expect(ctrl.scriptText, typed);
      expect(ctrl.dirty, true);
    });

    test('given a typed mistake, when it is read, then the scene stays and '
        'the status names the problem', () {
      final before = ctrl.scene.encode();
      final typed = '${ctrl.scriptText}      leave nothing\n';
      expect(ctrl.editScript(typed), false);
      expect(ctrl.scene.encode(), before);
      expect(ctrl.status, contains('Unknown look “nothing”'));
      expect(ctrl.script.ok, false);
    });

    test('given a typed change, when undone, then the scene and the script '
        'are as before, and redo brings both back', () {
      final original = ctrl.scriptText;
      final before = ctrl.scene.encode();
      ctrl.editScript(original.replaceFirst('lift at 1.2s', 'lift at 1s'));
      expect(ctrl.scene.parts.first.lift, 1);
      ctrl.undo();
      expect(ctrl.scene.encode(), before);
      expect(ctrl.scriptText, original);
      ctrl.redo();
      expect(ctrl.scene.parts.first.lift, 1);
      expect(ctrl.scriptText, contains('lift at 1s\n'));
    });

    test('given a canvas edit after a typed one, when undone twice, then '
        'each is taken back in turn', () {
      final before = ctrl.scene.encode();
      ctrl.editScript(ctrl.scriptText.replaceFirst('lift at 1.2s', 'lift at 1s'));
      final typed = ctrl.scene.encode();
      ctrl.select('part-0');
      ctrl.setLeave(LeaveBehind.skeleton);
      ctrl.undo();
      expect(ctrl.scene.encode(), typed);
      ctrl.undo();
      expect(ctrl.scene.encode(), before);
    });
  });

  group('Lines and the selection', () {
    test('given a click on a path key\'s line, then its part is selected, '
        'the key picked and the playhead on it', () {
      ctrl.selectFromLine(lineOf('at 4.4s move'));
      expect(ctrl.selected, 'part-0');
      expect(ctrl.selectedKey, const KeyRef('part-0', 'Position', 4.4));
      expect(ctrl.t, closeTo(4.4, 1e-9));
    });

    test('given a click on a camera key\'s line, then the camera key', () {
      ctrl.selectFromLine(lineOf('at 1.2s turn'));
      expect(ctrl.selected, 'camera');
      expect(ctrl.selectedKey, const KeyRef('camera', null, 1.2));
    });

    test('given a click on the clip\'s line, then the clip is picked', () {
      ctrl.selectFromLine(lineOf('type "Fynbos'));
      expect(ctrl.selected, 'part-0');
      expect(ctrl.selectedAction, 0);
    });

    test('given a key picked on the timeline, then its line and its '
        'layer\'s line are found', () {
      ctrl.pickKey(const KeyRef('part-0', null, 2.8));
      final lines = ctrl.linesForSelection();
      expect(lines.layer, lineOf('part SayItTranscript'));
      expect(lines.picked, {lineOf('at 2.8s move')});
    });
  });

  group('The timeline', () {
    test('given a time near another layer\'s key, then it snaps to the key',
        () {
      // The camera keys at 1.2 s.
      final s = ctrl.snapTime(1.23, tolerance: 0.05);
      expect(s.t, 1.2);
      expect(s.to, 'a key of Camera');
    });

    test('given a time near a clip\'s end, then it snaps to the edge', () {
      final s = ctrl.snapTime(3.58, tolerance: 0.05);
      expect(s.t, closeTo(3.6, 1e-9));
      expect(s.to, contains('end of a Type clip'));
    });

    test('given nothing near, then it lands on a whole frame', () {
      final s = ctrl.snapTime(2.012, tolerance: 0.001);
      expect(s.t, closeTo(2.0, 1e-9));
      expect(s.to, isNull);
    });

    test('given the modifier held, then nothing snaps', () {
      expect(ctrl.snapTime(1.23, tolerance: 0.05, free: true).t, 1.23);
    });

    test('given the keys being dragged, then they are not snapped to', () {
      final s = ctrl.snapTime(
        2.81,
        tolerance: 0.05,
        ignore: {('part-0', 2.8)},
      );
      expect(s.to, isNull);
    });

    test('given two keys picked, when dragged 0.2 s, then both move and the '
        'third stays', () {
      ctrl.pickKey(const KeyRef('part-0', null, 1.2));
      ctrl.pickKey(const KeyRef('part-0', null, 2.8), add: true);
      expect(ctrl.selectedKeys, hasLength(2));
      final from = {for (final k in ctrl.selectedKeys) k: k.t};
      ctrl.moveKeysBy(from, 0.2);
      final path = ctrl.scene.parts.first.path;
      expect(path.map((k) => k.t), [
        closeTo(1.4, 1e-9),
        closeTo(3.0, 1e-9),
        closeTo(4.4, 1e-9),
      ]);
      expect(ctrl.scriptText, contains('at 1.4s move 0 0 0'));
    });

    test('given keys dragged past a key that stays, then they stop a frame '
        'short of it', () {
      ctrl.pickKey(const KeyRef('part-0', null, 2.8));
      final from = {for (final k in ctrl.selectedKeys) k: k.t};
      ctrl.moveKeysBy(from, 3);
      expect(
        ctrl.scene.parts.first.path[1].t,
        closeTo(4.4 - 1 / 30, 1e-9),
      );
    });

    test('given keys picked across two layers, when deleted, then both go',
        () {
      ctrl.pickKey(const KeyRef('camera', null, 1.2));
      ctrl.pickKey(const KeyRef('part-0', null, 4.4), add: true);
      ctrl.deleteSelectedKey();
      expect(EditorController.keyTimes(ctrl.scene.camera), [0]);
      expect(ctrl.scene.parts.first.path, hasLength(2));
    });
  });

  group('The viewport', () {
    test('given a zoom about a point, then that point stays put, and Fit '
        'puts it all back', () {
      const at = Offset(100, -50);
      // The stage point under [at] before: (at - pan) / zoom.
      final before = (at - ctrl.pan) / ctrl.zoom;
      ctrl.zoomViewport(2.5, at: at);
      expect((at - ctrl.pan) / ctrl.zoom, before);
      ctrl.panViewport(const Offset(30, 0));
      expect(ctrl.pan.dx, closeTo(-150 + 30, 1e-9));
      ctrl.fitViewport();
      expect(ctrl.zoom, 1);
      expect(ctrl.pan, Offset.zero);
      ctrl.panViewport(const Offset(30, 0));
      expect(ctrl.pan, Offset.zero, reason: 'no pan when fitted');
    });
  });

  group('The file', () {
    test('given an edit, when saved, then the file is the scene\'s script, '
        'and it reads back as the same scene', () {
      ctrl.select('part-0');
      ctrl.setLeave(LeaveBehind.gap);
      ctrl.save();
      expect(File(path).readAsStringSync(), ctrl.scriptText);
      expect(SceneDoc.load(path).encode(), ctrl.scene.encode());
    });

    test('given the file changed on disk, when checked, then it is read '
        'again', () {
      File(path).writeAsStringSync(
        sayItReel.replaceFirst('lift at 1.2s', 'lift at 0.9s'),
      );
      // A stamp a second on, as a later write would leave.
      File(path).setLastModifiedSync(
        DateTime.now().add(const Duration(seconds: 2)),
      );
      expect(ctrl.checkFile(), true);
      expect(ctrl.scene.parts.first.lift, 0.9);
      expect(ctrl.scriptText, contains('lift at 0.9s'));
    });

    test('given a file with a mistake, when read again, then the scene '
        'stays and the script shows the mistake', () {
      final before = ctrl.scene.encode();
      File(path).writeAsStringSync(
        sayItReel.replaceFirst('ease cinematic', 'ease smoth'),
      );
      ctrl.reload();
      expect(ctrl.scene.encode(), before);
      expect(ctrl.script.errors.single.message, contains('smoth'));
      expect(ctrl.status, contains('Did you mean smooth?'));
    });

    test('given the script with a mistake, when saved, then the text is '
        'kept as typed and the status says so', () {
      final typed = ctrl.scriptText.replaceFirst('lift at', 'lif at');
      ctrl.editScript(typed);
      ctrl.save();
      expect(File(path).readAsStringSync(), typed);
      expect(ctrl.status, contains('with a problem'));
    });

    test('given the quick fix taken, when read, then the scene reads', () {
      final typed = ctrl.scriptText.replaceFirst(
        'distance 30',
        'distance 30 ease smoth',
      );
      ctrl.editScript(typed);
      // "ease" twice on the line: the first problem is the duplicate; take
      // the mistake out instead and fix the ease of the other key.
      final fixable = ctrl.scriptText
          .replaceFirst('distance 30 ease smoth', 'distance 30')
          .replaceFirst(
            'aim y 0.9 ease cinematic',
            'aim y 0.9 ease cinematik',
          );
      ctrl.editScript(fixable);
      final fix = ctrl.script.errors.single.fix!;
      expect(fix.label, 'Change to cinematic');
      ctrl.editScript(fix.apply(ctrl.scriptText));
      expect(ctrl.script.ok, true);
      expect(ctrl.scene.encode(), SceneDoc.fromScript(sayItReel).encode());
      expect(parseScript(ctrl.scriptText).ok, true);
    });
  });
}
