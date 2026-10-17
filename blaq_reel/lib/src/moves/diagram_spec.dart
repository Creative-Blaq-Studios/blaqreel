/// Product diagrams as a spec writes them, and the moments the plan gives
/// their pieces. Pure Dart, with no Flutter: the plan, the command line and
/// the studio read it, and the engine draws what it says.
///
/// A diagram explains what the product does with the app's own widgets,
/// outside the phone: a collapse ("8 payments become 3 transfers"), a flow
/// ("Say it → Check it → Save it"), a total, a before and after.
library;

import 'dart:math' as math;

import '../narration/model.dart' show normWord;

/// The shape a product diagram takes.
enum DiagramForm {
  /// Copies of real rows fan out beside the phone, then merge into fewer.
  collapse,

  /// Parts or labels in a row (or a column), joined by arrows, lighting
  /// one by one as they are said.
  flow,

  /// Rows stack up and add into a total that counts.
  total,

  /// Two states of a part or a screen, side by side or as a wipe.
  compare,
}

/// How long a diagram stays past the end of its line, when no `hold` is
/// given.
const diagramHold = 0.6;

/// How long copies take to lift out of the screen and reach their places.
const diagramArrive = 0.75;

/// How long a diagram takes to leave.
const diagramLeave = 0.4;

/// How long after it arrives a collapse merges, when no word says.
const collapseMerge = 1.5;

/// How long a collapse's merge takes, from gathering to the fewer rows
/// standing in their places.
const collapseMergeLength = 1.0;

/// The gap between a total's rows arriving, when no word brings them.
const totalStagger = 0.22;

/// How long a total's figure counts.
const totalCount = 0.9;

/// How long after it arrives a compare's after comes, when no word says.
const compareAfter = 1.0;

/// The most pieces a diagram takes from one name.
const diagramMostPieces = 12;

final _partName = RegExp(r'^([A-Za-z0-9_\-]+)/([A-Za-z_$][\w$]*)$');

/// One piece of a diagram: a copy of a part of a screen, a whole screen as
/// a thumbnail, or a chip drawn in the look's colours.
///
/// As a spec writes it:
///
/// - `"home/PaymentRow"`: every `PaymentRow` on the `home` screen, in the
///   order the screen builds them (at most [diagramMostPieces]);
/// - `{"part": "home/PaymentRow", "nth": 2}` or `{"screen": "home",
///   "type": "PaymentRow", "text": "Rent"}`: one, as parts are named
///   elsewhere (`text` finds the one holding it);
/// - `{"screen": "check"}`: the whole screen;
/// - any other text, `"Check it"`, or `{"text": "Rent", "amount": 4200}`:
///   a chip;
/// - `{}`: a blank chip, the shape of a row.
///
/// Any of the maps may add a `label` (a caption under it) and an `amount`
/// (what a total adds).
class DiagramItem {
  /// `part`, `screen` or `chip`.
  final String kind;

  /// The kit's id of the screen it comes from; null for a chip.
  final String? screen;

  /// The part, as parts are named: `{"type", "text", "nth"}`.
  final Map<String, Object?>? part;

  /// Whether it names every match of [part] on the screen (no `nth`).
  final bool every;

  /// A chip's words; null for a blank chip.
  final String? text;

  /// A caption under it.
  final String? label;

  /// What it adds up to in a total.
  final double? amount;

  /// A piece.
  const DiagramItem(
    this.kind, {
    this.screen,
    this.part,
    this.every = false,
    this.text,
    this.label,
    this.amount,
  });

  /// A chip saying [text], or a blank one.
  const DiagramItem.chip({this.text, this.label, this.amount})
    : kind = 'chip',
      screen = null,
      part = null,
      every = false;

  /// Reads a piece as a spec writes it; [where] names it in an error.
  factory DiagramItem.fromJson(Object? v, String where) {
    double? amountOf(Object? x) => x is num ? x.toDouble() : null;
    String? textOf(Object? x) =>
        x is String && x.trim().isNotEmpty ? x.trim() : null;
    if (v is String) {
      final m = _partName.firstMatch(v.trim());
      if (m != null) {
        return DiagramItem(
          'part',
          screen: m.group(1),
          part: {'type': m.group(2)},
          every: true,
        );
      }
      if (v.trim().isEmpty) {
        throw FormatException('diagram: $where is empty');
      }
      return DiagramItem.chip(text: v.trim());
    }
    if (v is num) return DiagramItem.chip(amount: v.toDouble());
    if (v is! Map) {
      throw FormatException(
        'diagram: $where should be a part ("home/PaymentRow"), '
        'a screen ({"screen": "home"}) or a chip ("Rent"), not $v',
      );
    }
    final j = v.cast<String, Object?>();
    final label = textOf(j['label']);
    final amount = amountOf(j['amount']);
    var screen = textOf(j['screen']);
    var type = textOf(j['type']);
    final named = j['part'];
    if (named is String) {
      final m = _partName.firstMatch(named.trim());
      if (m == null) {
        throw FormatException(
          'diagram: $where names the part "$named"; write it as '
          '"screen/Type", "home/PaymentRow"',
        );
      }
      screen = m.group(1);
      type = m.group(2);
    } else if (named is Map) {
      type = textOf(named['type']);
      screen = textOf(named['screen']) ?? screen;
    }
    if (type != null) {
      if (screen == null) {
        throw FormatException(
          'diagram: $where names the part "$type" but not its screen',
        );
      }
      final nth = j['nth'] ?? (named is Map ? named['nth'] : null);
      final text = j['text'] ?? (named is Map ? named['text'] : null);
      return DiagramItem(
        'part',
        screen: screen,
        part: {
          'type': type,
          if (text is String && text.isNotEmpty) 'text': text,
          if (nth is int) 'nth': nth,
        },
        every: nth is! int && text is! String,
        label: label,
        amount: amount,
      );
    }
    if (screen != null) {
      return DiagramItem('screen', screen: screen, label: label);
    }
    return DiagramItem.chip(
      text: textOf(j['text']),
      label: label,
      amount: amount,
    );
  }

  /// Reads a piece as the plan writes it ([toJson]).
  factory DiagramItem.fromPlan(Map<String, Object?> j) => DiagramItem(
    '${j['kind']}',
    screen: j['screen'] as String?,
    part: (j['part'] as Map?)?.cast<String, Object?>(),
    every: j['every'] == true,
    text: j['text'] as String?,
    label: j['label'] as String?,
    amount: (j['amount'] as num?)?.toDouble(),
  );

  /// As the plan writes it.
  Map<String, Object?> toJson() => {
    'kind': kind,
    'screen': ?screen,
    'part': ?part,
    if (every) 'every': true,
    'text': ?text,
    'label': ?label,
    'amount': ?amount,
  };

  /// As a spec writes it, as short as it can be.
  Object? toSpec() {
    if (kind == 'part' &&
        every &&
        part!.length == 1 &&
        label == null &&
        amount == null) {
      return '$screen/${part!['type']}';
    }
    if (kind == 'chip' && label == null && amount == null && text != null) {
      return text;
    }
    if (kind == 'chip' && label == null && text == null && amount != null) {
      return amount;
    }
    return {
      if (kind == 'part') 'part': '$screen/${part!['type']}',
      if (kind == 'part' && part!['text'] != null) 'text': part!['text'],
      if (kind == 'part' && part!['nth'] != null) 'nth': part!['nth'],
      if (kind == 'screen') 'screen': screen,
      if (kind == 'chip' && text != null) 'text': text,
      'label': ?label,
      'amount': ?amount,
    };
  }

  /// What is said for it, to light it on its words: its label, else a
  /// chip's text.
  String? get spoken => label ?? text;
}

/// One diagram on an anchor: its form and what it holds, read from a
/// spec's `{"diagram": {"collapse": {…}}}` (the action's value is the
/// inner map).
///
/// Every form takes `hold` (seconds it stays from its start, over the
/// line's end + [diagramHold]).
///
/// - `collapse`: `from` and `to` (pieces, or a count of blank chips),
///   `label`, `merge` (a word of the line the merge starts on);
/// - `flow`: `nodes` (pieces), `direction` (`auto`, `row`, `column`); a
///   list alone is the nodes;
/// - `total`: `rows` (pieces), `label` (`Total`), `to` (the figure; else
///   what the rows add up to), and a count's `prefix`, `suffix`,
///   `decimals`, `group`, `point`; a list alone is the rows;
/// - `compare`: `before` and `after` (one piece each), `labels` (`Before`,
///   `After`), `style` (`side` or `wipe`).
class DiagramSpec {
  /// The form.
  final DiagramForm form;

  /// The pieces it starts from: a collapse's `from`, a flow's nodes, a
  /// total's rows, a compare's before.
  final List<DiagramItem> from;

  /// What a collapse merges into, a compare's after; empty for the rest.
  final List<DiagramItem> to;

  /// The words: a collapse's label, a total's label, a compare's two.
  final List<String> labels;

  /// The other settings as written: `hold`, `merge`, `direction`, `to` (a
  /// total's figure), `prefix`, `suffix`, `decimals`, `group`, `point`,
  /// `style`.
  final Map<String, Object?> options;

  /// A diagram.
  const DiagramSpec(
    this.form, {
    required this.from,
    this.to = const [],
    this.labels = const [],
    this.options = const {},
  });

  /// The settings a total keeps for its figure, as a count does.
  static const figureKeys = ['prefix', 'suffix', 'decimals', 'group', 'point'];

  /// Reads `{"collapse": {…}}`, `{"flow": [...]}` and the rest. Throws a
  /// [FormatException] saying what is wrong.
  factory DiagramSpec.fromJson(Object? v) {
    if (v is! Map || v.length != 1) {
      throw const FormatException(
        'diagram: name one form, {"collapse": {…}}, {"flow": {…}}, '
        '{"total": {…}} or {"compare": {…}}',
      );
    }
    final key = '${v.keys.single}';
    final form = DiagramForm.values.where((f) => f.name == key);
    if (form.isEmpty) {
      throw FormatException(
        'diagram: unknown form "$key"; the forms are '
        '${DiagramForm.values.map((f) => f.name).join(', ')}',
      );
    }
    final f = form.single;
    final raw = v.values.single;
    final m = raw is Map
        ? raw.cast<String, Object?>()
        : raw is List && (f == DiagramForm.flow || f == DiagramForm.total)
        ? {f == DiagramForm.flow ? 'nodes' : 'rows': raw}
        : throw FormatException(
            'diagram: $key takes a map of its settings'
            '${f == DiagramForm.flow || f == DiagramForm.total ? ' or a list' : ''}',
          );
    final hold = m['hold'];
    if (hold != null && (hold is! num || hold <= 0)) {
      throw FormatException('diagram: $key\'s hold is seconds above 0');
    }
    String? word(String k) {
      final x = m[k];
      if (x == null) return null;
      if (x is! String) throw FormatException('diagram: $key\'s $k is words');
      return x.trim().isEmpty ? null : x.trim();
    }

    List<DiagramItem> pieces(String k, {int least = 1, int most = 12}) {
      final x = m[k];
      if (x == null) throw FormatException('diagram: $key needs "$k"');
      List<DiagramItem> out;
      if (x is int && x > 0) {
        if (x > most) {
          throw FormatException('diagram: $key\'s $k is at most $most');
        }
        out = [for (var i = 0; i < x; i++) const DiagramItem.chip()];
      } else if (x is List) {
        out = [
          for (final (i, e) in x.indexed)
            DiagramItem.fromJson(e, '$key\'s $k[$i]'),
        ];
      } else {
        out = [DiagramItem.fromJson(x, '$key\'s $k')];
      }
      final named = out.where((p) => !p.every).length;
      if (out.length < least) {
        throw FormatException(
          'diagram: $key\'s $k needs at least $least piece'
          '${least == 1 ? '' : 's'}',
        );
      }
      if (named > most) {
        throw FormatException(
          'diagram: $key\'s $k has ${out.length} pieces; at most $most',
        );
      }
      return out;
    }

    final options = <String, Object?>{'hold': ?hold};
    switch (f) {
      case DiagramForm.collapse:
        final merge = word('merge');
        return DiagramSpec(
          f,
          from: pieces('from'),
          to: pieces('to', most: 8),
          labels: [?word('label')],
          options: {...options, 'merge': ?merge},
        );
      case DiagramForm.flow:
        final direction = m['direction'] ?? 'auto';
        if (!const ['auto', 'row', 'column'].contains(direction)) {
          throw const FormatException(
            'diagram: flow\'s direction is auto, row or column',
          );
        }
        // A node is one thing: a part named for every match is its first.
        return DiagramSpec(
          f,
          from: pieces('nodes', least: 2, most: 6),
          options: {...options, 'direction': direction},
        );
      case DiagramForm.total:
        final to = m['to'];
        if (to != null && to is! num) {
          throw const FormatException('diagram: total\'s to is a number');
        }
        final decimals = m['decimals'];
        if (decimals != null && (decimals is! int || decimals < 0)) {
          throw const FormatException(
            'diagram: total\'s decimals is a whole number',
          );
        }
        return DiagramSpec(
          f,
          from: pieces('rows', most: 8),
          labels: [word('label') ?? 'Total'],
          options: {
            ...options,
            'to': ?to,
            for (final k in figureKeys)
              if (m[k] != null) k: m[k],
          },
        );
      case DiagramForm.compare:
        final style = m['style'] ?? 'side';
        if (!const ['side', 'wipe'].contains(style)) {
          throw const FormatException(
            'diagram: compare\'s style is side or wipe',
          );
        }
        final labels = m['labels'];
        if (labels != null &&
            (labels is! List ||
                labels.length != 2 ||
                labels.any((l) => l is! String))) {
          throw const FormatException(
            'diagram: compare\'s labels are two words, ["Before", "After"]',
          );
        }
        DiagramItem one(String k) {
          final p = pieces(k, most: 1);
          if (p.length != 1) {
            throw FormatException('diagram: compare\'s $k is one piece');
          }
          return p.single;
        }

        return DiagramSpec(
          f,
          from: [one('before')],
          to: [one('after')],
          labels: [
            for (final l in (labels as List?) ?? const ['Before', 'After'])
              '$l',
          ],
          options: {...options, 'style': style},
        );
    }
  }

  /// Reads the options an action keeps (`{"form": "collapse", …}`, as
  /// [toOptions] writes them).
  factory DiagramSpec.fromOptions(Map<String, Object?> o) => DiagramSpec(
    DiagramForm.values.byName('${o['form']}'),
    from: [
      for (final p in (o['from'] as List? ?? const []))
        _itemOf((p as Map).cast()),
    ],
    to: [
      for (final p in (o['to'] as List? ?? const []))
        _itemOf((p as Map).cast()),
    ],
    labels: [for (final l in (o['labels'] as List? ?? const [])) '$l'],
    options: (o['options'] as Map?)?.cast<String, Object?>() ?? const {},
  );

  static DiagramItem _itemOf(Map<String, Object?> j) => DiagramItem.fromPlan(j);

  /// What an action keeps of it: everything, in the plan's shape.
  Map<String, Object?> toOptions() => {
    'form': form.name,
    'from': [for (final p in from) p.toJson()],
    'to': [for (final p in to) p.toJson()],
    'labels': labels,
    'options': options,
  };

  /// This diagram as a spec writes it: `{"collapse": {…}}`.
  Map<String, Object?> toJson() {
    List<Object?> list(List<DiagramItem> ps) => [
      for (final p in ps) p.toSpec(),
    ];
    Object? side(List<DiagramItem> ps) {
      final blank = ps.every((p) => p.kind == 'chip' && p.spoken == null);
      if (blank) return ps.length;
      return ps.length == 1 ? ps.single.toSpec() : list(ps);
    }

    final o = {...options};
    if (o['direction'] == 'auto') o.remove('direction');
    if (o['style'] == 'side') o.remove('style');
    return {
      form.name: switch (form) {
        DiagramForm.collapse => {
          'from': side(from),
          'to': side(to),
          if (labels.isNotEmpty) 'label': labels.first,
          ...o,
        },
        DiagramForm.flow => {'nodes': list(from), ...o},
        DiagramForm.total => {
          'rows': list(from),
          if (labels.isNotEmpty && labels.first != 'Total')
            'label': labels.first,
          ...o,
        },
        DiagramForm.compare => {
          'before': from.single.toSpec(),
          'after': to.single.toSpec(),
          if (labels.length == 2 &&
              (labels[0] != 'Before' || labels[1] != 'After'))
            'labels': labels,
          ...o,
        },
      },
    };
  }

  /// The screens its pieces come from.
  Set<String> get screens => {
    for (final p in [...from, ...to])
      if (p.screen != null) p.screen!,
  };
}

/// The plan's entry for [spec] on an anchor said from [t] (seconds on the
/// video's clock, the action's own time), in a line whose last word ends at
/// [lineEnd]: its settings, its pieces, `e` (when it has gone, before it
/// leaves) and the moments its pieces move. [words] are the line's words
/// from the anchor on, `(w, s)` on the same clock, so a node, a row or a
/// compare's after lights as its label is said.
///
/// - collapse: `merge`, when the pieces gather (on the `merge` word, else
///   [collapseMerge] after `t`);
/// - flow: each node's `t`;
/// - total: each row's `t`, and `count` `{s, e}`, when the figure runs;
/// - compare: `swap`, when the after comes.
///
/// `e` is the line's end + [diagramHold], or `t + hold`, but never sooner
/// than its moves need. The plan then keeps it before the next diagram and
/// the end card.
Map<String, Object?> diagramPlan(
  DiagramSpec spec, {
  required double t,
  required double lineEnd,
  List<({String w, double s})> words = const [],
}) {
  double r(double x) => (x * 1000).roundToDouble() / 1000;
  final said = _Said(words);
  final hold = (spec.options['hold'] as num?)?.toDouble();
  var e = hold != null ? t + hold : lineEnd + diagramHold;
  final out = <String, Object?>{'form': spec.form.name, 'labels': spec.labels};
  switch (spec.form) {
    case DiagramForm.collapse:
      final w = spec.options['merge'] as String?;
      final heard = w == null ? null : said.find(w, after: t + 0.3);
      final merge = math.max(t + 0.9, heard ?? t + collapseMerge);
      out['from'] = [for (final p in spec.from) p.toJson()];
      out['to'] = [for (final p in spec.to) p.toJson()];
      out['merge'] = r(merge);
      e = math.max(e, merge + collapseMergeLength + 0.9);
    case DiagramForm.flow:
      final times = said.light(
        [for (final n in spec.from) n.spoken],
        start: t,
        gap: 0.45,
      );
      out['nodes'] = [
        for (final (i, n) in spec.from.indexed)
          {...n.toJson(), 't': r(times[i])},
      ];
      out['direction'] = spec.options['direction'] ?? 'auto';
      e = math.max(e, times.last + 1.0);
    case DiagramForm.total:
      final times = said.light(
        [for (final n in spec.from) n.spoken],
        start: t,
        gap: totalStagger,
      );
      final s = times.last + 0.45;
      out['rows'] = [
        for (final (i, n) in spec.from.indexed)
          {...n.toJson(), 't': r(times[i])},
      ];
      out['count'] = {'s': r(s), 'e': r(s + totalCount)};
      final given = spec.options['to'] as num?;
      final amounts = [for (final n in spec.from) n.amount];
      if (given != null) {
        out['to'] = given.toDouble();
      } else if (spec.from.every((n) => n.kind == 'chip') &&
          amounts.every((a) => a != null)) {
        out['to'] = r(amounts.fold<double>(0, (p, a) => p + a!));
      }
      for (final k in DiagramSpec.figureKeys) {
        if (spec.options[k] != null) out[k] = spec.options[k];
      }
      e = math.max(e, s + totalCount + 0.9);
    case DiagramForm.compare:
      final heard = spec.labels.length == 2
          ? said.find(spec.labels[1], after: t + 0.3)
          : null;
      final swap = math.max(t + 0.6, heard ?? t + compareAfter);
      out['before'] = spec.from.single.toJson();
      out['after'] = spec.to.single.toJson();
      out['style'] = spec.options['style'] ?? 'side';
      out['swap'] = r(swap);
      e = math.max(e, swap + 1.4);
  }
  if (hold != null) out['hold'] = hold;
  out['e'] = r(e);
  return out;
}

/// A line's words from an anchor on, for finding when a label is said.
class _Said {
  final List<({String w, double s})> words;

  _Said(this.words);

  /// When [label]'s first word is said after [after]; null if it is not.
  /// A label of several words matches where its words come in order.
  double? find(String label, {required double after, int from = 0}) {
    final at = _index(label, after: after, from: from);
    return at == null ? null : words[at].s;
  }

  int? _index(String label, {required double after, int from = 0}) {
    final want = [
      for (final w in label.split(RegExp(r'\s+')))
        if (normWord(w).isNotEmpty) normWord(w),
    ];
    if (want.isEmpty) return null;
    for (var i = from; i < words.length; i++) {
      if (words[i].s < after - 1e-6) continue;
      var ok = true;
      for (var k = 0; k < want.length && ok; k++) {
        ok = i + k < words.length && normWord(words[i + k].w) == want[k];
      }
      // Its first word alone will do when the rest is said differently.
      if (ok || normWord(words[i].w) == want.first) return i;
    }
    return null;
  }

  /// When each of [labels] lights: the first at [start], each later one as
  /// its words are said (in order, after the one before), the rest spread
  /// evenly between their neighbours, [gap] apart where nothing follows.
  List<double> light(
    List<String?> labels, {
    required double start,
    required double gap,
  }) {
    final n = labels.length;
    final times = List<double?>.filled(n, null);
    times[0] = start;
    var from = 0;
    var after = start + 0.15;
    for (var i = 1; i < n; i++) {
      final l = labels[i];
      if (l == null) continue;
      final at = _index(l, after: after, from: from);
      if (at == null) continue;
      times[i] = math.max(words[at].s - 0.08, after);
      from = at + 1;
      after = times[i]! + 0.15;
    }
    var k = 1;
    while (k < n) {
      if (times[k] != null) {
        k++;
        continue;
      }
      var end = k;
      while (end < n && times[end] == null) {
        end++;
      }
      final lo = times[k - 1]!;
      if (end == n) {
        for (var x = k; x < n; x++) {
          times[x] = lo + gap * (x - k + 1);
        }
      } else {
        final hi = times[end]!;
        for (var x = k; x < end; x++) {
          times[x] = lo + (hi - lo) * (x - k + 1) / (end - k + 1);
        }
      }
      k = end;
    }
    return [for (final x in times) x!];
  }
}
