import 'dart:convert';
import 'dart:io';

import '../src/narration/model.dart';
import 'ai.dart';
import 'claude_run.dart';
import 'hook_draft.dart';
import 'narration_check.dart';
import 'narration_inventory.dart';
import 'project.dart';

/// What the person asks the narration drafter for.
class NarrationBrief {
  /// The arcs a draft can take.
  static const arcs = ['walkthrough', 'explainer'];

  /// The formats a draft can be written for.
  static const formats = ['wide', 'vertical', 'square', 'portrait'];

  /// The tone when none is given.
  static const defaultTone = 'warm, plain, unhurried, like showing a friend';

  /// What the reel shows, who it is for, the one thing to remember.
  final String brief;

  /// `walkthrough` (one task, step by step) or `explainer` (one idea).
  final String arc;

  /// How long it should run, in seconds.
  final double seconds;

  /// Words a minute: with [seconds], how many words the script has.
  final double pace;

  /// How the voice sounds.
  final String tone;

  /// The format the reel is for.
  final String format;

  /// The spec the reel has now, if it has one: its voice, look, music and
  /// end card carry over to the draft.
  final Map<String, Object?>? start;

  /// Whether to revise [start]'s lines instead of writing new ones.
  final bool revise;

  /// How many alternative openings to draft beside the script, as the
  /// spec's `hooks` (0 for none).
  final int hooks;

  /// A request.
  const NarrationBrief({
    required this.brief,
    this.arc = 'walkthrough',
    this.seconds = 30,
    this.pace = 150,
    this.tone = defaultTone,
    this.format = 'wide',
    this.start,
    this.revise = false,
    this.hooks = 0,
  });

  /// Reads a studio request: `brief`, `arc`, `seconds`, `pace`, `tone`,
  /// `format`, `revise`, with [start] the reel's spec. Throws a
  /// [FormatException] saying what is wrong.
  factory NarrationBrief.fromJson(
    Map<String, Object?> j, {
    Map<String, Object?>? start,
  }) {
    final tone = '${j['tone'] ?? ''}'.trim();
    final brief = NarrationBrief(
      brief: '${j['brief'] ?? ''}'.trim(),
      arc: '${j['arc'] ?? 'walkthrough'}',
      seconds: (j['seconds'] as num?)?.toDouble() ?? 30,
      pace: (j['pace'] as num?)?.toDouble() ?? 150,
      tone: tone.isEmpty ? defaultTone : tone,
      format: '${j['format'] ?? 'wide'}',
      start: start,
      revise: j['revise'] == true,
      hooks: (j['hooks'] as num?)?.toInt() ?? 0,
    )..validate();
    return brief;
  }

  /// The words, lines and length this asks for.
  LengthTarget get target => LengthTarget(seconds, pace);

  /// Throws a [FormatException] saying what is wrong with the request.
  void validate() {
    if (brief.trim().isEmpty) {
      throw const FormatException(
        'Say what the reel shows, who it is for, and the one thing to '
        'remember.',
      );
    }
    if (!arcs.contains(arc)) {
      throw FormatException('The arc is ${arcs.join(' or ')}, not "$arc".');
    }
    if (!formats.contains(format)) {
      throw FormatException(
        'The format is one of ${formats.join(', ')}, not "$format".',
      );
    }
    if (seconds < 10 || seconds > 180) {
      throw const FormatException('The length is 10 to 180 seconds.');
    }
    if (pace < 100 || pace > 200) {
      throw const FormatException('The pace is 100 to 200 words a minute.');
    }
    if (revise &&
        (start?['lines'] is! List || (start!['lines']! as List).isEmpty)) {
      throw const FormatException('There is no script to revise yet.');
    }
    if (hooks < 0 || hooks > maxDraftHooks) {
      throw const FormatException('Draft 1 to $maxDraftHooks hooks.');
    }
  }
}

/// A drafted script: the spec, how it measures up, and what is still wrong
/// with it.
class NarrationDraft {
  /// The narrated spec, ready to save as `app_reels/specs/<reel>.json`.
  final Map<String, Object?> spec;

  /// What still breaks the drafter's rules, after the one retry; empty when
  /// the draft is clean.
  final List<DraftProblem> problems;

  /// Whether the problems of a first draft were sent back to Claude.
  final bool retried;

  /// Claude's one sentence on what the draft shows.
  final String? note;

  /// What it was asked to fit.
  final LengthTarget target;

  /// A draft.
  const NarrationDraft({
    required this.spec,
    required this.target,
    this.problems = const [],
    this.retried = false,
    this.note,
  });

  /// The script in [spec].
  NarrationScript get script => NarrationScript.fromSpec(spec)!;

  /// The words that are spoken.
  int get words => script.words.length;

  /// How long it runs spoken at the pace asked for, pauses included.
  double get seconds => estimateTiming(script, wpm: target.pace).length;

  /// As `POST /api/n/draft` reports it.
  Map<String, Object?> toJson() => {
    'spec': spec,
    'problems': [for (final p in problems) p.toJson()],
    'retried': retried,
    'note': note,
    'words': words,
    'seconds': (seconds * 10).round() / 10,
    'target': {
      'seconds': target.seconds,
      'pace': target.pace,
      'words': target.words.round(),
      'minWords': target.minWords,
      'maxWords': target.maxWords,
    },
  };
}

/// Asks Claude [prompt] and returns the finished run, whose `result` is
/// its answer. [pictures] says Claude may look at the screens' picture
/// files. Throws a [CliError] when Claude cannot answer.
typedef AskClaude =
    Future<ClaudeRun> Function(
      String prompt, {
      required String task,
      required bool pictures,
    });

/// Drafts a narrated reel with Claude Code (`claude -p`) on the person's
/// machine: the lines, which screen each plays on, and the actions on their
/// words, from a brief.
///
/// It is given the app's own copy and its screens (ids, titles, parts and
/// where they are, a picture of each) and held to the rules in [prompt].
/// What comes back is checked by [checkNarration]; if it breaks a rule the
/// problems go back to Claude once, and whatever is left is returned with
/// the draft for the person to fix.
class NarrationDrafter {
  /// The app.
  final Project project;

  /// Told of every step of every Claude run, as it happens.
  final void Function(ClaudeRun run)? onUpdate;

  /// How Claude is asked: `claude -p`, or a stand-in in tests.
  final AskClaude ask;

  /// A drafter.
  NarrationDrafter(this.project, {this.onUpdate, AskClaude? ask})
    : ask = ask ?? _claude(project, onUpdate);

  /// `claude -p` in the app's folder, at medium effort and without the
  /// person's MCP servers (their tool lists would cost a draft ten times as
  /// much and say nothing it needs). With pictures Claude may read files and
  /// nothing else; without, it has no tools and only answers.
  static AskClaude _claude(
    Project project,
    void Function(ClaudeRun run)? onUpdate,
  ) => (prompt, {required task, required pictures}) async {
    final run = await runClaude(
      project,
      task: task,
      prompt: prompt,
      args: [
        '--strict-mcp-config',
        '--effort',
        'medium',
        ...pictures
            ? const ['--tools', 'Read', '--allowedTools', 'Read']
            : const ['--tools', ''],
      ],
      timeout: const Duration(minutes: 6),
      onUpdate: onUpdate,
    );
    if (!run.ok) {
      throw CliError('Claude did not answer: ${run.error ?? run.result}');
    }
    return run;
  };

  static const _arcRules = {
    'walkthrough':
        'A walkthrough follows one task from the first tap to the result, in '
        'the order a person does it: the hook, then each step on its own '
        'screen with the finger doing what the voice says, then the payoff on '
        'the screen where the result shows, then the end line.',
    'explainer':
        'An explainer makes one idea clear: what is hard without it, how the '
        'app does it, what the person gets. It has fewer taps than a '
        'walkthrough and leans on focus and lift, pointing at parts while the '
        'voice explains them. It still ends on the end line.',
  };

  /// The prompt for [brief], on the app's [inventory] and [copy].
  ///
  /// With [fix], the problems found in [last] (the script of the answer
  /// before) are sent back with it, to be put right.
  String prompt(
    NarrationBrief brief,
    NarrationInventory inventory, {
    String copy = '',
    List<DraftProblem> fix = const [],
    Map<String, Object?>? last,
  }) {
    final t = brief.target;
    final pictures = inventory.hasPictures;
    final lines = brief.revise
        ? (brief.start?['lines'] as List? ?? const <Object?>[])
        : const <Object?>[];
    return '''
You are writing the script of a narrated video for the Flutter app "${project.name}". BlaqReel makes it from the app's real screens: a voice reads the script, and what happens on the screen (a finger taps, text is typed, the camera closes in on a part, the next screen arrives) is tied to the words it happens on.

The person's brief:
${brief.brief}

Make a ${brief.arc}: about ${brief.seconds.round()} seconds, in the ${brief.format} format. Tone of the voice: ${brief.tone}.
${_arcRules[brief.arc]}

What the app really does, in its own words. Claim nothing it does not support:
${copy.trim().isEmpty ? "(the app has no copy file: rely on its screens' own text)" : copy.trim()}

The screens you may use, by id. Each lists its parts, to be copied exactly (type, text and nth where given), each with its place as [left, top, width, height] in fractions of the screen.${pictures ? ' Where a picture is listed you can look at it: open the file with the Read tool, and do so for every screen you point at, before you give it a point or a box.' : ''}
${_screens(inventory)}
end — the end card (no parts)

How long. ${brief.seconds.round()} seconds at ${brief.pace.round()} words a minute is ${t.words.round()} words. All the "say" texts together must have ${t.minWords} to ${t.maxWords} words (brackets do not count), in ${t.minLines} to ${t.maxLines} lines. Pauses between sentences and lines add to the speaking time, so lean to the lower half of that range. Count the words before you answer.

The lines.
- One idea to a line, short enough for one breath: usually 6 to 14 words, never more than $maxLineWords.
- The first line is the hook, at most $maxHookWords words: the moment the viewer knows, or the question they ask themselves. Nothing happens on screen yet.
- The last line is the end line, at most $maxEndWords words: the app's name and the one thing to remember. Its screen is "end", and its closing words are an anchor with "go": "end".
- Every line names its "screen": the one showing as the line starts. The first line's is where the story opens; every other line's is the screen the line before left on (a "go" moves the screen on). Use only ids from the list, or "end".
- Give "chapter" (two to four words, like "Say it" or "Check it") to the line that starts each step: two to four chapters in all, none on the end line.
- "hold" is an optional pause after a line, in seconds (0.2 to 0.6 is usual).
- Build the script round what the brief wants remembered: that moment gets its own line or two, with an action on it (a type, a focus or a lift) so the viewer sees it happen as the voice says it.
- Say each step in the order it happens, and a result only after the step that causes it: nothing is "saved" before the line where the person saves it, and a title like "check and save" is two steps.
- Show what you say: when a line speaks of something the person can see on another screen (a wallet, a list), "go" to that screen and point at it while you say it.
- Write for the ear: plain words, contractions, nothing a voice stumbles on. In "say", write numbers and money as words ("eight forty-two"), never digits; no symbols, no abbreviations.
${brief.format == 'vertical' || brief.format == 'portrait' ? '- This format shows each line on a small plate under the phone: keep lines to 12 words or fewer.\n' : ''}
Anchors and actions.
- Put [brackets] round the words an action should land on: "Tap the [mic]," The action fires just before the word is said. Keep an anchor to one to four words, except a spoken sentence being typed or heard, which may be the whole sentence. Use few: about one anchor with an action to a line, and let the voice carry the rest.
- "do" maps each anchor's words, exactly the text between its brackets and letter for letter, to its actions: {"mic": {"tap": TARGET, "go": "say-it"}}. Every key of "do" must be a bracketed phrase of that line's "say".
- The actions. "tap": TARGET (a finger presses it). "type": {"text": "R120 at Corner Cafe", "into": TARGET} (the text is drawn in as the words are said, in the form the app shows it, while the voice says it naturally: "one hundred and twenty rand"). ${_hearAction(inventory.cues)}"focus": TARGET (the camera closes in and the rest dims: use it for what the line is about). "lift": TARGET (a part rises off the screen: one thing that matters). "go": a screen id or "end" (the next screen arrives: give a tap and a go to the same anchor when a person would tap to get there). No "scroll" and no "press".
- A TARGET is a named part of the screen showing when the anchor is said (the line's screen, or the one an earlier "go" in the same line brought), written exactly as listed: {"type": "AppBtn", "text": "Save"}; copy both fields, and leave "text" out if the part has none. Name a part wherever one is listed: a part fits what it names and follows the app's layout, and a box drawn over a listed part is sent back. Only where the listing names nothing at all, a point [x, y] or a box [left, top, width, height] in fractions of the screen, on or beside a listed box. Never invent a part or a place.
- The camera looks at what the voice talks about: when a line names something on its screen (a button, a row, a total), bracket those words and focus, lift or tap that part.
- The app does what the line says. Each screen starts as the app does, never already in the state the line describes: when a line says the person speaks or types something, put ${inventory.cues == null || inventory.cues!.isNotEmpty ? 'a "hear" (when they speak) or a "type" (when they type)' : 'a "type"'} on those words, so the app itself makes the result as it is said, and only then point at the result. Never describe a result no action on the screen has made.
- Write what the person says to the app in the order the app reads it, so the words heard become what the line promises: "eight forty-two at Fynbos Market" when the app reads an amount and then a place. Spoken input and the voice's words agree, apart from figures, which the voice says in words.
- Typed and heard text and money are written as the app writes them: copy the form from the parts' text and the copy above. Never type the spoken words for a figure. What you type, and what the voice says about a screen, is what that screen shows: use the names, items and figures it already shows (look at its picture), never different ones.

What to claim. Say only what the app's copy and screens support. Product only: no people, characters or testimonials, no quotes from users, no numbers about users or results (no "thousands of", "twice as fast", percentages), no comparison with other apps, nothing about price, security or availability beyond the copy. Say who does what: the person taps, speaks or checks; the app listens, shows or saves. Do not skip a step the person takes (a check, a confirmation, a save) and do not add one the screens do not show. Where you cannot tell from the titles and parts where a tap leads, use focus or lift instead of a tap. Names and figures on the screens are demo data: you may type them, but do not talk about them as real people.

${hooksPrompt(brief.hooks)}${_revise(lines)}${_fix(fix, last)}Reply with one JSON object and nothing else: no code fence, no commentary.
{
  "lines": [
    {"screen": "…", "say": "…", "do": {"…": {"tap": {"type": "…", "text": "…"}, "go": "…"}}, "hold": 0.3, "chapter": "…"}
  ],
  "end": {"line": "the closing line on the end card, at most six words"},${brief.hooks > 0 ? '\n  "hooks": [{"screen": "…", "say": "…"}],' : ''}
  "names": ["names the voice says that a listener could mishear: the app, brands, places"],
  "note": "one sentence on what the draft shows"
}
"do", "hold" and "chapter" are optional on a line. A short example of lines, for a notes app (not yours):
[{"screen": "notes", "say": "Lost a note again?", "hold": 0.3, "chapter": "Find it"},
 {"screen": "notes", "say": "Tap [search],", "do": {"search": {"tap": {"type": "IconButton", "text": "Search"}, "go": "results"}}},
 {"screen": "results", "say": "and type [two words of it].", "do": {"two words of it": {"type": {"text": "trip plan", "into": {"type": "TextField"}}}}}]${inventory.cues == null || inventory.cues!.isNotEmpty ? '''
And a line where the person speaks to that app, which makes the note itself as the words are heard:
 {"screen": "notes", "say": "Or just say [milk and eggs at six].", "do": {"milk and eggs at six": {"hear": "Milk and eggs at 6"}}}''' : ''}
''';
  }

  /// The prompt's words on `hear`, given the [cues] the app's host offers
  /// (null: the host file does not tell).
  static String _hearAction(Set<String>? cues) {
    const what =
        '"hear": "842 at Fynbos Market" (the person speaks to the app: the '
        "text, written as the phone's recogniser writes it, goes into the "
        "app's own code as the voice says the words, and the app makes what "
        'follows itself, a record appearing as its words are said; the voice '
        'says it naturally, "eight forty-two at Fynbos Market")';
    if (cues == null) {
      return '$what, or {"text": "…", "cue": "…"} for a cue other than '
          '"speech", where the app\'s host offers one. ';
    }
    if (cues.isEmpty) {
      return 'There is no "hear" in this app: its host offers no cues, so '
          'what the person says is typed. ';
    }
    final names = (cues.toList()..sort()).map((c) => '"$c"').join(', ');
    return cues.length == 1 && cues.contains('speech')
        ? '$what. '
        : '$what, as {"text": "…", "cue": "…"} with one of the cues the '
              'host offers: $names. ';
  }

  static String _revise(List<Object?> lines) => lines.isEmpty
      ? ''
      : '''The person already has a script. Revise it for the brief above: keep what works, change what the brief asks for, and return the whole script. The current lines:
${const JsonEncoder.withIndent(' ').convert(lines)}

''';

  static String _fix(List<DraftProblem> problems, Map<String, Object?>? last) =>
      problems.isEmpty
      ? ''
      : '''Your last answer broke these rules:
${problems.map((p) => '- $p').join('\n')}
${last == null ? '' : '\nYour last answer:\n${const JsonEncoder.withIndent(' ').convert(last)}\n'}
Answer again with the whole script, every problem put right and nothing else changed that does not need to be. Count the lines and the words again, and land inside the range rather than past it.

''';

  /// The screens as the prompt lists them: an id, a title, what it is, a
  /// picture, and one JSON object for each part.
  static String _screens(NarrationInventory inventory) {
    final b = StringBuffer();
    for (final s in inventory.screens) {
      b.write('${s.id} — ${s.label}');
      if (s.kind != 'screen') b.write(' (a ${s.kind})');
      if (s.about != null) b.write(': ${s.about}');
      b.writeln();
      if (s.picture != null) b.writeln('  picture: ${s.picture}');
      if (s.parts.isEmpty) {
        b.writeln(
          s.drawn
              ? '  (no parts recorded)'
              : '  (not drawn yet, so only its title is known: it can be gone to, '
                    'but give it no tap, focus, lift or type, and say nothing '
                    'of it beyond its title)',
        );
      }
      for (final p in s.parts) {
        b.writeln('  ${jsonEncode(p.toJson())}');
      }
    }
    return b.toString().trimRight();
  }

  /// Asks for the script, checks it, and, if it breaks a rule, asks once
  /// more with the problems. [log] hears what it is doing.
  ///
  /// Throws a [CliError] when Claude cannot be asked, when there are no
  /// screens to draw from, or when its answers cannot be read at all.
  Future<NarrationDraft> draft(
    NarrationBrief brief, {
    void Function(String message)? log,
  }) async {
    brief.validate();
    final inventory = NarrationInventory.read(project);
    if (inventory.screens.isEmpty) {
      throw const CliError(
        'The kit has no screens to draw from. Run `dart run blaq_reel '
        'studio` once so the screens are drawn, or stage some in '
        'app_reels/kit.dart.',
      );
    }
    final copy = Drafter(project).copy();
    log?.call(
      'Drafting from ${inventory.screens.length} screens'
      '${copy.trim().isEmpty ? ' (the app has no copy file)' : ''}',
    );
    final first = await _attempt(
      prompt(brief, inventory, copy: copy),
      brief,
      inventory,
      task: 'Drafting the script',
    );
    if (first.problems.isEmpty && first.spec != null) {
      log?.call('The draft follows every rule');
      return first.result(brief);
    }
    log?.call(
      '${first.problems.length} '
      '${first.problems.length == 1 ? 'problem' : 'problems'} in the first '
      'draft; sending ${first.problems.length == 1 ? 'it' : 'them'} back',
    );
    for (final p in first.problems) {
      log?.call('  - $p');
    }
    final _Attempt second;
    try {
      second = await _attempt(
        prompt(
          brief,
          inventory,
          copy: copy,
          fix: first.problems,
          last: first.answer,
        ),
        brief,
        inventory,
        task: 'Fixing the draft',
      );
    } on CliError catch (e) {
      if (first.spec == null) rethrow;
      log?.call(e.message);
      return first.result(
        brief,
        retried: true,
        extra: [DraftProblem(null, 'retry', e.message)],
      );
    }
    // The corrected draft, unless it could not be read or is worse.
    final _Attempt kept;
    var extra = const <DraftProblem>[];
    if (second.spec == null) {
      if (first.spec == null) throw CliError(second.problems.first.message);
      kept = first;
      extra = [
        DraftProblem(
          null,
          'retry',
          'The corrected draft could not be read: '
              '${second.problems.first.message}',
        ),
      ];
    } else if (first.spec == null ||
        second.problems.length <= first.problems.length) {
      kept = second;
    } else {
      kept = first;
    }
    log?.call(
      kept.problems.isEmpty
          ? 'The second draft follows every rule'
          : '${kept.problems.length} '
                '${kept.problems.length == 1 ? 'problem is' : 'problems are'} '
                'left to put right by hand',
    );
    return kept.result(brief, retried: true, extra: extra);
  }

  Future<_Attempt> _attempt(
    String promptText,
    NarrationBrief brief,
    NarrationInventory inventory, {
    required String task,
  }) async {
    final run = await ask(
      promptText,
      task: task,
      pictures: inventory.hasPictures,
    );
    void done(String summary) {
      run.result = summary;
      run.steps.add(ClaudeStep(summary, 'note'));
      onUpdate?.call(run);
    }

    final Map<String, Object?> answer;
    final Map<String, Object?> spec;
    final NarrationScript script;
    try {
      answer = jsonObjectIn(run.result ?? '');
      spec = assemble(brief, inventory, answer);
      script = NarrationScript.fromSpec(spec)!;
    } on FormatException catch (e) {
      done('The answer could not be read');
      return _Attempt(null, null, [DraftProblem(null, 'shape', e.message)]);
    } on TypeError {
      done('The answer could not be read');
      return _Attempt(null, null, [
        const DraftProblem(
          null,
          'shape',
          'The answer has a value of the wrong kind: lines, "do" and targets '
              'are objects and lists as the example shows.',
        ),
      ]);
    }
    final problems = [
      ...checkNarration(spec, inventory, target: brief.target),
      if (brief.hooks > 0) ...checkHooks(spec, inventory, count: brief.hooks),
    ];
    final n = problems.length;
    done(
      problems.isEmpty
          ? 'Drafted ${script.lines.length} lines, ${script.words.length} '
                'words'
          : '$n ${n == 1 ? 'problem' : 'problems'} in the draft',
    );
    return _Attempt(spec, answer, problems);
  }

  /// The narrated spec for Claude's [answer]: its lines cleaned of anything
  /// a spec does not read, set in the reel's settings (the voice, look,
  /// music and end card of [NarrationBrief.start]) with the arc, format,
  /// pace and tone asked for. Throws a [FormatException] when the answer has
  /// no readable lines.
  static Map<String, Object?> assemble(
    NarrationBrief brief,
    NarrationInventory inventory,
    Map<String, Object?> answer,
  ) {
    final raw = answer['lines'];
    if (raw is! List || raw.isEmpty) {
      throw const FormatException('The answer has no "lines".');
    }
    final lines = <Map<String, Object?>>[];
    for (final (i, l) in raw.indexed) {
      if (l is! Map) {
        throw FormatException('Line ${i + 1} is not an object.');
      }
      lines.add({
        'screen': _text(l['screen']),
        'say': _text(l['say']),
        if (l['do'] is Map && (l['do']! as Map).isNotEmpty)
          'do': _withoutPress(l['do']),
        if (l['hold'] is num && l['hold'] != 0) 'hold': l['hold'],
        if (_text(l['chapter']).isNotEmpty) 'chapter': _text(l['chapter']),
      });
    }
    final start = brief.start ?? const <String, Object?>{};
    Map<String, Object?> map(Object? v) =>
        v is Map ? v.cast<String, Object?>() : const {};
    final names = <String>{
      for (final n in [
        ...(map(start['voice'])['names'] as List? ?? const []),
        ...(answer['names'] as List? ?? const []),
      ])
        if (n is String && n.trim().isNotEmpty) n.trim(),
    }.take(12).toList();
    final voice = <String, Object?>{
      'provider': 'kokoro',
      'voice': 'af_heart',
      ...map(start['voice']),
      'pace': brief.pace == brief.pace.roundToDouble()
          ? brief.pace.round()
          : brief.pace,
      'tone': brief.tone,
      if (names.isNotEmpty) 'names': names,
    };
    final endLine = _text(map(answer['end'])['line']);
    final hooks = hooksFromAnswer(answer, brief.hooks);
    final logo = inventory.logos.contains('wordmark')
        ? 'wordmark'
        : inventory.logos.contains('mark')
        ? 'mark'
        : null;
    final end = <String, Object?>{
      'logo': ?logo,
      ...map(start['end']),
      if (endLine.isNotEmpty) 'line': endLine,
    };
    return {
      'arc': brief.arc,
      'format': brief.format,
      'look': start['look'] ?? 'clean',
      'timing': start['timing'] ?? 'voice',
      'voice': voice,
      'lines': lines,
      if (hooks.isNotEmpty)
        'hooks': [for (final h in hooks) _withoutPress(h)]
      else if (start['hooks'] != null)
        'hooks': start['hooks'],
      if (end.isNotEmpty) 'end': end,
      for (final e in start.entries)
        if (!const {
          'arc',
          'format',
          'look',
          'timing',
          'voice',
          'lines',
          'end',
          'name',
          'hooks',
        }.contains(e.key))
          e.key: e.value,
    };
  }

  static String _text(Object? v) => v is String ? v.trim() : '';

  /// An anchor's actions without `press`: a draft never makes a tap real.
  static Map<String, Object?> _withoutPress(Object? doMap) {
    Object? clean(Object? v) => v is Map
        ? {
            for (final e in v.entries)
              if (e.key != 'press') '${e.key}': clean(e.value),
          }
        : v;
    return clean(doMap)! as Map<String, Object?>;
  }
}

class _Attempt {
  final Map<String, Object?>? spec;
  final Map<String, Object?>? answer;
  final List<DraftProblem> problems;

  _Attempt(this.spec, this.answer, this.problems);

  NarrationDraft result(
    NarrationBrief brief, {
    bool retried = false,
    List<DraftProblem> extra = const [],
  }) => NarrationDraft(
    spec: spec!,
    target: brief.target,
    problems: [...problems, ...extra],
    retried: retried,
    note: answer?['note'] is String ? '${answer!['note']}'.trim() : null,
  );
}

/// The JSON object in Claude's [text]: the whole answer, or what sits
/// between the first `{` and the last `}` when it came with a code fence or
/// a word of introduction. Throws a [FormatException] when there is none.
Map<String, Object?> jsonObjectIn(String text) {
  final start = text.indexOf('{'), end = text.lastIndexOf('}');
  if (start < 0 || end <= start) {
    throw FormatException('The answer has no JSON object: ${_excerpt(text)}');
  }
  try {
    final doc = jsonDecode(text.substring(start, end + 1));
    if (doc is Map) return doc.cast<String, Object?>();
  } on FormatException catch (e) {
    throw FormatException('The answer is not valid JSON (${e.message}).');
  }
  throw const FormatException('The answer is not a JSON object.');
}

String _excerpt(String text) {
  final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return t.length > 120 ? '${t.substring(0, 117)}…' : t;
}

/// Drafts a narrated reel for [project] from [brief] with the person's own
/// Claude Code: [NarrationDrafter.draft]. Told of every step of every
/// Claude run through [onUpdate] and of its own progress through [log].
Future<NarrationDraft> draftNarration(
  Project project,
  NarrationBrief brief, {
  void Function(ClaudeRun run)? onUpdate,
  void Function(String message)? log,
}) => NarrationDrafter(project, onUpdate: onUpdate).draft(brief, log: log);

/// A reel name that is safe as a file name.
final _reelName = RegExp(r'^[a-z0-9][a-z0-9_-]{0,60}$');

/// Drafts the narrated reel [reel] from [brief] and saves it as
/// `app_reels/specs/<reel>.json`, only when there is no such reel yet or
/// [force] is given. A reel that is there is refused before Claude is asked
/// anything. Returns the draft, problems and all.
///
/// [drafter] defaults to the person's own Claude Code.
Future<NarrationDraft> draftReel(
  Project project,
  String reel,
  NarrationBrief brief, {
  bool force = false,
  NarrationDrafter? drafter,
  void Function(String message)? log,
}) async {
  if (!_reelName.hasMatch(reel)) {
    throw const CliError('A reel name is lowercase letters, digits, - and _.');
  }
  final file = File('${project.reels}/specs/$reel.json');
  if (file.existsSync() && !force) {
    throw CliError(
      'app_reels/specs/$reel.json is already there. Pass --force to replace '
      'it, or draft under another name.',
    );
  }
  final draft = await (drafter ?? NarrationDrafter(project)).draft(
    brief,
    log: log,
  );
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(draft.spec)}\n',
  );
  return draft;
}
