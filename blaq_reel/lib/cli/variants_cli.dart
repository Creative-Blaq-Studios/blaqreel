import 'dart:io';

import 'package:args/command_runner.dart';

import '../src/narration/languages.dart';
import '../src/narration/variant_files.dart';
import '../src/narration/variants.dart';
import 'categories.dart';
import 'claude_run.dart';
import 'project.dart';
import 'translate.dart';

/// The variants of [reel] a command is asked for: the reel (or the variant
/// it names, `promo.fr`) in [lang] (`fr`, `fr,pt`, or `all` for the reel and
/// every language it has), each opened with every hook when [hooks] is set.
///
/// Throws a [CliError] for a language the reel has not been translated into,
/// or hooks it does not have.
List<String> variantNames(
  Project project,
  String reel, {
  String? lang,
  bool hooks = false,
}) {
  final v = ReelVariant.parse(reel);
  final dir = '${project.reels}/specs';
  final List<String?> langs;
  if (lang == null || lang.trim().isEmpty) {
    langs = [v.lang];
  } else if (lang.trim() == 'all') {
    langs = [null, ...languagesOf(dir, v.reel)];
  } else {
    try {
      langs = parseLanguages(lang);
    } on FormatException catch (e) {
      throw CliError(e.message);
    }
  }
  final own = File('$dir/${v.reel}.json').existsSync()
      ? specLanguage(readVariantSpec(dir, v.reel) ?? const {})
      : 'en';
  final out = <String>[];
  for (final l in langs) {
    final at = ReelVariant(
      v.reel,
      lang: l == own ? null : l,
      hook: hooks ? null : v.hook,
    );
    if (at.lang != null &&
        !File(languageFile(dir, v.reel, at.lang!)).existsSync()) {
      throw CliError(
        '${v.reel} has not been translated into ${languageName(at.lang!)}: '
        '`dart run blaq_reel translate ${v.reel} --to ${at.lang}` first.',
      );
    }
    if (!hooks) {
      out.add(at.id);
      continue;
    }
    final Map<String, Object?>? spec;
    try {
      spec = readVariantSpec(dir, at.id);
    } on FormatException catch (e) {
      throw CliError(e.message);
    }
    final count = spec == null ? 0 : hooksOf(spec).length;
    if (count == 0) {
      throw CliError(
        '${at.id} has no hooks: add "hooks" to app_reels/specs/'
        '${at.lang == null ? v.reel : '${v.reel}.${at.lang}'}.json, or draft '
        'some with `draft ${v.reel} --hooks 3 --from ${v.reel}`.',
      );
    }
    for (var n = 1; n <= count; n++) {
      out.add(at.withHook(n).id);
    }
  }
  return out;
}

/// `blaq_reel translate <reel> --to fr,de,pt`.
class TranslateCommand extends Command<int> {
  @override
  String get category => jsonCategory;

  /// The command.
  TranslateCommand() {
    argParser
      ..addOption(
        'to',
        valueHelp: 'fr,de,pt',
        help:
            'The languages, as tags: fr, de, pt (Brazilian), pt-pt, es, it, '
            'ja, zh, …',
      )
      ..addFlag(
        'force',
        negatable: false,
        help: 'Translate a language again even if it is already there.',
      );
  }

  @override
  String get name => 'translate';

  @override
  String get description =>
      'Translate a narrated reel with Claude Code: its lines for speech, '
      'the anchors on the words they land on, and the screens\' text as the '
      'app shows it in each language.';

  @override
  String get invocation => 'blaq_reel translate <reel> --to fr,de,pt [--force]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name a reel.', usage);
    final to = r['to'] as String?;
    if (to == null) {
      throw UsageException('Say which languages: --to fr.', usage);
    }
    final List<String> langs;
    try {
      langs = parseLanguages(to);
    } on FormatException catch (e) {
      throw UsageException(e.message, usage);
    }
    final project = Project.find();
    final reel = r.rest.first;
    var shown = 0;
    final outcomes = await translateReel(
      project,
      reel,
      langs,
      force: r['force'] as bool,
      translator: Translator(
        project,
        onUpdate: (ClaudeRun run) {
          for (final step in run.steps.skip(shown)) {
            stdout.writeln('  · ${step.text}');
          }
          shown = run.steps.length;
        },
      ),
      log: (m) => stdout.writeln('  $m'),
    );
    for (final o in outcomes) {
      final name = languageName(o.lang);
      if (o.skipped != null) {
        stdout.writeln('  - ${o.file}: $name ${o.skipped}');
        continue;
      }
      final t = o.translation!;
      final voice = t.overlay['voice'] as Map?;
      stdout.writeln(
        '  ✓ ${o.file}  ($name, voiced by ${voice?['provider']} '
        '${voice?['voice']})',
      );
      if (t.voiceNote != null) stdout.writeln('    ${t.voiceNote}');
      if (t.problems.isNotEmpty) {
        stdout.writeln(
          '    Still to put right (${t.problems.length}), in ${o.file} or '
          'in the studio:',
        );
        for (final p in t.problems) {
          stdout.writeln('      - $p');
        }
      }
    }
    final made = [
      for (final o in outcomes)
        if (o.translation != null) o.lang,
    ];
    if (made.isNotEmpty) {
      stdout.writeln(
        'Next: `dart run blaq_reel voice $reel --lang ${made.join(',')}`, '
        'then `render $reel --lang ${made.join(',')}`.',
      );
    }
    return 0;
  }
}
