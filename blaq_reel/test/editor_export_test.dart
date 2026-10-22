// The editor's export: shapes, outputs, layers and each scene's framing
// set from the Inspector, each change one undo step written into the
// script's export block, and the plan the Export dialog lists following.
import 'dart:io';

import 'package:blaq_reel/editor.dart';
import 'package:blaq_reel/export.dart';
import 'package:blaq_reel/src/editor/studio/film_panels.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'film_test.dart' show promoReel;

void main() {
  late Directory dir;
  late EditorController ctrl;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('editor_export');
    final path = '${dir.path}/promo.reel';
    File(path).writeAsStringSync(promoReel);
    ctrl = EditorController(path: path, film: FilmDoc.load(path));
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('given no export, when shapes are ticked, then they are kept in '
      'their order, written into the script, and undo takes them away', () {
    ctrl.toggleShape(ExportAspect.square);
    ctrl.toggleShape(ExportAspect.tall);
    expect(ctrl.film.export.formats.map((f) => f.aspect.word), ['9:16', '1:1']);
    expect(
      ctrl.scriptText,
      contains('  export\n    format 9:16\n    format 1:1\n'),
    );
    expect(FilmDoc.fromScript(ctrl.scriptText).encode(), ctrl.film.encode());
    // Two clicks in quick succession are one step, as every quick run of
    // the same edit is.
    ctrl.undo();
    expect(ctrl.film.export.isEmpty, isTrue);
    expect(ctrl.scriptText, isNot(contains('export')));
  });

  test(
    'given a shape seen in the viewport, when a scene is nudged, then the '
    'nudge is that shape\'s and that scene\'s, and a reset takes it away',
    () {
      ctrl.previewIn(ExportAspect.wide);
      expect(ctrl.previewFormat!.aspect, ExportAspect.wide);
      expect(ctrl.film.export.formats, isEmpty); // seen, not yet exported
      ctrl.nudge(ExportAspect.wide, 'say-it', 40, -20, 1.1);
      final n = ctrl.nudgeOf(ExportAspect.wide, 'say-it')!;
      expect([n.x, n.y, n.scale], [40, -20, 1.1]);
      expect(ctrl.nudgeOf(ExportAspect.square, 'say-it'), isNull);
      expect(
        ctrl.scriptText,
        contains('    format 16:9\n      scene say-it x 40 y -20 scale 110%\n'),
      );
      final wide = planExport(ctrl.film, out: '/o').single;
      expect(wide.framing.keys, [1]);
      ctrl.nudge(ExportAspect.wide, 'say-it', 0, 0, 1);
      expect(ctrl.nudgeOf(ExportAspect.wide, 'say-it'), isNull);
    },
  );

  test('given outputs ticked and changed, when planned, then the dialog\'s '
      'list follows them', () {
    ctrl
      ..toggleOutput(OutputKind.layers)
      ..toggleOutput(OutputKind.alpha, codec: AlphaCodec.webm)
      ..toggleOutput(OutputKind.clips)
      ..toggleOutput(OutputKind.film);
    expect(ctrl.film.export.outputs.map((o) => o.kind), [
      OutputKind.film,
      OutputKind.clips,
      OutputKind.alpha,
      OutputKind.layers,
    ]);
    final layers = ctrl.outputOf(OutputKind.layers)!;
    ctrl.replaceOutput(
      layers,
      ExportOutput.layers(const [ExportLayer.phone], scene: 'goals'),
      'Export layers',
    );
    ctrl.replaceOutput(
      ctrl.outputOf(OutputKind.clips)!,
      ExportOutput.clips(handles: 0.5),
      'Clip handles',
    );
    final ids = [for (final j in planExport(ctrl.film, out: '/o')) j.id];
    expect(ids, [
      'film-1080x1920',
      'clip-01-1080x1920',
      'clip-02-1080x1920',
      'clip-03-1080x1920',
      'alpha-webm-1080x1920',
      'layer-03-phone-1080x1920',
    ]);
    final jobs = planExport(ctrl.film, out: '/o');
    expect(jobs[1].head, 15);
    expect(jobs.last.head, 15); // a scene's layers take the clips' handles
    expect(FilmDoc.fromScript(ctrl.scriptText).encode(), ctrl.film.encode());
  });

  testWidgets('given the export picked in Layers, when shown, then the '
      'Inspector shows its shapes, outputs and the nudge of the scene seen, '
      'and a click there changes the film', (tester) async {
    ctrl
      ..toggleShape(ExportAspect.wide)
      ..toggleOutput(OutputKind.clips)
      ..previewIn(ExportAspect.wide)
      ..select('export');
    Future<void> show() => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 340,
          height: 1400,
          child: SettingsInspector(ctrl: ctrl),
        ),
      ),
    );
    await show();
    expect(find.textContaining('16:9 1920×1080'), findsOneWidget);
    expect(find.byKey(const ValueKey('export-nudge-x')), findsOneWidget);
    expect(find.byKey(const ValueKey('export-handles')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('export-shape-1:1')));
    await show();
    expect(ctrl.formatOf(ExportAspect.square), isNotNull);
    expect(ctrl.scriptText, contains('    format 1:1\n'));
  });
}
