// The shared pass before steps 5 to 7: the slots for sound (music, cues,
// voice-over), the export and note pins, and a text layer's face. Each is
// read, written, kept in the JSON, checked, offered by autocomplete and the
// language server, placed on the film's clock and shown read-only in the
// editor; nothing acts on them yet. And the words over the frame are set
// in the kit's own type.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/blaq_reel.dart' show ReelFace, ReelType, antonFamily;
import 'package:blaq_reel/editor.dart';
import 'package:blaq_reel/reel_script.dart';
import 'package:blaq_reel/src/editor/studio/film_panels.dart'
    show SettingsInspector;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lsp_test.dart' show Client;

/// A film with every new line in it, as the editor writes it.
const slotsReel = '''
film "khumio-promo"
  size 1080×1920
  fps 30

  title "Share a wallet. Then just say it."
    font body
    shows from 0.8s to 13.6s

  music "media/bed.m4a" to 30s
    trim 12s to 42s
    gain -8dB
    fade in 1s
    duck off

  cue sound whoosh at 9.2s auto join-0
  cue "media/click.wav" at 12s gain -3dB

  voice "Share a wallet with the people you live with." at 1.2s
    by kokoro:af_bella
    take "app_reels/voice/promo/1.wav"
    captions off

  export
    quality draft
    fps 60
    format 9:16
    format 16:9 size 3840×2160
      scene invite y -40 scale 90%
      scene say-it scale 110%
    output film
    output clips handles 1.5s
    output alpha prores
    output alpha webm
    output layers ground phone app text as webm

  note "Hold the title a beat longer." by dan
    on title-0 at 13s
    reply "Moved its end to 13.6s." by claude change c-0007

  scene "invite" 10s
    camera

    text "Bring them in."
      font "packages/khumio_shared/Gabarito"

    phone invite
      part AppCard

    cue sound tap at 4.6s auto part-0.action-0

    voice "Tap to share the code." at 4s

    note "The card lands too hard." by dan
      on part-0 at 4.2s
      status resolved
      change c-0142
      reply "Eased it with a spring." by claude change c-0143

    note "Something odd here." by "Dan M"
      box 120 300 200 140 at 6s

  crossfade for 0.8s

  scene "say-it" 12s
    camera

    phone say-it-live

    music "media/say-it.m4a"

    note "Hold this beat longer."
      id hold
      at 9.2s
''';

ScriptDiagnostics problems(String src) => ScriptDiagnostics(parseScript(src));

/// The problems a script has, by message.
class ScriptDiagnostics {
  ScriptDiagnostics(this.doc);
  final ScriptDoc doc;
  List<String> get errors => [for (final d in doc.errors) d.message];
  List<String> get warnings => [
    for (final d in doc.diagnostics)
      if (d.severity == Severity.warning) d.message,
  ];
}

List<String> completeAt(String src, String marker) {
  final at = src.indexOf(marker) + marker.length;
  return [for (final s in complete(src, at).items) s.label];
}

void main() {
  group('The script', () {
    test('given a film with sound, an export, notes and faces, when read, '
        'then it has no problems and writes back unchanged', () {
      final doc = parseScript(slotsReel);
      expect(
        doc.diagnostics.map((d) => '${doc.where(d.span.start)} ${d.message}'),
        isEmpty,
      );
      final f = FilmDoc.fromScript(slotsReel);
      expect(f.toScript(), slotsReel);
    });

    test('given the film, when read, then every value is where the model '
        'keeps it', () {
      final f = FilmDoc.fromScript(slotsReel);
      expect(f.titles.single.font, TextLayer.body);
      final m = f.sound.music.single;
      expect(
        [m.file, m.from, m.to, m.trimIn, m.trimOut, m.gain, m.fadeIn],
        ['media/bed.m4a', 0, 30, 12, 42, -8, 1],
      );
      expect(m.fadeOut, MusicClip.defaultFadeOut);
      expect(m.duck, isFalse);
      final whoosh = f.sound.cues.first, click = f.sound.cues.last;
      expect([whoosh.sound, whoosh.at, whoosh.auto], ['whoosh', 9.2, true]);
      expect(whoosh.origin, 'join-0');
      expect(
        [click.file, click.gain, click.auto],
        ['media/click.wav', -3, false],
      );
      final v = f.sound.voice.single;
      expect(
        [v.voice, v.take, v.captions],
        ['kokoro:af_bella', 'app_reels/voice/promo/1.wav', false],
      );
      final e = f.export;
      expect(e.quality, ExportQuality.draft);
      expect(e.fps, 60);
      expect(e.formats.map((x) => x.aspect), [
        ExportAspect.tall,
        ExportAspect.wide,
      ]);
      expect(e.formats.first.pixels, (1080, 1920));
      expect(e.formats.last.pixels, (3840, 2160));
      final nudge = e.formats.last.nudges.first;
      expect(
        [nudge.scene, nudge.x, nudge.y, nudge.scale],
        ['invite', 0, -40, 0.9],
      );
      expect(e.outputs.map((o) => o.kind), [
        OutputKind.film,
        OutputKind.clips,
        OutputKind.alpha,
        OutputKind.alpha,
        OutputKind.layers,
      ]);
      expect(e.outputs[1].handles, 1.5);
      expect(e.outputs[3].codec, AlphaCodec.webm);
      expect(e.outputs[4].layers, ExportLayer.values);
      expect(e.outputs[4].codec, AlphaCodec.webm);
      final filmNote = f.notes.single;
      expect(filmNote.anchor!.kind, AnchorKind.layer);
      expect([filmNote.anchor!.layer, filmNote.anchor!.at], ['title-0', 13]);
      expect(filmNote.replies.single.change, 'c-0007');
      final invite = f.scenes.first;
      expect(invite.texts.single.font, 'packages/khumio_shared/Gabarito');
      expect(invite.sound.cues.single.origin, 'part-0.action-0');
      expect(invite.sound.voice.single.voice, VoiceClip.defaultVoice);
      final card = invite.notes.first, odd = invite.notes.last;
      expect(
        [card.id, card.author, card.status, card.change],
        ['note-0', 'dan', NoteStatus.resolved, 'c-0142'],
      );
      expect(odd.author, 'Dan M');
      expect(odd.anchor!.kind, AnchorKind.region);
      expect(odd.anchor!.box, [120, 300, 200, 140]);
      final hold = f.scenes.last.notes.single;
      expect(
        [hold.id, hold.author, hold.anchor!.kind, hold.anchor!.at],
        ['hold', '', AnchorKind.moment, 9.2],
      );
    });

    test('given the film as JSON, when imported, then it is the same film '
        'and writes the same script', () {
      final f = FilmDoc.fromScript(slotsReel);
      final json = FilmDoc.fromJson(
        (jsonDecode(f.encode()) as Map).cast<String, Object?>(),
      );
      expect(json.encode(), f.encode());
      expect(json.toScript(), slotsReel);
      expect(f.toJson().keys, containsAll(['cues', 'voice', 'export']));
    });

    test('given a lone scene with an export, when read and written, then '
        'the export is kept with it', () {
      const lone = '''
scene "say-it" 5s
  size 1080×1920
  fps 30

  camera

  phone say-it-live

  export
    format 1:1
''';
      final f = FilmDoc.fromScript(lone);
      expect(f.isFilm, isFalse);
      expect(f.export.formats.single.aspect, ExportAspect.square);
      expect(f.toScript(), lone);
      final viaJson = FilmDoc.fromJson(
        (jsonDecode(f.encode()) as Map).cast<String, Object?>(),
      );
      expect(viaJson.toScript(), lone);
    });

    test('given mistakes in the new lines, when read, then each is said '
        'plainly, with a fix where one can be guessed', () {
      final film = slotsReel.replaceFirst(
        '  scene "invite" 10s\n',
        '  scene "invite" 10s\n    export\n      format 1:1\n',
      );
      expect(
        problems(film).errors,
        contains(
          'A film is exported as a whole: write export under film, not here.',
        ),
      );
      final twice = slotsReel.replaceFirst(
        '    format 9:16\n',
        '    format 9:16\n    format 9:16\n',
      );
      expect(
        problems(twice).errors,
        contains('There is a 9:16 format here already (line 26).'),
      );
      final unit = parseScript(slotsReel.replaceFirst('gain -8dB', 'gain -8'));
      final d = unit.errors.single;
      expect(d.message, 'Write the level with its unit: -8dB.');
      expect(d.fix!.text, '-8dB');
      final shape = problems(
        slotsReel.replaceFirst('format 9:16', 'format 3:2'),
      );
      expect(
        shape.errors.single,
        'Unknown shape “3:2”: write one of 9:16, 16:9, 1:1 or 4:5.',
      );
      final layer = parseScript(
        slotsReel.replaceFirst('ground phone app', 'ground phnoe app'),
      );
      expect(
        layer.errors.single.message,
        'Unknown layer “phnoe”. Did you mean phone?',
      );
      expect(layer.errors.single.fix!.text, 'phone');
      final sound = parseScript(
        slotsReel.replaceFirst('cue sound whoosh', 'cue sound whosh'),
      );
      expect(
        sound.errors.single.message,
        'Unknown sound “whosh”. Did you mean whoosh?',
      );
      final pinned = problems(
        slotsReel.replaceFirst(
          '      box 120 300 200 140 at 6s\n',
          '      box 120 300 200 140 at 6s\n      at 7s\n',
        ),
      );
      expect(
        pinned.errors.single,
        'This note is pinned already (line 60): a note is pinned to one '
        'layer, box or moment.',
      );
      final late = problems(
        slotsReel.replaceFirst('at 4.6s auto', 'at 14.6s auto'),
      );
      expect(late.warnings, contains('It starts after the scene ends (10s).'));
      final missing = problems(
        slotsReel.replaceFirst('on part-0', 'on part-9'),
      );
      expect(
        missing.warnings,
        contains('No layer in this scene is called “part-9”.'),
      );
      final nudge = problems(
        slotsReel.replaceFirst('scene invite y', 'scene invte y'),
      );
      expect(
        nudge.warnings,
        contains(
          'No scene is called “invte”: a nudge names one of the film\'s '
          'scenes.',
        ),
      );
    });

    test('given the new blocks, when typing in them, then autocomplete '
        'offers their lines and words', () {
      const film = 'film "f"\n  \n';
      expect(
        completeAt(film, 'film "f"\n  '),
        containsAll(['music', 'cue', 'voice', 'export', 'note']),
      );
      const sound = 'film "f"\n  cue sound \n';
      expect(completeAt(sound, 'cue sound '), [
        'tap',
        'tick',
        'pop',
        'rise',
        'whoosh',
        'chime',
      ]);
      const music = 'film "f"\n  music "a.m4a"\n    \n';
      expect(
        completeAt(music, '"a.m4a"\n    '),
        containsAll(['trim', 'gain', 'fade in', 'fade out', 'duck']),
      );
      const voice = 'film "f"\n  voice "Hi." at 1s\n    by \n';
      expect(completeAt(voice, 'by '), contains('kokoro:af_heart'));
      const export = 'film "f"\n  export\n    output \n';
      expect(completeAt(export, 'output '), [
        'film',
        'clips',
        'alpha',
        'layers',
      ]);
      const layers = 'film "f"\n  export\n    output layers ground \n';
      // Step 6 added `scene`: test/export_test.dart has the whole list.
      expect(
        completeAt(layers, 'ground '),
        containsAll(['phone', 'app', 'text', 'as']),
      );
      const note = 'film "f"\n  note "x"\n    \n';
      expect(
        completeAt(note, 'note "x"\n    '),
        containsAll(['on', 'box', 'at', 'status', 'change', 'reply', 'id']),
      );
      const font = 'scene "s" 1s\n  text "Hi"\n    font \n';
      expect(completeAt(font, 'font '), ['headline', 'body']);
    });

    test('given the film\'s lines, when read, then the new ones point at '
        'their sound, export or note', () {
      final doc = parseScript(slotsReel);
      ScriptTarget? at(String words) => doc
          .lines[slotsReel.split('\n').indexWhere((l) => l.trim() == words)]
          ?.target;
      final bed = at('gain -8dB')!;
      expect(
        [bed.kind, bed.layer, bed.index, bed.scene],
        [TargetKind.sound, 'music', 0, -1],
      );
      final click = at('cue "media/click.wav" at 12s gain -3dB')!;
      expect([click.layer, click.index], ['cue', 1]);
      expect(at('output alpha webm')!.kind, TargetKind.export);
      final resolved = at('status resolved')!;
      expect(
        [resolved.kind, resolved.layer, resolved.scene],
        [TargetKind.note, 'note-0', 0],
      );
      expect(at('id hold')!.layer, 'hold');
      expect(at('music "media/say-it.m4a"')!.scene, 1);
    });
  });

  group('On the film\'s clock', () {
    test('given the film, when its sounds are placed, then a scene\'s move '
        'with the scene and its music ends with it', () {
      final f = FilmDoc.fromScript(slotsReel);
      final placed = f.sounds;
      final bed = placed.first;
      expect(
        [bed.kind, bed.scene, bed.start, bed.end],
        [SoundKind.music, -1, 0, 30],
      );
      final tap = placed.firstWhere(
        (p) => p.scene == 0 && p.kind == SoundKind.cue,
      );
      expect(tap.start, 4.6);
      final sayIt = placed.last;
      expect(sayIt.scene, 1);
      expect(sayIt.start, f.start(1));
      expect(sayIt.end, f.end(1));
    });

    test('given the film, when its notes are pinned, then each sits at its '
        'film second', () {
      final f = FilmDoc.fromScript(slotsReel);
      final pins = f.pinnedNotes;
      expect(pins.map((p) => p.at), [13, 4.2, 6, f.start(1) + 9.2]);
    });

    test('given a title with a face, when evaluated, then its state names '
        'the face', () {
      final f = FilmDoc.fromScript(slotsReel);
      final s = evaluateFilm(f, 1);
      expect(s.titles.single.font, TextLayer.body);
    });
  });

  group('The kit\'s type', () {
    test('given a type, when a layer names headline, body or a family, then '
        'the face is the kit\'s, or that family', () {
      const type = ReelType(
        headline: ReelFace('Display', height: 1.05, variable: true),
        body: ReelFace('Text', height: 1.3),
      );
      expect(type.face('headline').family, 'Display');
      expect(type.face('body').family, 'Text');
      expect(type.face('Serif').family, 'Serif');
      expect(type.face('Serif').height, 1.05);
      final style = type.headline.style(
        size: 40,
        weight: 800,
        color: const Color(0xFF111114),
      );
      expect(style.fontWeight, FontWeight.w800);
      expect(style.fontVariations!.single.value, 800);
      const plain = ReelType(headline: ReelFace('Display'));
      expect(plain.face('body').family, 'Display');
    });

    test('given no type of the kit\'s own, when words are set, then they '
        'are in the bundled face exactly as before', () {
      final style = ReelType.bundled
          .face('headline')
          .style(size: 44, weight: 800, color: const Color(0xFF111114));
      expect(style.fontFamily, antonFamily);
      expect(style.height, 1.02);
      expect(style.letterSpacing, -0.2);
      expect(style.fontVariations, isNull);
    });
  });

  group('The editor', () {
    late Directory dir;
    late EditorController ctrl;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('slots');
      final path = '${dir.path}/promo.reel';
      File(path).writeAsStringSync(slotsReel);
      ctrl = EditorController(path: path, film: FilmDoc.load(path));
    });
    tearDown(() => dir.deleteSync(recursive: true));

    int line(String words) =>
        slotsReel.split('\n').indexWhere((l) => l.trim() == words);

    test('given a sound, export or note line, when clicked, then its row is '
        'selected and its lines light', () {
      ctrl.selectFromLine(line('trim 12s to 42s'));
      expect(ctrl.selected, 'sound');
      expect(
        ctrl.linesForSelection().layer,
        line('music "media/bed.m4a" to 30s'),
      );
      ctrl.selectFromLine(line('output film'));
      expect(ctrl.selected, 'export');
      expect(ctrl.linesForSelection().layer, line('export'));
      ctrl.selectFromLine(line('box 120 300 200 140 at 6s'));
      expect(ctrl.selected, 'notes');
      expect(ctrl.sceneIndex, 0);
      expect(EditorController.isSetting('notes'), isTrue);
    });

    testWidgets('given the sound, export and notes, when shown, then the '
        'inspector lists them read-only', (tester) async {
      Future<void> show(String id) async {
        ctrl.select(id);
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: SizedBox(
              width: 340,
              height: 900,
              child: SettingsInspector(ctrl: ctrl),
            ),
          ),
        );
      }

      await show('sound');
      expect(find.text('♪ media/bed.m4a'), findsOneWidget);
      expect(find.text('“Tap to share the code.”'), findsOneWidget);
      await show('export');
      expect(find.textContaining('16:9 · 3840×2160'), findsOneWidget);
      expect(
        find.text('A clip per scene, 1.5s handles either side'),
        findsOneWidget,
      );
      await show('notes');
      expect(find.text('dan: The card lands too hard.'), findsOneWidget);
      expect(
        find.text('claude: Eased it with a spring. (change c-0143)'),
        findsOneWidget,
      );
    });
  });

  group('The language server', () {
    test(
      'given a script with a level written bare, when opened, then the '
      'server says so, offers the fix and completes BlaqReel\'s sounds',
      () async {
        final toServer = StreamController<List<int>>();
        final fromServer = StreamController<List<int>>();
        final server = ReelLanguageServer(toServer.stream, fromServer.sink);
        final serving = server.serve();
        final c = Client(fromServer.stream, toServer.sink);
        await c.request('initialize', {
          'processId': null,
          'rootUri': null,
          'capabilities': <String, Object?>{},
        });
        c.notify('initialized', {});
        const uri = 'file:///promo.reel';
        const text =
            'film "f"\n'
            '  music "bed.m4a"\n'
            '    gain -8\n'
            '  cue sound \n'
            '  scene "a" 1s\n'
            '    phone home\n';
        final published = c.diagnostics();
        c.notify('textDocument/didOpen', {
          'textDocument': {
            'uri': uri,
            'languageId': 'blaqreel',
            'version': 1,
            'text': text,
          },
        });
        final problems = await published;
        expect(
          problems.map((d) => d['message']),
          contains('Write the level with its unit: -8dB.'),
        );
        final completion =
            (await c.request('textDocument/completion', {
                  'textDocument': {'uri': uri},
                  'position': {'line': 3, 'character': 12},
                }))!
                as Map;
        expect(
          [for (final i in completion['items']! as List) (i as Map)['label']],
          ['tap', 'tick', 'pop', 'rise', 'whoosh', 'chime'],
        );
        expect(await c.request('shutdown', {}), isNull);
        c.notify('exit', {});
        await serving.timeout(const Duration(seconds: 5));
      },
    );
  });
}
