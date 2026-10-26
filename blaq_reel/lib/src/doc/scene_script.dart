// A scene as its plain-words script (decision Q9): the `.reel` file is the
// project. sceneToScript writes a scene as the script's lines, always the
// same way, leaving out whatever is at its default; sceneFromScript reads
// a script back into the very scene it was written from. JSON (format 2)
// stays only as a way in: a `.json` scene reads, and saves as `.reel`.
import 'dart:io';
import 'dart:ui' show Color;

import 'package:vector_math/vector_math.dart' as vm;

import '../script/merge.dart';
import '../script/numbers.dart';
import '../script/parser.dart';
import '../script/schema.dart';
import '../script/tree.dart';
import '../script/writer.dart';
import 'action.dart';
import 'alone.dart';
import 'become.dart';
import 'camera_moves.dart';
import 'group_moves.dart';
import 'focus.dart';
import '../ground_pattern.dart';
import 'backdrop.dart';
import 'ease.dart';
import 'export.dart';
import 'figures.dart';
import 'ghost.dart';
import 'layers.dart';
import 'leave.dart';
import 'notes.dart';
import 'part_moves.dart';
import 'path.dart';
import 'preset.dart';
import 'prop.dart';
import 'scene.dart';
import 'sound.dart';
import 'touch.dart';
import 'words.dart';
import 'track.dart';

/// A script that could not be read: its problems, the first one first.
class ScriptException implements Exception {
  /// The problems in [doc], read from [file].
  ScriptException(this.doc, {this.file});

  /// The script, read as far as it went.
  final ScriptDoc doc;

  /// Where it came from, if a file.
  final String? file;

  @override
  String toString() {
    final first = doc.errors.first;
    final n = doc.errors.length;
    return '${file ?? 'script'} ${doc.where(first.span.start)}: '
        '${first.message}${n > 1 ? ' (and ${n - 1} more)' : ''}';
  }
}

/// The ground a scene has when its file names none.
const defaultGround = [0xFFEDEFF3, 0xFFD5D9E1];

int _argb(Color c) => c.toARGB32();

bool _same(double a, double b) => roundMillionth(a) == roundMillionth(b);

/// [s] as its script.
String sceneToScript(SceneDoc s) => writeScript(sceneToLines(s));

/// [s] as the script's lines: a lone scene's file (with the [export] its
/// file holds), or (with [inFilm]) one scene of a film, whose frame and
/// rate are the film's.
ScriptLine sceneToLines(SceneDoc s, {bool inFilm = false, ExportDoc? export}) {
  final sb = ReelSchema.block('scene');
  final scene = ScriptLine(
    ReelSchema.block(inFilm ? 'film' : 'root').form('scene'),
    values: {'name': s.name, 'length': s.duration},
  );
  if (!inFilm) {
    scene.children
      ..add(ScriptLine(sb.form('size'), values: {'size': (s.width, s.height)}))
      ..add(ScriptLine(sb.form('fps'), values: {'fps': s.fps}));
  }
  final g = s.ground;
  if (g != null) scene.children.add(groundLine(sb, g));
  final camera = ScriptLine(sb.form('camera'));
  final cb = ReelSchema.block('camera');
  camera.children
    ..addAll(_keyLines(cb, s.camera.tracks, Prop.camera))
    ..addAll([
      for (final m in s.camera.screen)
        ScriptLine(
          cb.form(m.kind.key),
          values: {
            'target': m.target,
            'at': m.at,
            'for': m.length,
            if (m.fit != ScreenFit.fill) 'to': m.fit.key,
            if (m.ease != DocEase.cinematic) 'ease': m.ease.key,
          },
        ),
      for (final d in s.camera.dolly)
        ScriptLine(
          cb.form('dolly'),
          values: {
            'fov': d.fov,
            'at': d.at,
            'for': d.length,
            if (d.ease != DocEase.cinematic) 'ease': d.ease.key,
          },
        ),
      for (final f in s.camera.follow)
        ScriptLine(
          cb.form('follow'),
          values: {'part': f.part, 'at': f.at, 'until': ?f.until},
        ),
      for (final f in s.camera.focus)
        ScriptLine(
          cb.form(f.on == null ? 'focus-off' : 'focus-on'),
          values: {
            'on': ?f.on,
            'at': f.at,
            if (!_same(f.length, FocusMove.defaultLength)) 'for': f.length,
            if (f.on != null && !_same(f.blur, FocusMove.defaultBlur))
              'blur': f.blur,
            if (f.ease != DocEase.cinematic) 'ease': f.ease.key,
          },
        ),
    ]);
  scene.children.add(camera);
  for (var i = 0; i < s.texts.length; i++) {
    scene.children.add(textToLine(s.texts[i], i));
  }
  var part = 0;
  for (var k = 0; k < s.phones.length; k++) {
    final p = s.phones[k];
    final parts = s.partsOf(p.id);
    scene.children.add(_phone(p, k, parts, part));
    part += parts.length;
  }
  scene.children.addAll(soundLines(sb, s.sound));
  final e = export == null ? null : exportLine(sb, export);
  if (e != null) scene.children.add(e);
  scene.children.addAll(noteLines(sb, s.notes));
  return scene;
}

// ── Sound, export and notes ────────────────────────────────────────────

/// [s] as lines of [b] (a film's or a scene's block): its music, its cues,
/// then its voice-over.
List<ScriptLine> soundLines(BlockSchema b, DocSound s) {
  final mb = ReelSchema.block('music'), vb = ReelSchema.block('voice');
  return [
    for (final m in s.music)
      ScriptLine(
        b.form('music'),
        values: {
          'file': m.file,
          if (!_same(m.from, 0)) 'from': m.from,
          if (m.to.isFinite) 'to': m.to,
        },
        children: [
          if (!_same(m.trimIn, 0) || m.trimOut != null)
            ScriptLine(
              mb.form('trim'),
              values: {'in': m.trimIn, 'out': ?m.trimOut},
            ),
          if (!_same(m.gain, MusicClip.defaultGain))
            ScriptLine(mb.form('gain'), values: {'gain': m.gain}),
          if (!_same(m.fadeIn, MusicClip.defaultFadeIn))
            ScriptLine(mb.form('fade-in'), values: {'fade-in': m.fadeIn}),
          if (!_same(m.fadeOut, MusicClip.defaultFadeOut))
            ScriptLine(mb.form('fade-out'), values: {'fade-out': m.fadeOut}),
          if (!m.duck) ScriptLine(mb.form('duck'), values: {'duck': 'off'}),
        ],
      ),
    for (final c in s.cues)
      ScriptLine(
        b.form(c.file != null ? 'cue' : 'cue-sound'),
        values: {
          if (c.file != null) 'file': c.file else 'sound': c.sound,
          'at': c.at,
          if (!_same(c.gain, 0)) 'gain': c.gain,
          'auto': ?c.origin,
        },
      ),
    for (final v in s.voice)
      ScriptLine(
        b.form('voice'),
        values: {'text': v.text, 'at': v.at},
        children: [
          if (v.voice != VoiceClip.defaultVoice)
            ScriptLine(vb.form('by'), values: {'voice': v.voice}),
          if (v.take != null)
            ScriptLine(vb.form('take'), values: {'take': v.take}),
          if (!_same(v.gain, 0))
            ScriptLine(vb.form('gain'), values: {'gain': v.gain}),
          if (!v.captions)
            ScriptLine(vb.form('captions'), values: {'captions': 'off'}),
        ],
      ),
  ];
}

/// The sound [owner]'s lines hold (a film's or a scene's).
DocSound readSound(ScriptLine owner) => DocSound(
  music: [
    for (final l in owner.childrenOf('music'))
      () {
        final trim = l.child('trim');
        return MusicClip(
          l.str('file'),
          from: l.has('from') ? l.dbl('from') : 0,
          to: l.has('to') ? l.dbl('to') : double.infinity,
          trimIn: trim?.dbl('in') ?? 0,
          trimOut: trim != null && trim.has('out') ? trim.dbl('out') : null,
          gain: l.child('gain')?.dbl('gain') ?? MusicClip.defaultGain,
          fadeIn: l.child('fade-in')?.dbl('fade-in') ?? MusicClip.defaultFadeIn,
          fadeOut:
              l.child('fade-out')?.dbl('fade-out') ?? MusicClip.defaultFadeOut,
          duck: l.child('duck')?.str('duck') != 'off',
        );
      }(),
  ],
  cues: [
    for (final l in owner.children)
      if (l.form.id == 'cue' || l.form.id == 'cue-sound')
        CueClip(
          file: l.values['file'] as String?,
          sound: l.values['sound'] as String?,
          at: l.dbl('at'),
          gain: l.has('gain') ? l.dbl('gain') : 0,
          origin: l.values['auto'] as String?,
        ),
  ],
  voice: [
    for (final l in owner.childrenOf('voice'))
      VoiceClip(
        l.str('text'),
        at: l.dbl('at'),
        voice: l.child('by')?.str('voice') ?? VoiceClip.defaultVoice,
        take: l.child('take')?.str('take'),
        gain: l.child('gain')?.dbl('gain') ?? 0,
        captions: l.child('captions')?.str('captions') != 'off',
      ),
  ],
);

/// [e] as an `export` line of [b], or null when it is all defaults.
ScriptLine? exportLine(BlockSchema b, ExportDoc e) {
  if (e.isEmpty) return null;
  final xb = ReelSchema.block('export'), fb = ReelSchema.block('format');
  return ScriptLine(
    b.form('export'),
    children: [
      if (e.quality != ExportQuality.full)
        ScriptLine(xb.form('quality'), values: {'quality': e.quality.word}),
      if (e.fps != null) ScriptLine(xb.form('fps'), values: {'fps': e.fps}),
      if (e.motionBlur case final m?)
        ScriptLine(
          xb.form('motion-blur'),
          values: {
            if (m.shutter != 180) 'shutter': m.shutter,
            if (m.samples != 8) 'samples': m.samples,
          },
        ),
      for (final f in e.formats)
        ScriptLine(
          xb.form('format'),
          values: {'aspect': f.aspect.word, 'size': ?f.size},
          children: [
            for (final n in f.nudges)
              ScriptLine(
                fb.form('scene'),
                values: {
                  'scene': n.scene,
                  if (!_same(n.x, 0)) 'x': n.x,
                  if (!_same(n.y, 0)) 'y': n.y,
                  if (!_same(n.scale, 1)) 'scale': n.scale,
                },
              ),
          ],
        ),
      for (final o in e.outputs)
        switch (o.kind) {
          OutputKind.film => ScriptLine(xb.form('output-film')),
          OutputKind.clips => ScriptLine(
            xb.form('output-clips'),
            values: {
              if (!_same(o.handles, ExportOutput.defaultHandles))
                'handles': o.handles,
            },
          ),
          OutputKind.alpha => ScriptLine(
            xb.form('output-alpha'),
            values: {'codec': o.codec.word},
          ),
          OutputKind.layers => ScriptLine(
            xb.form('output-layers'),
            values: {
              'layers': [for (final l in o.layers) l.word],
              if (o.codec != AlphaCodec.prores) 'as': o.codec.word,
              'scene': ?o.scene,
            },
          ),
        },
    ],
  );
}

/// The export an `export` line holds; the defaults for none.
ExportDoc readExport(ScriptLine? l) {
  if (l == null) return ExportDoc();
  final fps = l.child('fps')?.values['fps'] as int?;
  return ExportDoc(
    quality: ExportQuality.parse(l.child('quality')?.str('quality')),
    fps: fps,
    motionBlur: switch (l.child('motion-blur')) {
      null => null,
      final m => MotionBlur(
        shutter: (m.values['shutter'] as double?) ?? 180,
        samples: (m.values['samples'] as int?) ?? 8,
      ),
    },
    formats: [
      for (final f in l.childrenOf('format'))
        ExportFormat(
          ExportAspect.tryParse(f.str('aspect'))!,
          size: f.values['size'] as (int, int)?,
          nudges: [
            for (final n in f.childrenOf('scene'))
              FrameNudge(
                n.str('scene'),
                x: n.has('x') ? n.dbl('x') : 0,
                y: n.has('y') ? n.dbl('y') : 0,
                scale: n.has('scale') ? n.dbl('scale') : 1,
              ),
          ],
        ),
    ],
    outputs: [
      for (final o in l.children)
        ?switch (o.form.id) {
          'output-film' => ExportOutput.film(),
          'output-clips' => ExportOutput.clips(
            handles: o.has('handles')
                ? o.dbl('handles')
                : ExportOutput.defaultHandles,
          ),
          'output-alpha' => ExportOutput.alpha(
            AlphaCodec.tryParse(o.str('codec'))!,
          ),
          'output-layers' => ExportOutput.layers(
            [
              for (final w in o.values['layers']! as List<String>)
                ExportLayer.tryParse(w)!,
            ],
            codec:
                AlphaCodec.tryParse(o.values['as'] as String?) ??
                AlphaCodec.prores,
            scene: o.values['scene'] as String?,
          ),
          _ => null,
        },
    ],
  );
}

/// [notes] as `note` lines of [b] (a film's or a scene's block).
List<ScriptLine> noteLines(BlockSchema b, List<NotePin> notes) {
  final nb = ReelSchema.block('note');
  return [
    for (var i = 0; i < notes.length; i++)
      () {
        final n = notes[i];
        final a = n.anchor;
        return ScriptLine(
          b.form('note'),
          values: {'text': n.text, if (n.author.isNotEmpty) 'by': n.author},
          children: [
            if (n.id != 'note-$i')
              ScriptLine(nb.form('id'), values: {'id': n.id}),
            if (a != null)
              switch (a.kind) {
                AnchorKind.layer => ScriptLine(
                  nb.form('on'),
                  values: {'layer': a.layer, 'at': ?a.at},
                ),
                AnchorKind.region => ScriptLine(
                  nb.form('box'),
                  values: {
                    'x': a.box![0],
                    'y': a.box![1],
                    'w': a.box![2],
                    'h': a.box![3],
                    'at': a.at,
                  },
                ),
                AnchorKind.moment => ScriptLine(
                  nb.form('moment'),
                  values: {'at': a.at},
                ),
              },
            if (n.status != NoteStatus.open)
              ScriptLine(nb.form('status'), values: {'status': n.status.word}),
            if (n.change != null)
              ScriptLine(nb.form('change'), values: {'change': n.change}),
            for (final r in n.replies)
              ScriptLine(
                nb.form('reply'),
                values: {
                  'text': r.text,
                  if (r.author.isNotEmpty) 'by': r.author,
                  'change': ?r.change,
                },
              ),
          ],
        );
      }(),
  ];
}

/// The notes [owner]'s lines hold (a film's or a scene's).
List<NotePin> readNotes(ScriptLine owner) {
  final lines = owner.childrenOf('note').toList();
  return [
    for (var i = 0; i < lines.length; i++)
      () {
        final l = lines[i];
        final on = l.child('on'), box = l.child('box');
        final moment = l.child('moment');
        return NotePin(
          id: l.child('id')?.str('id') ?? 'note-$i',
          text: l.str('text'),
          author: l.values['by'] as String? ?? '',
          anchor: on != null
              ? NoteAnchor.layer(
                  on.str('layer'),
                  at: on.has('at') ? on.dbl('at') : null,
                )
              : box != null
              ? NoteAnchor.region([
                  for (final k in const ['x', 'y', 'w', 'h']) box.dbl(k),
                ], at: box.dbl('at'))
              : moment != null
              ? NoteAnchor.moment(moment.dbl('at'))
              : null,
          status: NoteStatus.parse(l.child('status')?.str('status')),
          change: l.child('change')?.str('change'),
          replies: [
            for (final r in l.childrenOf('reply'))
              NoteReply(
                r.str('text'),
                author: r.values['by'] as String? ?? '',
                change: r.values['change'] as String?,
              ),
          ],
        );
      }(),
  ];
}

/// [g] as a `ground` line of [b] (a scene's or the film's).
ScriptLine groundLine(BlockSchema b, Backdrop g, {Map<String, Object?>? more}) {
  if (g.image != null) {
    return ScriptLine(
      b.form('ground-image'),
      values: {'image': g.image, ...?more},
    );
  }
  final m = g.move;
  if (m == null) {
    return ScriptLine(
      b.form('ground'),
      values: {
        'colours': [for (final c in g.colours) _argb(c)],
        ...?more,
      },
    );
  }
  // A moving ground's gradient is one or two colours; with colours that
  // move after it, two (a single colour is written twice), so the line
  // reads back as it was.
  final gradient = g.colours.length > 2
      ? g.colours.sublist(0, 2)
      : g.colours.length == 1 && m.colours.isNotEmpty
      ? [g.colours.first, g.colours.first]
      : g.colours;
  return ScriptLine(
    b.form('ground-${m.pattern.key}'),
    values: {
      'colours': [
        for (final c in gradient) _argb(c),
        for (final c in m.colours) _argb(c),
      ],
      if (m.speed != 1) 'speed': m.speed,
      if (m.grain != 0) 'grain': m.grain,
      'beat': ?m.beat,
      if (m.seed != 7) 'seed': m.seed,
      'at': ?m.at,
      'for': ?m.length,
      ...?more,
    },
  );
}

/// Whether [l] is a ground line: `ground`, `ground image` or a moving
/// `ground <pattern>`.
bool isGroundLine(ScriptLine l) =>
    l.form.id == 'ground' || l.form.id.startsWith('ground-');

/// The ground a `ground`, `ground image` or `ground <pattern>` line holds.
Backdrop groundOf(ScriptLine l) {
  if (l.form.id == 'ground-image') {
    return Backdrop(const [], image: l.str('image'));
  }
  final all = [for (final c in l.values['colours']! as List<int>) Color(c)];
  final pattern = l.form.id.startsWith('ground-')
      ? GroundPattern.tryParse(l.form.id.substring('ground-'.length))
      : null;
  if (pattern == null) return Backdrop(all);
  // One or two colours are the gradient; past two, the rest move.
  final gradient = all.length > 2 ? all.sublist(0, 2) : all;
  return Backdrop(
    gradient,
    move: GroundMove(
      pattern,
      colours: all.length > 2 ? all.sublist(2) : const [],
      speed: l.has('speed') ? l.dbl('speed') : 1,
      grain: l.has('grain') ? l.dbl('grain') : 0,
      beat: l.has('beat') ? l.dbl('beat') : null,
      seed: l.values['seed'] as int? ?? 7,
      at: l.values['at'] as double?,
      length: l.values['for'] as double?,
    ),
  );
}

/// Words over the frame as a `text` line (with [title], a film's `title`
/// line, whose ids are `title-<n>`).
ScriptLine textToLine(TextLayer t, int i, {bool title = false}) {
  final b = ReelSchema.block('text');
  final scene = ReelSchema.block('scene');
  final figure = title ? null : t.figure;
  final l = ScriptLine(
    title
        ? ReelSchema.block('film').form('title')
        : figure != null
        ? scene.form(figure.key)
        : t.logo != null
        ? scene.form('logo')
        : scene.form('text'),
    values: switch (figure) {
      FigureKind.icon => {'icons': t.icons},
      FigureKind.clock => const {},
      FigureKind.curve => {'labels': t.text},
      FigureKind.ribbon => const {},
      null when t.logo != null && !title => {'logo': t.logo},
      null => {'text': t.text},
    },
  );
  final c = l.children;
  if (t.id != '${title ? 'title' : 'text'}-$i') {
    c.add(ScriptLine(b.form('id'), values: {'id': t.id}));
  }
  if (t.name != '“${t.text}”') {
    c.add(ScriptLine(b.form('name'), values: {'name': t.name}));
  }
  if (!_same(t.size, 44)) {
    c.add(ScriptLine(b.form('size'), values: {'size': t.size}));
  }
  if (t.weight != 800) {
    c.add(ScriptLine(b.form('weight'), values: {'weight': t.weight}));
  }
  if (t.font != TextLayer.headline) {
    c.add(ScriptLine(b.form('font'), values: {'font': t.font}));
  }
  if (_argb(t.color) != 0xFF111114) {
    c.add(ScriptLine(b.form('colour'), values: {'colour': _argb(t.color)}));
  }
  if (!_same(t.from, 0) || t.to.isFinite) {
    c.add(
      ScriptLine(
        b.form('shows'),
        values: {'from': t.from, if (t.to.isFinite) 'to': t.to},
      ),
    );
  }
  final w = t.words;
  if (w.reveal != WordReveal.none || w.revealAt != null || w.each != null) {
    c.add(
      ScriptLine(
        b.form('reveal'),
        values: {'reveal': w.reveal.key, 'at': ?w.revealAt, 'each': ?w.each},
      ),
    );
  }
  if (w.accent.isNotEmpty) {
    c.add(
      ScriptLine(
        b.form('accent'),
        values: {
          'accent': w.accent.first,
          if (w.accent.length > 1) 'to': w.accent[1],
        },
      ),
    );
  }
  if (w.emphasis != WordEmphasis.none || w.emphasisAt != null) {
    c.add(
      ScriptLine(
        b.form('emphasis'),
        values: {'emphasis': w.emphasis.key, 'at': ?w.emphasisAt},
      ),
    );
  }
  if (!_same(w.swapEach, 1.2) || w.swapAt != null || w.swapOnce) {
    c.add(
      ScriptLine(
        b.form('swap'),
        values: {
          'each': w.swapEach,
          'at': ?w.swapAt,
          if (w.swapOnce) 'then': 'stay',
        },
      ),
    );
  }
  if (w.stretch case final st?) {
    c.add(
      ScriptLine(
        b.form('stretch'),
        values: {
          'letter': st.letter,
          'to': st.to,
          'at': ?st.at,
          if (!_same(st.length, StretchLook.defaultLength)) 'for': st.length,
        },
      ),
    );
  }
  if (t.behind) c.add(ScriptLine(b.form('behind')));
  if (t.appear != LogoAppear.none || t.appearAt != null) {
    c.add(
      ScriptLine(
        b.form('appear'),
        values: {
          'appear': t.appear.key,
          'from': ?t.appearFrom,
          'at': ?t.appearAt,
        },
      ),
    );
  }
  if (!_same(t.push, 0)) {
    c.add(ScriptLine(b.form('push'), values: {'push': t.push}));
  }
  if (t.callout case final co?) {
    c.add(
      ScriptLine(
        b.form('callout'),
        values: {
          'target': co.target,
          'at': co.at,
          if (!_same(co.length, TargetClip.defaultLength)) 'for': co.length,
        },
      ),
    );
  }
  if (t.working case final p?) {
    c.add(ScriptLine(b.form('working'), values: {'at': p.at, 'for': p.length}));
  }
  if (t.light case final p?) {
    c.add(ScriptLine(b.form('light'), values: {'at': p.at, 'each': p.each}));
  }
  if (t.run case final p?) {
    c.add(
      ScriptLine(
        b.form('run'),
        values: {
          'at': p.at,
          'for': p.length,
          if (!_same(p.turns, FigurePlay.defaultTurns)) 'turns': p.turns,
        },
      ),
    );
  }
  if (t.draw case final p?) {
    c.add(ScriptLine(b.form('draw'), values: {'at': p.at, 'for': p.length}));
  }
  for (final (line, clip) in [('into', t.into), ('dock', t.dock)]) {
    if (clip == null) continue;
    c.add(ScriptLine(b.form(line), values: _toward(clip)));
  }
  if (!t.visible) c.add(ScriptLine(b.form('hidden')));
  c
    ..addAll(_keyLines(b, t.tracks, Prop.layer))
    ..addAll(_presets(b, t.presets))
    ..addAll(_actions(b, t.actions));
  return l;
}

/// The id a scene's [k]th phone has when the script names none.
String phoneIdAt(int k) => k == 0 ? 'phone' : 'phone-$k';

ScriptLine _phone(PhoneLayer p, int k, List<PartLayer> parts, int first) {
  final b = ReelSchema.block('phone');
  final l = ScriptLine(
    ReelSchema.block('scene').form('phone'),
    values: {'screen': p.screen},
  );
  final c = l.children;
  if (p.id != phoneIdAt(k)) {
    c.add(ScriptLine(b.form('id'), values: {'id': p.id}));
  }
  if (p.name != p.screen) {
    c.add(ScriptLine(b.form('name'), values: {'name': p.name}));
  }
  if (!p.visible) c.add(ScriptLine(b.form('hidden')));
  if (p.focus != ScreenFocus.unchanged) {
    c.add(ScriptLine(b.form('focus'), values: {'focus': p.focus.key}));
  }
  if (!p.framed) c.add(ScriptLine(b.form('frame'), values: {'frame': 'none'}));
  if (p.wipeIn case final w?) {
    c.add(
      ScriptLine(
        b.form('wipe-in'),
        values: {
          if (w.fromRight) 'from': 'right',
          'at': w.at,
          if (!_same(w.length, 1.2)) 'for': w.length,
        },
      ),
    );
  }
  if (p.wireframe case final w?) {
    c.add(
      ScriptLine(
        b.form('wireframe'),
        values: {
          'at': w.at,
          if (!_same(w.length, WireClip.defaultLength)) 'for': w.length,
          'until': ?w.until,
        },
      ),
    );
  }
  for (final g in p.groups) {
    c.add(
      ScriptLine(
        b.form(g.kind.key),
        values: {
          'at': g.at,
          if (!_same(g.length, GroupMove.defaultLength(g.kind)))
            'for': g.length,
          if (g.amount != 0) g.kind.amountWord: g.amount,
        },
      ),
    );
  }
  if (p.touches != TouchStyle.press ||
      p.touchColour != null ||
      p.touchLabel != null) {
    c.add(
      ScriptLine(
        b.form('touches'),
        values: {
          'touches': p.touches.key,
          if (p.touchColour != null) 'colour': _argb(p.touchColour!),
          'label': ?p.touchLabel,
        },
      ),
    );
  }
  c
    ..addAll(_keyLines(b, p.tracks, Prop.layer))
    ..addAll(_presets(b, p.presets))
    ..addAll(_actions(b, p.actions));
  for (var i = 0; i < parts.length; i++) {
    c.add(_part(parts[i], first + i));
  }
  return l;
}

ScriptLine _part(PartLayer p, int i) {
  final b = ReelSchema.block('part');
  final l = ScriptLine(
    ReelSchema.block('phone').form('part'),
    values: {'type': p.type, if (p.index != 0) 'match': p.index + 1},
  );
  final c = l.children;
  if (p.id != 'part-$i') c.add(ScriptLine(b.form('id'), values: {'id': p.id}));
  if (p.name != p.type) {
    c.add(ScriptLine(b.form('name'), values: {'name': p.name}));
  }
  if (p.partKind != null) {
    c.add(ScriptLine(b.form('kind'), values: {'kind': p.partKind!.key}));
  }
  if (p.morph != null) {
    c.add(ScriptLine(b.form('morph'), values: {'morph': p.morph}));
  }
  if (!p.visible) c.add(ScriptLine(b.form('hidden')));
  if (!_same(p.lift, 0)) {
    c.add(ScriptLine(b.form('lift'), values: {'lift': p.lift}));
  }
  final becomes = p.becomes;
  if (becomes != null) {
    c.add(
      ScriptLine(
        b.form('becomes'),
        values: {
          'into': becomes.into,
          'at': becomes.at,
          if (!_same(becomes.length, BecomeClip.defaultLength))
            'for': becomes.length,
          if (becomes.style != BecomeStyle.morph) 'as': becomes.style.key,
        },
      ),
    );
  }
  final copies = p.copies;
  if (copies != null) {
    c.add(
      ScriptLine(
        b.form('copies'),
        values: {
          'count': copies.count,
          'at': copies.at,
          if (!_same(copies.length, CopiesClip.defaultLength))
            'for': copies.length,
          if (copies.seed != 7) 'seed': copies.seed,
        },
      ),
    );
  }
  final alone = p.alone;
  if (alone != null) {
    c.add(
      ScriptLine(
        b.form('alone'),
        values: {
          'at': alone.at,
          if (!_same(alone.length, AloneClip.defaultLength))
            'for': alone.length,
          'until': ?alone.until,
          if (alone.centre) 'place': 'centre',
        },
      ),
    );
  }
  if (p.stepIn case final st?) {
    c.add(
      ScriptLine(
        b.form('step-in'),
        values: {
          if (st.side != StepSide.top) 'from': st.side.key,
          'at': st.at,
          if (!_same(st.length, StepIn.defaultLength)) 'for': st.length,
          'until': ?st.until,
        },
      ),
    );
  }
  for (final (line, clip) in [
    ('converge', p.converge),
    ('flows-into', p.flowsInto),
    ('flows-out', p.flowsOut),
  ]) {
    if (clip == null) continue;
    c.add(ScriptLine(b.form(line), values: _toward(clip)));
  }
  if (p.label case final lb?) {
    c.add(
      ScriptLine(
        b.form('label'),
        values: {
          'text': lb.text,
          'at': lb.at,
          if (lb.place.isNotEmpty) 'place': lb.place,
        },
      ),
    );
  }
  if (p.leave != null) {
    c.add(ScriptLine(b.form('leave'), values: {'leave': p.leave!.word}));
  }
  if (!_same(p.shadow, 0.18)) {
    c.add(ScriptLine(b.form('shadow'), values: {'shadow': p.shadow}));
  }
  final g = p.ghost;
  if (!_same(g.opacity, GhostLook.defaultOpacity) ||
      !_same(g.blur, GhostLook.defaultBlur) ||
      !_same(g.saturation, GhostLook.defaultSaturation) ||
      g.patch != null) {
    c.add(
      ScriptLine(
        b.form('ghost'),
        values: {
          'opacity': g.opacity,
          if (!_same(g.blur, GhostLook.defaultBlur)) 'blur': g.blur,
          if (!_same(g.saturation, GhostLook.defaultSaturation))
            'saturation': g.saturation,
          if (g.patch != null) 'patch': _argb(g.patch!),
        },
      ),
    );
  }
  // The path's keys and the keys of its looks, in time order, a path key
  // first where both fall at once.
  final at = b.form('at');
  final path = [
    for (final k in p.path)
      ScriptLine(
        at,
        values: {
          't': k.t,
          'move': _vec(k.at),
          if (k.handle != null) 'bend': _vec(k.handle!),
          if (k.inHandle != null) 'in': _vec(k.inHandle!),
          if (k.outHandle != null) 'out': _vec(k.outHandle!),
          if (k.ease != null) 'ease': k.ease!.key,
        },
      ),
  ];
  final looks = _keyLines(b, p.tracks, ReelSchema.partProps);
  var a = 0, k = 0;
  while (a < path.length || k < looks.length) {
    if (k >= looks.length ||
        (a < path.length && path[a].dbl('t') <= looks[k].dbl('t'))) {
      c.add(path[a++]);
    } else {
      c.add(looks[k++]);
    }
  }
  c
    ..addAll(_presets(b, p.presets))
    ..addAll(_actions(b, p.actions));
  return l;
}

List<double> _vec(vm.Vector3 v) => [v.x, v.y, v.z];

/// A move toward another layer as a line's values: its target, when, and
/// how long when that is not the 0.8 s such moves take.
Map<String, Object?> _toward(TargetClip c) => {
  'target': c.target,
  'at': c.at,
  if (!_same(c.length, TargetClip.moveLength)) 'for': c.length,
};

/// A move toward another layer, read from line [l] (null when there is
/// none).
TargetClip? _readToward(ScriptLine? l) => l == null
    ? null
    : TargetClip(
        target: l.str('target'),
        at: l.dbl('at'),
        length: (l.values['for'] as double?) ?? TargetClip.moveLength,
      );

/// One `at` line per time and ease, holding every property keyed then, in
/// time order (as the JSON form groups them).
List<ScriptLine> _keyLines(
  BlockSchema b,
  Map<Prop, PropTrack> tracks,
  List<Prop> props,
) {
  final groups = <(double, DocEase), Map<String, Object?>>{};
  for (final p in props) {
    final tr = tracks[p];
    if (tr == null) continue;
    for (final k in tr.keys) {
      final g = groups.putIfAbsent((k.t, k.ease), () => {'t': k.t});
      g[p.key] = p.isColor ? (k.value.round() & 0xFFFFFFFF) : k.value;
    }
  }
  final order = groups.entries.toList();
  // Stable: equal times keep the order they were met in.
  final indexed = [for (var i = 0; i < order.length; i++) (i, order[i])]
    ..sort((x, y) {
      final c = x.$2.key.$1.compareTo(y.$2.key.$1);
      return c != 0 ? c : x.$1.compareTo(y.$1);
    });
  return [
    for (final (_, e) in indexed)
      ScriptLine(
        b.form('at'),
        values: {
          ...e.value,
          if (e.key.$2 != DocEase.smooth) 'ease': e.key.$2.key,
        },
      ),
  ];
}

List<ScriptLine> _presets(BlockSchema b, List<PresetUse> presets) => [
  for (final p in presets) _preset(b, p),
];

ScriptLine _preset(BlockSchema b, PresetUse p) {
  final def = Presets.named(p.name);
  final l = def != null
      ? ScriptLine(
          b.form('preset:${def.name.toLowerCase()}'),
          values: {'at': p.at, 'for': p.length},
        )
      : ScriptLine(
          b.form('preset'),
          values: {'name': p.name, 'at': p.at, 'for': p.length},
        );
  if (def == null || !p.isStock) {
    final pb = ReelSchema.block('preset');
    final keys = _keyLines(pb, {
      for (final e in p.keys.entries) e.key: PropTrack(e.key, e.value),
    }, Prop.layer);
    l.children.addAll(keys.isEmpty ? [ScriptLine(pb.form('none'))] : keys);
  }
  return l;
}

List<ScriptLine> _actions(BlockSchema b, List<ActionClip> actions) => [
  for (final a in actions)
    ScriptLine(
      b.form(a.kind.key),
      values: switch (a.kind) {
        ActionKind.type => {
          'text': a.text,
          if (a.cue != 'speech') 'into': a.cue,
          if (a.target.isNotEmpty) 'on': a.target,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.clip => {
          'text': a.text,
          'at': a.at,
          'for': a.length,
          'from': ?a.from,
          if (a.by != 0 && a.by != 1) 'speed': a.by,
          if (a.style == 'frame') 'as': 'frame',
        },
        ActionKind.tap ||
        ActionKind.touch ||
        ActionKind.scan ||
        ActionKind.check ||
        ActionKind.pulse ||
        ActionKind.orbit ||
        ActionKind.burst ||
        ActionKind.hover ||
        ActionKind.glow => {
          if (a.target.isNotEmpty) 'target': a.target,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.wave || ActionKind.timer => {
          if (a.target.isNotEmpty) 'target': a.target,
          if (a.style.isNotEmpty) 'place': a.style,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.drag => {
          if (a.target.isNotEmpty) 'target': a.target,
          if (a.right != 0) 'right': a.right,
          if (a.by != 0) 'down': a.by,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.point => {
          if (a.target.isNotEmpty) 'target': a.target,
          if (a.style.isNotEmpty) 'as': a.style,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.count || ActionKind.badge => {
          if (a.target.isNotEmpty) 'target': a.target,
          'to': a.to ?? 0,
          'from': ?a.from,
          if (a.format.isNotEmpty) 'as': a.format,
          'on': ?a.colour,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.pill || ActionKind.tip => {
          'text': a.text,
          if (a.target.isNotEmpty) 'on': a.target,
          if (a.style.isNotEmpty) 'place': a.style,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.mark || ActionKind.select || ActionKind.redact => {
          'text': a.text,
          if (a.target.isNotEmpty) 'on': a.target,
          'at': a.at,
          'for': a.length,
        },
        ActionKind.scroll => {
          if (a.target.isNotEmpty) 'target': a.target,
          'by': a.by,
          'at': a.at,
          'for': a.length,
        },
      },
    ),
];

// ── Reading ────────────────────────────────────────────────────────────

/// The scene [source] describes; throws a [ScriptException] when it
/// cannot be read, and a [FormatException] for a film's script (read it
/// with FilmDoc.fromScript).
SceneDoc sceneFromScript(String source, {String? file}) {
  final doc = parseScript(source);
  if (!doc.ok || doc.root == null) throw ScriptException(doc, file: file);
  if (doc.root!.form.id == 'film') {
    throw FormatException(
      '${file ?? 'The script'} is a film of scenes: open it as a film.',
    );
  }
  return sceneFromLines(doc.root!);
}

/// The scene the script's [scene] line holds (read without problems). In a
/// film, [size] and [fps] are the film's.
SceneDoc sceneFromLines(ScriptLine scene, {(int, int)? size, int? fps}) {
  final sized = size ?? scene.child('size')?.values['size'] as (int, int)?;
  final groundLine = scene.children.where(isGroundLine).firstOrNull;
  final camera = scene.child('camera');
  final phoneLines = scene.childrenOf('phone').toList();
  final texts = scene.children
      .where((c) => ReelSchema.overFrame.contains(c.form.id))
      .toList();
  final phones = <PhoneLayer>[];
  final parts = <PartLayer>[];
  for (var k = 0; k < phoneLines.length; k++) {
    final l = phoneLines[k];
    final p = PhoneLayer(
      screen: l.str('screen'),
      id: l.child('id')?.str('id') ?? phoneIdAt(k),
      name: l.child('name')?.str('name'),
      focus: ScreenFocus.parse(l.child('focus')?.str('focus')),
      touches: TouchStyle.parse(
        l.child('touches')?.values['touches'] as String?,
      ),
      touchColour: l.child('touches')?.values['colour'] == null
          ? null
          : Color(l.child('touches')!.values['colour']! as int),
      touchLabel: l.child('touches')?.values['label'] as String?,
      wireframe: switch (l.child('wireframe')) {
        null => null,
        final w => WireClip(
          at: w.dbl('at'),
          length: (w.values['for'] as double?) ?? WireClip.defaultLength,
          until: w.values['until'] as double?,
        ),
      },
      framed: l.child('frame')?.str('frame') != 'none',
      wipeIn: switch (l.child('wipe-in')) {
        null => null,
        final w => WipeIn(
          at: w.dbl('at'),
          length: (w.values['for'] as double?) ?? 1.2,
          fromRight: w.values['from'] == 'right',
        ),
      },
      groups: [
        for (final g in l.children)
          if (GroupKind.values.any((k) => k.key == g.form.id))
            () {
              final kind = GroupKind.parse(g.form.id);
              return GroupMove(
                kind: kind,
                at: g.dbl('at'),
                length:
                    (g.values['for'] as double?) ??
                    GroupMove.defaultLength(kind),
                amount: g.values[kind.amountWord] as double?,
              );
            }(),
      ]..sort((a, b) => a.at.compareTo(b.at)),
      visible: l.child('hidden') == null,
      tracks: _readKeys(l, Prop.layer),
      presets: _readPresets(l),
      actions: _readActions(l),
    );
    phones.add(p);
    for (final pl in l.childrenOf('part')) {
      parts.add(_readPart(pl, parts.length, p.id));
    }
  }
  return SceneDoc(
    name: scene.str('name'),
    width: sized?.$1 ?? 1080,
    height: sized?.$2 ?? 1920,
    fps: fps ?? scene.child('fps')?.values['fps'] as int? ?? 30,
    duration: scene.dbl('length'),
    ground: groundLine == null ? null : groundOf(groundLine),
    camera: CameraLayer(
      tracks: camera == null ? null : _readKeys(camera, Prop.camera),
      screen: [
        for (final m in camera?.children ?? const <ScriptLine>[])
          if (m.form.id == 'into' || m.form.id == 'out')
            ScreenMove(
              kind: ScreenMoveKind.parse(m.form.id),
              target: m.values['target'] as String? ?? ScreenMove.screen,
              at: m.dbl('at'),
              length: m.dbl('for'),
              fit: ScreenFit.parse(m.values['to'] as String?),
              ease: DocEase.parse(
                m.values['ease'] as String?,
                DocEase.cinematic,
              ),
            ),
      ]..sort((a, b) => a.at.compareTo(b.at)),
      dolly: [
        for (final m in camera?.childrenOf('dolly') ?? const <ScriptLine>[])
          DollyMove(
            fov: m.dbl('fov'),
            at: m.dbl('at'),
            length: m.dbl('for'),
            ease: DocEase.parse(m.values['ease'] as String?, DocEase.cinematic),
          ),
      ]..sort((a, b) => a.at.compareTo(b.at)),
      follow: [
        for (final m in camera?.childrenOf('follow') ?? const <ScriptLine>[])
          FollowMove(
            part: m.str('part'),
            at: m.dbl('at'),
            until: m.values['until'] as double?,
          ),
      ]..sort((a, b) => a.at.compareTo(b.at)),
      focus: [
        for (final m in camera?.children ?? const <ScriptLine>[])
          if (m.form.id == 'focus-on' || m.form.id == 'focus-off')
            FocusMove(
              on: m.values['on'] as String?,
              at: m.dbl('at'),
              length: (m.values['for'] as double?) ?? FocusMove.defaultLength,
              blur: (m.values['blur'] as double?) ?? FocusMove.defaultBlur,
              ease: DocEase.parse(
                m.values['ease'] as String?,
                DocEase.cinematic,
              ),
            ),
      ]..sort((a, b) => a.at.compareTo(b.at)),
    ),
    phone: phones.first,
    morePhones: phones.skip(1).toList(),
    parts: parts,
    texts: [for (var i = 0; i < texts.length; i++) readTextLine(texts[i], i)],
    sound: readSound(scene),
    notes: readNotes(scene),
  );
}

Map<Prop, PropTrack> _readKeys(ScriptLine owner, List<Prop> props) {
  final tracks = <Prop, PropTrack>{};
  for (final k in owner.childrenOf('at')) {
    if (k.has('move')) continue;
    final t = k.dbl('t');
    final ease = DocEase.parse(k.values['ease'] as String?);
    for (final p in props) {
      final v = k.values[p.key];
      if (v == null) continue;
      tracks
          .putIfAbsent(p, () => PropTrack(p))
          .keys
          .add(DocKey(t, (v as num).toDouble(), ease: ease));
    }
  }
  for (final tr in tracks.values) {
    tr.sort();
  }
  return tracks;
}

List<PresetUse> _readPresets(ScriptLine owner) => [
  for (final l in owner.children)
    if (l.form.opens == 'preset')
      () {
        final def = l.form.preset;
        final keys = l.children.isEmpty
            ? def?.copyKeys() ?? <Prop, List<DocKey>>{}
            : {
                for (final e in _readKeys(l, Prop.layer).entries)
                  e.key: e.value.keys,
              };
        return PresetUse(
          name: def?.name ?? l.str('name'),
          at: l.dbl('at'),
          length: l.dbl('for'),
          keys: keys,
        );
      }(),
];

List<ActionClip> _readActions(ScriptLine owner) => [
  for (final l in owner.children)
    if (ActionKind.values.any((k) => k.key == l.form.id))
      ActionClip(
        kind: ActionKind.parse(l.form.id),
        at: l.dbl('at'),
        length: l.dbl('for'),
        cue: l.values['into'] as String? ?? 'speech',
        text: l.values['text'] as String? ?? '',
        target:
            (l.values['on'] is String ? l.values['on'] : l.values['target'])
                as String? ??
            '',
        by:
            (l.values['by'] as double?) ??
            (l.values['down'] as double?) ??
            (l.values['speed'] as double?) ??
            0,
        right: (l.values['right'] as double?) ?? 0,
        style: switch (l.form.id) {
          'point' => l.values['as'] as String? ?? '',
          'pill' ||
          'tip' ||
          'wave' ||
          'timer' => l.values['place'] as String? ?? '',
          'clip' => l.values['as'] == 'frame' ? 'frame' : '',
          _ => '',
        },
        to: l.values['to'] as double?,
        from: l.values['from'] as double?,
        format: l.form.id == 'count' ? l.values['as'] as String? ?? '' : '',
        colour: l.values['on'] is int ? l.values['on'] as int : null,
      ),
];

PartLayer _readPart(ScriptLine l, int i, String phone) {
  final ghost = l.child('ghost');
  final leave = l.child('leave')?.str('leave');
  return PartLayer(
    id: l.child('id')?.str('id') ?? 'part-$i',
    type: l.str('type'),
    name: l.child('name')?.str('name'),
    phone: phone,
    morph: l.child('morph')?.str('morph'),
    becomes: switch (l.child('becomes')) {
      null => null,
      final b => BecomeClip(
        into: b.str('into'),
        at: b.dbl('at'),
        length: (b.values['for'] as double?) ?? BecomeClip.defaultLength,
        style: BecomeStyle.parse(b.values['as'] as String?),
      ),
    },
    copies: switch (l.child('copies')) {
      null => null,
      final c => CopiesClip(
        count: c.values['count'] as int? ?? 8,
        at: c.dbl('at'),
        length: (c.values['for'] as double?) ?? CopiesClip.defaultLength,
        seed: c.values['seed'] as int? ?? 7,
      ),
    },
    alone: switch (l.child('alone')) {
      null => null,
      final a => AloneClip(
        at: a.dbl('at'),
        length: (a.values['for'] as double?) ?? AloneClip.defaultLength,
        until: a.values['until'] as double?,
        centre: a.values['place'] == 'centre',
      ),
    },
    stepIn: switch (l.child('step-in')) {
      null => null,
      final st => StepIn(
        side: StepSide.parse(st.values['from'] as String?),
        at: st.dbl('at'),
        length: (st.values['for'] as double?) ?? StepIn.defaultLength,
        until: st.values['until'] as double?,
      ),
    },
    converge: _readToward(l.child('converge')),
    flowsInto: _readToward(l.child('flows-into')),
    flowsOut: _readToward(l.child('flows-out')),
    label: switch (l.child('label')) {
      null => null,
      final lb => PartLabel(
        text: lb.str('text'),
        at: lb.dbl('at'),
        place: lb.values['place'] as String? ?? '',
      ),
    },
    index: ((l.values['match'] as int?) ?? 1) - 1,
    partKind: PartKind.tryParse(l.child('kind')?.str('kind')),
    lift: l.child('lift')?.dbl('lift') ?? 0,
    leave: leave == null
        ? null
        : LeaveBehind.values.firstWhere((x) => x.word == leave),
    ghost: ghost == null
        ? null
        : GhostLook(
            opacity: ghost.dbl('opacity'),
            blur: (ghost.values['blur'] as double?) ?? GhostLook.defaultBlur,
            saturation:
                (ghost.values['saturation'] as double?) ??
                GhostLook.defaultSaturation,
            patch: ghost.has('patch')
                ? Color(ghost.values['patch']! as int)
                : null,
          ),
    shadow: l.child('shadow')?.dbl('shadow') ?? 0.18,
    path: [
      for (final k in l.childrenOf('at'))
        if (k.has('move'))
          PathKey(
            k.dbl('t'),
            _v(k.values['move'])!,
            handle: _v(k.values['bend']),
            inHandle: _v(k.values['in']),
            outHandle: _v(k.values['out']),
            ease: DocEase.tryParse(k.values['ease'] as String?),
          ),
    ],
    visible: l.child('hidden') == null,
    tracks: _readKeys(l, ReelSchema.partProps),
    presets: _readPresets(l),
    actions: _readActions(l),
  );
}

vm.Vector3? _v(Object? v) {
  if (v == null) return null;
  final l = v as List<double>;
  return vm.Vector3(l[0], l[1], l[2]);
}

/// The words a `text` line holds (with [title], a film's `title` line).
TextLayer readTextLine(ScriptLine l, int i, {bool title = false}) {
  final shows = l.child('shows');
  final colour = l.child('colour')?.values['colour'] as int?;
  final logo = l.form.id == 'logo' ? l.str('logo') : null;
  final figure = FigureKind.tryParse(l.form.id);
  final appear = l.child('appear');
  FigurePlay? play(String id) => switch (l.child(id)) {
    null => null,
    final x => FigurePlay(
      at: x.dbl('at'),
      length: (x.values['for'] as double?) ?? 1,
      each: (x.values['each'] as double?) ?? 0,
      turns: (x.values['turns'] as double?) ?? FigurePlay.defaultTurns,
    ),
  };
  return TextLayer(
    id: l.child('id')?.str('id') ?? '${title ? 'title' : 'text'}-$i',
    text: switch (figure) {
      FigureKind.icon => (l.values['icons'] as List<String>).join(' '),
      FigureKind.clock => 'clock',
      FigureKind.curve => l.str('labels'),
      FigureKind.ribbon => 'ribbon',
      null => logo ?? l.str('text'),
    },
    logo: logo,
    figure: figure,
    working: play('working'),
    light: play('light'),
    run: play('run'),
    draw: play('draw'),
    callout: switch (l.child('callout')) {
      null => null,
      final co => TargetClip(
        target: co.str('target'),
        at: co.dbl('at'),
        length: (co.values['for'] as double?) ?? TargetClip.defaultLength,
      ),
    },
    appear: LogoAppear.parse(appear?.values['appear'] as String?),
    appearAt: appear?.values['at'] as double?,
    appearFrom: appear?.values['from'] as String?,
    into: _readToward(l.child('into')),
    dock: _readToward(l.child('dock')),
    name: l.child('name')?.str('name'),
    size: l.child('size')?.dbl('size') ?? 44,
    weight: l.child('weight')?.values['weight'] as int? ?? 800,
    font: l.child('font')?.str('font') ?? TextLayer.headline,
    color: Color(colour ?? 0xFF111114),
    from: shows?.dbl('from') ?? 0,
    to: shows != null && shows.has('to') ? shows.dbl('to') : double.infinity,
    words: _readWords(l),
    behind: l.child('behind') != null,
    push: l.child('push')?.dbl('push') ?? 0,
    visible: l.child('hidden') == null,
    tracks: _readKeys(l, Prop.layer),
    presets: _readPresets(l),
    actions: _readActions(l),
  );
}

/// The words' motion a text line's block sets.
WordsLook _readWords(ScriptLine l) {
  final r = l.child('reveal'), a = l.child('accent');
  final e = l.child('emphasis'), s = l.child('swap');
  final st = l.child('stretch');
  double? time(ScriptLine? x, String k) =>
      x != null && x.has(k) ? x.dbl(k) : null;
  return WordsLook(
    reveal: WordReveal.parse(r?.values['reveal'] as String?),
    revealAt: time(r, 'at'),
    each: time(r, 'each'),
    accent: [
      if (a?.values['accent'] case final int c) c,
      if (a?.values['to'] case final int c) c,
    ],
    emphasis: WordEmphasis.parse(e?.values['emphasis'] as String?),
    emphasisAt: time(e, 'at'),
    swapEach: time(s, 'each') ?? 1.2,
    swapAt: time(s, 'at'),
    swapOnce: s?.values['then'] == 'stay',
    stretch: st == null
        ? null
        : StretchLook(
            letter: st.str('letter'),
            to: st.values['to'] as int? ?? 1,
            at: time(st, 'at'),
            length: time(st, 'for') ?? StretchLook.defaultLength,
          ),
  );
}

// ── Files ──────────────────────────────────────────────────────────────

/// Writes [s] to the script file [path], keeping the notes the file there
/// already has.
void saveSceneScript(SceneDoc s, String path) {
  final f = File(path);
  final fresh = sceneToScript(s);
  final text = f.existsSync()
      ? mergeNotes(f.readAsStringSync(), fresh).text
      : fresh;
  f.writeAsStringSync(text);
}

/// Imports the JSON scene file [json] (any format the editor reads) as the
/// script file [reel]: what `say_it.json` became `say_it.reel` with.
SceneDoc importSceneJson(String json, String reel) {
  final s = SceneDoc.load(json);
  File(reel).writeAsStringSync(sceneToScript(s));
  return s;
}
