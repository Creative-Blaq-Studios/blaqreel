/// Which look is in force at each moment of a narrated reel, and which of
/// its slots are borrowed from other looks: the rules of mix and match,
/// worked out once from the spec. Pure Dart, so the plan (and through it the
/// studio) and the engine agree.
///
/// For each line, the look is the first of: the line's own `look` (it holds
/// until another line sets one or the next chapter starts), the chapter's
/// (`chapters.<name>.look`), the format's (`formats.<format>.look`), the
/// reel's (`look`), else `clean`. `borrow` maps slots to looks the same way,
/// slot by slot, a line's over its chapter's over its format's over the
/// reel's. The intro (`open`) takes `chapters.intro`, and the end card
/// `end.look`, else `chapters.end`, else the reel's look.
library;

import 'catalogue.dart';

/// The slots one look can take from another with `borrow`, and what each
/// brings:
///
/// - `camera`: drift, zooms onto actions, depth blur.
/// - `reveal`, `transition`, `focus`, `hand`, `captions`: that move.
/// - `ground`: the ground, its type colours and plate, and any props.
/// - `type`: faces, weight, case, tracking and sizes.
/// - `device`: the phone's body, shadow, scale and pose.
const lookSlots = [
  'camera',
  'reveal',
  'transition',
  'focus',
  'hand',
  'captions',
  'ground',
  'type',
  'device',
];

/// The parts of an arc a `chapters` key may name besides a chapter:
/// `intro` (the open), `hook` (the first chapter, when there are two or
/// more), `steps` (the middle ones), `payoff` (the last, when there are
/// three or more) and `end` (the end card).
const arcParts = ['intro', 'hook', 'steps', 'payoff', 'end'];

/// A look in force and the slots it borrows: `look` with `borrow[slot]`'s
/// slot in place of its own.
class LookPick {
  /// The look's id.
  final String look;

  /// Slot → the id of the look it is taken from. Only slots that differ
  /// from [look] are kept.
  final Map<String, String> borrow;

  /// A pick.
  LookPick(this.look, [Map<String, String> borrow = const {}])
    : borrow = Map.unmodifiable({
        for (final s in lookSlots)
          if (borrow[s] != null && borrow[s] != look) s: borrow[s]!,
      });

  /// The look [slot] comes from.
  String of(String slot) => borrow[slot] ?? look;

  /// Every look this pick draws on.
  Set<String> get uses => {look, ...borrow.values};

  /// One string that names the pick: `clean` or `clean+camera:glow`.
  String get key => borrow.isEmpty
      ? look
      : '$look+${[for (final e in borrow.entries) '${e.key}:${e.value}'].join(',')}';

  @override
  bool operator ==(Object other) => other is LookPick && other.key == key;

  @override
  int get hashCode => key.hashCode;

  @override
  String toString() => key;
}

/// A spec's choice of looks, resolved for one format.
class LookMix {
  /// The pick for each line, in order.
  final List<LookPick> lines;

  /// The intro's pick.
  final LookPick intro;

  /// The end card's pick.
  final LookPick end;

  /// The reel's own pick: its look and borrows (after the format's), with
  /// no chapter or line over them.
  final LookPick reel;

  /// Where each named look came from, for messages: `lines[2].look`.
  final List<({String id, String where})> named;

  LookMix._(this.lines, this.intro, this.end, this.reel, this.named);

  /// The looks of [spec] (a narrated spec: it has `lines`) in [format].
  factory LookMix.of(Map<String, Object?> spec, {String format = 'vertical'}) {
    final named = <({String id, String where})>[];
    String? idOf(Object? v, String where) {
      if (v is! String || v.trim().isEmpty) return null;
      named.add((id: v.trim(), where: where));
      return v.trim();
    }

    Map<String, String> borrowOf(Object? v, String where) {
      if (v is! Map) return const {};
      final out = <String, String>{};
      for (final e in v.entries) {
        final slot = '${e.key}';
        if (!lookSlots.contains(slot)) {
          throw FormatException(
            'Unknown slot "$slot" in $where. Slots: ${lookSlots.join(', ')}',
          );
        }
        final id = idOf(e.value, '$where.$slot');
        if (id != null) out[slot] = id;
      }
      return out;
    }

    Map<String, Object?> mapOf(Object? v) =>
        v is Map ? v.cast<String, Object?>() : const {};

    final fmt = mapOf(mapOf(spec['formats'])[format]);
    final base = idOf(spec['look'], 'look') ?? defaultLook;
    final reelLook = idOf(fmt['look'], 'formats.$format.look') ?? base;
    final reelBorrow = {
      ...borrowOf(spec['borrow'], 'borrow'),
      ...borrowOf(fmt['borrow'], 'formats.$format.borrow'),
    };
    final reel = LookPick(reelLook, reelBorrow);

    // Chapters by name (any case, spaces and dashes alike) and by part.
    String norm(String s) =>
        s.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), ' ');
    final chapters = <String, ({String? look, Map<String, String> borrow})>{};
    for (final e in mapOf(spec['chapters']).entries) {
      final c = mapOf(e.value);
      final where = 'chapters.${e.key}';
      chapters[norm(e.key)] = (
        look: idOf(c['look'], '$where.look'),
        borrow: borrowOf(c['borrow'], '$where.borrow'),
      );
    }

    final raw = [
      for (final l in (spec['lines'] as List?) ?? const []) mapOf(l),
    ];
    // Lines grouped into chapters: a group starts at the first line and at
    // every line with a chapter.
    final group = <int>[];
    for (var i = 0; i < raw.length; i++) {
      final starts = i > 0 && raw[i]['chapter'] is String;
      group.add(i == 0 ? 0 : group.last + (starts ? 1 : 0));
    }
    final groups = raw.isEmpty ? 0 : group.last + 1;
    String partOf(int g) {
      if (groups > 1 && g == 0) return 'hook';
      if (groups > 2 && g == groups - 1) return 'payoff';
      return 'steps';
    }

    final picks = <LookPick>[];
    String? lineLook;
    Map<String, String>? lineBorrow;
    var named0 = '';
    for (var i = 0; i < raw.length; i++) {
      final g = group[i];
      if (i == 0 || group[i - 1] != g) {
        lineLook = null;
        lineBorrow = null;
        // The group's chapter is the one its first line names.
        final name = raw[i]['chapter'];
        named0 = name is String ? norm(name) : '';
      }
      final l = raw[i];
      lineLook = idOf(l['look'], 'lines[$i].look') ?? lineLook;
      if (l['borrow'] is Map) {
        lineBorrow = borrowOf(l['borrow'], 'lines[$i].borrow');
      }
      final byName = chapters[named0];
      final byPart = chapters[partOf(g)];
      final chapterLook = byName?.look ?? byPart?.look;
      picks.add(
        LookPick(lineLook ?? chapterLook ?? reelLook, {
          ...reelBorrow,
          ...?byPart?.borrow,
          ...?byName?.borrow,
          ...?lineBorrow,
        }),
      );
    }

    final introC = chapters['intro'];
    final intro = LookPick(introC?.look ?? reelLook, {
      ...reelBorrow,
      ...?introC?.borrow,
    });
    final endRaw = mapOf(spec['end']);
    final endC = chapters['end'];
    final end = LookPick(
      idOf(endRaw['look'], 'end.look') ?? endC?.look ?? reelLook,
      {
        ...reelBorrow,
        ...?endC?.borrow,
        ...borrowOf(endRaw['borrow'], 'end.borrow'),
      },
    );
    return LookMix._(picks, intro, end, reel, named);
  }

  /// Every look id the spec names that is not in [known], with where it is
  /// named; empty when all are known.
  List<String> unknown(Iterable<String> known) {
    final k = known.toSet();
    return [
      for (final n in named)
        if (!k.contains(n.id)) '"${n.id}" (${n.where})',
    ];
  }

  /// Throws a [FormatException] naming every unknown look and listing the
  /// known ones, if the spec names any look not in [known].
  void check(Iterable<String> known) {
    final bad = unknown(known);
    if (bad.isEmpty) return;
    throw FormatException(
      'Unknown look${bad.length == 1 ? '' : 's'} ${bad.join(', ')}. '
      'Known looks: ${known.join(', ')}',
    );
  }
}

/// [spec] in the look [id] alone: every other choice of look left out (its
/// lines', chapters', formats', end card's looks and every borrow). A render
/// comparing looks wears each in turn, and so does the studio's comparison.
Map<String, Object?> specWearing(Map<String, Object?> spec, String id) => {
  for (final e in spec.entries)
    if (!const {'look', 'chapters', 'borrow'}.contains(e.key))
      e.key: switch (e.key) {
        'lines' => [
          for (final l in (e.value as List? ?? const []))
            if (l is Map)
              ({...l}
                ..remove('look')
                ..remove('borrow'))
            else
              l,
        ],
        'end' when e.value is Map => {...(e.value! as Map)}..remove('look'),
        'formats' when e.value is Map => {
          for (final f in (e.value! as Map).entries)
            f.key: f.value is Map
                ? ({...(f.value as Map)}
                    ..remove('look')
                    ..remove('borrow'))
                : f.value,
        },
        _ => e.value,
      },
  'look': id,
};
