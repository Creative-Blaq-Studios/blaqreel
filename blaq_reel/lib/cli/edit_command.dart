// `blaq_reel edit <film.reel>`: opens the Mac editor on any film, with no
// edit to `editor_main.dart` and no rebuild for the film itself. The app's
// Mac build (found, or built when stale, as `render` does) is launched with
// the film's path in `BLAQ_REEL_SHOT`, which the editor reads at launch.
import 'dart:io';

import 'package:args/command_runner.dart';

import 'categories.dart';
import 'mac_app.dart';
import 'mac_render.dart';

/// The environment the editor is launched with to open [script] (an
/// absolute path) for the app in [root]: the film, the app's folder and
/// its FFmpeg, and every render variable emptied, so a shell that has one
/// set does not turn the launch into a render.
Map<String, String> editorEnvironment(String root, String script) => {
  ...launchEnvironment(root),
  'BLAQ_REEL_ROOT': root,
  'BLAQ_REEL_SHOT': script,
  for (final k in const [
    'BLAQ_REEL_RENDER',
    'BLAQ_REEL_JOB',
    'BLAQ_REEL_PLAN',
    'BLAQ_REEL_STILLS',
    'BLAQ_REEL_TOUR',
  ])
    k: '',
};

/// `blaq_reel edit <film.reel>`.
class EditCommand extends Command<int> {
  @override
  String get category => filmCategory;

  /// The command and its options.
  EditCommand() {
    addBuildOptions(argParser, lanes: false);
    argParser.addFlag(
      'wait',
      negatable: false,
      help:
          'Stay attached: print what the editor prints and return when it '
          'quits. Otherwise the editor opens on its own and this returns.',
    );
  }

  @override
  String get name => 'edit';

  @override
  String get description =>
      'Open the Mac editor on a film (built first when stale). A film that '
      'is not there yet starts as the starter.';

  @override
  String get invocation =>
      'blaq_reel edit <film.reel> [--wait] [--mode debug | --app <app>]';

  @override
  Future<int> run() async {
    final r = argResults!;
    if (r.rest.isEmpty) throw UsageException('Name a .reel.', usage);
    final film = File(r.rest.first).absolute;
    if (!isSceneScript(film.path)) {
      throw UsageException(
        'The editor opens a scene script (a .reel): ${r.rest.first}.',
        usage,
      );
    }
    final root = appRootOf(film.path, '');
    if (root.isEmpty) {
      throw UsageException(
        'No app above ${film.path}: a film lives in an app\'s '
        'app_reels/shots/ (run `dart run blaq_reel init` there first).',
        usage,
      );
    }
    final app = await renderAppOf(
      r,
      usage,
      root: root,
      log: (m) => stdout.writeln('  $m'),
    );
    final environment = editorEnvironment(root, film.path);
    final what = film.existsSync() ? 'on' : 'on a new film (the starter),';
    if (r['wait'] as bool) {
      stdout.writeln('Opening the editor $what ${_rel(film.path)}');
      final p = await Process.start(
        app,
        const [],
        environment: environment,
        mode: ProcessStartMode.inheritStdio,
      );
      return p.exitCode;
    }
    final p = await Process.start(
      app,
      const [],
      environment: environment,
      mode: ProcessStartMode.detached,
    );
    stdout
      ..writeln('Opened the editor $what ${_rel(film.path)} (pid ${p.pid}).')
      ..writeln(
        '  It saves into the .reel, and reads it again when it changes on '
        'disk. Quit it to close.',
      );
    return 0;
  }

  static String _rel(String p) {
    final here = '${Directory.current.path}/';
    return p.startsWith(here) ? p.substring(here.length) : p;
  }
}
