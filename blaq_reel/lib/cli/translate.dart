import 'dart:convert';
import 'dart:io';

import '../src/narration/languages.dart';
import '../src/narration/model.dart';
import '../src/narration/variant_files.dart';
import '../src/narration/variants.dart';
import 'ai.dart';
import 'app_strings.dart';
import 'claude_run.dart';
import 'narration_check.dart';
import 'narration_draft.dart';
import 'project.dart';

/// One language of a reel, as translated: the language file to write, and
/// what is still wrong with it.
class Translation {
  /// The language: `fr`.
  final String lang;

  /// The language file, ready to save as `app_reels/specs/<reel>.<lang>.json`.
  final Map<String, Object?> overlay;

  /// What breaks the rules, after the one retry; empty when it is clean.
  final List<DraftProblem> problems;

  /// Whether the problems of a first answer were sent back.
  final bool retried;

  /// Why the voice is not the reel's own provider, when it had to change.
  final String? voiceNote;

  /// A translation.
  const Translation(
    this.lang,
    this.overlay, {
    this.problems = const [],
    this.retried = false,
    this.voiceNote,
  });

  /// As the studio reports it.
  Map<String, Object?> toJson() => {
    'lang': lang,
    'name': languageName(lang),
    'problems': [for (final p in problems) p.toJson()],
    'retried': retried,
    'voiceNote': voiceNote,
  };
}

/// Translates a narrated reel with the person's own Claude Code, as the
/// drafter drafts one: what is said, line by line, for speech in the new
/// language, with every anchor moved onto the words its action should land
/// on there, the text the screen shows put as the app would show it there,
/// and the step names, the intro, the end card and the hooks translated.
///
/// Claude answers only words. The rest is BlaqReel's: each line keeps its
/// screen, hold and look; each `do` keeps its actions under the translated
/// anchor; a part named by its text is renamed from the app's own ARB files.
/// What comes back is checked by [checkTranslation], sent back once with its
/// problems, and returned with whatever is left.
class Translator {
  /// The app.
  final Project project;

  /// Told of every step of every Claude run.
  final void Function(ClaudeRun run)? onUpdate;

  /// How Claude is asked: `claude -p`, or a stand-in in tests.
  final AskClaude ask;

  /// The app's own words, by language.
  final AppStrings strings;

  /// A translator.
  Translator(this.project, {this.onUpdate, AskClaude? ask, AppStrings? strings})
    : ask = ask ?? _claude(project, onUpdate),
      strings = strings ?? AppStrings.read(project);

  /// `claude -p` with no tools, at medium effort, without the person's MCP
  /// servers: a translation needs only the prompt.
  static AskClaude _claude(
    Project project,
    void Function(ClaudeRun run)? onUpdate,
  ) => (prompt, {required task, required pictures}) async {
    final run = await runClaude(
      project,
      task: task,
      prompt: prompt,
      args: const ['--strict-mcp-config', '--effort', 'medium', '--tools', ''],
      timeout: const Duration(minutes: 6),
      onUpdate: onUpdate,
    );
    if (!run.ok) {
      throw CliError('Claude did not answer: ${run.error ?? run.result}');
    }
    return run;
  };

  /// The prompt to translate [english] (a narrated spec) into [lang].
  ///
  /// With [fix], the problems found in [last] (the answer before) are sent
  /// back with it, to be put right.
  String prompt(
    Map<String, Object?> english,
    String lang, {
    String copy = '',
    List<DraftProblem> fix = const [],
    Map<String, Object?>? last,
  }) {
    final from = languageName(specLanguage(english));
    final to = '${languageName(lang)} ($lang)';
    final tone =
        (english['voice'] as Map?)?['tone'] ?? NarrationBrief.defaultTone;
    final pairs = strings.pairs(strings.template, lang);
    final open = english['open'], end = english['end'];
    final thumb = english['thumbnail'];
    final hooks = hooksOf(english);
    final words = NarrationScript.fromSpec(english)?.words.length ?? 0;
    return '''
You are translating the script of a narrated video for the Flutter app "${project.name}" from $from into $to. BlaqReel makes the video from the app's real screens: a voice reads the script, and what happens on the screen (a finger taps, text is typed, the camera closes in on a part, the next screen arrives) fires on the words in [brackets].

Translate for speech: what a native speaker would say aloud in a product video, in the same tone ($tone), not word for word. Keep each line one breath, about as long as the original: the script has $words words, and yours should have about as many (up to a fifth more is fine).

The rules.
- One translation for each line, in order. Every bracketed phrase of a line becomes one bracketed phrase of yours, round the words the same action should land on in $to: the word for the thing tapped, typed or pointed at, said at the moment it happens. Write the brackets into your "say" itself, as the original does ("Tap [Save]." becomes, in French, "Touchez [Enregistrer]."). Keep the number of brackets; never nest them.
- "anchors" maps each original bracketed phrase, letter for letter, to yours, letter for letter as it stands between your brackets. It does not replace the brackets in "say".
- Numbers and money in "say" are words, as a $to voice says them: never digits, symbols or abbreviations.
- "shown" maps each text the screen shows (typed into a field, or a label that pops up) to that text as the app shows it in $to: its own words for its labels (listed below), figures written the $to way (the decimal mark, how thousands are grouped, where the currency sign goes), the currency itself kept. Names of people, shops and places stay as they are.
- "chapter" is a step's name: two to four words.
- Claim nothing the original does not, and leave nothing out.
${_pairs(pairs, from, to)}${copy.trim().isEmpty ? '' : '\nWhat the app does, in its own words (for its terms):\n${copy.trim()}\n'}
The script, line by line (what each bracketed phrase does, and what each line's screen shows, is there to help you place the brackets):
${_lines((english['lines'] as List?) ?? const [])}
${hooks.isEmpty ? '' : '\nAlternative openings ("hooks"), each translated the same way:\n${[for (final (i, h) in hooks.indexed) 'Hook ${i + 1}:\n${_lines(h.lines)}'].join('\n')}\n'}${open is Map && open['lines'] is List ? '\nThe intro\'s lines, shown before the voice: ${jsonEncode(open['lines'])}\n' : ''}${end is Map && end['line'] is String ? '\nThe end card\'s line: ${jsonEncode(end['line'])}\n' : ''}${thumb is Map && thumb['title'] is String ? '\nThe poster image\'s title: ${jsonEncode(thumb['title'])}\n' : ''}
${_fix(fix, last)}Reply with one JSON object and nothing else: no code fence, no commentary.
{
  "lines": [{"say": "… [your phrase] …", "anchors": {"original phrase": "your phrase"}, "shown": {"original text": "your text"}, "chapter": "…"}],
${hooks.isEmpty ? '' : '  "hooks": [{"lines": [the same shape as "lines"]}],\n'}${open is Map && open['lines'] is List ? '  "open": ["…"],\n' : ''}${end is Map && end['line'] is String ? '  "end": "…",\n' : ''}${thumb is Map && thumb['title'] is String ? '  "title": "…",\n' : ''}  "names": ["names the voice says that a listener could mishear"]
}
"anchors", "shown" and "chapter" only where the original line has them.
''';
  }

  static String _pairs(Map<String, String> pairs, String from, String to) =>
      pairs.isEmpty
      ? ''
      : '\nThe app\'s own words in $from and in $to, from its translations. '
            'Use them for anything the screen says:\n'
            '${[for (final e in pairs.entries.take(120)) '${jsonEncode(e.key)} → ${jsonEncode(e.value)}'].join('\n')}\n';

  static String _lines(List<Object?> lines) {
    final b = StringBuffer();
    for (final (i, l) in lines.indexed) {
      if (l is! Map) continue;
      b.writeln(
        '${i + 1}. ${jsonEncode({'say': l['say'], if (l['chapter'] != null) 'chapter': l['chapter']})}',
      );
      final doMap = l['do'];
      if (doMap is Map) {
        for (final e in doMap.entries) {
          b.writeln('   [${e.key}]: ${_does(e.value)}');
        }
      }
      final shown = _shown(doMap);
      if (shown.isNotEmpty) b.writeln('   shown: ${jsonEncode(shown)}');
    }
    return b.toString().trimRight();
  }

  /// What an anchor's actions do, in a few words.
  static String _does(Object? acts) {
    if (acts is! Map) return 'nothing';
    String part(Object? t) => t is Map
        ? '${t['type'] ?? 'a part'}${t['text'] == null ? '' : ' "${t['text']}"'}'
        : 'a place on the screen';
    return [
      for (final e in acts.entries)
        switch ('${e.key}') {
          'tap' => 'taps ${part(e.value)}',
          'type' =>
            'types into ${part(e.value is Map ? (e.value as Map)['into'] : null)}',
          'focus' => 'points at ${part(e.value)}',
          'lift' => 'lifts ${part(e.value)}',
          'move' => 'moves ${part(e.value)}',
          'camera' => 'moves the camera',
          'lens' => 'changes the focus',
          'go' => 'goes to the screen "${e.value}"',
          'count' => 'counts up a figure',
          'pill' => 'shows a label',
          'scroll' => 'scrolls',
          final k => k,
        },
    ].join(', then ');
  }

  /// The texts the screen shows in a line's [doMap]: typed text, pill labels.
  static List<String> _shown(Object? doMap) {
    final out = <String>[];
    if (doMap is! Map) return out;
    for (final acts in doMap.values) {
      if (acts is! Map) continue;
      for (final key in ['type', 'pill']) {
        final v = acts[key];
        final text = v is String ? v : (v is Map ? v['text'] : null);
        if (text is String && text.trim().isNotEmpty) out.add(text);
      }
    }
    return out;
  }

  static String _fix(List<DraftProblem> problems, Map<String, Object?>? last) =>
      problems.isEmpty
      ? ''
      : '''Your last answer broke these rules:
${problems.map((p) => '- $p').join('\n')}
${last == null ? '' : '\nYour last answer:\n${const JsonEncoder.withIndent(' ').convert(last)}\n'}
Answer again with the whole translation, every problem put right and nothing else changed that does not need to be.

''';

  /// Translates [english] (the narrated spec of [reel]) into [lang], checks
  /// it, and, if it breaks a rule, asks once more with the problems.
  ///
  /// Throws a [CliError] when Claude cannot be asked, or when neither answer
  /// can be read at all.
  Future<Translation> translate(
    Map<String, Object?> english,
    String lang, {
    required String reel,
    void Function(String message)? log,
  }) async {
    final copy = Drafter(project).copy();
    final first = await _attempt(
      prompt(english, lang, copy: copy),
      english,
      lang,
      reel,
      task: 'Translating into ${languageName(lang)}',
    );
    if (first.problems.isEmpty && first.overlay != null) {
      return first.result(lang);
    }
    log?.call(
      '${first.problems.length} '
      '${first.problems.length == 1 ? 'problem' : 'problems'} in the '
      '${languageName(lang)}; sending '
      '${first.problems.length == 1 ? 'it' : 'them'} back',
    );
    for (final p in first.problems) {
      log?.call('  - $p');
    }
    final _Attempt second;
    try {
      second = await _attempt(
        prompt(
          english,
          lang,
          copy: copy,
          fix: first.problems,
          last: first.answer,
        ),
        english,
        lang,
        reel,
        task: 'Fixing the ${languageName(lang)}',
      );
    } on CliError catch (e) {
      if (first.overlay == null) rethrow;
      return first.result(
        lang,
        retried: true,
        extra: [DraftProblem(null, 'retry', e.message)],
      );
    }
    if (second.overlay == null) {
      if (first.overlay == null) throw CliError(second.problems.first.message);
      return first.result(
        lang,
        retried: true,
        extra: [
          DraftProblem(
            null,
            'retry',
            'The corrected translation could not be read: '
                '${second.problems.first.message}',
          ),
        ],
      );
    }
    final kept =
        first.overlay == null || second.problems.length <= first.problems.length
        ? second
        : first;
    return kept.result(lang, retried: true);
  }

  Future<_Attempt> _attempt(
    String promptText,
    Map<String, Object?> english,
    String lang,
    String reel, {
    required String task,
  }) async {
    final run = await ask(promptText, task: task, pictures: false);
    final Map<String, Object?> answer;
    final ({Map<String, Object?> overlay, String? voiceNote}) built;
    try {
      answer = jsonObjectIn(run.result ?? '');
      built = assemble(english, lang, answer, reel: reel, strings: strings);
    } on FormatException catch (e) {
      return _Attempt(null, null, null, [
        DraftProblem(null, 'shape', e.message),
      ]);
    } on TypeError {
      return _Attempt(null, null, null, [
        const DraftProblem(
          null,
          'shape',
          'The answer has a value of the wrong kind: lines are objects, '
              '"anchors" and "shown" map text to text.',
        ),
      ]);
    }
    return _Attempt(
      built.overlay,
      answer,
      built.voiceNote,
      checkTranslation(english, mergeVariant(english, built.overlay)),
    );
  }

  /// The language file for Claude's [answer]: each of [english]'s lines with
  /// its words, anchors, shown text and chapter translated and everything
  /// else kept; its `do` re-keyed by the translated anchors, with typed text
  /// and labels as the answer shows them and parts named by their text
  /// renamed from [strings]; the voice for [lang] ([translatedVoice]); the
  /// intro, end card, poster title and hooks, where the reel has them.
  ///
  /// Throws a [FormatException] when the answer has no readable lines.
  static ({Map<String, Object?> overlay, String? voiceNote}) assemble(
    Map<String, Object?> english,
    String lang,
    Map<String, Object?> answer, {
    required String reel,
    AppStrings strings = AppStrings.none,
  }) {
    final pairs = strings.pairs(strings.template, lang);
    List<Map<String, Object?>> lines(List<Object?> en, Object? got, String of) {
      if (got is! List) throw FormatException('The answer has no "$of".');
      return [
        for (final (i, l) in en.indexed)
          if (l is Map)
            _line(
              l.cast<String, Object?>(),
              i < got.length && got[i] is Map
                  ? (got[i] as Map).cast<String, Object?>()
                  : const {},
              pairs,
            ),
      ];
    }

    final voice = translatedVoice(
      lang,
      (english['voice'] as Map?)?.cast<String, Object?>() ?? const {},
    );
    final names = <String>{
      for (final n in [
        ...(voice.voice['names'] as List? ?? const []),
        ...(answer['names'] as List? ?? const []),
      ])
        if (n is String && n.trim().isNotEmpty) n.trim(),
    }.take(12).toList();
    final open = english['open'], end = english['end'];
    final thumb = english['thumbnail'];
    final hooks = hooksOf(english);
    final gotHooks = answer['hooks'] is List
        ? answer['hooks']! as List
        : const <Object?>[];
    String text(Object? v) => v is String ? v.trim() : '';
    final overlay = <String, Object?>{
      'variantOf': reel,
      'language': lang,
      'source': translationSource(english),
      'voice': {...voice.voice, if (names.isNotEmpty) 'names': names},
      'lines': lines(
        (english['lines'] as List?) ?? const [],
        answer['lines'],
        'lines',
      ),
      if (open is Map && open['lines'] is List && answer['open'] is List)
        'open': {
          'lines': [for (final l in answer['open']! as List) text(l)],
        },
      if (end is Map && end['line'] is String && text(answer['end']).isNotEmpty)
        'end': {'line': text(answer['end'])},
      if (thumb is Map &&
          thumb['title'] is String &&
          text(answer['title']).isNotEmpty)
        'thumbnail': {'title': text(answer['title'])},
      if (hooks.isNotEmpty)
        'hooks': [
          for (final (i, h) in hooks.indexed)
            ReelHook(
              lines(
                h.lines,
                i < gotHooks.length && gotHooks[i] is Map
                    ? (gotHooks[i] as Map)['lines']
                    : null,
                'hooks',
              ),
              replaces: h.replaces,
            ).toJson(),
        ],
    };
    return (overlay: overlay, voiceNote: voice.note);
  }

  static Map<String, Object?> _line(
    Map<String, Object?> en,
    Map<String, Object?> got,
    Map<String, String> pairs,
  ) {
    String text(Object? v) => v is String ? v.trim() : '';
    final anchors = (got['anchors'] as Map?)?.cast<String, Object?>() ?? {};
    final shown = (got['shown'] as Map?)?.cast<String, Object?>() ?? {};
    String show(String t) => shown[t] is String ? text(shown[t]) : t;
    Object? part(Object? t) {
      if (t is! Map || t['text'] is! String) return t;
      final to = remapText(t['text']! as String, pairs);
      return to == null ? t : {...t, 'text': to};
    }

    Object? acts(Object? a) {
      if (a is! Map) return a;
      return {
        for (final e in a.entries)
          '${e.key}': switch ('${e.key}') {
            'type' || 'pill' when e.value is String => show(e.value! as String),
            'type' || 'pill' when e.value is Map => {
              ...(e.value! as Map).cast<String, Object?>(),
              if ((e.value! as Map)['text'] is String)
                'text': show((e.value! as Map)['text']! as String),
              if ((e.value! as Map)['into'] != null)
                'into': part((e.value! as Map)['into']),
              if ((e.value! as Map)['at'] != null)
                'at': part((e.value! as Map)['at']),
            },
            'tap' || 'focus' || 'lift' || 'move' => part(e.value),
            'count' when e.value is Map && (e.value! as Map)['part'] != null =>
              {
                ...(e.value! as Map).cast<String, Object?>(),
                'part': part((e.value! as Map)['part']),
              },
            _ => e.value,
          },
      };
    }

    final doMap = en['do'];
    String label(Object? k) =>
        text(anchors['$k']).isEmpty ? '$k' : text(anchors['$k']);
    return {
      for (final e in en.entries)
        if (!const {'say', 'do', 'chapter'}.contains(e.key)) e.key: e.value,
      'say': bracketAnchors(text(got['say']), [
        if (doMap is Map)
          for (final k in doMap.keys) label(k),
      ]),
      if (doMap is Map && doMap.isNotEmpty)
        'do': {for (final e in doMap.entries) label(e.key): acts(e.value)},
      if (en['chapter'] != null)
        'chapter': text(got['chapter']).isEmpty
            ? en['chapter']
            : text(got['chapter']),
    };
  }
}

class _Attempt {
  final Map<String, Object?>? overlay;
  final Map<String, Object?>? answer;
  final String? voiceNote;
  final List<DraftProblem> problems;

  _Attempt(this.overlay, this.answer, this.voiceNote, this.problems);

  Translation result(
    String lang, {
    bool retried = false,
    List<DraftProblem> extra = const [],
  }) {
    final all = [...problems, ...extra];
    return Translation(
      lang,
      {
        ...overlay!,
        if (all.isNotEmpty) 'problems': [for (final p in all) '$p'],
      },
      problems: all,
      retried: retried,
      voiceNote: voiceNote,
    );
  }
}

/// [say] with each of [labels] in brackets: one already bracketed stays as
/// it is, and one written without brackets is bracketed where it stands,
/// when it is there exactly once as whole words and outside any brackets.
/// Claude sometimes maps an anchor and forgets to bracket it in the line; a
/// label that is not there, or there twice, is left for the check to name.
String bracketAnchors(String say, Iterable<String> labels) {
  var out = say;
  for (final l in labels) {
    if (l.isEmpty || out.contains('[$l]')) continue;
    final at = [
      for (final m in RegExp(
        '(?<![\\p{L}\\p{N}])${RegExp.escape(l)}(?![\\p{L}\\p{N}])',
        unicode: true,
      ).allMatches(out))
        if ('['.allMatches(out.substring(0, m.start)).length ==
            ']'.allMatches(out.substring(0, m.start)).length)
          m,
    ];
    if (at.length != 1) continue;
    final m = at.single;
    out = '${out.substring(0, m.start)}[$l]${out.substring(m.end)}';
  }
  return out;
}

/// What is wrong with [translated] (a reel's spec with its language laid
/// over it) beside [english], the reel it was translated from: nothing,
/// when it is good.
///
/// Every line is there, in order, with the anchors the original acts on:
/// every `do` key is a bracketed phrase of the line's `say`, and the
/// brackets pair and do not nest. `say` has no digits; typed text that had
/// figures still has them; a line that starts a chapter still names one;
/// and the words come to about as many as the original's (0.7 to 1.45
/// times, and no line more than 1.6 times its original and three words).
/// Hooks are checked the same way, as `Hook 2, line 1: …`.
List<DraftProblem> checkTranslation(
  Map<String, Object?> english,
  Map<String, Object?> translated,
) {
  final out = <DraftProblem>[];
  void lines(List<Object?> en, List<Object?> tr, String? hook) {
    void add(int? line, String rule, String message) => out.add(
      DraftProblem(
        hook == null ? line : null,
        rule,
        hook == null
            ? message
            : '$hook${line == null ? '' : ', line ${line + 1}'}: $message',
      ),
    );
    if (tr.length != en.length) {
      add(
        null,
        'shape',
        'The translation has ${tr.length} lines and the original '
            '${en.length}: give one for each.',
      );
    }
    for (var i = 0; i < en.length && i < tr.length; i++) {
      final e = en[i], t = tr[i];
      if (e is! Map || t is! Map) continue;
      final say = '${t['say'] ?? ''}';
      if (say.trim().isEmpty) {
        add(i, 'shape', 'It has no "say".');
        continue;
      }
      var depth = 0, bad = false;
      for (final c in say.split('')) {
        if (c == '[') depth++;
        if (c == ']') depth--;
        if (depth < 0 || depth > 1) bad = true;
      }
      if (bad || depth != 0) {
        add(i, 'brackets', 'Its brackets do not pair: "$say".');
        continue;
      }
      final labels = {
        for (final m in RegExp(r'\[([^\]]+)\]').allMatches(say)) m[1]!,
      };
      final doMap = t['do'];
      if (doMap is Map) {
        for (final k in doMap.keys) {
          if (!labels.contains('$k')) {
            add(
              i,
              'anchor',
              'The action on "$k" has no bracketed phrase to land on: put '
                  '[$k] round those words in "$say", or map the original to '
                  'the phrase you bracketed.',
            );
          }
        }
      }
      if (RegExp(r'\d').hasMatch(say)) {
        add(
          i,
          'speech',
          'It has digits: write numbers and money as words, for the voice.',
        );
      }
      final enDo = e['do'], trDo = t['do'];
      if (enDo is Map && trDo is Map) {
        final a = enDo.values.toList(), b = trDo.values.toList();
        for (var k = 0; k < a.length && k < b.length; k++) {
          for (final key in ['type', 'pill']) {
            final x = _textOf(a[k], key), y = _textOf(b[k], key);
            if (x != null &&
                RegExp(r'\d').hasMatch(x) &&
                (y == null || !RegExp(r'\d').hasMatch(y))) {
              add(
                i,
                'typed',
                'The screen shows "$x"; shown as "${y ?? ''}" it lost its '
                    'figures. Show it as the app does, in figures.',
              );
            }
          }
        }
      }
      if (e['chapter'] != null && '${t['chapter'] ?? ''}'.trim().isEmpty) {
        add(i, 'chapter', 'The original starts a chapter here: name it.');
      }
      final ew = _words('${e['say'] ?? ''}'), tw = _words(say);
      if (tw > ew * 1.6 + 3) {
        add(
          i,
          'long',
          'It has $tw words for the original\'s $ew: say it in fewer, so it '
              'fits the same moment.',
        );
      }
    }
  }

  lines(
    (english['lines'] as List?) ?? const [],
    (translated['lines'] as List?) ?? const [],
    null,
  );
  final a = hooksOf(english), b = hooksOf(translated);
  if (a.length != b.length) {
    out.add(
      DraftProblem(
        null,
        'shape',
        'The translation has ${b.length} hooks and the original ${a.length}.',
      ),
    );
  }
  for (var h = 0; h < a.length && h < b.length; h++) {
    lines(a[h].lines, b[h].lines, 'Hook ${h + 1}');
  }
  final en = NarrationScript.fromSpec(english)?.words.length ?? 0;
  final tr = NarrationScript.fromSpec(translated)?.words.length ?? 0;
  if (en > 0 && (tr < en * 0.7 || tr > en * 1.45)) {
    out.add(
      DraftProblem(
        null,
        'budget',
        'The translation has $tr words and the original $en: keep it to '
            'about as many (${(en * 0.7).ceil()} to ${(en * 1.45).floor()}), '
            'so it runs about as long.',
      ),
    );
  }
  return out;
}

String? _textOf(Object? acts, String key) {
  if (acts is! Map) return null;
  final v = acts[key];
  if (v is String) return v;
  if (v is Map && v['text'] is String) return v['text'] as String;
  return null;
}

int _words(String say) => say
    .replaceAll('[', '')
    .replaceAll(']', '')
    .split(RegExp(r'\s+'))
    .where((w) => w.isNotEmpty)
    .length;

/// What `translate` did with one language.
class TranslateOutcome {
  /// The language.
  final String lang;

  /// The language file, relative to the app's folder.
  final String file;

  /// The translation, or null when it was left as it was.
  final Translation? translation;

  /// Why it was left as it was, when it was.
  final String? skipped;

  /// An outcome.
  const TranslateOutcome(
    this.lang,
    this.file, {
    this.translation,
    this.skipped,
  });
}

/// The language tags in [arg] (`fr,de,pt`), lowercased, `_` read as `-`.
/// Throws a [FormatException] for one that is not a tag.
List<String> parseLanguages(String arg) {
  final out = <String>[];
  for (final raw in arg.split(',')) {
    final t = raw.trim().toLowerCase().replaceAll('_', '-');
    if (t.isEmpty) continue;
    if (!languageTag.hasMatch(t)) {
      throw FormatException(
        '"$raw" is not a language tag: use one like fr, de, pt or pt-br.',
      );
    }
    if (!out.contains(t)) out.add(t);
  }
  if (out.isEmpty) throw const FormatException('Name a language: --to fr.');
  return out;
}

/// Translates the narrated reel [reel] of [project] into each of [langs],
/// writing `app_reels/specs/<reel>.<lang>.json`. A language that is already
/// there is left alone unless [force] is given (and the output says whether
/// it is still the reel's current script). [translator] defaults to the
/// person's own Claude Code.
Future<List<TranslateOutcome>> translateReel(
  Project project,
  String reel,
  List<String> langs, {
  bool force = false,
  Translator? translator,
  void Function(String message)? log,
}) async {
  if (ReelVariant.parse(reel).isVariant) {
    throw CliError(
      'Translate the reel itself, not "$reel": `translate '
      '${ReelVariant.parse(reel).reel} --to …`.',
    );
  }
  final dir = '${project.reels}/specs';
  final Map<String, Object?>? english;
  try {
    english = readVariantSpec(dir, reel);
  } on FormatException catch (e) {
    throw CliError(e.message);
  }
  if (english == null) {
    throw CliError(
      'No reel "$reel": app_reels/specs/$reel.json does not exist.',
    );
  }
  if (NarrationScript.fromSpec(english) == null) {
    throw CliError(
      'app_reels/specs/$reel.json has no "lines": only a narrated reel can '
      'be translated.',
    );
  }
  final own = specLanguage(english);
  final t = translator ?? Translator(project);
  final out = <TranslateOutcome>[];
  for (final lang in langs) {
    final rel = 'app_reels/specs/$reel.$lang.json';
    if (lang == own) {
      out.add(TranslateOutcome(lang, rel, skipped: 'the reel is in $lang'));
      continue;
    }
    if (File(languageFile(dir, reel, lang)).existsSync() && !force) {
      out.add(
        TranslateOutcome(
          lang,
          rel,
          skipped: translationIsCurrent(dir, reel, lang)
              ? 'already there, and up to date (--force translates it again)'
              : 'already there, but the reel changed since it was '
                    'translated: --force translates it again',
        ),
      );
      continue;
    }
    if (!t.strings.has(lang)) {
      log?.call(
        t.strings.byLanguage.isEmpty
            ? 'The app has no translations (no ARB files), so its screens '
                  'stay in ${languageName(own)}; the voice and captions are in '
                  '${languageName(lang)}.'
            : 'The app has no ${languageName(lang)} strings, so its screens '
                  'stay in ${languageName(own)}; the voice and captions are in '
                  '${languageName(lang)}.',
      );
    }
    log?.call('Translating $reel into ${languageName(lang)} ($lang)…');
    final tr = await t.translate(english, lang, reel: reel, log: log);
    final file = File(languageFile(dir, reel, lang));
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(tr.overlay)}\n',
    );
    out.add(TranslateOutcome(lang, rel, translation: tr));
  }
  return out;
}
