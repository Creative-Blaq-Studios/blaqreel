import 'dart:io';

import 'package:blaq_reel/cli/cli.dart';

/// `dart run blaq_reel <command>`, from an app that has blaq_reel as a dev
/// dependency.
Future<void> main(List<String> args) async {
  // `dart run` prints "Running build hooks..." to stderr with no newline
  // (a package here has build hooks), so the first line written after it
  // would join it, and a `grep -v '^Running build'` would hide that line.
  // End the line here; stdout (JSON, the language server) is untouched.
  stderr.writeln();
  await stderr.flush();
  exitCode = await runCli(args);
  // The studio returns only once it is stopped (Ctrl-C or a kill) and has
  // stopped its renderer; its file watchers would keep the process alive.
  exit(exitCode);
}
