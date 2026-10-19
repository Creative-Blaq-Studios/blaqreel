/// The `check` command's pure side: which moments of a reel get a still,
/// what the engine found wrong at them, and the one page that shows both.
///
/// No Flutter in here: the command line reads the report a check wrote and
/// makes the page, and the tests run it without a stage.
library;

import 'dart:convert';

/// What the engine can find wrong in a reel by itself, without anyone
/// looking at it.
abstract final class CheckCode {
  /// A tap or press whose part is not on its screen when it should land.
  static const tapNotFound = 'tap-not-found';

  /// A tap or press whose part is there but scrolled out of the screen.
  static const tapOffScreen = 'tap-off-screen';

  /// A real press after which the screen looks the same as before it.
  static const pressNoChange = 'press-no-change';

  /// A focus on a part that is not on its screen.
  static const focusNotFound = 'focus-not-found';

  /// A focus on a part that is off the screen.
  static const focusOffScreen = 'focus-off-screen';

  /// The app is still on its splash after the reel's first scene.
  static const splash = 'splash';
}

/// One action of a narrated reel, or one tap or focus found in a reel's
/// layers: what it does, where, and on which word of which line.
class CheckAction {
  /// What it does: `tap`, `focus`, `lift`, `hear`, `go`, `type`…
  final String kind;

  /// When, in seconds on the video's clock.
  final double at;

  /// The line it belongs to (counted from 0), what the line says (anchors
  /// in brackets) and the anchor's words; null for an action found in the
  /// layers, which no line names.
  final int? line;

  /// What the line says, brackets included.
  final String? say;

  /// The anchor's words the action is on.
  final String? word;

  /// What it acts on, in words: `AppBtn "Done · 3"`, `label "Say it"`, a
  /// screen's name.
  final String? target;

  /// For a tap: whether the app is meant to receive it.
  final bool press;

  /// When it has done, if it says (a hear's last word, a count's end).
  final double? until;

  /// An action.
  const CheckAction(
    this.kind,
    this.at, {
    this.line,
    this.say,
    this.word,
    this.target,
    this.press = false,
    this.until,
  });

  /// Reads one entry of a narrated plan's `actions`; [lines] is the plan's
  /// `lines`, for what the action's line says.
  factory CheckAction.fromPlan(
    Map<String, Object?> a,
    List<Map<String, Object?>> lines,
  ) {
    double? number(Object? x) => x is num ? x.toDouble() : null;
    final l = a['line'];
    final words = (a['words'] as List?)?.cast<Map<String, Object?>>();
    return CheckAction(
      '${a['kind']}',
      number(a['t']) ?? 0,
      line: l is int ? l : null,
      say: l is int && l < lines.length ? '${lines[l]['say']}' : null,
      word: a['anchor'] as String?,
      target: describeTarget(a),
      press: a['press'] == true,
      until:
          number(a['e']) ??
          (words != null && words.isNotEmpty ? number(words.last['t']) : null),
    );
  }

  /// This action as JSON.
  Map<String, Object?> toJson() => {
    'kind': kind,
    'at': at,
    'line': ?line,
    'say': ?say,
    'word': ?word,
    'target': ?target,
    if (press) 'press': true,
    'until': ?until,
  };

  /// Reads [toJson].
  factory CheckAction.fromJson(Map<String, Object?> j) => CheckAction(
    '${j['kind']}',
    (j['at']! as num).toDouble(),
    line: j['line'] as int?,
    say: j['say'] as String?,
    word: j['word'] as String?,
    target: j['target'] as String?,
    press: j['press'] == true,
    until: (j['until'] as num?)?.toDouble(),
  );
}

/// What an action of a plan acts on, in words: its part
/// (`AppBtn "Done · 3"`, `label "Say it"`), its box, the screen a `go`
/// brings, or the text it types, hears or shows.
String? describeTarget(Map<String, Object?> a) {
  final part = a['part'];
  if (part is Map) {
    final type = part['type'], label = part['label'], text = part['text'];
    return [
      if (type is String) type,
      if (label is String) 'label "$label"',
      if (text is String) '"$text"',
      if (part['nth'] is int) '#${part['nth']}',
    ].join(' ');
  }
  final box = a['box'];
  if (box is List) {
    return 'box ${[for (final x in box) (x as num).toStringAsFixed(2)]}';
  }
  if (a['kind'] == 'go') return 'screen ${a['screen']}';
  final text = a['text'];
  return text is String && text.isNotEmpty ? '"$text"' : null;
}

/// The actions of a narrated [plan] (see `narrationPlan`), in order.
List<CheckAction> checkActions(Map<String, Object?> plan) {
  final lines = (plan['lines'] as List? ?? const [])
      .cast<Map<String, Object?>>();
  return [
    for (final a
        in (plan['actions'] as List? ?? const []).cast<Map<String, Object?>>())
      CheckAction.fromPlan(a, lines),
  ]..sort((a, b) => a.at.compareTo(b.at));
}

/// How long after an action's word its effect is in the picture, in
/// seconds: a tap is made at its word, a focus has closed in a moment
/// later, a screen has arrived by the end of its push, a typed or heard
/// line has said its words. Held short of [CheckAction.until] when the
/// action is over by then.
double shotOffset(CheckAction a) {
  final span = a.until == null ? null : a.until! - a.at;
  if (a.kind == 'hear' || a.kind == 'type') {
    return span == null ? 1.0 : (span + 0.2).clamp(0.3, 20.0);
  }
  final base = switch (a.kind) {
    'tap' => 0.0,
    'focus' || 'lift' || 'go' => 0.7,
    'camera' || 'lens' || 'move' => 1.0,
    _ => 0.6,
  };
  return span != null && span > 0.1 && span < base ? span * 0.8 : base;
}

/// One still: the actions that fall on it, and when it is taken.
class CheckMoment {
  /// What it is called in the file name: the actions' kinds joined with `+`,
  /// or `first` and `last`.
  final String name;

  /// The word time of its first action, in seconds.
  final double at;

  /// When the still is taken: [at] plus the longest [shotOffset], kept
  /// inside the video.
  final double shot;

  /// The actions on it.
  final List<CheckAction> actions;

  /// A moment.
  const CheckMoment(this.name, this.at, this.shot, this.actions);
}

/// The stills to take for [actions]: one per word time, actions within
/// [together] seconds of each other sharing one, between a first frame and
/// a last one, in order. [length] is the video's, [frame] one frame's.
List<CheckMoment> checkMoments(
  List<CheckAction> actions, {
  required double length,
  required double frame,
  double together = 0.05,
}) {
  final sorted = [...actions]..sort((a, b) => a.at.compareTo(b.at));
  final groups = <List<CheckAction>>[];
  for (final a in sorted) {
    if (groups.isNotEmpty && a.at - groups.last.first.at <= together) {
      groups.last.add(a);
    } else {
      groups.add([a]);
    }
  }
  final end = length > frame ? length - frame : 0.0;
  double within(double t) => t < 0 ? 0 : (t > end ? end : t);
  return [
    CheckMoment('first', 0, 0, const []),
    for (final g in groups)
      CheckMoment(
        {for (final a in g) a.kind}.join('+'),
        g.first.at,
        within(g.first.at + g.map(shotOffset).reduce((a, b) => a > b ? a : b)),
        g,
      ),
    CheckMoment('last', end, end, const []),
  ];
}

/// The file name of still [n] of [moment]: `03-tap-12.4s.png`.
String checkFileName(int n, CheckMoment moment) =>
    '${n.toString().padLeft(2, '0')}-${moment.name}-'
    '${moment.at.toStringAsFixed(1)}s.png';

/// Something the engine found wrong at a moment.
class CheckFinding {
  /// Which kind, one of [CheckCode]'s.
  final String code;

  /// When, in seconds on the video's clock.
  final double at;

  /// What is wrong, in words.
  final String message;

  /// A finding.
  const CheckFinding(this.code, this.at, this.message);

  /// This finding as JSON.
  Map<String, Object?> toJson() => {'code': code, 'at': at, 'message': message};

  /// Reads [toJson].
  factory CheckFinding.fromJson(Map<String, Object?> j) => CheckFinding(
    '${j['code']}',
    (j['at']! as num).toDouble(),
    '${j['message']}',
  );
}

/// A still taken, with the actions on it and what was found wrong there.
class CheckStill {
  /// Its place in the report, from 0.
  final int n;

  /// Its file, beside the report.
  final String file;

  /// What it is called: its actions' kinds, `first` or `last`.
  final String name;

  /// The word time, and when the still was taken, in seconds.
  final double at, shot;

  /// The actions on it.
  final List<CheckAction> actions;

  /// What was found wrong at it.
  final List<CheckFinding> findings;

  /// A still.
  const CheckStill({
    required this.n,
    required this.file,
    required this.name,
    required this.at,
    required this.shot,
    this.actions = const [],
    this.findings = const [],
  });

  /// This still as JSON.
  Map<String, Object?> toJson() => {
    'n': n,
    'file': file,
    'name': name,
    'at': at,
    'shot': shot,
    'actions': [for (final a in actions) a.toJson()],
    'findings': [for (final f in findings) f.toJson()],
  };

  /// Reads [toJson].
  factory CheckStill.fromJson(Map<String, Object?> j) => CheckStill(
    n: j['n']! as int,
    file: '${j['file']}',
    name: '${j['name']}',
    at: (j['at']! as num).toDouble(),
    shot: (j['shot']! as num).toDouble(),
    actions: [
      for (final a in (j['actions'] as List).cast<Map<String, Object?>>())
        CheckAction.fromJson(a),
    ],
    findings: [
      for (final f in (j['findings'] as List).cast<Map<String, Object?>>())
        CheckFinding.fromJson(f),
    ],
  );
}

/// A reel checked in one format: its stills and what was found.
class CheckReport {
  /// The reel and the format.
  final String reel, format;

  /// The video's length in seconds.
  final double length;

  /// The stills, in order.
  final List<CheckStill> stills;

  /// A report.
  const CheckReport({
    required this.reel,
    required this.format,
    required this.length,
    required this.stills,
  });

  /// Every finding, in the order of the stills.
  List<CheckFinding> get problems => [for (final s in stills) ...s.findings];

  /// This report as JSON.
  Map<String, Object?> toJson() => {
    'reel': reel,
    'format': format,
    'length': length,
    'stills': [for (final s in stills) s.toJson()],
  };

  /// Reads [toJson].
  factory CheckReport.fromJson(Map<String, Object?> j) => CheckReport(
    reel: '${j['reel']}',
    format: '${j['format']}',
    length: (j['length']! as num).toDouble(),
    stills: [
      for (final s in (j['stills'] as List).cast<Map<String, Object?>>())
        CheckStill.fromJson(s),
    ],
  );

  /// Reads a report from its JSON text.
  factory CheckReport.parse(String text) =>
      CheckReport.fromJson((jsonDecode(text) as Map).cast<String, Object?>());
}

/// [t] seconds as `12.4 s`.
String checkTime(double t) => '${t.toStringAsFixed(1)} s';

/// What a finding says, with the line and word it is on: a line of text for
/// the terminal.
String checkProblemLine(CheckStill still, CheckFinding f) {
  final on = still.actions.where((a) => a.say != null).firstOrNull;
  final where = on == null
      ? ''
      : '  (line ${on.line! + 1}: "${_plain(on.say!)}"'
            '${on.word == null ? '' : ', on "${on.word}"'})';
  return '${checkTime(f.at)}  ${f.message}$where';
}

String _plain(String say) => say.replaceAll('[', '').replaceAll(']', '');

/// The terminal's summary of [report]: one line, then a line per problem.
List<String> checkSummary(CheckReport report, {String? page}) {
  final problems = report.problems;
  return [
    '${problems.isEmpty ? '✓' : '✗'} ${report.reel} ${report.format}: '
        '${report.stills.length} stills, '
        '${problems.isEmpty ? 'no problems' : '${problems.length} '
                  'problem${problems.length == 1 ? '' : 's'}'}'
        '${page == null ? '' : '  $page'}',
    for (final s in report.stills)
      for (final f in s.findings) '  ✗ ${checkProblemLine(s, f)}',
  ];
}

String _esc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// A line as HTML with its anchors (the bracketed words) marked.
String _sayHtml(String say) {
  final out = StringBuffer();
  var rest = say;
  while (true) {
    final open = rest.indexOf('[');
    final close = open < 0 ? -1 : rest.indexOf(']', open);
    if (open < 0 || close < 0) break;
    out
      ..write(_esc(rest.substring(0, open)))
      ..write('<mark>${_esc(rest.substring(open + 1, close))}</mark>');
    rest = rest.substring(close + 1);
  }
  return (out..write(_esc(rest))).toString();
}

/// The one page for [report]: the problems first, then every still with
/// its line, its word and its actions. Opens straight in a browser, beside
/// the PNGs it names.
String checkIndexHtml(CheckReport report) {
  final problems = report.problems;
  final b = StringBuffer()
    ..writeln('<!doctype html>')
    ..writeln('<html lang="en"><head><meta charset="utf-8">')
    ..writeln(
      '<meta name="viewport" content="width=device-width, initial-scale=1">',
    )
    ..writeln(
      '<title>Check: ${_esc(report.reel)} ${_esc(report.format)}</title>',
    )
    ..writeln(_style)
    ..writeln('</head><body>')
    ..writeln(
      '<h1>${_esc(report.reel)} <small>${_esc(report.format)} · '
      '${checkTime(report.length)} · ${report.stills.length} stills</small>'
      '</h1>',
    );
  if (problems.isEmpty) {
    b.writeln('<p class="ok">No problems found by the engine.</p>');
  } else {
    b.writeln(
      '<section class="problems"><h2>${problems.length} '
      'problem${problems.length == 1 ? '' : 's'}</h2><ul>',
    );
    for (final s in report.stills) {
      for (final f in s.findings) {
        b.writeln(
          '<li><a href="#s${s.n}">${checkTime(f.at)}</a> '
          '<code>${_esc(f.code)}</code> ${_esc(f.message)}</li>',
        );
      }
    }
    b.writeln('</ul></section>');
  }
  b.writeln('<div class="grid">');
  for (final s in report.stills) {
    b.writeln(
      '<figure id="s${s.n}"${s.findings.isEmpty ? '' : ' class="bad"'}>'
      '<a href="${_esc(s.file)}"><img src="${_esc(s.file)}" loading="lazy" '
      'alt="${_esc(s.name)} at ${checkTime(s.at)}"></a><figcaption>'
      '<b>${s.n.toString().padLeft(2, '0')} · ${_esc(s.name)}</b> '
      '<span>${checkTime(s.at)}'
      '${s.shot == s.at ? '' : ', shown at ${checkTime(s.shot)}'}</span>',
    );
    for (final a in s.actions) {
      b.writeln(
        '<div class="act"><code>${_esc(a.kind)}</code>'
        '${a.press ? ' <em>press</em>' : ''}'
        '${a.target == null ? '' : ' ${_esc(a.target!)}'}</div>',
      );
    }
    final line = s.actions.where((a) => a.say != null).firstOrNull;
    if (line != null) {
      b.writeln(
        '<p class="say">Line ${line.line! + 1}: ${_sayHtml(line.say!)}</p>',
      );
    }
    for (final f in s.findings) {
      b.writeln('<p class="finding">${_esc(f.message)}</p>');
    }
    b.writeln('</figcaption></figure>');
  }
  b
    ..writeln('</div>')
    ..writeln('</body></html>');
  return b.toString();
}

const _style = '''<style>
:root { color-scheme: dark; }
body { margin: 0; padding: 24px 16px 48px; background: #0f0f10; color: #eee;
  font: 14px/1.45 system-ui, sans-serif; }
h1 { font-size: 20px; margin: 0 0 16px; }
h1 small { font-weight: 400; color: #999; font-size: 14px; }
h2 { font-size: 16px; margin: 0 0 8px; }
.ok { color: #6fcf8a; }
.problems { border: 1px solid #a33; background: #2a1212; padding: 12px 16px;
  margin-bottom: 20px; }
.problems a { color: #ff9b9b; }
.grid { display: grid; gap: 16px;
  grid-template-columns: repeat(auto-fill, minmax(280px, 1fr)); }
figure { margin: 0; background: #17171a; border: 1px solid #2a2a2e; }
figure.bad { border-color: #c44; }
figure img { display: block; width: 100%; height: auto; background: #000; }
figcaption { padding: 8px 10px 10px; }
figcaption span { color: #999; }
code { background: #26262b; padding: 0 4px; border-radius: 3px; }
.act { margin-top: 4px; }
.say { margin: 6px 0 0; color: #bbb; }
mark { background: #4a3d12; color: #ffd97a; padding: 0 2px; }
.finding { margin: 6px 0 0; color: #ff8a8a; }
</style>''';
