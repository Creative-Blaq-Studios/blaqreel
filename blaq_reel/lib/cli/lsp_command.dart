// `blaq_reel lsp`: the scene script's language server on stdin and stdout,
// for VS Code (editors/vscode in the BlaqReel repo) or any editor that
// speaks the Language Server Protocol. `--check` reads script files and
// prints their problems instead.
import 'dart:io';

import 'package:args/command_runner.dart';

import '../reel_script.dart';
import 'categories.dart';
import 'mac_app.dart';
import 'mac_setup.dart';
import 'part_check.dart';
import 'project.dart';

/// The `lsp` command.
class LspCommand extends Command<int> {
  @override
  String get category => filmCategory;

  /// The command.
  LspCommand() {
    argParser.addFlag(
      'check',
      negatable: false,
      help:
          'Print the problems in the .reel files named after it, and exit '
          'with 1 if any has an error.',
    );
  }

  @override
  String get name => 'lsp';

  @override
  String get description =>
      'The scene script\'s language server (.reel files) on stdin and '
      'stdout: problems, autocomplete, hover help and quick fixes. With '
      '--check, print the problems in the files named instead.';

  @override
  Future<int> run() async {
    if (argResults!['check'] as bool) {
      var failed = false;
      for (final path in argResults!.rest) {
        final doc = parseScript(File(path).readAsStringSync());
        for (final d in doc.diagnostics) {
          stdout.writeln(
            '$path:${doc.where(d.span.start)}: ${d.severity.name}: '
            '${d.message}',
          );
          if (d.severity == Severity.error) failed = true;
        }
        final unstaged = unstagedPhones(path, doc);
        for (final (at, screen) in unstaged) {
          stdout.writeln(
            '$path:${doc.where(at)}: error: phone $screen: app_reels/kit.dart '
            "does not stage “$screen”. Stage it there ('$screen': "
            "ReelScreen(TheScreen(), label: '…')) or show a screen it has.",
          );
          failed = true;
        }
        final root = appRootOf(File(path).absolute.path, '');
        final unbuilt = root.isEmpty
            ? const <PartMiss>[]
            : unbuiltParts(root, doc);
        for (final m in unbuilt) {
          stdout.writeln('$path:${doc.where(m.at)}: warning: ${m.message}');
        }
        if (doc.diagnostics.isEmpty && unstaged.isEmpty && unbuilt.isEmpty) {
          stdout.writeln('$path: no problems');
        }
      }
      return failed ? 1 : 0;
    }
    await ReelLanguageServer(stdin, stdout).serve();
    return 0;
  }
}

/// The phones in [doc] (the script at [path]) whose screen the kit of the
/// app the script is in does not stage, each with where its screen is
/// written. None when the script is in no app, or the app has no kit yet.
List<(int, String)> unstagedPhones(String path, ScriptDoc doc) {
  final root = appRootOf(File(path).absolute.path, '');
  if (root.isEmpty || !File('$root/app_reels/kit.dart').existsSync()) {
    return const [];
  }
  final staged = {for (final s in kitScreens(Project(Directory(root)))) s.$1};
  final out = <(int, String)>[];
  void walk(ScriptLine l) {
    final screen = l.values['screen'];
    if (l.form.id == 'phone' && screen is String && !staged.contains(screen)) {
      out.add(((l.spans['screen'] ?? l.span).start, screen));
    }
    l.children.forEach(walk);
  }

  if (doc.root != null) walk(doc.root!);
  return out;
}
