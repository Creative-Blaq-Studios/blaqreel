/// `blaq_reel beats`: listening to a track for its beats, and what the studio
/// asks for the same: the beats under a reel's music, and the reel's spec
/// with those beats in it for the plan to snap to.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:args/command_runner.dart';
import 'package:yaml/yaml.dart';

import '../beats.dart';
import 'categories.dart';
import 'project.dart';

/// `dart run blaq_reel beats <track or reel>`: the tempo, the first beats and
/// bars of a track (or of the music a reel plays), written to the cache the
/// renders read.
class BeatsCommand extends Command<int> {
  @override
  String get category => soundCategory;

  final StringSink _out;

  /// The command, printing to [out] (the terminal by default).
  BeatsCommand({StringSink? out}) : _out = out ?? stdout {
    argParser
      ..addFlag(
        'force',
        negatable: false,
        help: 'Listen again, whatever the cache says.',
      )
      ..addFlag(
        'json',
        negatable: false,
        help: 'Print the whole result as JSON.',
      );
  }

  @override
  String get name => 'beats';

  @override
  String get description =>
      'Find the tempo, beats and bars of a track, or of the music a reel '
      'plays, and keep them for the renders.';

  @override
  String get invocation => 'blaq_reel beats <track or reel>';

  @override
  Future<int> run() async {
    final rest = argResults!.rest;
    if (rest.isEmpty) throw UsageException('Name a track or a reel.', usage);
    final what = rest.first;

    Project? project;
    try {
      project = Project.find();
    } on CliError {
      project = null;
    }
    Map<String, Object?>? spec;
    String track;
    if (File(what).existsSync()) {
      track = what;
    } else if (project != null &&
        File('${project.reels}/specs/$what.json').existsSync()) {
      spec =
          (jsonDecode(
                    File(
                      '${project.reels}/specs/$what.json',
                    ).readAsStringSync(),
                  )
                  as Map)
              .cast<String, Object?>();
      final music = reelMusic(project, spec);
      if (music.path == null) throw CliError('${music.reason}');
      track = music.path!;
    } else {
      throw CliError('No track or reel called "$what".');
    }

    final json = argResults!['json'] as bool;
    final BeatGrid grid;
    try {
      grid = loadBeatsSync(
        track,
        ffmpeg: project?.initialized == true ? project!.ffmpeg : 'ffmpeg',
        cacheDir: _cacheDir(project),
        force: argResults!['force'] as bool,
        log: json ? null : _out.writeln,
      );
    } on BeatsException catch (e) {
      throw CliError(e.message);
    }
    final cache = beatsCachePath(track, dir: _cacheDir(project));
    if (json) {
      _out.writeln(const JsonEncoder.withIndent(' ').convert(grid.toJson()));
      return 0;
    }
    _print(grid, cache, spec);
    return 0;
  }

  static String? _cacheDir(Project? project) =>
      project != null && project.initialized ? '${project.out}/beats' : null;

  void _print(BeatGrid g, String cache, Map<String, Object?>? spec) {
    final name = g.file ?? cache;
    _out.writeln('$name  ${_clock(g.length)}');
    if (!g.hasBeats) {
      for (final n in g.notes) {
        _out.writeln('  $n');
      }
      _out.writeln('  ✓ $cache');
      return;
    }
    String times(List<double> ts) =>
        [for (final t in ts.take(8)) t.toStringAsFixed(2)].join('  ');
    String more(List<double> ts) =>
        ts.length > 8 ? '  … (${ts.length} in all)' : '';
    final other = g.alternatives.isEmpty
        ? ''
        : '  (could also be ${g.alternatives.map((a) => a.toStringAsFixed(1)).join(' or ')})';
    _out
      ..writeln(
        '  tempo   ${g.bpm.toStringAsFixed(1)} BPM$other   '
        'confidence ${g.confidence.toStringAsFixed(2)} '
        '(${_word(g.confidence, confidentTempo)})',
      )
      ..writeln('  beats   ${times(g.beats)}${more(g.beats)}')
      ..writeln(
        '  bars    ${g.beatsPerBar}/4 · ${times(g.downbeats)}${more(g.downbeats)}   '
        'confidence ${g.barConfidence.toStringAsFixed(2)} '
        '(${_word(g.barConfidence, confidentBars)})',
      );
    for (final n in g.notes) {
      _out.writeln('  ! $n');
    }
    if (spec != null) {
      try {
        final s = BeatSetup.fromSpec(spec, narrated: spec['lines'] is List);
        _out.writeln(
          '  the reel: ${[if (s.snap != null) 'snaps to the ${s.snap!.name} within ${s.within} s', if (s.autoOffset) 'starts the music on a bar at the first scene change', if (s.endOnBeat) 'lands a bar on the end card', if (!s.wantsGrid) 'does not sync to the beats ("beats": true turns it on)'].join('; ')}',
        );
      } on FormatException catch (e) {
        _out.writeln('  ! ${e.message}');
      }
    }
    _out.writeln('  ✓ $cache');
  }

  static String _word(double v, double sure) =>
      v >= 0.75 ? 'high' : (v >= sure ? 'fair' : 'low');

  static String _clock(double s) {
    final m = s ~/ 60;
    final r = (s - m * 60).round();
    return r == 60 ? '${m + 1}:00' : '$m:${r.toString().padLeft(2, '0')}';
  }
}

/// The music file a reel plays, in the app, or why there is none: the
/// spec's own `music`, else reel.yaml's. The placeholder pad has no beat.
({String? path, String? reason}) reelMusic(
  Project project,
  Map<String, Object?> spec,
) {
  if (specMusicOff(spec)) return (path: null, reason: 'The reel has no music.');
  final sound = spec['sound'];
  if (sound == 'effects' || sound == 'silent') {
    return (
      path: null,
      reason: 'The reel\'s sound is "$sound": no music plays.',
    );
  }
  var file = specMusicFile(spec);
  if (file == null) {
    final yaml = File('${project.reels}/reel.yaml');
    if (yaml.existsSync()) {
      final doc = loadYaml(yaml.readAsStringSync());
      if (doc is YamlMap && doc['music'] != null) file = '${doc['music']}';
    }
  }
  if (file == null) {
    return (
      path: null,
      reason: 'The reel has no music: set "music" in the spec or in reel.yaml.',
    );
  }
  if (file == 'pad') {
    return (
      path: null,
      reason:
          'The reel\'s music is the placeholder pad, which has no beat: point '
          '"music" at a track.',
    );
  }
  final path = file.startsWith('/') ? file : '${project.root.path}/$file';
  if (!File(path).existsSync()) {
    return (path: null, reason: 'No track at $file.');
  }
  return (path: path, reason: null);
}

/// What `GET /api/n/beats?reel=` answers for [spec]: the beats under its
/// music, or why there are none. Listens off the server's thread the first
/// time, then reads the cache.
Future<Map<String, Object?>> beatsAnswer(
  Project project,
  Map<String, Object?> spec,
) async {
  final music = reelMusic(project, spec);
  final path = music.path;
  if (path == null) return {'available': false, 'reason': music.reason};
  final ffmpeg = project.ffmpeg, dir = '${project.out}/beats';
  try {
    final grid = await Isolate.run(
      () => loadBeatsSync(path, ffmpeg: ffmpeg, cacheDir: dir),
    );
    final setup = BeatSetup.fromSpec(spec, narrated: spec['lines'] is List);
    return {
      'available': true,
      ...grid.toJson(),
      'snap': setup.snap?.name,
      'within': setup.within,
    };
  } on BeatsException catch (e) {
    return {'available': false, 'reason': e.message};
  }
}

/// [spec] with the music's beats in it (see [withBeatGrid]) when it syncs to
/// them, for the plan to snap to; as it was when it does not, or when the
/// music cannot be heard.
Future<Map<String, Object?>> specWithBeats(
  Project project,
  Map<String, Object?> spec,
) async {
  final BeatSetup setup;
  try {
    setup = BeatSetup.fromSpec(spec, narrated: true);
  } on FormatException {
    return spec;
  }
  if (!setup.wantsGrid) return spec;
  final path = reelMusic(project, spec).path;
  if (path == null) return spec;
  final ffmpeg = project.ffmpeg, dir = '${project.out}/beats';
  try {
    final grid = await Isolate.run(
      () => loadBeatsSync(path, ffmpeg: ffmpeg, cacheDir: dir),
    );
    return withBeatGrid(spec, grid);
  } on BeatsException {
    return spec;
  }
}
