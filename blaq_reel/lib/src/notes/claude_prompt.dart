// What Claude is told when a note asks for a change: who it is talking to
// and what it may do (a system prompt), the grammar of the `.reel` script
// (written from ReelSchema, so it is always the parser's own list of
// words), what the note says and what it is pinned to, the thread so far,
// and the script itself. Claude answers in one JSON shape: whether it
// changed anything, a one-line summary for the note's thread, and exact
// find-and-replace edits on the script. It is given no tools at all: it
// cannot read or write a file or run anything. The editor applies the
// edits, reads the result with the parser and keeps it only if it reads.
// Pure Dart.
import 'dart:convert';

import '../script/schema.dart';

/// The JSON Claude answers in (passed to `claude --json-schema`).
const answerSchema = {
  'type': 'object',
  'properties': {
    'changed': {
      'type': 'boolean',
      'description': 'Whether the edits change the scene.',
    },
    'summary': {
      'type': 'string',
      'description':
          'One plain sentence for the note\'s thread: what was changed, or '
          'politely why nothing was.',
    },
    'edits': {
      'type': 'array',
      'description':
          'Exact find-and-replace edits on the script, made in order. Empty '
          'when nothing changes.',
      'items': {
        'type': 'object',
        'properties': {
          'find': {
            'type': 'string',
            'description':
                'Text copied exactly from the script (indents and line '
                'breaks too), found there exactly once.',
          },
          'replace': {'type': 'string', 'description': 'What it becomes.'},
        },
        'required': ['find', 'replace'],
      },
    },
  },
  'required': ['changed', 'summary', 'edits'],
};

/// [answerSchema] as one line, for the command line.
String get answerSchemaJson => jsonEncode(answerSchema);

/// The system prompt: Claude's job, its limits, and how to answer.
const systemPrompt = '''
You edit motion-design scenes for BlaqReel, a Mac editor that makes promo videos from an app's real screens. A scene is a plain-words script (a `.reel` file): one thing per line, indented two spaces under what it belongs to.

Someone pinned a note to the scene, in the editor, while watching it. Make the smallest change to the script that does what the note asks, and nothing else: keep every other line as it is, keep the indents, use only the words in the grammar you are given, and keep values in their units (1.2s, 18°, 40%, #FFD97A). Times are seconds on the clock the note names.

Answer only in the JSON asked for:
- changed: true when your edits change the scene.
- summary: one short plain sentence for the note's thread, saying what you did ("Tinted the transcript card Butter from 4 s.") or, when you can't, politely why ("I couldn't: …").
- edits: exact find-and-replace edits. Each "find" is copied exactly from the script, including its leading spaces and line breaks, and is found there exactly once: include a line above or below when a line alone is not unique. To add lines, find the line they go after and replace it with itself plus the new lines.

If the note does not ask for a change the script can make (it makes no sense, asks for something the grammar has no words for, or asks about something not in the scene), answer changed false, no edits, and a polite one-sentence summary saying you couldn't and why. Never invent words that are not in the grammar.''';

/// What a note is pinned to, described for Claude.
class NoteBrief {
  /// A brief.
  const NoteBrief({
    required this.text,
    required this.author,
    required this.anchor,
    this.thread = const [],
    this.context = const [],
    this.focus = const [],
  });

  /// What the note says.
  final String text;

  /// Who wrote it.
  final String author;

  /// What it is pinned to, in a sentence: "the layer SayItTranscript
  /// (part-0, a card) of scene 2 “say-it”, at 6 s on that scene's clock".
  final String anchor;

  /// The thread so far, oldest first: `author: words`.
  final List<String> thread;

  /// What the editor knows about the anchor: one fact per line (what is
  /// under a box, a layer's values at the moment, what happens near it).
  final List<String> context;

  /// The script's lines about the anchor, verbatim.
  final List<String> focus;
}

/// The message Claude is sent for [brief] about [script] (the `.reel`
/// text as Claude may edit it).
String buildPrompt(NoteBrief brief, String script, {String? colours}) {
  final b = StringBuffer()
    ..writeln('# The note')
    ..writeln()
    ..writeln(
      '${brief.author.isEmpty ? 'Someone' : brief.author} wrote: '
      '"${brief.text}"',
    )
    ..writeln()
    ..writeln('It is pinned to ${brief.anchor}.');
  if (brief.context.isNotEmpty) {
    b
      ..writeln()
      ..writeln('What the editor sees there:');
    for (final c in brief.context) {
      b.writeln('- $c');
    }
  }
  if (brief.thread.isNotEmpty) {
    b
      ..writeln()
      ..writeln('The thread so far (oldest first):');
    for (final t in brief.thread) {
      b.writeln('- $t');
    }
    b.writeln('Answer the last message in it.');
  }
  if (brief.focus.isNotEmpty) {
    b
      ..writeln()
      ..writeln('The lines of the script about it:')
      ..writeln('```reel')
      ..writeln(brief.focus.join('\n'))
      ..writeln('```');
  }
  if (colours != null) {
    b
      ..writeln()
      ..writeln('# Colours by name')
      ..writeln()
      ..writeln(colours);
  }
  b
    ..writeln()
    ..writeln('# The script')
    ..writeln()
    ..writeln('```reel')
    ..write(script)
    ..writeln(script.endsWith('\n') ? '```' : '\n```')
    ..writeln()
    ..writeln('# The grammar')
    ..writeln()
    ..writeln(scriptPrimer)
    ..writeln()
    ..writeln(scriptReference());
  return b.toString();
}

/// How the script is written, in brief: the rules the list of lines does
/// not say.
const scriptPrimer = '''
- Indent two spaces per step in. A line starts with its words, then its own values, then any clauses in any order.
- Values: time `1.2s` (the s is required), angle `18°`, percent `110%` (a factor, 1.1), number `-40` (points; the frame is 540 points wide and 960 tall, its centre is 0 0 for words), colour `#FF6B00`, tint `#FF6B00 40%` (a colour and how strong it is), size `1080×1920`, match `#2` (the second widget of that type on the screen, in the screen's order; left out, the first), vector `0 -10 120` (x y z).
- A film holds scenes in order, each on its own clock from 0 s; a join line between two scenes (crossfade, push, zoom-through, cut) makes them overlap by its length. The film level (titles, ground) is on the film's clock.
- Keys: `at <time> …` keys every property it names at that time; between keys values travel by the key's ease (smooth when left out). One key alone holds its value all along. A layer with no key of a property keeps its default (no tint, 100% opacity, 100% scale).
- A part is a widget of the app's screen detached from the glass: `part <WidgetType> [#n]` under its phone. Its path keys are `at <time> move x y z` (x and y from its slot, z above the glass). Its look keys (turns, scale, opacity, tint, blur, corners) go on their own `at` lines, never on a line with `move`. Before `lift at` it sits on the glass; from then on it follows its path, and its slot shows what it leaves (`leave`). A part that is `hidden` is not drawn.
- `tint` washes a colour over the whole layer, words and all, at its strength: 100% is a flat fill of that colour that hides any words on it, 50% half way. To recolour something with words on it, about 60–75% keeps them readable.
- To drop something from the screen, detach it as a part (`part <WidgetType> #n` with its `kind`), `leave gap` (its spot is left empty from `lift at`, 0s when left out) and key its copy away with `at <time> opacity 0%`. Do not use `hidden` for that: a hidden part is not drawn at all, so its spot keeps showing the widget.
- `type`, `tap` and `scroll` act on the app at a time, for a length.
- Defaults are left out: shadow 18%, lift at 0s, size 44 and weight 800 for words, a key's ease smooth.
- To hold a moment longer, push everything after it later by the same amount (keys, presets, clips, `shows` times) and lengthen the scene by that much.
- Lines starting with `//` are remarks nothing reads; keep them.''';

/// The grammar, block by block: every line each block may hold, with its
/// values and clauses and what it does, from [ReelSchema].
String scriptReference() {
  final b = StringBuffer();
  for (final block in ReelSchema.blocks.values) {
    if (block.id == 'note') continue;
    b.writeln(
      '## Under `${block.id == 'root' ? 'the file' : block.id}` '
      '(${block.about})',
    );
    for (final f in block.forms) {
      // Notes are the editor's, never Claude's to write.
      if (f.id == 'note') continue;
      final parts = [
        f.label,
        for (final s in f.args) _slot(s),
        for (final c in f.clauses)
          c.required
              ? '${c.label} ${_slot(c.slot)}'
              : '[${c.label} ${_slot(c.slot)}]',
      ];
      final notes = [
        if (f.about.isNotEmpty) f.about,
        if (f.once) 'once',
        if (f.opens != null) 'its lines are a `${f.opens}` block',
      ];
      b.writeln('- `${parts.join(' ')}`: ${notes.join('; ')}');
      final choices = [
        for (final s in f.args)
          if (s.kind == SlotKind.choice) s,
        for (final c in f.clauses)
          if (c.slot.kind == SlotKind.choice && c.id != 'ease') c.slot,
      ];
      for (final s in choices) {
        b.writeln(
          '  - ${s.id}: ${[for (final c in s.choices) '${c.word} (${c.about})'].join(', ')}',
        );
      }
    }
    b.writeln();
  }
  final ease = ReelSchema.easeSlot;
  b.writeln(
    'Eases: ${[for (final c in ease.choices) '${c.word} (${c.about})'].join(', ')}.',
  );
  return b.toString();
}

String _slot(Slot s) {
  // Written without a switch over every kind, so kinds added to the
  // grammar later still read (by their name).
  final k = s.kind;
  final String v;
  if (k == SlotKind.text) {
    v = '"${s.id}"';
  } else if (k == SlotKind.time) {
    v = '<${s.id} time>';
  } else if (k == SlotKind.angle) {
    v = '<${s.id}°>';
  } else if (k == SlotKind.percent) {
    v = '<${s.id}%>';
  } else if (k == SlotKind.colour) {
    v = '<#colour>';
  } else if (k == SlotKind.colours) {
    v = '<#colours…|none>';
  } else if (k == SlotKind.size) {
    v = '<w×h>';
  } else if (k == SlotKind.ordinal) {
    v = '<#n>';
  } else if (k == SlotKind.vector) {
    v = '<x y z>';
  } else if (k == SlotKind.tint) {
    v = '<#colour strength%>';
  } else if (k == SlotKind.choice) {
    v = s.choices.length <= 6
        ? s.choices.map((c) => c.word).join('|')
        : '<${s.id}>';
  } else {
    v = '<${s.id}>';
  }
  return s.optional ? '[$v]' : v;
}
