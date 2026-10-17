/// Device clips, as reels find them: recordings of the real app on a
/// simulator or emulator (or recorded by hand), played inside the phone on
/// a spoken word for what widgets can't draw — a live camera, a map, a
/// share sheet, a permission dialog, the system keyboard.
///
/// Pure Dart, with no Flutter: the command line records and the engine only
/// reads what it left, so a reel never starts a simulator. Where a clip
/// goes, the record kept beside it, whether it still matches its flow and
/// the app's build, the pass that hands a spec's `clip` actions their
/// frames, and the rules for trimming a recording and fitting it to a line.
library;

import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import '../hero/hash.dart';

export 'fit.dart';

/// How tall a clip's frames are kept, at most, in pixels: sharp in a phone
/// that fills a 4K frame's height, light enough to decode each frame.
const clipFrameHeight = 1800;

/// Where the project's clip [name] goes: `<out>/clips/<name>/`.
String clipDir(String out, String name) => '$out/clips/$name';

/// The trimmed recording: `<out>/clips/<name>/clip.mp4`.
String clipVideo(String out, String name) => '${clipDir(out, name)}/clip.mp4';

/// Its frames, for a reel: `<out>/clips/<name>/frames-<key>/`, named by
/// the recording's [key] so a studio that has read one recording never
/// shows its frames for the next.
String clipFramesDir(String out, String name, String key) =>
    '${clipDir(out, name)}/${clipFramesName(key)}';

/// The frames folder's name for a recording's [key].
String clipFramesName(String key) =>
    'frames-${key.length > 10 ? key.substring(0, 10) : key}';

/// A frame's file name: `frame-0001.jpg` for frame 0.
String clipFrameName(int frame) =>
    'frame-${(frame + 1).toString().padLeft(4, '0')}.jpg';

/// Where flow [name] is written: `app_reels/clips/<name>.yaml`, a Maestro
/// flow.
String clipFlowPath(String reels, String name) => '$reels/clips/$name.yaml';

/// The name a recording made by hand is kept under: its file's name without
/// the extension (`app_reels/clips/share.mp4` is `share`).
String clipNameOfFile(String file) {
  final base = file.split('/').last;
  final dot = base.lastIndexOf('.');
  return dot > 0 ? base.substring(0, dot) : base;
}

/// The platforms a clip can be recorded on.
const clipPlatforms = ['ios', 'android'];

/// What reel.yaml's `clips` section says about [platform] (`ios` or
/// `android`), under the app at [root]:
///
/// ```yaml
/// clips:
///   device: ios                 # the default for `clip record`
///   ios:
///     app: build/ios/iphonesimulator/Runner.app   # installed first
///     simulator: iPhone 17 Pro
///   android:
///     app: build/app/outputs/flutter-apk/app-debug.apk
/// ```
///
/// An empty map when there is none.
Map<String, Object?> clipSettings(String root, [String? platform]) {
  final f = File('$root/app_reels/reel.yaml');
  if (!f.existsSync()) return const {};
  final doc = loadYaml(f.readAsStringSync());
  final c = doc is YamlMap ? doc['clips'] : null;
  if (c is! YamlMap) return const {};
  final all = jsonDecode(jsonEncode(c)) as Map<String, Object?>;
  if (platform == null) return all;
  final p = all[platform];
  return {
    if (all['device'] != null) 'device': all['device'],
    if (p is Map) ...p.cast<String, Object?>(),
  };
}

/// A key for the app build at [path] (a `.app` folder or an `.apk`): each
/// file's path, size and time, so a rebuild changes it without reading the
/// whole build. Null when there is nothing there.
String? appBuildKey(String path) {
  final type = FileSystemEntity.typeSync(path);
  if (type == FileSystemEntityType.notFound) return null;
  if (type == FileSystemEntityType.file) {
    final s = File(path).statSync();
    return hashString('${s.size} ${s.modified.millisecondsSinceEpoch}');
  }
  final rows = <String>[];
  for (final e in Directory(path).listSync(recursive: true)) {
    if (e is! File) continue;
    final s = e.statSync();
    rows.add(
      '${e.path.substring(path.length)} ${s.size} '
      '${s.modified.millisecondsSinceEpoch}',
    );
  }
  rows.sort();
  return hashString(rows.join('\n'));
}

/// The key of the build reel.yaml names for [platform] under [root], or
/// null when it names none (the app is already installed) or the build is
/// not there.
String? clipAppKey(String root, String platform) {
  final app = clipSettings(root, platform)['app'];
  if (app is! String || app.isEmpty) return null;
  return appBuildKey(app.startsWith('/') ? app : '$root/$app');
}

/// The cache key of a recording: the flow's (or the hand recording's)
/// contents, the app's build, the platform and the device.
String clipKey({
  required String source,
  required String? app,
  required String platform,
  required String device,
}) => hashString(
  jsonEncode({
    'source': source,
    'app': app,
    'platform': platform,
    'device': device,
  }),
);

/// The record kept beside a clip: `clip.json`.
class ClipManifest {
  /// The cache key ([clipKey]).
  final String key;

  /// Where it came from: `flow` (recorded by `clip record`) or `file` (a
  /// recording made by hand, imported).
  final String source;

  /// The hash of the flow file, or of the file recorded by hand.
  final String input;

  /// The key of the app build it was recorded from; null when the app was
  /// already installed.
  final String? app;

  /// `ios` or `android`; `file` for a recording made by hand.
  final String platform;

  /// The simulator or emulator it was recorded on.
  final String device;

  /// Frames per second.
  final int fps;

  /// How many frames.
  final int frames;

  /// The frame, in pixels.
  final List<int> size;

  /// Where it was cut from the raw recording, in seconds.
  final ({double from, double to}) trim;

  /// When the flow's clip started (its first step acted) and its last step
  /// ended, on the raw recording's clock; null for a recording made by
  /// hand.
  final ({double start, double end})? flow;

  /// When it was recorded.
  final String recorded;

  /// A record.
  const ClipManifest({
    required this.key,
    required this.source,
    required this.input,
    required this.app,
    required this.platform,
    required this.device,
    required this.fps,
    required this.frames,
    required this.size,
    required this.trim,
    required this.recorded,
    this.flow,
  });

  /// How long the clip runs, in seconds.
  double get length => frames / fps;

  /// Reads `clip.json` in [dir]; null when there is none or it does not
  /// read.
  static ClipManifest? read(String dir) {
    final f = File('$dir/clip.json');
    if (!f.existsSync()) return null;
    try {
      final j = (jsonDecode(f.readAsStringSync()) as Map)
          .cast<String, Object?>();
      final trim = (j['trim'] as Map?)?.cast<String, Object?>() ?? const {};
      return ClipManifest(
        key: '${j['key']}',
        source: '${j['source']}',
        input: '${j['input']}',
        app: j['app'] as String?,
        platform: '${j['platform']}',
        device: '${j['device']}',
        fps: (j['fps']! as num).toInt(),
        frames: (j['frames']! as num).toInt(),
        size: [
          for (final x in (j['size'] as List?) ?? const []) (x as num).toInt(),
        ],
        trim: (
          from: (trim['from'] as num?)?.toDouble() ?? 0,
          to: (trim['to'] as num?)?.toDouble() ?? 0,
        ),
        recorded: '${j['recorded'] ?? ''}',
        flow: j['flow'] is Map
            ? (
                start: ((j['flow']! as Map)['start'] as num).toDouble(),
                end: ((j['flow']! as Map)['end'] as num).toDouble(),
              )
            : null,
      );
    } on Object {
      return null;
    }
  }

  /// Writes it to `clip.json` in [dir].
  void write(String dir) => File('$dir/clip.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'key': key,
      'source': source,
      'input': input,
      'app': app,
      'platform': platform,
      'device': device,
      'fps': fps,
      'frames': frames,
      'length': double.parse(length.toStringAsFixed(3)),
      'size': size,
      'trim': {'from': trim.from, 'to': trim.to},
      if (flow case final f?)
        'flow': {
          'start': double.parse(f.start.toStringAsFixed(3)),
          'end': double.parse(f.end.toStringAsFixed(3)),
        },
      'recorded': recorded,
    }),
  );
}

/// A device clip a reel can not use yet, and the command that makes it.
class ClipError implements Exception {
  /// What is wrong and what to run.
  final String message;

  /// An error.
  const ClipError(this.message);

  @override
  String toString() => message;
}

/// A recorded clip, found for a reel.
class DeviceClip {
  /// The folder of frames.
  final String dir;

  /// Its frames per second.
  final int fps;

  /// How many frames.
  final int frames;

  /// The frame, in pixels; empty when not known.
  final List<int> size;

  /// A clip.
  const DeviceClip(this.dir, this.fps, this.frames, {this.size = const []});

  /// How long it runs, in seconds.
  double get length => frames / fps;
}

/// What a `clip` action names: a `flow` in `app_reels/clips/`, or a `file`
/// recorded by hand. [settings] is the action's (`{"flow": "share"}`).
({String name, String? flow, String? file}) clipSource(
  Map<String, Object?> settings,
) {
  final file = settings['file'];
  if (file is String && file.isNotEmpty) {
    return (name: clipNameOfFile(file), flow: null, file: file);
  }
  final flow = '${settings['flow'] ?? ''}';
  return (name: flow, flow: flow, file: null);
}

/// Why the clip in [dir] cannot be used, or null when it can: missing,
/// unfinished, or recorded from another flow ([input] is the flow's hash
/// now) or another build of the app ([app] is its key now; null skips the
/// check).
String? clipStale(String dir, {required String input, String? app}) {
  final m = ClipManifest.read(dir);
  if (m == null) return 'it has not been recorded';
  final frames = '$dir/${clipFramesName(m.key)}';
  for (var i = 0; i < m.frames; i++) {
    if (!File('$frames/${clipFrameName(i)}').existsSync()) {
      return 'frame ${i + 1} is missing';
    }
  }
  if (m.frames == 0) return 'it has no frames';
  if (m.input != input) {
    return m.source == 'file'
        ? 'the recording changed'
        : 'the flow changed since it was recorded';
  }
  if (app != null && m.app != null && m.app != app) {
    return 'the app was built again since it was recorded';
  }
  return null;
}

/// The command that makes clip [settings] (a `clip` action's):
/// `clip record <flow> --device <platform>`, or `clip import <file>`.
String clipCommand(Map<String, Object?> settings, {String? platform}) {
  final src = clipSource(settings);
  if (src.file != null) return 'dart run blaq_reel clip import ${src.file}';
  return 'dart run blaq_reel clip record ${src.name}'
      '${platform == null ? '' : ' --device $platform'}';
}

/// The clip a `clip` action's [settings] name, under the app at [root]
/// with its output in [out]. Throws [ClipError] naming the command to run.
DeviceClip findClip({
  required String root,
  required String out,
  required Map<String, Object?> settings,
}) {
  final src = clipSource(settings);
  if (src.name.isEmpty) {
    throw const ClipError(
      'A clip action names no flow: {"clip": {"flow": "<name>"}} or '
      '{"clip": {"file": "<video>"}}.',
    );
  }
  final dir = clipDir(out, src.name);
  final was = ClipManifest.read(dir);
  final platform = was?.platform != null && was!.platform != 'file'
      ? was.platform
      : '${clipSettings(root)['device'] ?? 'ios'}';
  final command = clipCommand(settings, platform: platform);
  final input = src.file != null
      ? File(_abs(root, src.file!))
      : File(clipFlowPath('$root/app_reels', src.name));
  if (!input.existsSync()) {
    throw ClipError(
      src.file != null
          ? 'No recording at ${src.file} for the device clip "${src.name}".'
          : 'No flow for the device clip "${src.name}": '
                'app_reels/clips/${src.name}.yaml is missing. Write one: '
                '`dart run blaq_reel clip new ${src.name} --from <reel> '
                '--line <n>`',
    );
  }
  final app = was == null || was.platform == 'file'
      ? null
      : clipAppKey(root, was.platform);
  final why = clipStale(dir, input: hashFile(input), app: app);
  if (why != null) {
    // On one line: the render's log shows only the first line of an error.
    throw ClipError(
      'The device clip "${src.name}" cannot play: $why. '
      '${src.file != null ? 'Import' : 'Record'} it first: `$command`',
    );
  }
  final m = ClipManifest.read(dir)!;
  return DeviceClip(
    '$dir/${clipFramesName(m.key)}',
    m.fps,
    m.frames,
    size: m.size,
  );
}

String _abs(String root, String path) =>
    path.startsWith('/') ? path : '$root/$path';

/// Whether [spec] plays a device clip on any line.
bool usesClips(Map<String, Object?> spec) {
  for (final l in (spec['lines'] as List?) ?? const []) {
    final d = l is Map ? l['do'] : null;
    if (d is Map && d.values.any((a) => a is Map && a['clip'] != null)) {
      return true;
    }
  }
  return false;
}

/// The `clip` actions' settings in [spec], in order: `{"flow": "share"}`
/// for the short form.
List<Map<String, Object?>> clipActions(Map<String, Object?> spec) => [
  for (final l in (spec['lines'] as List?) ?? const [])
    if (l is Map && l['do'] is Map)
      for (final a in (l['do']! as Map).values)
        if (a is Map && a['clip'] != null) _settings(a['clip']),
];

Map<String, Object?> _settings(Object? c) =>
    c is Map ? c.cast<String, Object?>() : <String, Object?>{'flow': '$c'};

/// [spec] with each line's `clip` action handed its clip's `frames`, `fps`
/// and `length` ([clip] finds one from the action's settings;
/// [findClip] in a render). Anything [clip] can not supply stops with the
/// command to run.
Map<String, Object?> resolveClips(
  Map<String, Object?> spec, {
  required DeviceClip Function(Map<String, Object?> settings) clip,
}) {
  if (spec['lines'] is! List) return spec;
  return {
    ...spec,
    'lines': [
      for (final l in spec['lines']! as List)
        if (l is Map && l['do'] is Map)
          {
            ...l.cast<String, Object?>(),
            'do': {
              for (final MapEntry(:key, :value)
                  in (l['do']! as Map).cast<String, Object?>().entries)
                key: value is Map && value['clip'] != null
                    ? {
                        ...value.cast<String, Object?>(),
                        'clip': () {
                          final m = _settings(value['clip']);
                          final c = clip(m);
                          return {
                            ...m,
                            'frames': c.dir,
                            'fps': c.fps,
                            'length': double.parse(c.length.toStringAsFixed(3)),
                          };
                        }(),
                      }
                    : value,
            },
          }
        else
          l,
    ],
  };
}
