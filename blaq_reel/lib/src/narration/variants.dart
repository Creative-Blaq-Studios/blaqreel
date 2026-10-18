/// Variants of a narrated reel: the same reel in another language, and with
/// another opening (a hook). Pure Dart, like the rest of the narration core,
/// so the command line, the engine and the studio name and build them alike.
///
/// A variant is named by its reel and its tags, joined by dots (a reel's own
/// name never has one): `promo.fr` is the French reel, `promo.hook2` the
/// reel with its second hook, `promo.fr.hook2` both. That name is what the
/// voice folder (`app_reels/voice/promo.fr/`) and the studio use.
///
/// A language lives beside its reel as `app_reels/specs/<reel>.<lang>.json`:
/// only what the language changes (the lines, the voice, the words of the
/// intro and the end card, the hooks), laid over the reel's own spec when it
/// is read ([mergeVariant]). Hooks live in the reel's spec, as `hooks`.
library;

import 'dart:convert';

import 'model.dart';
import '../fnv.dart';

/// A language tag as BlaqReel writes it: lowercase, a language and an
/// optional region or script (`fr`, `pt-br`, `zh-hant`).
final languageTag = RegExp(r'^[a-z]{2,3}(-[a-z0-9]{2,8})?$');

final _hookTag = RegExp(r'^hook([1-9][0-9]?)$');

/// A reel, and which of its variants: a language, a hook, or both.
class ReelVariant {
  /// The reel's own name: `promo`.
  final String reel;

  /// The language, or null for the reel's own.
  final String? lang;

  /// The hook, counted from 1, or null for the reel's own opening.
  final int? hook;

  /// A variant of [reel].
  const ReelVariant(this.reel, {this.lang, this.hook});

  /// Reads a name: `promo`, `promo.fr`, `promo.hook2`, `promo.fr.hook2`. A
  /// name whose tags are not a language and a hook, in that order, is taken
  /// whole as a reel's name.
  factory ReelVariant.parse(String id) {
    final parts = id.split('.');
    if (parts.length < 2 || parts.length > 3 || parts.first.isEmpty) {
      return ReelVariant(id);
    }
    String? lang;
    int? hook;
    var k = 1;
    if (languageTag.hasMatch(parts[k])) lang = parts[k++];
    if (k < parts.length) {
      final m = _hookTag.firstMatch(parts[k]);
      if (m == null) return ReelVariant(id);
      hook = int.parse(m[1]!);
      k++;
    }
    if (k != parts.length) return ReelVariant(id);
    return ReelVariant(parts.first, lang: lang, hook: hook);
  }

  /// The name: `promo.fr.hook2`.
  String get id => [reel, ?lang, if (hook != null) 'hook$hook'].join('.');

  /// Whether this is a variant rather than the reel itself.
  bool get isVariant => lang != null || hook != null;

  /// The same language with the reel's own opening: what a hook replaces
  /// lines of.
  ReelVariant get withoutHook => ReelVariant(reel, lang: lang);

  /// This variant with [hook].
  ReelVariant withHook(int hook) => ReelVariant(reel, lang: lang, hook: hook);

  /// The name of its files without the extension: the reel, the format when
  /// it is not the app's own, the hook, `-4k`, `-loop`, then the language,
  /// which always comes last: `promo-wide-hook2-4k.fr`.
  String stem({String? format, bool fourK = false, bool loop = false}) =>
      '$reel${format == null ? '' : '-$format'}'
      '${hook == null ? '' : '-hook$hook'}'
      '${fourK ? '-4k' : ''}${loop ? '-loop' : ''}'
      '${lang == null ? '' : '.$lang'}';

  @override
  bool operator ==(Object other) =>
      other is ReelVariant &&
      other.reel == reel &&
      other.lang == lang &&
      other.hook == hook;

  @override
  int get hashCode => Object.hash(reel, lang, hook);

  @override
  String toString() => id;
}

/// The keys of a language file that say what it is, not what the reel says:
/// never laid over the reel.
const variantMetaKeys = {'variantOf', 'source', 'problems'};

/// [base] with [overlay] laid over it: a map in both is merged key by key
/// (so `"end": {"line": "…"}` changes the end card's line and keeps its
/// look), anything else in [overlay] replaces [base]'s (a list whole). The
/// overlay's [variantMetaKeys] are left out; its `language` is kept. The
/// reel's `hooks` never carry over: a language has its own, or none.
Map<String, Object?> mergeVariant(
  Map<String, Object?> base,
  Map<String, Object?> overlay,
) {
  // Copies, so the merged spec can be changed without changing either.
  Object? copy(Object? v) => v is Map
      ? <String, Object?>{for (final e in v.entries) '${e.key}': copy(e.value)}
      : v is List
      ? [for (final x in v) copy(x)]
      : v;
  Object? merge(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return <String, Object?>{
        for (final e in a.entries) '${e.key}': copy(e.value),
        for (final e in b.entries) '${e.key}': merge(a['${e.key}'], e.value),
      };
    }
    return copy(b);
  }

  // A language's hooks are its own: the reel's would open it in the reel's
  // language.
  return {
    for (final e in base.entries)
      if (e.key != 'hooks') e.key: copy(e.value),
    for (final e in overlay.entries)
      if (!variantMetaKeys.contains(e.key)) e.key: merge(base[e.key], e.value),
  };
}

/// What [edited] (a variant as the studio edits it, [base] laid under it)
/// changes from [base]: the language file to save. Maps are compared key by
/// key; `language`, `lines` and [keep] are always written.
Map<String, Object?> overlayOf(
  Map<String, Object?> base,
  Map<String, Object?> edited, {
  Map<String, Object?> keep = const {},
}) {
  const same = _JsonEquality();
  Object? diff(Object? a, Object? b) {
    if (a is Map && b is Map) {
      final out = <String, Object?>{
        for (final e in b.entries)
          if (!same.equals(a[e.key], e.value))
            '${e.key}': diff(a[e.key], e.value),
      };
      return out;
    }
    return b;
  }

  return {
    ...keep,
    for (final e in edited.entries)
      if (const {'language', 'lines'}.contains(e.key) ||
          !same.equals(base[e.key], e.value))
        e.key: diff(base[e.key], e.value),
  };
}

/// Equality of decoded JSON: maps by key, lists by element.
class _JsonEquality {
  const _JsonEquality();

  bool equals(Object? a, Object? b) {
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final k in a.keys) {
        if (!b.containsKey(k) || !equals(a[k], b[k])) return false;
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!equals(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is num && b is num) return a == b;
    return a == b;
  }
}

/// The language a spec is in: its `language`, else English.
String specLanguage(Map<String, Object?> spec) {
  final l = spec['language'];
  return l is String && languageTag.hasMatch(l.toLowerCase())
      ? l.toLowerCase()
      : 'en';
}

/// The language part of [lang] alone (`pt` for `pt-br`): what whisper.cpp's
/// `-l` takes.
String baseLanguage(String lang) => lang.split('-').first;

/// [lang] as the parts of a Flutter `Locale`: `pt-br` is `pt` with country
/// `BR`, `zh-hant` is `zh` with script `Hant`.
({String language, String? script, String? country}) localeParts(String lang) {
  final p = lang.split('-');
  if (p.length < 2) return (language: p.first, script: null, country: null);
  final sub = p[1];
  if (sub.length == 4) {
    return (
      language: p.first,
      script: sub[0].toUpperCase() + sub.substring(1),
      country: null,
    );
  }
  return (language: p.first, script: null, country: sub.toUpperCase());
}

/// A hash of what a translation is made from in [spec]: each line's words,
/// anchors, typed text and chapter, the hooks, the intro's lines, the end
/// card's line and the poster's title. A language file keeps the hash of the
/// reel it was translated from as `source`, so a change to the reel shows.
String translationSource(Map<String, Object?> spec) {
  Map<String, Object?> line(Object? l) {
    final m = l is Map ? l : const <String, Object?>{};
    return {'say': m['say'], 'do': m['do'], 'chapter': m['chapter']};
  }

  final open = spec['open'], end = spec['end'], thumb = spec['thumbnail'];
  final text = jsonEncode({
    'lines': [for (final l in (spec['lines'] as List?) ?? const []) line(l)],
    'hooks': [
      for (final h in hooksOf(spec))
        {
          'replaces': h.replaces,
          'lines': [for (final l in h.lines) line(l)],
        },
    ],
    'open': open is Map ? open['lines'] : null,
    'end': end is Map ? end['line'] : null,
    'title': thumb is Map ? thumb['title'] : null,
  });
  var h = fnvOffset;
  for (final b in utf8.encode(text)) {
    h ^= b;
    h *= fnvPrime;
  }
  String half(int x) => (x & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0');
  return half(h >>> 32) + half(h);
}

// ── Hooks ──────────────────────────────────────────────────────────────

/// One alternative opening: [lines] in place of the reel's first [replaces].
class ReelHook {
  /// The lines it opens with, as a spec writes lines.
  final List<Map<String, Object?>> lines;

  /// How many of the reel's first lines it replaces.
  final int replaces;

  /// A hook.
  const ReelHook(this.lines, {this.replaces = 1});

  /// Reads one entry of `hooks`: a line (`{"say", "screen", "look", "do"}`)
  /// that replaces the first line, or `{"lines": [...], "replaces": 2}`.
  /// Either may give `replaces`; it is 1 when not given.
  factory ReelHook.fromJson(Map<String, Object?> j) {
    final r = j['replaces'];
    final replaces = r is num && r >= 1 ? r.toInt() : 1;
    final ls = j['lines'];
    if (ls is List) {
      return ReelHook([
        for (final l in ls)
          if (l is Map) l.cast<String, Object?>(),
      ], replaces: replaces);
    }
    return ReelHook([
      {...j}..remove('replaces'),
    ], replaces: replaces);
  }

  /// As a spec writes it: a line alone when it is one line replacing one.
  Map<String, Object?> toJson() => lines.length == 1 && replaces == 1
      ? lines.first
      : {'lines': lines, if (replaces != 1) 'replaces': replaces};

  /// What is said, all lines joined, brackets left out.
  String get text => [
    for (final l in lines) '${l['say'] ?? ''}',
  ].join(' ').replaceAll('[', '').replaceAll(']', '').trim();
}

/// The hooks of [spec], in order: its `hooks` list.
List<ReelHook> hooksOf(Map<String, Object?> spec) {
  final raw = spec['hooks'];
  if (raw is! List) return const [];
  return [
    for (final h in raw)
      if (h is Map) ReelHook.fromJson(h.cast<String, Object?>()),
  ];
}

/// [spec] opened with its hook [n] (counted from 1): the hook's lines in
/// place of the reel's first `replaces`, and no `hooks`. A hook line that
/// names no `screen` starts on the first replaced line's; the hook's first
/// line takes the first replaced line's `chapter` when it has none, so the
/// chapters stay. `hook` says which it is.
///
/// Throws a [FormatException] when there is no such hook or it would leave
/// the reel no line of its own.
Map<String, Object?> withHook(Map<String, Object?> spec, int n) {
  final hooks = hooksOf(spec);
  if (n < 1 || n > hooks.length) {
    throw FormatException(
      hooks.isEmpty
          ? 'The reel has no hooks.'
          : 'There is no hook $n: the reel has ${hooks.length} '
                '(1 to ${hooks.length}).',
    );
  }
  final hook = hooks[n - 1];
  final lines = [
    for (final l in (spec['lines'] as List?) ?? const [])
      if (l is Map) l.cast<String, Object?>(),
  ];
  if (hook.lines.isEmpty) throw FormatException('Hook $n has no lines.');
  if (hook.replaces >= lines.length) {
    throw FormatException(
      'Hook $n replaces ${hook.replaces} lines, and the reel has '
      '${lines.length}: a hook leaves at least one line of the reel.',
    );
  }
  final first = lines.first;
  final opened = [
    for (final (i, l) in hook.lines.indexed)
      {
        ...l,
        if (l['screen'] == null || '${l['screen']}'.isEmpty)
          'screen': first['screen'],
        if (i == 0 && l['chapter'] == null && first['chapter'] != null)
          'chapter': first['chapter'],
      },
  ];
  return {
    for (final e in spec.entries)
      if (e.key != 'hooks' && e.key != 'lines') e.key: e.value,
    'lines': [...opened, ...lines.skip(hook.replaces)],
    'hook': n,
  };
}

/// The times of a reel opened with a hook: the hook's own lines as heard
/// ([hook], whose lines count from 0 and whose times are on the new take's
/// clock), then the rest of the reel as [base] timed it, each line moved
/// from where it lay in the reel's take ([baseStarts]) to where it lies in
/// the new one ([starts]). [replaced] is how many of the reel's lines the
/// hook took the place of.
///
/// So the reel after the hook keeps every word time it was heard at, later
/// or earlier by exactly what the hook's length changed.
Timing hookTiming({
  required Timing base,
  required List<double> baseStarts,
  required int replaced,
  required Timing hook,
  required List<double> starts,
  required String source,
  required double length,
  String? audio,
}) {
  final hookLines = starts.length - (baseStarts.length - replaced);
  final words = <WordTime>[
    for (final w in hook.words)
      if (w.line < hookLines) w,
  ];
  var replacedWords = 0;
  for (final w in base.words) {
    if (w.line < replaced) {
      replacedWords++;
      continue;
    }
    final to = w.line - replaced + hookLines;
    final by = starts[to] - baseStarts[w.line];
    words.add(WordTime(w.w, w.s + by, w.e + by, to, w.index));
  }
  final restMatched = base.matched == null
      ? null
      : (base.matched! - replacedWords).clamp(0, base.words.length);
  return Timing(
    source: source,
    audio: audio,
    length: length,
    matched: hook.matched == null || restMatched == null
        ? null
        : hook.matched! + restMatched,
    heard: hook.heard,
    words: words,
  );
}
