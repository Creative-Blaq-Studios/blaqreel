import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../src/clips/clip.dart';
import '../src/looks/catalogue.dart';
import '../src/looks/mix.dart';
import '../src/hero/clip.dart';
import '../src/loudness.dart';
import '../src/narration/deliver.dart';
import '../src/narration/model.dart';
import '../src/narration/outputs.dart';
import '../src/narration/plan.dart';
import '../src/narration/variant_files.dart';
import '../src/narration/variants.dart';
import 'ai.dart';
import 'beats_command.dart';
import 'claude_run.dart';
import 'clips.dart';
import 'editor_page.dart';
import 'files.dart';
import 'hero.dart';
import 'narration_check.dart';
import 'narration_draft.dart';
import 'narration_inventory.dart';
import 'project.dart';
import 'studio_page.dart';
import 'translate.dart';
import 'variants_studio.dart';
import 'voice/voice.dart';
import 'worker.dart';

/// What a job does, for saying that it is not built yet.
const _jobVerb = {
  'voice': 'Voicing',
  'align': 'Aligning',
  'draft': 'Drafting',
  'translate': 'Translating',
};

/// The formats a rendered file's name can end in.
const _formats = reelFormats;

/// The studio: every reel and every rendered video of an app in one page.
///
/// `/` is the editor (`editor_page.dart`) for narrated reels: the script as
/// the timeline, with its plan, voice, preview and render. `/classic` is the
/// Library and builder as before, for every reel.
///
/// Pick a reel and a format to work on it: a quick preview renders, with a
/// scrubber, frame stepping, the timeline of scenes, words and cues, and
/// full-size stills on demand, and it renders again whenever a file under
/// `app_reels/` or `lib/` changes. Pick a finished video to watch it with
/// the same timeline. Render a finished video of what you are working on
/// from the page.
class Studio {
  /// The app.
  final Project project;

  /// The port to serve on.
  final int port;

  /// Whether file changes re-render.
  final bool watch;

  /// Whether the studio renders on its own when it starts: reads the reels,
  /// draws the catalogue and renders a preview. Off for tests, which only
  /// talk to its endpoints.
  final bool render;

  /// Works out a narrated reel's plan: [narrationPlan], or a stand-in in
  /// tests.
  final Map<String, Object?> Function(
    Map<String, Object?> spec,
    Timing timing, {
    String format,
  })
  planner;

  /// Voices a reel for `POST /api/n/voice`: [voiceReel], or a stand-in in
  /// tests.
  final Future<VoiceResult> Function(
    Project project,
    String reel, {
    int? line,
    VoiceOptions? options,
    void Function(String message)? log,
  })
  voicer;

  /// Times a recording for `POST /api/n/align`: [alignReel], or a stand-in
  /// in tests.
  final Future<Timing> Function(
    Project project,
    String reel, {
    String? audio,
    void Function(String message)? log,
  })
  aligner;

  /// Drafts a narrated script for `POST /api/n/draft`: [draftNarration], or
  /// a stand-in in tests.
  final Future<NarrationDraft> Function(
    Project project,
    NarrationBrief brief, {
    void Function(ClaudeRun run)? onUpdate,
    void Function(String message)? log,
  })
  scripter;

  /// Translates a reel for `POST /api/n/translate`: [translateReel] with
  /// the person's Claude Code, or a stand-in in tests.
  final Future<List<TranslateOutcome>> Function(
    Project project,
    String reel,
    List<String> langs, {
    bool force,
    void Function(ClaudeRun run)? onUpdate,
    void Function(String message)? log,
  })
  translator;

  HttpServer? _server;

  /// The reel being worked on.
  String reel;

  /// Its format.
  String format;

  /// The latest Claude Code run the studio started, live.
  ClaudeRun? _agent;

  Drafter get _drafter => Drafter(project, onUpdate: (run) => _agent = run);

  var _version = 0;
  var _library = 0;
  String? _job;

  /// How far the render under way is, 0 to 1, from its frame count.
  double? _progress;

  /// When the job under way started.
  DateTime? _jobStarted;
  String _status = 'Starting';
  final List<String> _log = [];
  DateTime? _renderedAt;
  Future<void> _queue = Future.value();
  var _previewQueued = false;

  /// The renderer, kept running so renders skip compiling the app.
  late final RenderWorker _worker = RenderWorker(project);

  /// The 3D hero clips' endpoints.
  late final HeroStudio _hero = HeroStudio(project);

  /// The device clips' endpoints.
  late final ClipStudio _clips = ClipStudio(project);

  /// [spec] with its device clips' lengths, so the plan times them: the
  /// recorded clip's, or before then [clipLength].
  Map<String, Object?> _clipTimes(Map<String, Object?> spec) {
    if (!usesClips(spec)) return spec;
    return resolveClips(
      spec,
      clip: (settings) {
        try {
          return findClip(
            root: project.root.path,
            out: project.out,
            settings: settings,
          );
        } on ClipError {
          return const DeviceClip('', clipFps, clipLength * clipFps ~/ 1);
        }
      },
    );
  }

  /// [spec] with its hero clips' lengths for [format], so the plan times
  /// them: the rendered clip's, or before then its scene's `length`.
  Map<String, Object?> _heroTimes(Map<String, Object?> spec, String format) {
    if (!usesHeroes(spec)) return spec;
    return resolveHeroes(
      spec,
      format: format,
      clip: (name) {
        try {
          return findHeroClip(
            root: project.root.path,
            out: project.out,
            name: name,
            format: format,
          );
        } on HeroClipError {
          final s = heroLengths(spec, project.root.path)[name] ?? heroLength;
          return HeroClip('', 30, (s * 30).round());
        }
      },
    );
  }

  /// The last beat rendered on its own: which, in what frame, and whether it
  /// is rendering, rendered or failed.
  Map<String, Object?>? _beat;

  /// A studio.
  Studio(
    this.project, {
    required this.reel,
    required this.format,
    this.port = 4455,
    this.watch = true,
    this.render = true,
    this.planner = narrationPlan,
    this.voicer = voiceReel,
    this.aligner = alignReel,
    this.scripter = draftNarration,
    this.translator = _translate,
  });

  static Future<List<TranslateOutcome>> _translate(
    Project project,
    String reel,
    List<String> langs, {
    bool force = false,
    void Function(ClaudeRun run)? onUpdate,
    void Function(String message)? log,
  }) => translateReel(
    project,
    reel,
    langs,
    force: force,
    translator: Translator(project, onUpdate: onUpdate),
    log: log,
  );

  String get _dir => '${project.out}/studio';

  String get _specs => '${project.reels}/specs';

  /// Draws every screen the app's kit offers, with its parts, for the
  /// builder's Screens and Parts steps.
  Future<void> catalogue() => _serial('Drawing the screens', () async {
    final code = await _run({'BLAQ_REEL_TASK': 'catalogue'}, log: false);
    if (code == 0) _library++;
  });

  /// The four styles, each drawn on [spec]'s first two beats: short
  /// previews to choose a style by eye. Written as hidden specs (`_style-…`)
  /// and rendered as studio previews.
  Future<bool> styles(Map<String, Object?> spec) {
    var ok = true;
    return _serial('Rendering the style previews', () async {
      final catalogue = _json('$_dir/catalogue/map.json');
      final screens = {
        for (final s
            in (catalogue?['screens'] as List? ?? const [])
                .cast<Map<String, Object?>>())
          '${s['id']}': s,
      };
      final beats = [
        for (final b
            in (spec['beats'] as List? ?? const [])
                .take(2)
                .cast<Map<String, Object?>>())
          _sampleBeat(b, screens),
      ];
      if (beats.isEmpty) {
        ok = false;
        return;
      }
      String brief() {
        final b = '${spec['brief'] ?? ''}'.trim();
        if (b.isEmpty) return 'Your story starts {here}.';
        final first = b.split(RegExp(r'(?<=[.!?])\s')).first;
        return first.length > 48 ? '${first.substring(0, 46)}…' : first;
      }

      Directory(_specs).createSync(recursive: true);
      void write(String pack, Map<String, Object?> extra) =>
          File('$_specs/_style-$pack.json').writeAsStringSync(
            jsonEncode({
              'pack': pack,
              'look': spec['look'] ?? 'mesh',
              'music': 'none',
              'beats': beats,
              ...extra,
            }),
          );
      write('glass', {});
      write('story', {
        'hook': [brief()],
      });
      write('kinetic', {'look': spec['look'] ?? 'mesh'});
      write('glow', {'look': 'ink'});
      for (final (names, format) in [
        ('_style-glass,_style-story', 'vertical'),
        ('_style-kinetic,_style-glow', 'wide'),
      ]) {
        _status = 'Rendering the style previews ($format)';
        final code = await _run({
          'BLAQ_REEL_TASK': 'preview',
          'BLAQ_REEL_NAME': names,
          'BLAQ_REEL_FORMATS': format,
        });
        if (code != 0) ok = false;
      }
      _status = ok ? 'Style previews rendered' : 'A style preview failed';
    }).then((_) => ok);
  }

  /// A beat for a style preview: its own words and parts if it has them,
  /// otherwise the screen's name and its biggest card.
  Map<String, Object?> _sampleBeat(
    Map<String, Object?> b,
    Map<String, Map<String, Object?>> screens,
  ) {
    final screen = screens['${b['screen']}'];
    final label = '${screen?['label'] ?? b['screen']}'
        .split(RegExp(r'[ ·]'))
        .first;
    var parts = (b['parts'] as List?) ?? const [];
    if (parts.isEmpty && screen != null) {
      final candidates =
          (screen['parts']! as List).cast<Map<String, Object?>>().where((p) {
            final n = '${p['name']}';
            return !n.contains('Btn') &&
                !n.contains('Island') &&
                !n.contains('Segmented') &&
                !n.contains('Bar');
          }).toList()..sort((a, c) {
            double area(Map<String, Object?> p) {
              final r = (p['rect']! as List).cast<num>();
              return (r[2] * r[3]).toDouble();
            }

            return area(c).compareTo(area(a));
          });
      parts = [
        if (candidates.isNotEmpty)
          {'type': candidates.first['name'], 'text': candidates.first['text']},
      ];
    }
    final word = '${b['word'] ?? ''}'.trim();
    final line = '${b['line'] ?? ''}'.trim();
    return {
      'screen': b['screen'],
      'parts': parts,
      'word': word.isNotEmpty ? word : '$label.',
      'line': line.isNotEmpty ? line : 'This is {$label}.',
      'length': 4.6,
      if (b['move'] != null) 'move': b['move'],
    };
  }

  /// Renders [look]s of spec [name] at [at] seconds into
  /// `studio/looks/<name>/`, one still each.
  Future<bool> looks(
    String name,
    String format,
    double at,
    List<String> looks,
  ) {
    var ok = true;
    return _serial('Rendering the grounds', () async {
      final dir = Directory('$_dir/looks/$name')..createSync(recursive: true);
      final stem = format == project.format ? name : '$name-$format';
      for (final look in looks) {
        _status = 'Rendering $name on $look';
        final code = await _run({
          'BLAQ_REEL_TASK': 'stills',
          'BLAQ_REEL_NAME': name,
          'BLAQ_REEL_FORMATS': format,
          'BLAQ_REEL_AT': '$at',
          'BLAQ_REEL_LOOK': look,
        });
        if (code != 0) {
          ok = false;
          return;
        }
        File(
          '${project.out}/stills/$stem-${at}s.png',
        ).renameSync('${dir.path}/$look.png');
      }
      _status = 'Grounds rendered';
    }).then((_) => ok);
  }

  /// Serves until the process is stopped.
  Future<Uri> serve({void Function(Uri)? onReady}) async {
    final server = _server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      port,
    );
    final uri = Uri.parse('http://localhost:${server.port}/');
    server.listen(_handle);
    onReady?.call(uri);
    if (watch) _watch();
    if (!render) return uri;
    unawaited(_describe());
    // Compiled while the page loads, ready for the first render.
    unawaited(_worker.start());
    if (!File('$_dir/catalogue/map.json').existsSync()) unawaited(catalogue());
    // A preview from an earlier session is shown as it is; saving a file
    // renders a fresh one.
    if (!File('$_dir/$reel-$format.mp4').existsSync()) unawaited(preview());
    return uri;
  }

  /// Stops serving.
  Future<void> close() async => _server?.close(force: true);

  /// Runs [job] after every job before it: one render at a time.
  Future<void> _serial(String name, Future<void> Function() job) {
    final next = _queue.then((_) async {
      _job = name;
      _progress = null;
      _jobStarted = DateTime.now();
      try {
        await job();
      } finally {
        _job = null;
        _progress = null;
      }
    });
    _queue = next.catchError((Object _) {});
    return next;
  }

  Future<int> _run(Map<String, String> defines, {bool log = true}) async {
    void onLine(String line) {
      // `blaq_reel: promo frame 120/309`: how far the render is.
      final m = RegExp(r'frame (\d+)/(\d+)').firstMatch(line);
      if (m != null) {
        _progress = int.parse(m[1]!) / int.parse(m[2]!);
      }
      if (!log) return;
      if (line.contains('blaq_reel:') ||
          line.contains('EXCEPTION') ||
          line.contains('Error')) {
        _log.add(line.trim());
        if (_log.length > 40) _log.removeAt(0);
      }
    }

    // Renders go to the worker, which has the app compiled already; the rest
    // (and anything it cannot take) run on their own.
    const tasks = {'preview', 'video', 'stills'};
    final task = defines['BLAQ_REEL_TASK'];
    if (tasks.contains(task)) {
      List<String> list(String? v) => [
        for (final x in (v ?? '').split(','))
          if (x.trim().isNotEmpty) x.trim(),
      ];
      var code = 0;
      var taken = true;
      for (final name in list(defines['BLAQ_REEL_NAME'])) {
        final c = await _worker.run({
          'task': task,
          'name': name,
          'formats': list(defines['BLAQ_REEL_FORMATS']),
          'quick': defines['BLAQ_REEL_QUICK'] == 'true',
          'half': defines['BLAQ_REEL_HALF'] == 'true',
          'fourK': defines['BLAQ_REEL_4K'] == 'true',
          if (defines['BLAQ_REEL_LOUDNESS'] != null)
            'loudness': defines['BLAQ_REEL_LOUDNESS'],
          'audio': defines['BLAQ_REEL_AUDIO'] != 'off',
          'at': [
            for (final a in list(defines['BLAQ_REEL_AT'])) double.parse(a),
          ],
          if (defines['BLAQ_REEL_SCENE'] != null)
            'scene': defines['BLAQ_REEL_SCENE'],
          if (defines['BLAQ_REEL_FPS'] != null)
            'fps': int.parse(defines['BLAQ_REEL_FPS']!),
          if (task == 'video')
            ...DeliverOptions.fromDefines(
              chapters: defines['BLAQ_REEL_CHAPTERS'] ?? '',
              thumbnail: defines['BLAQ_REEL_THUMBNAIL'] ?? '',
              loop: defines['BLAQ_REEL_LOOP'] ?? '',
              loopWidth:
                  int.tryParse(defines['BLAQ_REEL_LOOP_WIDTH'] ?? '') ?? 0,
              loopFps: int.tryParse(defines['BLAQ_REEL_LOOP_FPS'] ?? '') ?? 0,
            ).toJob(),
        }, onLine: onLine);
        if (c == null) {
          taken = false;
          break;
        }
        if (c != 0) code = c;
      }
      if (taken) return code;
    }
    return project.renderTest(defines, quiet: true, onLine: onLine);
  }

  /// Reads every reel's timeline in every format, for the library.
  Future<void> _describe() => _serial('Reading the reels', () async {
    await _run({
      'BLAQ_REEL_TASK': 'describe',
      'BLAQ_REEL_FORMATS': 'all',
    }, log: false);
    _library++;
  });

  /// Renders the preview of the reel being worked on. Asking while one is
  /// waiting to start does not queue another.
  Future<void> preview() {
    if (_previewQueued) return Future.value();
    _previewQueued = true;
    return _serial('Rendering the preview', () async {
      _previewQueued = false;
      final r = reel, f = format;
      _status = 'Rendering $r · $f';
      _log.clear();
      final watch = Stopwatch()..start();
      final code = await _run({
        'BLAQ_REEL_TASK': 'preview',
        'BLAQ_REEL_NAME': r,
        'BLAQ_REEL_FORMATS': f,
      });
      if (code == 0) {
        _version++;
        _renderedAt = DateTime.now();
        _status = 'Preview rendered in ${watch.elapsed.inSeconds}s';
      } else {
        _status = 'Render failed — see the log';
      }
      stdout.writeln('studio: $_status');
    });
  }

  /// Renders beat [index] of [spec] on its own, as the reel would draw it,
  /// in [format]: the real screens, so what the editor only sketches (text
  /// typed into a field, a tap) shows as it will. Written as the hidden
  /// spec `_beat` and rendered as a studio preview, `_beat-<format>.mp4`.
  Future<void> beat(
    Map<String, Object?> spec,
    Object index,
    String format, {
    double? pace,
  }) {
    final beats = (spec['beats'] as List? ?? const []);
    // The opening or the end: the reel as it is, only that scene drawn.
    final bookend = index == 'intro' || index == 'outro';
    if (!bookend && (index is! int || index < 0 || index >= beats.length)) {
      return Future.value();
    }
    final b = bookend
        ? const <String, Object?>{}
        : (beats[index as int] as Map).cast<String, Object?>();
    final name = index == 'intro'
        ? 'The intro'
        : index == 'outro'
        ? 'The outro'
        : 'Beat ${(index as int) + 1} · ${b['word'] ?? ''}';
    final version = ((_beat?['version'] as int?) ?? 0) + 1;
    final about = {
      'reel': spec['name'],
      'index': index,
      'word': bookend ? name : b['word'],
      'format': format,
      'version': version,
    };
    _beat = {...about, 'state': 'queued'};
    return _serial(
      'Rendering ${name.toLowerCase().startsWith('the') ? name.toLowerCase() : name}',
      () async {
        _beat = {...about, 'state': 'rendering'};
        Directory(_specs).createSync(recursive: true);
        // Where the beat plays among the beats that play: an odd one swings
        // the other way in its reel, and alone it still does.
        final place = bookend
            ? 0
            : beats
                  .take(index as int)
                  .where((x) => (x as Map)['skip'] != true)
                  .length;
        final one = bookend
            ? ({...spec, 'music': 'none'}..remove('name'))
            : ({
                  ...spec,
                  'beats': [
                    {...b}..remove('skip'),
                  ],
                  'music': 'none',
                  'flip': place.isOdd,
                  // At the speed the beats play at in the whole reel: the
                  // reel's length is for the whole reel, not this beat.
                  'pace': ?pace,
                }
                // The beat alone: no opening, ending, story around it or music.
                ..remove('name')
                ..remove('open')
                ..remove('end')
                ..remove('hook')
                ..remove('problem')
                ..remove('meetLine')
                ..remove('proof')
                ..remove('length'));
        File('$_specs/_beat.json').writeAsStringSync(jsonEncode(one));
        final watch = Stopwatch()..start();
        final code = await _run({
          'BLAQ_REEL_TASK': 'preview',
          'BLAQ_REEL_NAME': '_beat',
          'BLAQ_REEL_FORMATS': format,
          if (index == 'intro') 'BLAQ_REEL_SCENE': 'open',
          if (index == 'outro') 'BLAQ_REEL_SCENE': 'end',
        });
        _beat = {
          ...about,
          'state': code == 0 ? 'done' : 'failed',
          'video': '/files/_beat-$format.mp4?v=$version',
          'seconds': watch.elapsed.inSeconds,
          'rendered': DateTime.now().toIso8601String(),
        };
        _status = code == 0
            ? '$name rendered in ${watch.elapsed.inSeconds}s'
            : '$name failed to render — see the log';
      },
    );
  }

  /// Renders the finished video of the reel being worked on: quick, full
  /// (1080p on the long side) or [fourK], its sound mastered to [loudness]
  /// (LUFS, or `social`) when given, with what [deliver] asks for beside it
  /// (chapters, a poster image, a loop).
  Future<void> finalRender({
    String? name,
    String? at,
    bool quick = false,
    bool fourK = false,
    String? loudness,
    DeliverOptions deliver = const DeliverOptions(),
  }) {
    final r = name ?? reel, f = at ?? format;
    final size = fourK ? ' in 4K' : '';
    return _serial('Rendering $r · $f final$size', () async {
      _status = 'Rendering the final $r · $f$size';
      _log.clear();
      final watch = Stopwatch()..start();
      final code = await _run({
        'BLAQ_REEL_TASK': 'video',
        'BLAQ_REEL_NAME': r,
        'BLAQ_REEL_FORMATS': f,
        if (quick) 'BLAQ_REEL_QUICK': 'true',
        if (fourK && !quick) 'BLAQ_REEL_4K': 'true',
        'BLAQ_REEL_LOUDNESS': ?loudness,
        ...deliver.toDefines(),
      });
      _status = code == 0
          ? 'Final $r · $f rendered in ${watch.elapsed.inSeconds}s'
          : 'Final render failed — see the log';
      _library++;
      stdout.writeln('studio: $_status');
    });
  }

  void _watch() {
    Timer? debounce;
    void changed(FileSystemEvent e) {
      final path = e.path;
      if (!path.endsWith('.dart') && !path.endsWith('.yaml')) return;
      if (path.contains('/out/') || path.contains('/sound/')) return;
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 700), () {
        stdout.writeln('studio: ${path.split('/').last} changed');
        // The worker runs the code it was compiled with.
        if (path.endsWith('.dart')) unawaited(_worker.restart());
        unawaited(_describe());
        unawaited(preview());
      });
    }

    for (final dir in [project.reels, '${project.root.path}/lib']) {
      if (Directory(dir).existsSync()) {
        Directory(dir).watch(recursive: true).listen(changed);
      }
    }
  }

  Map<String, Object?>? _json(String path) {
    final file = File(path);
    if (!file.existsSync()) return null;
    try {
      return jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    } on FormatException {
      return null;
    }
  }

  /// The reels, by the timelines `describe` wrote.
  List<Map<String, Object?>> _reels() {
    final dir = Directory('$_dir/describe');
    final byName = <String, List<Map<String, Object?>>>{};
    if (dir.existsSync()) {
      for (final f in dir.listSync().whereType<File>()) {
        if (!f.path.endsWith('.json')) continue;
        final meta = _json(f.path);
        if (meta == null || '${meta['name']}'.startsWith('_')) continue;
        (byName['${meta['name']}'] ??= []).add({
          'format': meta['format'],
          'length': meta['length'],
          'scenes': (meta['scenes'] as List?)?.length ?? 0,
        });
      }
    }
    return [
      for (final name in byName.keys.toList()..sort())
        {
          'name': name,
          'formats': byName[name]!
            ..sort(
              (a, b) => _formats
                  .indexOf('${a['format']}')
                  .compareTo(_formats.indexOf('${b['format']}')),
            ),
        },
    ];
  }

  /// What a rendered file is: its reel and format, from its name.
  (String, String) _parse(String file) {
    var stem = file.substring(0, file.length - 4);
    if (stem.endsWith('-4k')) stem = stem.substring(0, stem.length - 3);
    for (final f in _formats) {
      if (stem.endsWith('-$f')) {
        return (stem.substring(0, stem.length - f.length - 1), f);
      }
    }
    return (stem, project.format);
  }

  final Map<String, (DateTime, double)> _durations = {};

  double _duration(File file) {
    final modified = file.lastModifiedSync();
    final known = _durations[file.path];
    if (known != null && known.$1 == modified) return known.$2;
    final r = Process.runSync('ffprobe', [
      '-v',
      'error',
      '-show_entries',
      'format=duration',
      '-of',
      'csv=p=0',
      file.path,
    ]);
    final d = double.tryParse('${r.stdout}'.trim()) ?? 0;
    _durations[file.path] = (modified, d);
    return d;
  }

  /// The finished videos in `out/`, newest first.
  List<Map<String, Object?>> _videos() {
    final dir = Directory(project.out);
    if (!dir.existsSync()) return const [];
    final files =
        dir.listSync().whereType<File>().where((f) {
          final name = f.uri.pathSegments.last;
          return name.endsWith('.mp4') &&
              !name.contains('.silent.') &&
              !isLoopClip(project.out, name);
        }).toList()..sort(
          (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
        );
    return [
      for (final f in files)
        () {
          final name = f.uri.pathSegments.last;
          final (r, fmt) = _parse(name);
          return {
            'file': name,
            'path': f.absolute.path,
            'reel': r,
            'format': fmt,
            'bytes': f.lengthSync(),
            'duration': _duration(f),
            'modified': f.lastModifiedSync().toIso8601String(),
          };
        }(),
    ];
  }

  Future<void> _handle(HttpRequest req) async {
    final path = req.uri.path;
    final q = req.uri.queryParameters;
    try {
      switch (path) {
        case '/' || '/editor':
          _send(req, 'text/html; charset=utf-8', utf8.encode(editorPage));
        case '/classic':
          _send(req, 'text/html; charset=utf-8', utf8.encode(studioPage));
        case '/api/brand':
          _sendJson(req, project.brand);
        case '/api/state':
          _sendJson(req, {
            'version': _version,
            'library': _library,
            'job': _job,
            'progress': _progress,
            'jobStarted': _jobStarted?.toIso8601String(),
            'status': _status,
            'renderedAt': _renderedAt?.toIso8601String(),
            'log': _log,
            'reel': reel,
            'format': format,
            'preview': _json('$_dir/$reel-$format.json'),
            'agent': _agent?.toJson(),
            'beat': _beat,
          });
        case '/api/catalogue' when req.method == 'GET':
          _sendJson(req, _json('$_dir/catalogue/map.json'));
        case '/api/catalogue' when req.method == 'POST':
          unawaited(catalogue());
          _sendJson(req, {'ok': true});
        case '/api/specs':
          final dir = Directory(_specs);
          _sendJson(req, [
            // The most recently changed first.
            if (dir.existsSync())
              for (final f
                  in dir.listSync().whereType<File>().toList()..sort(
                    (a, b) =>
                        b.lastModifiedSync().compareTo(a.lastModifiedSync()),
                  ))
                // A reel's languages are listed with it (`/api/n/variants`).
                if (f.path.endsWith('.json') &&
                    !f.uri.pathSegments.last.startsWith('_') &&
                    !f.uri.pathSegments.last
                        .replaceAll('.json', '')
                        .contains('.'))
                  {
                    'name': f.uri.pathSegments.last.replaceAll('.json', ''),
                    'spec': _json(f.path),
                  },
          ]);
        case '/api/spec' when req.method == 'GET':
          final name = _safe(q['name']);
          _sendJson(
            req,
            ReelVariant.parse(name).isVariant
                ? _variantSpec(name)
                : _json('$_specs/$name.json'),
          );
        case '/api/spec'
            when req.method == 'PUT' &&
                ReelVariant.parse(q['name'] ?? '').isVariant:
          // A language saves only what it changes from its reel.
          final spec = jsonDecode(await utf8.decodeStream(req));
          final why = spec is Map
              ? saveVariant(_specs, _safe(q['name']), spec.cast())
              : 'Not a spec.';
          if (why != null) {
            req.response.statusCode = HttpStatus.conflict;
            req.response.write(why);
            await req.response.close();
            return;
          }
          _sendJson(req, {'ok': true});
        case '/api/spec' when req.method == 'PUT':
          final body = await utf8.decodeStream(req);
          final spec = jsonDecode(body);
          Directory(_specs).createSync(recursive: true);
          final file = File('$_specs/${_safe(q['name'])}.json');
          // A rename (`from`) moves the reel: it may not land on another.
          final from = q['from'] == null ? null : _safe(q['from']);
          if (from != null && from != _safe(q['name']) && file.existsSync()) {
            req.response.statusCode = HttpStatus.conflict;
            req.response.write(
              'A reel called "${_safe(q['name'])}" already exists.',
            );
            await req.response.close();
            return;
          }
          file.writeAsStringSync(
            '${const JsonEncoder.withIndent('  ').convert(spec)}\n',
          );
          if (from != null && from != _safe(q['name'])) {
            final old = File('$_specs/$from.json');
            if (old.existsSync()) old.deleteSync();
          }
          _sendJson(req, {'ok': true});
        case '/api/spec/preview' when req.method == 'POST':
          // Read the reels again (a new spec is a new reel), then work on it.
          reel = _safe(q['name']);
          format = q['format'] ?? format;
          unawaited(_describe());
          unawaited(preview());
          _version++;
          _sendJson(req, {'ok': true});
        case '/api/ai' when req.method == 'POST':
          final body =
              jsonDecode(await utf8.decodeStream(req)) as Map<String, Object?>;
          try {
            final draft = await _drafter.draft(
              spec: (body['spec'] as Map?)?.cast<String, Object?>() ?? {},
              brief: '${body['brief'] ?? ''}',
              all: body['all'] == true,
              catalogue: _json('$_dir/catalogue/map.json'),
            );
            _sendJson(req, {'ok': true, 'draft': draft});
          } on CliError catch (e) {
            _sendJson(req, {'ok': false, 'error': e.message});
          }
        case '/api/ai/intro' when req.method == 'POST':
          final body =
              jsonDecode(await utf8.decodeStream(req)) as Map<String, Object?>;
          final logos =
              (_json('$_dir/catalogue/map.json')?['logos'] as Map?)?.keys
                  .map((k) => '$k')
                  .toList() ??
              const <String>[];
          try {
            final intro = await _drafter.intro(
              spec: (body['spec'] as Map?)?.cast<String, Object?>() ?? {},
              asks: '${body['asks'] ?? ''}',
              logos: logos,
            );
            _sendJson(req, {'ok': true, 'intro': intro});
          } on CliError catch (e) {
            _sendJson(req, {'ok': false, 'error': e.message});
          }
        case '/api/styles':
          if (req.method == 'POST') {
            final spec =
                jsonDecode(await utf8.decodeStream(req))
                    as Map<String, Object?>;
            final ok = await styles(spec);
            if (!ok) {
              _sendJson(req, {'ok': false});
              return;
            }
          }
          final stamp = DateTime.now().millisecondsSinceEpoch;
          _sendJson(req, {
            'ok': true,
            'clips': {
              for (final (pack, format) in [
                ('glass', 'vertical'),
                ('kinetic', 'wide'),
                ('glow', 'wide'),
                ('story', 'vertical'),
              ])
                if (File('$_dir/_style-$pack-$format.mp4').existsSync())
                  pack: '/files/_style-$pack-$format.mp4?v=$stamp',
            },
          });
        case '/api/screens/unstaged':
          _sendJson(req, _unstaged());
        case '/api/inventory' when req.method == 'GET':
          _sendJson(req, _inventory());
        case '/api/inventory/scan' when req.method == 'POST':
          await _serial('Taking the inventory with Claude', () async {
            _status = 'Claude is reading the app';
            final found = await _drafter.inventory();
            mergeInventory(project, found, replace: true);
          });
          _sendJson(req, _inventory());
        case '/api/inventory/find' when req.method == 'POST':
          final body =
              jsonDecode(await utf8.decodeStream(req)) as Map<String, Object?>;
          var added = <Map<String, Object?>>[];
          await _serial('Looking for it with Claude', () async {
            _status = 'Claude is looking';
            added = await _drafter.inventory(
              lookFor: '${body['description'] ?? ''}',
            );
            mergeInventory(project, added);
          });
          _sendJson(req, {..._inventory(), 'added': added});
        case '/api/screens/stage' when req.method == 'POST':
          final body =
              jsonDecode(await utf8.decodeStream(req)) as Map<String, Object?>;
          String? summary;
          String? error;
          await _serial('Staging a screen with Claude', () async {
            _status = 'Claude is staging the screen';
            try {
              summary = await _drafter.stageScreen(
                name: body['name'] as String?,
                file: body['file'] as String?,
                description: body['description'] as String?,
                items: [
                  for (final i in (body['items'] as List?) ?? const [])
                    (i as Map).cast<String, Object?>(),
                ],
              );
            } on CliError catch (e) {
              error = e.message;
            }
          });
          if (error == null) await catalogue();
          _sendJson(req, {
            'ok': error == null,
            'summary': summary,
            'error': error,
          });
        case '/api/looks' when req.method == 'POST':
          final name = _safe(q['name']);
          final ok = await looks(
            name,
            q['format'] ?? project.format,
            double.parse(q['at'] ?? '4.2'),
            (q['looks'] ?? 'ink,mesh,butter,studio,grid').split(','),
          );
          _sendJson(req, {'ok': ok});
        case '/api/reveal' || '/api/openfile' when req.method == 'POST':
          // Only a file in the output folder, by its name.
          final name = q['file'] ?? '';
          final file = File('${project.out}/$name');
          if (name.isEmpty || name.contains('/') || !file.existsSync()) {
            _sendJson(req, {'ok': false, 'error': 'No such video'});
          } else {
            if (path == '/api/reveal') {
              await revealFile(file.path);
            } else {
              await openFile(file.path);
            }
            _sendJson(req, {'ok': true, 'path': file.absolute.path});
          }
        case '/api/clean':
          // GET: what would go; POST: clean it up.
          final items = cleanPlan(
            project,
            finals: q['finals'] == '1',
            keep: int.tryParse(q['keep'] ?? '') ?? 1,
          );
          final total = items.fold(0, (n, i) => n + i.bytes);
          if (req.method == 'POST') {
            final freed = cleanUp(items);
            _library++;
            _status = 'Cleaned up: freed ${readableSize(freed)}';
            _sendJson(req, {'ok': true, 'freed': freed});
          } else {
            _sendJson(req, {
              'items': [for (final i in items) i.toJson()],
              'total': total,
            });
          }
        case '/api/library':
          _sendJson(req, {'reels': _reels(), 'videos': _videos()});
        case '/api/meta':
          _sendJson(
            req,
            _json('$_dir/describe/${q['reel']}-${q['format']}.json'),
          );
        case '/api/select' when req.method == 'POST':
          reel = q['reel'] ?? reel;
          format = q['format'] ?? format;
          _version++;
          if (!File('$_dir/$reel-$format.mp4').existsSync()) {
            unawaited(preview());
          }
          _sendJson(req, {'ok': true});
        case '/api/render' when req.method == 'POST':
          unawaited(preview());
          _sendJson(req, {'ok': true});
        case '/api/beat' when req.method == 'POST':
          final body =
              jsonDecode(await utf8.decodeStream(req)) as Map<String, Object?>;
          unawaited(
            beat(
              (body['spec']! as Map).cast<String, Object?>(),
              body['index'] is num
                  ? (body['index']! as num).toInt()
                  : '${body['index']}',
              '${body['format'] ?? format}',
              pace: (body['pace'] as num?)?.toDouble(),
            ),
          );
          _sendJson(req, {'ok': true});
        case '/api/final' when req.method == 'POST':
          // Any reel, in one or more formats (`formats=vertical,wide`),
          // quick, full or 4K (`quality`), mastered to `loudness` when
          // given; each a job of its own, one after another.
          final level = q['loudness'];
          if (level != null) {
            try {
              parseLoudness(level);
            } on FormatException catch (e) {
              req.response.statusCode = HttpStatus.badRequest;
              _sendJson(req, {'ok': false, 'error': e.message});
              return;
            }
          }
          // Beside each video: `chapters=0`, `thumbnail=0` to leave them
          // out, `loop=4.5-9.2` (or `off`), `loopWidth`, `loopFps`.
          final deliver = DeliverOptions.fromQuery(q);
          try {
            deliver.validate();
          } on FormatException catch (e) {
            req.response.statusCode = HttpStatus.badRequest;
            _sendJson(req, {'ok': false, 'error': e.message});
            return;
          }
          for (final f in (q['formats'] ?? format).split(',')) {
            unawaited(
              finalRender(
                name: q['reel'],
                at: f.trim(),
                quick: q['quality'] == 'quick',
                fourK: q['quality'] == '4k',
                loudness: level,
                deliver: deliver,
              ),
            );
          }
          _sendJson(req, {'ok': true});
        case '/api/still' when req.method == 'POST':
          final t = double.parse(q['t'] ?? '0').toStringAsFixed(2);
          final r = q['reel'] ?? reel, f = q['format'] ?? format;
          var code = 1;
          await _serial('Rendering a still', () async {
            code = await _run({
              'BLAQ_REEL_TASK': 'stills',
              'BLAQ_REEL_NAME': r,
              'BLAQ_REEL_FORMATS': f,
              'BLAQ_REEL_AT': t,
            });
          });
          final stem = f == project.format ? r : '$r-$f';
          final name = '$stem-${double.parse(t)}s.png';
          _sendJson(req, {
            'ok': code == 0,
            'url': '/stills/$name',
            'path': '${project.out}/stills/$name',
          });
        default:
          if (path.startsWith('/api/hero') && await _hero.handle(req)) {
            // Answered.
          } else if (path.startsWith('/api/clips') &&
              await _clips.handle(req)) {
            // Answered.
          } else if (path.startsWith('/api/n/')) {
            try {
              await _narration(req, path.substring(7), q);
            } on FormatException catch (e) {
              // A spec or a name that does not read: say what, as JSON.
              _error(req, HttpStatus.unprocessableEntity, e.message);
            }
          } else if (path.startsWith('/files/')) {
            await _file(req, File('$_dir/${path.substring(7)}'));
          } else if (path.startsWith('/out/')) {
            await _file(req, File('${project.out}/${path.substring(5)}'));
          } else if (path.startsWith('/stills/')) {
            await _file(
              req,
              File('${project.out}/stills/${path.substring(8)}'),
            );
          } else if (path.startsWith('/catalogue/')) {
            await _file(req, File('$_dir/catalogue/${path.substring(11)}'));
          } else if (path.startsWith('/looks/')) {
            await _file(req, File('$_dir/looks/${path.substring(7)}'));
          } else if (path.startsWith('/thumbs/')) {
            await _thumb(req, path.substring(8));
          } else {
            req.response.statusCode = HttpStatus.notFound;
            await req.response.close();
          }
      }
    } catch (e) {
      req.response.statusCode = HttpStatus.internalServerError;
      req.response.write('$e');
      await req.response.close();
    }
  }

  static const _types = {
    'mp4': 'video/mp4',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'wav': 'audio/wav',
    'mp3': 'audio/mpeg',
    'm4a': 'audio/mp4',
    'webp': 'image/webp',
    'gif': 'image/gif',
    'srt': 'text/plain; charset=utf-8',
    'vtt': 'text/vtt; charset=utf-8',
    'txt': 'text/plain; charset=utf-8',
  };

  /// A frame from a second into a finished video, made once per version of
  /// it.
  Future<void> _thumb(HttpRequest req, String name) async {
    final video = File('${project.out}/${name.replaceAll('.jpg', '.mp4')}');
    if (!video.existsSync() || name.contains('..')) {
      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
      return;
    }
    final thumb = File('$_dir/thumbs/$name');
    if (!thumb.existsSync() ||
        thumb.lastModifiedSync().isBefore(video.lastModifiedSync())) {
      thumb.parent.createSync(recursive: true);
      await Process.run(project.ffmpeg, [
        '-y',
        '-loglevel',
        'error',
        '-ss',
        '1.2',
        '-i',
        video.path,
        '-frames:v',
        '1',
        '-vf',
        'scale=240:-2',
        thumb.path,
      ]);
    }
    await _file(req, thumb);
  }

  /// The inventory, each item marked with whether the kit stages it yet.
  Map<String, Object?> _inventory() {
    final file = File('${project.reels}/inventory.json');
    final staged = StringBuffer();
    for (final f in ['kit.dart', 'screens.dart']) {
      final k = File('${project.reels}/$f');
      if (k.existsSync()) staged.write(k.readAsStringSync());
    }
    if (!file.existsSync()) return {'items': const [], 'taken': null};
    final doc = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    return {
      'taken': doc['taken'],
      'items': [
        for (final i in (doc['items']! as List).cast<Map<String, Object?>>())
          {...i, 'staged': staged.toString().contains('${i['name']}')},
      ],
    };
  }

  /// Screens in the app's code that the kit does not offer yet: every
  /// `…Screen` widget in lib/ not named in app_reels/.
  List<Map<String, String>> _unstaged() {
    final staged = StringBuffer();
    for (final f in ['kit.dart', 'screens.dart']) {
      final file = File('${project.reels}/$f');
      if (file.existsSync()) staged.write(file.readAsStringSync());
    }
    final lib = Directory('${project.root.path}/lib');
    if (!lib.existsSync()) return const [];
    final found = <Map<String, String>>[];
    final pattern = RegExp(r'class (\w+Screen) extends');
    for (final f in lib.listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      for (final m in pattern.allMatches(f.readAsStringSync())) {
        final name = m.group(1)!;
        if (staged.toString().contains(name)) continue;
        found.add({
          'name': name,
          'file': f.path.substring(project.root.path.length + 1),
        });
      }
    }
    found.sort((a, b) => a['name']!.compareTo(b['name']!));
    return found;
  }

  // ---- Narration: the editor's endpoints (`/api/n/*`) ----

  /// Jobs the editor started (voicing, aligning), by id.
  final Map<String, NarrationJob> _jobs = {};
  var _jobCount = 0;

  /// Voicing and aligning run one at a time: they write the same files.
  Future<void> _voiceQueue = Future.value();

  String _voiceDir(String reel) => '${project.reels}/voice/$reel';

  /// The spec of the variant [name] (`promo.fr`, `promo.hook2`), or null.
  Map<String, Object?>? _variantSpec(String name) {
    try {
      return readVariantSpec(_specs, name);
    } on FormatException {
      return null;
    }
  }

  /// The spec of [reel] and its script, or an answer saying why not.
  ({Map<String, Object?> spec, NarrationScript script})? _narrated(
    HttpRequest req,
    String reel,
  ) {
    final spec = ReelVariant.parse(reel).isVariant
        ? _variantSpec(reel)
        : _json('$_specs/$reel.json');
    if (spec == null) {
      _error(req, HttpStatus.notFound, 'No reel called "$reel".');
      return null;
    }
    final script = NarrationScript.fromSpec(spec);
    if (script == null) {
      _error(
        req,
        HttpStatus.badRequest,
        '"$reel" is not narrated: it has no lines. Open it in the classic '
        'studio.',
      );
      return null;
    }
    return (spec: spec, script: script);
  }

  /// The times the plan of [reel] is built on: `timing.json` when it still
  /// fits the script; otherwise the estimate (or, for `timing: read`, the
  /// reading pace), with [stale] set when a take no longer fits.
  ({Timing timing, Timing? take, bool stale}) _timingOf(
    String reel,
    Map<String, Object?> spec,
    NarrationScript script,
  ) {
    Timing? take;
    final file = File('${_voiceDir(reel)}/timing.json');
    if (file.existsSync()) {
      try {
        take = Timing.fromJson(
          (jsonDecode(file.readAsStringSync()) as Map).cast<String, Object?>(),
        );
      } on Object {
        take = null;
      }
    }
    if (take != null && take.fits(script)) {
      return (timing: take, take: take, stale: false);
    }
    final paced = script.timing == 'read'
        ? readingTiming(script)
        : estimateTiming(script);
    return (timing: paced, take: take, stale: take != null);
  }

  /// The take of [reel]: `timing.json`'s audio when it is in the app's
  /// folder, else `voice/<reel>/take.wav`.
  File? _take(String reel) {
    final timing = _json('${_voiceDir(reel)}/timing.json');
    final audio = timing?['audio'];
    if (audio is String && audio.isNotEmpty && !audio.contains('..')) {
      final f = File(
        audio.startsWith('/') ? audio : '${project.root.path}/$audio',
      );
      if (f.path.startsWith(project.root.path) && f.existsSync()) return f;
    }
    final f = File('${_voiceDir(reel)}/take.wav');
    return f.existsSync() ? f : null;
  }

  /// When the preview of [reel] in [format] was rendered, and whether
  /// anything it was made from (the spec, the timing, the take) changed
  /// since.
  Map<String, Object?> _previewState(String reel, String format) {
    final video = File('$_dir/$reel-$format.mp4');
    final inputs = [
      File('$_specs/$reel.json'),
      File('${_voiceDir(reel)}/timing.json'),
      ?_take(reel),
    ].where((f) => f.existsSync()).map((f) => f.lastModifiedSync());
    final changed = inputs.isEmpty
        ? null
        : inputs.reduce((a, b) => a.isAfter(b) ? a : b);
    final rendered = video.existsSync() ? video.lastModifiedSync() : null;
    return {
      'reel': reel,
      'format': format,
      'exists': rendered != null,
      'url': rendered == null
          ? null
          : '/files/$reel-$format.mp4?v=${rendered.millisecondsSinceEpoch}',
      'rendered': rendered?.toIso8601String(),
      'changed': changed?.toIso8601String(),
      'stale': rendered != null && changed != null && changed.isAfter(rendered),
      'rendering': _job == 'Rendering the preview' && reel == this.reel,
      'version': _version,
    };
  }

  Future<Map<String, Object?>> _body(HttpRequest req) async {
    final text = await utf8.decodeStream(req);
    if (text.trim().isEmpty) return {};
    return (jsonDecode(text) as Map).cast<String, Object?>();
  }

  /// The cues `app_reels/host.dart` gives its host, sorted, for a `hear`
  /// action; null when the file is not there or cannot tell.
  List<String>? _hostCues() {
    final host = File('${project.reels}/host.dart');
    final cues = NarrationInventory.hostCues(
      host.existsSync() ? host.readAsStringSync() : null,
    );
    return cues == null ? null : (cues.toList()..sort());
  }

  /// Answers the editor's `/api/n/<what>` requests; see `docs/narration.md`.
  Future<void> _narration(
    HttpRequest req,
    String what,
    Map<String, String> q,
  ) async {
    switch (what) {
      case 'looks' when req.method == 'GET':
        // Every look a narrated reel can wear, the slots one can borrow,
        // and the parts a chapter key may name.
        _sendJson(req, {
          'default': defaultLook,
          'looks': [for (final l in lookCatalogue) l.toJson()],
          'slots': lookSlots,
          'parts': arcParts,
          'moves': {
            'hand': [for (final m in HandMove.values) m.name],
            'focus': [for (final m in FocusMove.values) m.name],
            'reveal': [for (final m in RevealMove.values) m.name],
            'transition': [for (final m in TransitionMove.values) m.name],
            'captions': [for (final m in CaptionMove.values) m.name],
          },
        });
      case 'plan' when req.method == 'GET':
        final reel = _safe(q['reel']);
        final n = _narrated(req, reel);
        if (n == null) return;
        final format = q['format'] ?? '${n.spec['format'] ?? project.format}';
        final t = _timingOf(reel, n.spec, n.script);
        final take = _take(reel);
        final studio = {
          'reel': reel,
          'format': format,
          'take': {
            'exists': take != null,
            'url': take == null
                ? null
                : '/api/n/audio?reel=$reel&v=${take.lastModifiedSync().millisecondsSinceEpoch}',
            'source': t.take?.source,
            'length': t.take?.length,
            'stale': t.stale,
          },
          'preview': _previewState(reel, format),
          // The seams the host offers a hear action; null when host.dart
          // cannot tell.
          'cues': _hostCues(),
        };
        try {
          // With the music's beats in it, when the spec syncs to them, and
          // the hero clips' lengths.
          final spec = await specWithBeats(
            project,
            _clipTimes(_heroTimes(n.spec, format)),
          );
          final plan = planner(spec, t.timing, format: format);
          // Where the take starts on the video's clock: after any intro.
          final lines = (plan['lines'] as List?) ?? const [];
          final firstWord = lines.isEmpty
              ? null
              : ((lines.first as Map)['words'] as List?)?.firstOrNull;
          final voiceAt = firstWord is Map && t.timing.words.isNotEmpty
              ? (firstWord['s'] as num).toDouble() - t.timing.words.first.s
              : 0.0;
          if (t.stale) {
            plan['timing'] = {
              ...?(plan['timing'] as Map?)?.cast<String, Object?>(),
              'stale': true,
            };
          }
          _sendJson(req, {
            ...plan,
            'studio': {
              ...studio,
              'voiceAt': voiceAt,
              // Looks the spec names that do not exist, with where: the
              // render would refuse them.
              'unknownLooks': LookMix.of(
                n.spec,
                format: format,
              ).unknown([for (final l in lookCatalogue) l.id]),
            },
          });
        } on UnimplementedError catch (e) {
          _unimplemented(req, 'The narration plan', e, {
            'studio': studio,
            'timing': t.timing.toJson(),
          });
        }
      case 'beats' when req.method == 'GET':
        final reel = _safe(q['reel']);
        final n = _narrated(req, reel);
        if (n == null) return;
        _sendJson(req, await beatsAnswer(project, n.spec));
      case 'script' when req.method == 'POST':
        final reel = _safe('${(await _body(req))['reel'] ?? q['reel']}');
        final n = _narrated(req, reel);
        if (n == null) return;
        try {
          final target = estimateTiming(n.script);
          final text = voiceScript(n.script, target, title: reel);
          final provider = '${n.script.voice['provider'] ?? 'elevenlabs'}';
          final tts = ttsText(
            n.script,
            provider: provider == 'kokoro' ? 'elevenlabs' : provider,
          );
          final dir = Directory(_voiceDir(reel))..createSync(recursive: true);
          File('${dir.path}/voice-script.txt').writeAsStringSync(text);
          File('${dir.path}/tts.txt').writeAsStringSync(tts);
          final timing = File('${dir.path}/timing.json');
          // A real take's times are never replaced by an estimate.
          if (!timing.existsSync()) {
            timing.writeAsStringSync(
              '${const JsonEncoder.withIndent('  ').convert(target.toJson())}\n',
            );
          }
          _sendJson(req, {
            'ok': true,
            'script': text,
            'tts': tts,
            'files': [
              for (final f in ['voice-script.txt', 'tts.txt', 'timing.json'])
                'app_reels/voice/$reel/$f',
            ],
          });
        } on UnimplementedError catch (e) {
          _unimplemented(req, 'The voice script', e);
        }
      case 'voice' || 'align' when req.method == 'POST':
        final body = await _body(req);
        final reel = _safe('${body['reel'] ?? q['reel']}');
        if (_narrated(req, reel) == null) return;
        final line = (body['line'] as num?)?.toInt();
        final options =
            body['provider'] == null &&
                body['voice'] == null &&
                body['speed'] == null
            ? null
            : VoiceOptions(
                provider: '${body['provider'] ?? 'kokoro'}',
                voice: body['voice'] as String?,
                speed: (body['speed'] as num?)?.toDouble() ?? 1,
              );
        final audio = body['audio'] as String?;
        final job = _startJob(what, reel, (log) async {
          if (what == 'voice') {
            final r = await voicer(
              project,
              reel,
              line: line,
              options: options,
              log: log,
            );
            return {'audio': r.audio, ..._timingSummary(r.timing)};
          }
          final t = await aligner(project, reel, audio: audio, log: log);
          return _timingSummary(t);
        }, line: line);
        // A job that cannot run at all says so straight away.
        await Future.any([
          job.finished.future,
          Future<void>.delayed(const Duration(milliseconds: 60)),
        ]);
        if (job.unimplemented) {
          _error(req, HttpStatus.notImplemented, job.error!, {
            'id': job.id,
            'unimplemented': true,
          });
        } else {
          _sendJson(req, {'ok': true, 'id': job.id, 'state': job.state});
        }
      case 'draft' when req.method == 'POST':
        final body = await _body(req);
        final reel = _safe('${body['reel'] ?? q['reel']}');
        if (_jobs.values.any(
          (j) => j.kind == 'draft' && !j.finished.isCompleted,
        )) {
          _error(req, HttpStatus.conflict, 'Claude is already drafting.');
          return;
        }
        // A reel that is there carries its voice, look and end card into
        // the draft; a new one starts from the defaults.
        Map<String, Object?>? start;
        if (File('$_specs/$reel.json').existsSync()) {
          final n = _narrated(req, reel);
          if (n == null) return;
          start = n.spec;
        }
        final brief = NarrationBrief.fromJson(body, start: start);
        final job = _startJob('draft', reel, (log) async {
          final draft = await scripter(
            project,
            brief,
            onUpdate: (run) => _agent = run,
            log: log,
          );
          return draft.toJson();
        }, queued: false);
        _sendJson(req, {'ok': true, 'id': job.id, 'state': job.state});
      case 'check' when req.method == 'POST':
        final body = await _body(req);
        final reel = _safe('${body['reel'] ?? q['reel']}');
        final n = _narrated(req, reel);
        if (n == null) return;
        final seconds = (body['seconds'] as num?)?.toDouble();
        final problems = checkNarration(
          n.spec,
          NarrationInventory.read(project),
          target: seconds == null
              ? null
              : LengthTarget(
                  seconds,
                  (body['pace'] as num?)?.toDouble() ?? n.script.pace,
                ),
        );
        _sendJson(req, {
          'ok': true,
          'problems': [for (final p in problems) p.toJson()],
          'warnings': [
            for (final p in warnNarration(
              n.spec,
              NarrationInventory.read(project),
            ))
              p.toJson(),
          ],
        });
      case 'job' when req.method == 'GET':
        final job = _jobs[q['id']];
        if (job == null) {
          _error(req, HttpStatus.notFound, 'No such job.');
        } else {
          _sendJson(req, job.toJson());
        }
      case 'audio' when req.method == 'GET':
        final take = _take(_safe(q['reel']));
        if (take == null) {
          _error(req, HttpStatus.notFound, 'This reel has no take yet.');
        } else {
          await _file(req, take);
        }
      case 'peaks' when req.method == 'GET':
        final take = _take(_safe(q['reel']));
        if (take == null) {
          _error(req, HttpStatus.notFound, 'This reel has no take yet.');
          return;
        }
        final count = (int.tryParse(q['n'] ?? '') ?? 480).clamp(1, 4000);
        final modified = take.lastModifiedSync();
        final key = '${take.path}#$count';
        final known = _peaks[key];
        WavPeaks peaks;
        if (known != null && known.$1 == modified) {
          peaks = known.$2;
        } else {
          try {
            peaks = wavPeaks(take.readAsBytesSync(), count: count);
          } on FormatException catch (e) {
            _error(req, HttpStatus.unsupportedMediaType, e.message);
            return;
          }
          _peaks[key] = (modified, peaks);
        }
        _sendJson(req, peaks.toJson());
      case 'preview' when req.method == 'GET':
        _sendJson(req, _previewState(_safe(q['reel']), q['format'] ?? format));
      case 'preview' when req.method == 'POST':
        final body = await _body(req);
        final r = _safe('${body['reel'] ?? q['reel']}');
        final f = '${body['format'] ?? q['format'] ?? format}';
        if (!_formats.contains(f)) {
          _error(req, HttpStatus.badRequest, 'No format "$f".');
          return;
        }
        reel = r;
        format = f;
        _version++;
        unawaited(preview());
        _sendJson(req, {
          'ok': true,
          'queued': true,
          'url': '/files/$r-$f.mp4',
          ..._previewState(r, f),
        });
      case 'variants' when req.method == 'GET':
        _sendJson(req, variantsOf(project, _safe(q['reel'])));
      case 'translate' when req.method == 'POST':
        final body = await _body(req);
        final reel = ReelVariant.parse(
          _safe('${body['reel'] ?? q['reel']}'),
        ).reel;
        if (_narrated(req, reel) == null) return;
        final List<String> langs;
        try {
          langs = parseLanguages(
            body['to'] is List
                ? (body['to']! as List).join(',')
                : '${body['to'] ?? ''}',
          );
        } on FormatException catch (e) {
          _error(req, 422, e.message);
          return;
        }
        if (_jobs.values.any(
          (j) => j.kind == 'translate' && !j.finished.isCompleted,
        )) {
          _error(req, HttpStatus.conflict, 'Claude is already translating.');
          return;
        }
        final job = _startJob('translate', reel, (log) async {
          final done = await translator(
            project,
            reel,
            langs,
            force: body['force'] == true,
            onUpdate: (run) => _agent = run,
            log: log,
          );
          return {
            'translations': [
              for (final o in done)
                {
                  'lang': o.lang,
                  'file': o.file,
                  'skipped': o.skipped,
                  ...?o.translation?.toJson(),
                },
            ],
          };
        }, queued: false);
        _sendJson(req, {'ok': true, 'id': job.id, 'state': job.state});
      case 'outputs' when req.method == 'GET':
        final reel = _safe(q['reel']);
        final dir = Directory(project.out);
        final files = dir.existsSync()
            ? (dir.listSync().whereType<File>().where((f) {
                final n = f.uri.pathSegments.last;
                return isRenderOf(
                  n,
                  reel,
                  exts: const [...renderExts, ...deliverExts],
                  loops: true,
                );
              }).toList()..sort(
                (a, b) => compareOutputs(
                  a.uri.pathSegments.last,
                  b.uri.pathSegments.last,
                ),
              ))
            : <File>[];
        _sendJson(req, [
          for (final f in files)
            {
              'file': f.uri.pathSegments.last,
              'url': '/out/${f.uri.pathSegments.last}',
              'bytes': f.lengthSync(),
              'modified': f.lastModifiedSync().toIso8601String(),
            },
        ]);
      default:
        _error(req, HttpStatus.notFound, 'No such endpoint: /api/n/$what');
    }
  }

  final Map<String, (DateTime, WavPeaks)> _peaks = {};

  Map<String, Object?> _timingSummary(Timing t) => {
    'source': t.source,
    'length': t.length,
    'matched': t.matched,
    'total': t.words.length,
  };

  /// Starts [work] as a job, after any voicing or aligning before it; a job
  /// that is not [queued] (a draft, which touches no file) starts at once.
  NarrationJob _startJob(
    String kind,
    String reel,
    Future<Map<String, Object?>> Function(void Function(String) log) work, {
    int? line,
    bool queued = true,
  }) {
    final job = NarrationJob(
      'j${++_jobCount}-${DateTime.now().millisecondsSinceEpoch}',
      kind,
      reel,
      line: line,
    );
    _jobs[job.id] = job;
    // Old finished jobs go; the last fifty are kept.
    if (_jobs.length > 50) _jobs.remove(_jobs.keys.first);
    Future<void> go() async {
      job.state = 'running';
      job.startedAt = DateTime.now();
      try {
        job.result = await work(job.add);
        job.state = 'done';
        if (kind != 'draft') _version++;
      } on UnimplementedError catch (e) {
        job
          ..state = 'failed'
          ..unimplemented = true
          ..error = '${_jobVerb[kind]} is not built yet: ${e.message ?? e}';
      } on Object catch (e) {
        job
          ..state = 'failed'
          ..error = e is CliError ? e.message : '$e';
      } finally {
        job.endedAt = DateTime.now();
        if (!job.finished.isCompleted) job.finished.complete();
      }
    }

    if (queued) {
      _voiceQueue = _voiceQueue.then((_) => go()).catchError((Object _) {});
    } else {
      unawaited(go());
    }
    return job;
  }

  void _unimplemented(
    HttpRequest req,
    String what,
    UnimplementedError e, [
    Map<String, Object?> extra = const {},
  ]) => _error(
    req,
    HttpStatus.notImplemented,
    '$what is not built yet: ${e.message ?? e}',
    {'unimplemented': true, ...extra},
  );

  void _error(
    HttpRequest req,
    int status,
    String message, [
    Map<String, Object?> extra = const {},
  ]) {
    req.response.statusCode = status;
    _sendJson(req, {'ok': false, 'error': message, ...extra});
  }

  /// A name safe to use as a file name.
  static String _safe(String? name) {
    final n = (name ?? '').trim();
    // A reel, or one of its languages and hooks: `promo.fr.hook2`.
    if (!RegExp(
      r'^[a-z0-9][a-z0-9_-]{0,60}(\.[a-z]{2,3}(-[a-z0-9]{2,8})?)?'
      r'(\.hook[1-9][0-9]?)?$',
    ).hasMatch(n)) {
      throw FormatException(
        'A reel name is lowercase letters, digits, - and _.',
      );
    }
    return n;
  }

  void _sendJson(HttpRequest req, Object? data) =>
      _send(req, 'application/json', utf8.encode(jsonEncode(data)));

  void _send(HttpRequest req, String type, List<int> body) {
    req.response.headers
      ..set(HttpHeaders.contentTypeHeader, type)
      ..set(HttpHeaders.cacheControlHeader, 'no-store');
    req.response.add(body);
    unawaited(req.response.close());
  }

  /// Serves [file], honouring Range requests so a video can be scrubbed.
  Future<void> _file(HttpRequest req, File file) async {
    final res = req.response;
    if (!file.existsSync() || file.path.contains('..')) {
      res.statusCode = HttpStatus.notFound;
      await res.close();
      return;
    }
    final length = file.lengthSync();
    final type = _types[file.path.split('.').last] ?? 'application/json';
    res.headers
      ..set(HttpHeaders.contentTypeHeader, type)
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..set(HttpHeaders.cacheControlHeader, 'no-store');
    final range = req.headers.value(HttpHeaders.rangeHeader);
    final m = range == null
        ? null
        : RegExp(r'bytes=(\d*)-(\d*)').firstMatch(range);
    if (m == null) {
      res.contentLength = length;
      await res.addStream(file.openRead());
      await res.close();
      return;
    }
    final start = m.group(1)!.isEmpty ? 0 : int.parse(m.group(1)!);
    final end = m.group(2)!.isEmpty ? length - 1 : int.parse(m.group(2)!);
    res.statusCode = HttpStatus.partialContent;
    res.headers.set(
      HttpHeaders.contentRangeHeader,
      'bytes $start-$end/$length',
    );
    res.contentLength = end - start + 1;
    await res.addStream(file.openRead(start, end + 1));
    await res.close();
  }
}

/// Adds [found] to the app's inventory (`app_reels/inventory.json`), or
/// with [replace] starts it afresh; items are kept unique by name.
void mergeInventory(
  Project project,
  List<Map<String, Object?>> found, {
  bool replace = false,
}) {
  final file = File('${project.reels}/inventory.json');
  final items = <String, Map<String, Object?>>{};
  if (!replace && file.existsSync()) {
    final doc = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    for (final i in (doc['items']! as List).cast<Map<String, Object?>>()) {
      items['${i['name']}'] = i;
    }
  }
  for (final i in found) {
    if (i['name'] == null) continue;
    items['${i['name']}'] = {...?items['${i['name']}'], ...i};
  }
  final list = items.values.toList()
    ..sort((a, b) {
      final k = '${a['kind']}'.compareTo('${b['kind']}');
      return k != 0 ? k : '${a['name']}'.compareTo('${b['name']}');
    });
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert({'taken': DateTime.now().toIso8601String(), 'items': list})}\n',
  );
}

/// A job the editor started: voicing a reel or a line, aligning a
/// recording, or drafting a script. `GET /api/n/job?id=` reports it.
class NarrationJob {
  /// Its id.
  final String id;

  /// `voice`, `align` or `draft`.
  final String kind;

  /// The reel it works on.
  final String reel;

  /// For voicing one line again: which.
  final int? line;

  /// `queued`, `running`, `done` or `failed`.
  String state = 'queued';

  /// What it has said so far, newest last.
  final List<String> log = [];

  /// What it made, when done.
  Map<String, Object?>? result;

  /// What went wrong, when failed.
  String? error;

  /// Whether it failed because the work it calls is not built yet.
  bool unimplemented = false;

  /// When it was asked for, started and ended.
  final DateTime queuedAt = DateTime.now();

  /// When it started running.
  DateTime? startedAt;

  /// When it ended.
  DateTime? endedAt;

  /// Completes when it ends, either way.
  final Completer<void> finished = Completer<void>();

  /// A job.
  NarrationJob(this.id, this.kind, this.reel, {this.line});

  /// Adds [message] to the log (the last two hundred lines are kept).
  void add(String message) {
    log.add(message);
    if (log.length > 200) log.removeAt(0);
  }

  /// As `GET /api/n/job` answers.
  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind,
    'reel': reel,
    'line': ?line,
    'state': state,
    'log': log,
    'result': ?result,
    'error': ?error,
    if (unimplemented) 'unimplemented': true,
    'queued': queuedAt.toIso8601String(),
    'started': startedAt?.toIso8601String(),
    'ended': endedAt?.toIso8601String(),
  };
}

/// A take's waveform: the loudest sample in each of [peaks]' stretches of
/// the audio, 0 (silence) to 1 (full scale), and how long it runs.
class WavPeaks {
  /// One value per stretch, 0 to 1.
  final List<double> peaks;

  /// How long the audio runs, in seconds.
  final double length;

  /// Samples a second.
  final int sampleRate;

  /// Peaks.
  const WavPeaks(this.peaks, this.length, this.sampleRate);

  /// As `GET /api/n/peaks` answers.
  Map<String, Object?> toJson() => {
    'length': (length * 1000).roundToDouble() / 1000,
    'sampleRate': sampleRate,
    'peaks': [for (final p in peaks) (p * 1000).roundToDouble() / 1000],
  };
}

/// The waveform of a WAV file's [bytes], in [count] peaks: PCM at 16, 24 or
/// 32 bits, or 32-bit float, any number of channels (the loudest channel
/// counts). Pure Dart, so the studio needs no audio tools for it. Throws a
/// [FormatException] for anything else.
WavPeaks wavPeaks(List<int> bytes, {int count = 480}) {
  final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  final view = ByteData.sublistView(data);
  String tag(int at) => String.fromCharCodes(data.sublist(at, at + 4));
  if (data.length < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') {
    throw const FormatException('Not a WAV file.');
  }
  int? format, channels, rate, bits;
  int? start, size;
  var at = 12;
  while (at + 8 <= data.length) {
    final id = tag(at), len = view.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (id == 'fmt ' && body + 16 <= data.length) {
      format = view.getUint16(body, Endian.little);
      channels = view.getUint16(body + 2, Endian.little);
      rate = view.getUint32(body + 4, Endian.little);
      bits = view.getUint16(body + 14, Endian.little);
      // WAVE_FORMAT_EXTENSIBLE keeps the real format in its sub-format.
      if (format == 0xFFFE && body + 26 <= data.length) {
        format = view.getUint16(body + 24, Endian.little);
      }
    } else if (id == 'data') {
      start = body;
      // A streamed file may give no length, or too long a one.
      size = len == 0 || body + len > data.length ? data.length - body : len;
      break;
    }
    at = body + len + (len.isOdd ? 1 : 0);
  }
  if (format == null || start == null || size == null) {
    throw const FormatException('The WAV file has no format or no data.');
  }
  final pcm = format == 1 && (bits == 16 || bits == 24 || bits == 32);
  final float = format == 3 && bits == 32;
  if (!pcm && !float || channels == null || channels < 1 || rate == null) {
    throw FormatException(
      'Only PCM (16, 24 or 32 bits) or 32-bit float WAV is read; this is '
      'format $format at $bits bits.',
    );
  }
  final width = bits! ~/ 8, frame = width * channels;
  final frames = size ~/ frame;
  double sample(int i) => switch (bits) {
    16 => view.getInt16(i, Endian.little) / 32768,
    24 =>
      ((data[i] | data[i + 1] << 8 | data[i + 2] << 16) << 8).toSigned(32) /
          2147483648,
    _ =>
      float
          ? view.getFloat32(i, Endian.little)
          : view.getInt32(i, Endian.little) / 2147483648,
  };
  final out = List<double>.filled(count, 0);
  if (frames > 0) {
    for (var b = 0; b < count; b++) {
      final from = frames * b ~/ count, to = frames * (b + 1) ~/ count;
      var peak = 0.0;
      for (var f = from; f < to; f++) {
        final base = start + f * frame;
        for (var c = 0; c < channels; c++) {
          final v = sample(base + c * width).abs();
          if (v > peak) peak = v;
        }
      }
      out[b] = peak > 1 ? 1 : peak;
    }
  }
  return WavPeaks(out, frames / rate, rate);
}
