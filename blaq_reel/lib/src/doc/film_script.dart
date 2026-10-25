// A film as its plain-words script: the film's frame and rate, its ground,
// its titles and music on its own clock, then its scenes in order with the
// join between each pair. A lone scene's file stays a scene's file. Written
// always the same way, leaving out whatever is at its default (a cut is
// the join written by leaving it out); read back into the very film it was
// written from.
import 'dart:io';

import '../script/merge.dart';
import '../script/parser.dart';
import '../script/schema.dart';
import '../script/tree.dart';
import '../script/writer.dart';
import 'ease.dart';
import 'film.dart';
import 'scene.dart';
import 'scene_script.dart';

/// [f] as its script.
String filmToScript(FilmDoc f) => writeScript(
  f.isFilm ? filmToLines(f) : sceneToLines(f.scenes.single, export: f.export),
);

/// [f] as the script's lines (a film's; see [sceneToLines] for a lone
/// scene's).
ScriptLine filmToLines(FilmDoc f) {
  final fb = ReelSchema.block('film');
  final film = ScriptLine(
    ReelSchema.block('root').form('film'),
    values: {'name': f.name},
  );
  final c = film.children
    ..add(ScriptLine(fb.form('size'), values: {'size': (f.width, f.height)}))
    ..add(ScriptLine(fb.form('fps'), values: {'fps': f.fps}));
  for (final g in f.grounds) {
    c.add(
      groundLine(
        fb,
        g.look,
        more: {if (g.from != 0) 'from': g.from, if (g.to.isFinite) 'to': g.to},
      ),
    );
  }
  for (var i = 0; i < f.titles.length; i++) {
    c.add(textToLine(f.titles[i], i, title: true));
  }
  c.addAll(soundLines(fb, f.sound));
  final e = exportLine(fb, f.export);
  if (e != null) c.add(e);
  c.addAll(noteLines(fb, f.notes));
  for (var i = 0; i < f.scenes.length; i++) {
    if (i > 0) {
      final j = f.joins[i - 1];
      if (j.kind != JoinKind.cut) {
        c.add(
          ScriptLine(
            fb.form('join:${j.kind.word}'),
            values: {
              if (j.kind.hasWay) 'way': j.way.word,
              if (j.kind == JoinKind.pour && j.colours.isNotEmpty)
                'colours': j.colours,
              if (j.kind == JoinKind.wipe) 'shape': j.shape.word,
              if (j.kind == JoinKind.iris) 'part': j.part ?? '',
              if (j.kind == JoinKind.wipe && j.part != null) 'from': j.part,
              'for': j.length,
              if (j.ease != DocEase.smooth) 'ease': j.ease.key,
            },
          ),
        );
      }
    }
    c.add(sceneToLines(f.scenes[i], inFilm: true));
  }
  return film;
}

/// The film [source] describes (a lone scene's script reads as a film of
/// one); throws a [ScriptException] when it cannot be read.
FilmDoc filmFromScript(String source, {String? file}) {
  final doc = parseScript(source);
  if (!doc.ok || doc.root == null) throw ScriptException(doc, file: file);
  return filmFromLines(doc.root!);
}

/// The film the script's first line holds (read without problems).
FilmDoc filmFromLines(ScriptLine root) {
  if (root.form.id != 'film') {
    return FilmDoc.of(
      sceneFromLines(root),
      export: readExport(root.child('export')),
    );
  }
  final size =
      root.child('size')?.values['size'] as (int, int)? ?? (1080, 1920);
  final fps = root.child('fps')?.values['fps'] as int? ?? 30;
  final scenes = <SceneDoc>[];
  final joins = <SceneJoin>[];
  SceneJoin? next;
  for (final l in root.children) {
    if (l.form.id == 'scene') {
      if (scenes.isNotEmpty) joins.add(next ?? SceneJoin());
      next = null;
      scenes.add(sceneFromLines(l, size: size, fps: fps));
    } else if (l.form.id.startsWith('join:')) {
      final kind = JoinKind.tryParse(l.form.id.substring(5))!;
      next = SceneJoin(
        kind: kind,
        length: kind == JoinKind.cut ? 0 : l.dbl('for'),
        way: PushWay.parse(l.values['way'] as String?),
        ease: DocEase.parse(l.values['ease'] as String?),
        shape: WipeShape.parse(l.values['shape'] as String?),
        part: kind == JoinKind.iris
            ? l.values['part'] as String?
            : l.values['from'] as String?,
        colours: [...?(l.values['colours'] as List?)?.cast<int>()],
      );
    }
  }
  final titles = root.childrenOf('title').toList();
  return FilmDoc(
    name: root.str('name'),
    width: size.$1,
    height: size.$2,
    fps: fps,
    scenes: scenes,
    joins: joins,
    titles: [
      for (var i = 0; i < titles.length; i++)
        readTextLine(titles[i], i, title: true),
    ],
    grounds: [
      for (final g in root.children)
        if (isGroundLine(g))
          FilmGround(
            groundOf(g),
            from: g.has('from') ? g.dbl('from') : 0,
            to: g.has('to') ? g.dbl('to') : double.infinity,
          ),
    ],
    sound: readSound(root),
    export: readExport(root.child('export')),
    notes: readNotes(root),
  );
}

/// Writes [f] to the script file [path], keeping the notes the file there
/// already has.
void saveFilmScript(FilmDoc f, String path) {
  final file = File(path);
  final fresh = filmToScript(f);
  final text = file.existsSync()
      ? mergeNotes(file.readAsStringSync(), fresh).text
      : fresh;
  file.writeAsStringSync(text);
}
