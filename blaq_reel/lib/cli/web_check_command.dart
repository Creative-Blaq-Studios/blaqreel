// `blaq_reel web-check`: whether the app compiles for the web, read from
// the film's imports in about a second, before a web build is tried. It
// names the line of the app's own code where the film's chain leaves for
// something a browser does not have, which is where a web path goes.
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';

import 'browser_app.dart';
import 'categories.dart';
import 'mac_app.dart' show appRootOf;

/// `blaq_reel web-check`.
class WebCheckCommand extends Command<int> {
  @override
  String get category => setUpCategory;

  /// The command.
  WebCheckCommand() {
    argParser.addFlag(
      'json',
      negatable: false,
      help:
          'Print what was found as JSON: `ready`, each blocker (the '
          'library, the file and line to change, what it imports, the '
          'whole chain) and the lines that read dart:io\'s Platform.',
    );
  }

  @override
  String get name => 'web-check';

  @override
  String get description =>
      'Read the film\'s imports and say whether the app compiles for the '
      'web (the browser lane), and if not, which line of the app to give a '
      'web path. About a second; nothing is built.';

  @override
  Future<int> run() async {
    final here = Directory.current.path;
    final root = appRootOf('$here/app_reels/x', '');
    if (root.isEmpty) {
      throw UsageException(
        'No app here with app_reels/: run it from the app\'s folder, after '
        '`dart run blaq_reel init`.',
        usage,
      );
    }
    final scan = scanAppForWeb(root);
    if (scan == null) {
      throw UsageException(
        'Nothing to read yet: the scan starts from app_reels/host.dart and '
        'app_reels/kit.dart, with the app\'s packages fetched (`flutter pub '
        'get`).',
        usage,
      );
    }
    if (argResults!['json'] as bool) {
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(scan.toJson()));
      return scan.ready ? 0 : 1;
    }
    if (scan.ready) {
      stdout.writeln(scan.headline);
    } else {
      scan.blockedLines().forEach(stdout.writeln);
    }
    if (scan.platformLines() case final lines when lines.isNotEmpty) {
      stdout.writeln('');
      lines.forEach(stdout.writeln);
    }
    stdout.writeln('');
    stdout.writeln(
      '(${scan.files} files followed, ${scan.filesRead} opened, in '
      '${(scan.ms / 1000).toStringAsFixed(1)} s)',
    );
    return scan.ready ? 0 : 1;
  }
}
