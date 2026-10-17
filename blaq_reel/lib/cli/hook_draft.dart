import '../src/narration/variants.dart';
import 'narration_check.dart';
import 'narration_inventory.dart';

/// The most hooks a draft is asked for.
const maxDraftHooks = 5;

/// What the drafter's prompt says when [count] hooks are asked for: what a
/// hook is, and where it goes in the answer.
String hooksPrompt(int count) => count < 1
    ? ''
    : '''
Hooks to test. Also write $count alternative openings, in "hooks": each replaces the first line, so each is one line on the same screen as the first (a "screen" of its own only if it shows something else), at most $maxHookWords words, ending where the first line's next line can follow. Make them different in kind, not in wording: a question the viewer asks themselves, the result first, the problem plainly said. Like the first line, a hook may carry a "focus" or "lift" on its words, on a named part, but no tap. Write them as lines: {"screen": "…", "say": "…", "do": {…}}.

''';

/// The hooks in Claude's [answer], as a spec's `hooks` keeps them: each a
/// line (`screen`, `say`, `do`, `hold`), cleaned as the drafter cleans
/// lines; at most [count].
List<Map<String, Object?>> hooksFromAnswer(
  Map<String, Object?> answer,
  int count,
) {
  final raw = answer['hooks'];
  if (raw is! List || count < 1) return const [];
  String text(Object? v) => v is String ? v.trim() : '';
  return [
    for (final h in raw.take(count))
      if (h is Map && text(h['say']).isNotEmpty)
        {
          if (text(h['screen']).isNotEmpty) 'screen': text(h['screen']),
          'say': text(h['say']),
          if (h['do'] is Map && (h['do']! as Map).isNotEmpty) 'do': h['do'],
          if (h['hold'] is num && h['hold'] != 0) 'hold': h['hold'],
          if (h['look'] is String) 'look': h['look'],
        },
  ];
}

/// What is wrong with [spec]'s hooks: each is checked as the reel opened
/// with it, by [checkNarration] (its screens, brackets, anchors, targets,
/// numbers in words, and a first line's length); and, with [count], that
/// many were written. Problems name their hook: `Hook 2: …`.
List<DraftProblem> checkHooks(
  Map<String, Object?> spec,
  NarrationInventory inventory, {
  int? count,
}) {
  final out = <DraftProblem>[];
  final hooks = hooksOf(spec);
  if (count != null && count > 0 && hooks.length < count) {
    out.add(
      DraftProblem(
        null,
        'hooks',
        'Write $count hooks in "hooks"; there ${hooks.length == 1 ? 'is' : 'are'} '
            '${hooks.length}.',
      ),
    );
  }
  for (var n = 1; n <= hooks.length; n++) {
    final Map<String, Object?> opened;
    try {
      opened = withHook(spec, n);
    } on FormatException catch (e) {
      out.add(DraftProblem(null, 'hooks', 'Hook $n: ${e.message}'));
      continue;
    }
    final lines = hooks[n - 1].lines.length;
    for (final p in checkNarration(opened, inventory)) {
      if (p.line == null || p.line! >= lines) continue;
      out.add(
        DraftProblem(
          null,
          p.rule,
          'Hook $n${lines > 1 ? ', line ${p.line! + 1}' : ''}: ${p.message}',
        ),
      );
    }
  }
  return out;
}
