// The export (step 6): the Inspector's panel, where the shapes, the
// outputs, the quality and each scene's framing in each shape are set
// (every change one undo step, written into the script's export block),
// and the Export dialog, which lists the files the export writes, renders
// them one after another (each in a launch of this same app, never two at
// once), shows each one's progress and checks what came out.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../clock/frame_clock.dart';
import '../../doc/film.dart';
import '../../export/job.dart';
import '../../export/plan.dart';
import '../../export/queue.dart';
import '../../script/numbers.dart';
import '../../ffmpeg_path.dart';
import 'controller.dart';
import 'film_panels.dart';
import 'ui.dart';

/// The export of [ctrl]'s film.
class ExportInspector extends StatelessWidget {
  /// The export [ctrl] edits.
  const ExportInspector({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final film = ctrl.film;
    final e = film.export;
    final scene = ctrl.scene.name;
    final shown = ctrl.preview;
    final layers = ctrl.outputOf(OutputKind.layers);
    final clips = ctrl.outputOf(OutputKind.clips);
    return Column(
      key: const ValueKey('export-inspector'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsInspector.title('Export', 'the script\'s export block'),
        const Head('Shapes'),
        _Chips([
          for (final a in ExportAspect.values)
            Chip(
              a.word,
              key: ValueKey('export-shape-${a.word}'),
              on: ctrl.formatOf(a) != null,
              onTap: () => ctrl.toggleShape(a),
            ),
        ]),
        _Line(
          e.formats.isEmpty
              ? 'None chosen: the film\'s own frame, ${film.width}×${film.height}'
              : e.formats
                    .map(
                      (f) => '${f.aspect.word} ${f.pixels.$1}×${f.pixels.$2}',
                    )
                    .join(' · '),
          dim: true,
        ),
        const Head('See it in'),
        _Chips([
          Chip(
            'Film',
            key: const ValueKey('export-preview-film'),
            on: shown == null,
            onTap: () => ctrl.previewIn(null),
          ),
          for (final a in ExportAspect.values)
            Chip(
              a.word,
              key: ValueKey('export-preview-${a.word}'),
              on: shown == a,
              onTap: () => ctrl.previewIn(a),
            ),
        ]),
        if (shown != null) ...[
          Head('“$scene” in ${shown.word}'),
          _NudgeRow(ctrl: ctrl, aspect: shown, scene: scene),
          _Line(
            'Moves and sizes this scene\'s picture in ${shown.word} only, in '
            'the frame\'s points (half its pixels). Words over the frame '
            'move with it; titles stay.',
            dim: true,
          ),
        ],
        const Head('Outputs'),
        _Chips([
          Chip(
            'Film',
            key: const ValueKey('export-out-film'),
            on: ctrl.outputOf(OutputKind.film) != null,
            onTap: () => ctrl.toggleOutput(OutputKind.film),
          ),
          Chip(
            'Scene clips',
            key: const ValueKey('export-out-clips'),
            on: clips != null,
            onTap: () => ctrl.toggleOutput(OutputKind.clips),
          ),
          for (final c in AlphaCodec.values)
            Chip(
              'See-through ${c.word}',
              key: ValueKey('export-out-alpha-${c.word}'),
              on: ctrl.outputOf(OutputKind.alpha, codec: c) != null,
              onTap: () => ctrl.toggleOutput(OutputKind.alpha, codec: c),
            ),
          Chip(
            'Layers apart',
            key: const ValueKey('export-out-layers'),
            on: layers != null,
            onTap: () => ctrl.toggleOutput(OutputKind.layers),
          ),
        ]),
        if (e.outputs.isEmpty) const _Line('None chosen: the film, as an MP4'),
        if (clips != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                const Text('Handles', style: St.body),
                const SizedBox(width: 8),
                NumberField(
                  key: const ValueKey('export-handles'),
                  value: clips.handles,
                  unit: 's',
                  step: 0.1,
                  min: 0,
                  max: 10,
                  onChanged: (v) => ctrl.replaceOutput(
                    clips,
                    ExportOutput.clips(handles: v),
                    'Clip handles',
                  ),
                ),
                const SizedBox(width: 8),
                const Text('either side', style: St.body),
              ],
            ),
          ),
        if (layers != null) ...[
          const Head('Layers'),
          _Chips([
            for (final l in ExportLayer.values)
              Chip(
                l.word,
                key: ValueKey('export-layer-${l.word}'),
                on: layers.layers.contains(l),
                onTap: () {
                  final now = [
                    for (final x in ExportLayer.values)
                      if (x == l
                          ? !layers.layers.contains(l)
                          : layers.layers.contains(x))
                        x,
                  ];
                  if (now.isEmpty) return;
                  ctrl.replaceOutput(
                    layers,
                    ExportOutput.layers(
                      now,
                      codec: layers.codec,
                      scene: layers.scene,
                    ),
                    'Export layers',
                  );
                },
              ),
          ]),
          const SizedBox(height: 6),
          _Chips([
            Chip(
              'Whole film',
              on: layers.scene == null,
              onTap: () => ctrl.replaceOutput(
                layers,
                ExportOutput.layers(layers.layers, codec: layers.codec),
                'Layers of',
              ),
            ),
            for (final s in film.scenes)
              Chip(
                s.name,
                key: ValueKey('export-layers-of-${s.name}'),
                on: layers.scene == s.name,
                onTap: () => ctrl.replaceOutput(
                  layers,
                  ExportOutput.layers(
                    layers.layers,
                    codec: layers.codec,
                    scene: s.name,
                  ),
                  'Layers of',
                ),
              ),
          ]),
          const SizedBox(height: 6),
          _Chips([
            for (final c in AlphaCodec.values)
              Chip(
                c.word,
                on: layers.codec == c,
                onTap: () => ctrl.replaceOutput(
                  layers,
                  ExportOutput.layers(
                    layers.layers,
                    codec: c,
                    scene: layers.scene,
                  ),
                  'Layers codec',
                ),
              ),
          ]),
        ],
        const Head('Quality'),
        _Chips([
          for (final q in ExportQuality.values)
            Chip(
              q.word,
              on: e.quality == q,
              onTap: () => ctrl.setExportQuality(q),
            ),
        ]),
        _Line(
          e.fps == null
              ? 'At the film\'s ${film.fps} fps'
              : 'At ${e.fps} fps (the film is ${film.fps})',
          dim: true,
        ),
        const SizedBox(height: 12),
        Btn(
          'Export …',
          key: const ValueKey('export-open'),
          icon: '⇪',
          primary: true,
          onTap: ctrl.openExport,
        ),
      ],
    );
  }
}

/// A scene's nudge in one shape: right, down, size.
class _NudgeRow extends StatelessWidget {
  const _NudgeRow({
    required this.ctrl,
    required this.aspect,
    required this.scene,
  });

  final EditorController ctrl;
  final ExportAspect aspect;
  final String scene;

  @override
  Widget build(BuildContext context) {
    final n = ctrl.nudgeOf(aspect, scene);
    final x = n?.x ?? 0, y = n?.y ?? 0, s = n?.scale ?? 1;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('x', style: St.body),
        NumberField(
          key: const ValueKey('export-nudge-x'),
          value: x,
          digits: 0,
          onChanged: (v) => ctrl.nudge(aspect, scene, v, y, s),
        ),
        const Text('y', style: St.body),
        NumberField(
          key: const ValueKey('export-nudge-y'),
          value: y,
          digits: 0,
          onChanged: (v) => ctrl.nudge(aspect, scene, x, v, s),
        ),
        const Text('size', style: St.body),
        NumberField(
          key: const ValueKey('export-nudge-scale'),
          value: s * 100,
          unit: '%',
          digits: 0,
          min: 20,
          max: 400,
          onChanged: (v) => ctrl.nudge(aspect, scene, x, y, v / 100),
        ),
        Chip(
          'Reset',
          enabled: n != null,
          onTap: () => ctrl.nudge(aspect, scene, 0, 0, 1),
        ),
      ],
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips(this.chips);

  final List<Widget> chips;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 6, runSpacing: 6, children: chips);
}

class _Line extends StatelessWidget {
  const _Line(this.text, {this.dim = false});

  final String text;
  final bool dim;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 4),
    child: Text(
      text,
      style: TextStyle(color: dim ? St.fg3 : St.fg2, fontSize: 11.5),
    ),
  );
}

/// The Export dialog over the editor: the files [ctrl]'s export writes,
/// each to tick, rendered one after another in launches of this app, with
/// each one's progress and what came out.
class ExportDialog extends StatefulWidget {
  /// The dialog for [ctrl]'s film; [onClose] closes it. [beforeRun] saves
  /// the film (it returns false when the script has an error).
  const ExportDialog({
    super.key,
    required this.ctrl,
    required this.onClose,
    required this.beforeRun,
    this.out,
  });

  /// The editor.
  final EditorController ctrl;

  /// Where the files go, when not the app's `app_reels/out/export/<film>`.
  final String? out;

  /// Closes the dialog.
  final VoidCallback onClose;

  /// Saves the film before a run; false stops it.
  final bool Function() beforeRun;

  @override
  State<ExportDialog> createState() => ExportDialogState();
}

/// The dialog's state: the plan, the ticks, the queue.
class ExportDialogState extends State<ExportDialog> {
  /// The files the export writes.
  late List<ExportJob> jobs = _plan();

  /// The files ticked to write.
  late Set<String> ticked = {for (final j in jobs) j.id};

  /// The run under way, or the last.
  ExportQueue? queue;

  StreamSubscription<void>? _changes;

  /// What the last run came to.
  String? note;

  /// Where the files go.
  String get folder =>
      widget.out ?? exportFolder(Directory.current.path, widget.ctrl.film);

  List<ExportJob> _plan() => planExport(widget.ctrl.film, out: folder);

  /// Whether a run is under way.
  bool get running => queue != null && queue!.runs.any(_active);

  static bool _active(JobRun r) =>
      r.state == JobState.running || r.state == JobState.waiting;

  @override
  void dispose() {
    unawaited(_changes?.cancel());
    super.dispose();
  }

  /// Ticks only the files [ids] (the tour's choice).
  void tickOnly(Set<String> ids) => setState(
    () => ticked = {
      for (final j in jobs)
        if (ids.contains(j.id)) j.id,
    },
  );

  /// Renders the ticked files, one after another.
  Future<void> run() async {
    if (running) return;
    if (!widget.beforeRun()) return;
    setState(() {
      jobs = _plan();
      ticked = ticked.intersection({for (final j in jobs) j.id});
      note = null;
    });
    final chosen = [
      for (final j in jobs)
        if (ticked.contains(j.id)) j,
    ];
    if (chosen.isEmpty) return;
    final q = ExportQueue(
      app: Platform.resolvedExecutable,
      root: Directory.current.path,
      script: File(widget.ctrl.path).absolute.path,
      ffmpeg: reelFfmpeg(),
      lock: Platform.environment['BLAQ_REEL_RENDER_LOCK'],
    );
    queue = q;
    await _changes?.cancel();
    _changes = q.changes.stream.listen(
      (_) => FrameClock.instance.inApp(() {
        if (mounted) setState(() {});
      }),
    );
    final watch = Stopwatch()..start();
    await FrameClock.offClock(() => q.run(chosen));
    FrameClock.instance.inApp(() {
      if (!mounted) return;
      final ok = q.runs.where((r) => r.state == JobState.done).length;
      setState(() {
        note =
            '$ok of ${q.runs.length} written in '
            '${(watch.elapsed.inSeconds / 60).toStringAsFixed(1)} min';
      });
      widget.ctrl.status = note!;
      widget.ctrl.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final runs = {for (final r in queue?.runs ?? const <JobRun>[]) r.job.id: r};
    final busy = running;
    final frames = [
      for (final j in jobs)
        if (ticked.contains(j.id)) j.frames,
    ].fold(0, (a, b) => a + b);
    return ColoredBox(
      color: const Color(0xAA000000),
      child: Center(
        child: SizedBox(
          width: 980,
          height: 640,
          child: Panel(
            key: const ValueKey('export-dialog'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SettingsInspector.title(
                          'Export “${widget.ctrl.film.name}”',
                          _short(folder),
                        ),
                      ),
                      Btn(
                        'Open folder',
                        onTap: () => unawaited(Process.run('open', [folder])),
                      ),
                      const SizedBox(width: 6),
                      Btn(
                        'Close',
                        key: const ValueKey('export-close'),
                        onTap: busy ? null : widget.onClose,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${ticked.length} of ${jobs.length} files · '
                    '$frames frames · one render at a time, each in its own '
                    'launch',
                    style: const TextStyle(color: St.fg2, fontSize: 11.5),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final j in jobs)
                          _JobRow(
                            job: j,
                            run: runs[j.id],
                            ticked: ticked.contains(j.id),
                            folder: folder,
                            onTick: busy
                                ? null
                                : () => setState(() {
                                    ticked.contains(j.id)
                                        ? ticked.remove(j.id)
                                        : ticked.add(j.id);
                                  }),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          note ??
                              (busy
                                  ? 'Rendering …'
                                  : 'Each file is checked with ffprobe '
                                        'when it is written.'),
                          style: const TextStyle(color: St.fg2, fontSize: 12),
                        ),
                      ),
                      if (busy)
                        Btn(
                          'Stop',
                          key: const ValueKey('export-stop'),
                          onTap: () => queue?.stop(),
                        )
                      else
                        Btn(
                          'Export ${ticked.length} file'
                          '${ticked.length == 1 ? '' : 's'}',
                          key: const ValueKey('export-run'),
                          icon: '●',
                          primary: true,
                          onTap: ticked.isEmpty ? null : () => unawaited(run()),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _short(String p) {
  final here = '${Directory.current.path}/';
  return p.startsWith(here) ? p.substring(here.length) : p;
}

class _JobRow extends StatelessWidget {
  const _JobRow({
    required this.job,
    required this.run,
    required this.ticked,
    required this.folder,
    required this.onTick,
  });

  final ExportJob job;
  final JobRun? run;
  final bool ticked;
  final String folder;
  final VoidCallback? onTick;

  @override
  Widget build(BuildContext context) {
    final r = run;
    final (mark, colour) = switch (r?.state) {
      JobState.done => ('✓ written', St.ok),
      JobState.failed => ('✕ failed', St.bad),
      JobState.running => ('● ${(r!.progress * 100).round()} %', St.accent),
      JobState.skipped => ('– skipped', St.fg3),
      JobState.waiting => ('waiting', St.fg3),
      null => ('', St.fg3),
    };
    final file = job.file.startsWith('$folder/')
        ? job.file.substring(folder.length + 1)
        : job.file;
    return Container(
      key: ValueKey('export-job-${job.id}'),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: St.raise,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: St.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Tap(
                key: ValueKey('export-tick-${job.id}'),
                onTap: onTick,
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: ticked ? St.accent : null,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: ticked ? St.accent : St.fg3),
                  ),
                  child: ticked
                      ? const Center(
                          child: Text(
                            '✓',
                            style: TextStyle(
                              color: Color(0xFF111111),
                              fontSize: 11,
                              height: 1,
                            ),
                          ),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 5,
                child: Text(
                  job.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: St.fg, fontSize: 12),
                ),
              ),
              Expanded(
                flex: 5,
                child: Text(
                  file,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: St.fg2,
                    fontSize: 11,
                    fontFamily: St.mono,
                  ),
                ),
              ),
              SizedBox(
                width: 72,
                child: Text(
                  '${job.frames} fr',
                  textAlign: TextAlign.right,
                  style: const TextStyle(color: St.fg3, fontSize: 11),
                ),
              ),
              SizedBox(
                width: 92,
                child: Text(
                  mark,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: colour,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (r != null && r.state == JobState.running) ...[
            const SizedBox(height: 5),
            _Bar(r.progress),
          ],
          if (r != null && r.message.isNotEmpty && r.state != JobState.waiting)
            Padding(
              padding: const EdgeInsets.only(left: 26, top: 3),
              child: Text(
                '${r.message}'
                '${r.took > Duration.zero ? ' · ${fmtNum(r.took.inMilliseconds / 1000)} s' : ''}',
                style: TextStyle(
                  color: r.state == JobState.failed ? St.bad : St.fg3,
                  fontSize: 10.5,
                  fontFamily: St.mono,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.value);

  final double value;

  @override
  Widget build(BuildContext context) => Container(
    height: 3,
    margin: const EdgeInsets.only(left: 26),
    decoration: BoxDecoration(
      color: St.line,
      borderRadius: BorderRadius.circular(2),
    ),
    alignment: Alignment.centerLeft,
    child: FractionallySizedBox(
      widthFactor: value,
      child: Container(color: St.accent),
    ),
  );
}
