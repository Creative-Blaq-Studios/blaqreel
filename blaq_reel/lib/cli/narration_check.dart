import 'dart:convert';
import 'dart:math' as math;

import '../src/narration/model.dart';
import 'narration_inventory.dart';

/// One thing wrong with a narrated script, and where.
class DraftProblem {
  /// The line it concerns, counted from 0; null when it concerns the whole
  /// script (its length, its chapters).
  final int? line;

  /// Which rule it breaks: `shape`, `screen`, `continuity`, `brackets`,
  /// `anchor`, `action`, `target`, `part`, `cue`, `unseen`, `go`, `typed`,
  /// `speech`, `long`, `hook`, `end`, `chapter`, `hold`, `lines`, `budget`,
  /// `length`; and `hand-box`, which only warns.
  final String rule;

  /// What is wrong, in a sentence a person (or Claude) can act on.
  final String message;

  /// Whether it is only a warning: the script still plays, and a draft is
  /// not sent back for it.
  final bool warning;

  /// A problem.
  const DraftProblem(
    this.line,
    this.rule,
    this.message, {
    this.warning = false,
  });

  /// As the studio sends it.
  Map<String, Object?> toJson() => {
    'line': line,
    'rule': rule,
    'message': message,
    if (warning) 'warning': true,
  };

  /// `Line 3: …`, or the message alone for the whole script.
  @override
  String toString() => line == null ? message : 'Line ${line! + 1}: $message';
}

/// How long a script should run at what pace, and so how many words and
/// lines it should have.
class LengthTarget {
  /// The length asked for, in seconds.
  final double seconds;

  /// Words a minute.
  final double pace;

  /// A target.
  const LengthTarget(this.seconds, this.pace);

  /// The words that fill [seconds] at [pace].
  double get words => seconds * pace / 60;

  /// The fewest words that still count as on budget (10% under).
  int get minWords => (words * 0.9).ceil();

  /// The most words that still count as on budget (10% over).
  int get maxWords => (words * 1.1).floor();

  /// The fewest lines: three, more as the reel runs longer.
  int get minLines => math.max(3, (seconds / 12).round());

  /// The most lines: seven up to 40 s, one more for every 6 s after.
  int get maxLines => math.max(7, (seconds / 6).round());
}

/// The longest line, in words, that is still one idea.
const maxLineWords = 22;

/// The longest hook, in words.
const maxHookWords = 14;

/// The longest end line, in words.
const maxEndWords = 12;

/// How far past the edge of a part, in fractions of the screen, a point or
/// a box may still count as being on it.
const _onPart = 0.05;

final _numberWord = RegExp(
  r'\b(zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|'
  r'thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|'
  r'thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million)\b',
  caseSensitive: false,
);

/// Checks a narrated [spec] against the rules a draft is held to, and
/// returns what breaks them (nothing, when it is good).
///
/// Every screen is one of [inventory]'s (or `end`); a line starts on the
/// screen the one before left; every `do` key is a bracketed phrase of its
/// line's `say`; a target is a part the screen has, or a point or box in
/// the screen on or beside one; a `go` goes to a real screen or `end`;
/// typed or heard text is not the spoken words; numbers and symbols are
/// spelled out in `say`; lines are short, a chapter is two to four words;
/// and, with a [target], the words, lines and estimated length fit it.
///
/// Three rules steer a script toward the app doing what it says: a box
/// drawn on a part the catalogue names is the part instead (`part`); a
/// `hear` feeds a cue the host offers, when `host.dart` tells (`cue`); and a
/// line that names a part of its screen looks at something (`unseen`).
List<DraftProblem> checkNarration(
  Map<String, Object?> spec,
  NarrationInventory inventory, {
  LengthTarget? target,
}) {
  final out = <DraftProblem>[];
  void add(int? line, String rule, String message) =>
      out.add(DraftProblem(line, rule, message));

  final raw = spec['lines'];
  if (raw is! List || raw.isEmpty) {
    add(null, 'shape', 'The script has no "lines".');
    return out;
  }
  final ids = inventory.ids.toList()..sort();
  var current = '';
  var chapters = 0;
  var words = 0;
  for (var i = 0; i < raw.length; i++) {
    final l = raw[i];
    if (l is! Map) {
      add(i, 'shape', 'A line is an object with "screen" and "say".');
      continue;
    }
    final screen = l['screen'], say = l['say'];

    // The screen.
    if (screen is! String || screen.isEmpty) {
      add(i, 'screen', 'It has no "screen".');
    } else if (!inventory.ids.contains(screen)) {
      add(
        i,
        'screen',
        '"$screen" is not a screen of the app. The screens are: '
            '${ids.join(', ')}.',
      );
    } else if (current.isNotEmpty && screen != 'end' && screen != current) {
      add(
        i,
        'continuity',
        'It starts on "$screen" but the line before leaves on "$current". '
            'Bring the screen in with a "go" on the line before, or put this '
            'line on "$current".',
      );
    }
    // A screen that is not one leaves the next line nothing to follow.
    current = screen is String && inventory.ids.contains(screen) ? screen : '';
    // The screens this line shows: where it starts, and where its gos go.
    final shown = <String>{if (current.isNotEmpty) current};
    var looks = false;

    // The words.
    if (say is! String || say.trim().isEmpty) {
      add(i, 'shape', 'It has nothing to "say".');
      continue;
    }
    final plain = say.replaceAll('[', '').replaceAll(']', '');
    final count = plain.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    words += count;
    if (count > maxLineWords) {
      add(
        i,
        'long',
        'It is $count words: one idea to a line, at most $maxLineWords words. '
            'Split it.',
      );
    }
    if (i == 0 && count > maxHookWords) {
      add(i, 'hook', 'The hook is $count words: at most $maxHookWords.');
    }
    if (i == raw.length - 1 && count > maxEndWords) {
      add(i, 'end', 'The end line is $count words: at most $maxEndWords.');
    }
    if (RegExp(r'\d').hasMatch(plain) ||
        RegExp(r'[%$€£&@#/+=<>*_~^|\\]').hasMatch(plain)) {
      add(
        i,
        'speech',
        'It has digits or symbols. A voice reads "say": write numbers and '
            'money in words ("eight forty-two"), and symbols out.',
      );
    }

    // The anchors.
    final labels = <String>[];
    if (!_pairs(say)) {
      add(i, 'brackets', 'Brackets in "say" must pair up and not nest.');
    } else {
      labels.addAll([
        for (final m in RegExp(r'\[([^\]]+)\]').allMatches(say)) m.group(1)!,
      ]);
      if (labels.toSet().length != labels.length) {
        add(i, 'anchor', 'Two anchors read the same: make each one distinct.');
      }
    }
    final doMap = l['do'];
    if (doMap != null && doMap is! Map) {
      add(i, 'shape', '"do" is an object keyed by an anchor\'s words.');
    } else if (doMap is Map) {
      for (final key in doMap.keys) {
        if (!labels.contains(key)) {
          add(
            i,
            'anchor',
            '"do" has "$key", which is not a bracketed phrase of "say" '
                '(${labels.isEmpty ? 'it has no brackets' : labels.map((x) => '"$x"').join(', ')}). '
                'Each key must equal the words between a pair of brackets, '
                'letter for letter.',
          );
        }
      }
      for (final label in labels) {
        final entry = doMap[label];
        if (entry == null) continue;
        if (entry is! Map) {
          add(
            i,
            'action',
            'The actions on ${_q(label)} are an object: {"tap": …}.',
          );
          continue;
        }
        for (final MapEntry(:key, value: written) in entry.entries) {
          // Several of a kind on one word: each is checked on its own.
          for (final value
              in isSeveral('$key', written) ? written as List : [written]) {
            switch ('$key') {
              case 'tap' || 'focus' || 'lift':
                looks = true;
                final why = _checkTarget(value, current, inventory);
                if (why != null) {
                  add(i, 'target', '$key on ${_q(label)}: $why');
                  break;
                }
                final part = _partUnder(value, current, inventory);
                if (part != null) {
                  add(
                    i,
                    'part',
                    '$key on ${_q(label)}: the box ${_short(_nums(value))} sits '
                        'on ${part.label}. Name the part instead, '
                        '${jsonEncode(part.target)}: it fits the part and '
                        'follows it wherever the app lays it out.',
                  );
                }
              case 'type':
                final text = value is Map ? value['text'] : value;
                if (text is! String || text.trim().isEmpty) {
                  add(i, 'action', 'type on ${_q(label)} has no "text".');
                  break;
                }
                if (value is Map && value['into'] != null) {
                  looks = true;
                  final why = _checkTarget(value['into'], current, inventory);
                  if (why != null) {
                    add(i, 'target', 'type on ${_q(label)}: $why');
                  }
                }
                if (_spellsNumber(label, text)) {
                  add(
                    i,
                    'typed',
                    'type on ${_q(label)} spells a number out. Type it as the '
                        'app writes it ("R842"); only the voice says it in '
                        'words.',
                  );
                }
              case 'hear':
                final text = value is Map ? value['text'] : value;
                if (text is! String || text.trim().isEmpty) {
                  add(i, 'action', 'hear on ${_q(label)} has no "text".');
                  break;
                }
                if (_spellsNumber(label, text)) {
                  add(
                    i,
                    'typed',
                    'hear on ${_q(label)} spells a number out. Write it as the '
                        "phone's recogniser does (\"842 at Fynbos Market\"); "
                        'only the voice says it in words.',
                  );
                }
                final cue = value is Map && value['cue'] is String
                    ? value['cue']! as String
                    : 'speech';
                final cues = inventory.cues;
                if (cues != null && !cues.contains(cue)) {
                  add(
                    i,
                    'cue',
                    cues.isEmpty
                        ? 'hear on ${_q(label)}: the app\'s host offers no cues '
                              '(ReelHost.cues in app_reels/host.dart), so the app '
                              'cannot hear it. Add the cue to the host, or type '
                              'the words instead.'
                        : 'hear on ${_q(label)}: the host offers no cue "$cue". '
                              'It offers ${cues.map((c) => '"$c"').join(', ')}.',
                  );
                }
              case 'go':
                break;
              case 'camera' || 'lens' || 'move':
                final problem = motionProblem('$key', value);
                if (problem != null) {
                  add(i, 'motion', '$problem (on ${_q(label)})');
                  break;
                }
                // A part named by its widget, or a box: both can be checked
                // against the screen (a label alone cannot).
                if (key == 'move' &&
                    value is Map &&
                    (value['box'] is List || value['type'] is String)) {
                  looks = true;
                  final why = _checkTarget(
                    value['box'] is List ? value['box'] : value,
                    current,
                    inventory,
                  );
                  if (why != null) {
                    add(i, 'target', 'move on ${_q(label)}: $why');
                  }
                }
              case 'scroll':
                add(
                  i,
                  'action',
                  'scroll on ${_q(label)}: drafts do not scroll, as the drafter '
                      'cannot see how far a list runs.',
                );
              default:
                add(
                  i,
                  'action',
                  '"$key" on ${_q(label)} is not an action. Use tap, type, '
                      'hear, focus, lift, go, camera, lens or move.',
                );
            }
          }
        }
        // A go lands after the tap or type on the same anchor.
        final go = entry['go'];
        if (go != null) {
          if (go is! String || !inventory.ids.contains(go)) {
            add(
              i,
              'go',
              'go on ${_q(label)} names "$go", which is not a screen of the '
                  'app (or "end"). The screens are: ${ids.join(', ')}.',
            );
          } else {
            current = go;
            shown.add(go);
          }
        }
      }
    }

    // What the line talks about, the camera looks at. The hook (nothing
    // happens on it yet) and the end line are free to talk.
    if (!looks && i > 0 && i < raw.length - 1) {
      final named = _named(plain, shown, inventory);
      if (named != null) {
        add(
          i,
          'unseen',
          'It names ${named.text == null ? named.name : '"${named.text}"'}, '
              'a part of the screen, but nothing on the line looks at it. '
              'Bracket those words and focus (or tap) '
              '${jsonEncode(named.target)}, so the camera is where the voice '
              'is.',
        );
      }
    }

    // Chapter and pause.
    final chapter = l['chapter'];
    if (chapter != null) {
      chapters++;
      final n = chapter is String
          ? chapter.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty)
          : const <String>[];
      if (n.length < 2 || n.length > 4) {
        add(
          i,
          'chapter',
          'The chapter "$chapter" should be two to four words '
              '("Say it", "Check it").',
        );
      }
    }
    final hold = l['hold'];
    if (hold != null && (hold is! num || hold < 0 || hold > 3)) {
      add(i, 'hold', '"hold" is a pause in seconds, from 0 to 3.');
    }
  }
  if (chapters == 0 && raw.length >= 3) {
    add(
      null,
      'chapter',
      'No chapters. Give each line that starts a step a "chapter" of two to '
          'four words.',
    );
  }

  // The length.
  if (target != null) {
    if (raw.length < target.minLines || raw.length > target.maxLines) {
      add(
        null,
        'lines',
        'It has ${raw.length} lines; for ${target.seconds.round()} seconds '
            'use ${target.minLines} to ${target.maxLines}.',
      );
    }
    var budgeted = true;
    if (words < target.minWords || words > target.maxWords) {
      budgeted = false;
      add(
        null,
        'budget',
        'It has $words words; ${target.seconds.round()} seconds at '
            '${target.pace.round()} words a minute is about '
            '${target.words.round()} (${target.minWords} to '
            '${target.maxWords}). ${words > target.maxWords ? 'Cut' : 'Add'} '
            '${(words - target.words).abs().round()} words.',
      );
    }
    if (budgeted) {
      try {
        final estimate = estimateTiming(
          NarrationScript.fromSpec(spec)!,
          wpm: target.pace,
        ).length;
        if ((estimate - target.seconds).abs() > target.seconds * 0.2) {
          add(
            null,
            'length',
            'Spoken with its pauses and holds it runs about '
                '${estimate.round()} seconds, not ${target.seconds.round()}: '
                '${estimate > target.seconds ? 'cut words or holds' : 'add a little'}.',
          );
        }
      } on Object {
        // A script that does not read is reported by its lines.
      }
    }
  }

  // The last word: the engine must be able to read it.
  if (out.isEmpty) {
    try {
      NarrationScript.fromSpec(spec);
    } on Object catch (e) {
      add(null, 'shape', 'The script does not read: $e');
    }
  }
  return out;
}

/// Whether [text], typed or heard on the anchor [label], spells out a number
/// the anchor says: the app writes "842", only the voice says it in words.
bool _spellsNumber(String label, String text) {
  final spoken = {
    for (final m in _numberWord.allMatches(label.toLowerCase())) m.group(0)!,
  };
  final written = {
    for (final m in _numberWord.allMatches(text.toLowerCase())) m.group(0)!,
  };
  return spoken.intersection(written).isNotEmpty;
}

/// The warnings for [spec], a narrated script: what plays but could be
/// better, which never fail a draft.
///
/// One rule, `hand-box`: an action aimed at a box measured by hand
/// (`[left, top, width, height]`, on `tap`, `focus`, `lift`, `type`'s
/// `into`, `orbit`'s `around`, `count`'s `box`, `pill` and `tip`'s `at`)
/// when a part the catalogue lists covers the same area (an intersection
/// over union of [handBoxIou] or more). The warning names the part to aim at
/// instead, by its accessibility label when it has a unique one on the
/// screen, else by `{"type", "text", "nth"}`: a part follows the app's
/// layout, a box only where it was measured.
///
/// A screen the catalogue has not drawn has no parts, so nothing is flagged.
List<DraftProblem> warnNarration(
  Map<String, Object?> spec,
  NarrationInventory inventory,
) {
  final out = <DraftProblem>[];
  final lines = spec['lines'];
  if (lines is! List) return out;
  for (var i = 0; i < lines.length; i++) {
    final l = lines[i];
    if (l is! Map || l['do'] is! Map) continue;
    var screen = '${l['screen']}';
    for (final MapEntry(key: label, value: entry)
        in (l['do']! as Map).entries) {
      if (entry is! Map) continue;
      for (final MapEntry(key: action, :value) in entry.entries) {
        for (final box in _boxesOf(value)) {
          final parts = inventory.screen(screen)?.parts ?? const [];
          final alike = partAlike(box, parts);
          if (alike == null) continue;
          out.add(
            DraftProblem(
              i,
              'hand-box',
              '$action on ${_q('$label')}: the box ${_short(box)} is '
                  '${alike.part.label} on "$screen" (overlap '
                  '${(alike.iou * 100).round()}%). Use '
                  '${jsonEncode(_aim(alike.part, parts))} instead: it follows '
                  'the part wherever the app lays it out.',
              warning: true,
            ),
          );
        }
      }
      // A go lands after the tap or type on the same anchor.
      final go = entry['go'];
      if (go is String && inventory.ids.contains(go)) screen = go;
    }
  }
  return out;
}

/// The warnings for the Dart reel in [source]: each `box: Rect.fromLTWH(…)`
/// written out in numbers (fractions of a screen) that covers, to within
/// [handBoxIou], a part of any screen in [inventory]. A reel's Dart does not
/// say which screen a box is on, so every drawn screen is tried; the line
/// is the one the box is written on.
List<DraftProblem> warnDartBoxes(String source, NarrationInventory inventory) {
  final out = <DraftProblem>[];
  const digits = r'(-?\d*\.?\d+)';
  final box = RegExp(
    'box:\\s*(?:const\\s+)?Rect\\.fromLTWH\\(\\s*$digits\\s*,\\s*$digits\\s*,'
    '\\s*$digits\\s*,\\s*$digits\\s*,?\\s*\\)',
  );
  for (final m in box.allMatches(source)) {
    final n = [for (var g = 1; g <= 4; g++) double.parse(m.group(g)!)];
    if (n.any((v) => v < 0 || v > 1)) continue;
    final line = '\n'.allMatches(source.substring(0, m.start)).length;
    for (final screen in inventory.screens) {
      final alike = partAlike(n, screen.parts);
      if (alike == null) continue;
      final part = alike.part, label = part.semantics;
      final pick =
          label != null &&
              screen.parts.where((p) => p.semantics == label).length == 1
          ? "Pick.label('${label.replaceAll("'", r"\'")}')"
          : "Pick.typeName('${part.name}')"
                "${part.text == null ? '' : ".containing(Pick.text('${part.text!.replaceAll("'", r"\'")}'))"}"
                "${part.nth == null ? '' : '.nth(${part.nth})'}";
      out.add(
        DraftProblem(
          line,
          'hand-box',
          'the box ${_short(n)} is ${part.label} on "${screen.id}" (overlap '
              '${(alike.iou * 100).round()}%). Use `where: $pick` instead: it '
              'follows the part wherever the app lays it out.',
          warning: true,
        ),
      );
    }
  }
  return out;
}

/// The boxes an action's [value] aims at: the value itself when it is one,
/// and any box under `into`, `around`, `at` or `box` in it.
List<List<double>> _boxesOf(Object? value) {
  final out = <List<double>>[];
  void add(Object? v) {
    final n = _nums(v);
    if (n.length == 4) out.add(n);
  }

  add(value);
  if (value is Map) {
    for (final key in const ['into', 'around', 'at', 'box']) {
      add(value[key]);
    }
  }
  return out;
}

/// How a spec names [part]: its accessibility label when no other part of
/// [parts] has the same, else its type, text and `nth`.
Map<String, Object?> _aim(InventoryPart part, List<InventoryPart> parts) {
  final label = part.semantics;
  if (label != null && parts.where((p) => p.semantics == label).length == 1) {
    return {'label': label};
  }
  return part.target;
}

/// [target] as numbers, when it is a list of them; else empty.
List<double> _nums(Object? target) =>
    target is List && target.every((e) => e is num)
    ? [for (final e in target) (e as num).toDouble()]
    : const [];

/// The part of [screenId] a box [target] was drawn on ([partUnder]), or
/// null: for a point, a part target, or a screen with no parts.
InventoryPart? _partUnder(
  Object? target,
  String screenId,
  NarrationInventory inventory,
) {
  final n = _nums(target);
  if (n.length != 4 || screenId.isEmpty) return null;
  final screen = inventory.screen(screenId);
  return screen == null ? null : partUnder(n, screen.parts);
}

/// A part on one of the [screens] whose text the line's [words] say, as a
/// phrase of its own; null when they name none. Texts of under three
/// letters (`OK`, `+`) are too common to count.
InventoryPart? _named(
  String words,
  Set<String> screens,
  NarrationInventory inventory,
) {
  for (final id in screens) {
    for (final p in inventory.screen(id)?.parts ?? const <InventoryPart>[]) {
      final text = p.text?.trim();
      if (text == null ||
          RegExp(r'\p{L}', unicode: true).allMatches(text).length < 3) {
        continue;
      }
      final said = RegExp(
        '(?<![\\p{L}\\p{N}])${RegExp.escape(text)}(?![\\p{L}\\p{N}])',
        caseSensitive: false,
        unicode: true,
      );
      if (said.hasMatch(words)) return p;
    }
  }
  return null;
}

/// [label] in quotes, cut short when it is a whole sentence.
String _q(String label) =>
    '"${label.length > 40 ? '${label.substring(0, 37)}…' : label}"';

/// Whether the brackets in [say] pair up and none nests.
bool _pairs(String say) {
  var open = false;
  for (final c in say.runes) {
    if (c == 0x5B) {
      if (open) return false;
      open = true;
    } else if (c == 0x5D) {
      if (!open) return false;
      open = false;
    }
  }
  return !open;
}

/// Why [target] cannot be acted on in [screenId], or null when it can.
///
/// A part is `{"type", "text"?, "nth"?}` as the map names it; a point is
/// `[x, y]` and a box `[left, top, width, height]`, in fractions of the
/// screen, which must sit on or beside a part the map found.
String? _checkTarget(
  Object? target,
  String screenId,
  NarrationInventory inventory,
) {
  if (screenId.isEmpty) return null;
  final screen = inventory.screen(screenId);
  if (target is List) {
    final ok =
        target.every((e) => e is num) &&
        (target.length == 2 || target.length == 4);
    if (!ok) {
      return 'a point is [x, y] and a box [left, top, width, height], all '
          'numbers.';
    }
    final n = target.cast<num>().map((e) => e.toDouble()).toList();
    const slack = 0.001;
    final inside =
        n.every((e) => e >= -slack && e <= 1 + slack) &&
        (n.length == 2 ||
            (n[2] > 0 &&
                n[3] > 0 &&
                n[0] + n[2] <= 1 + slack &&
                n[1] + n[3] <= 1 + slack));
    if (!inside) {
      return 'the ${n.length == 2 ? 'point' : 'box'} must lie inside the '
          'screen: fractions from 0 to 1.';
    }
    if (screen == null || screen.parts.isEmpty) return null;
    final x0 = n[0], y0 = n[1];
    final x1 = n.length == 4 ? n[0] + n[2] : n[0];
    final y1 = n.length == 4 ? n[1] + n[3] : n[1];
    final onPart = screen.parts.any((p) {
      final b = p.box;
      return x1 >= b[0] - _onPart &&
          x0 <= b[0] + b[2] + _onPart &&
          y1 >= b[1] - _onPart &&
          y0 <= b[1] + b[3] + _onPart;
    });
    return onPart
        ? null
        : 'the ${n.length == 2 ? 'point' : 'box'} ${_short(n)} is not on any '
              'part of "$screenId". Name a part instead: ${_parts(screen)}.';
  }
  if (target is Map) {
    final type = target['type'], text = target['text'], nth = target['nth'];
    if (type is! String || type.isEmpty) {
      return 'a part needs its "type", the widget name.';
    }
    if (text != null && text is! String) return '"text" is a string.';
    if (nth != null && (nth is! int || nth < 0)) {
      return '"nth" counts from 0.';
    }
    if (screen == null) {
      return screenId == 'end'
          ? 'the end card has no parts.'
          : 'there is no screen "$screenId" to find a part on.';
    }
    if (screen.parts.isEmpty) {
      return 'no parts are recorded for "$screenId" yet: leave this out, or '
          'use a point or box you are sure of.';
    }
    final found = screen.parts.any(
      (p) =>
          p.name == type &&
          (text == null || (text as String).isEmpty || p.text == text) &&
          (p.nth ?? 0) == (nth ?? 0),
    );
    return found
        ? null
        : '$type${text == null ? '' : ' "$text"'}${nth == null ? '' : ' nth $nth'}'
              ' is not a part of "$screenId". Copy one of its parts exactly: '
              '${_parts(screen)}.';
  }
  return 'a target is a part ({"type", "text"}), a point [x, y] or a box '
      '[left, top, width, height].';
}

String _short(List<double> n) =>
    '[${n.map((e) => e.toStringAsFixed(2)).join(', ')}]';

/// The parts of [screen] as a short list: `AppBtn "Save", SayItRow "Salary"`.
String _parts(InventoryScreen screen) => screen.parts
    .take(12)
    .map(
      (p) =>
          '${p.name}${p.text == null ? '' : ' "${p.text}"'}'
          '${p.nth == null ? '' : ' nth ${p.nth}'}',
    )
    .join(', ');
