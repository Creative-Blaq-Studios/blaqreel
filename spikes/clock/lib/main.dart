import 'dart:io';

import 'package:blaq_reel/clock.dart';
import 'package:flutter/material.dart';

import 'render.dart';
import 'scene.dart';

/// The spike. With `CLOCK_OUT` set it renders on its own clock and quits;
/// without, it just shows the scene running in real time.
void main() {
  final config = SpikeConfig.fromEnv(Platform.environment);
  if (config.realTimers) {
    // Control run: the binding, but no timer zone, so timers are real.
    FrameClock.ensureInitialized();
    runApp(SpikeApp(config: config));
  } else {
    FrameClock.run(() => runApp(SpikeApp(config: config)));
  }
}

class SpikeApp extends StatelessWidget {
  const SpikeApp({super.key, required this.config});

  final SpikeConfig config;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.indigo),
    home: SpikeHome(config: config),
  );
}

class SpikeHome extends StatefulWidget {
  const SpikeHome({super.key, required this.config});

  final SpikeConfig config;

  @override
  State<SpikeHome> createState() => _SpikeHomeState();
}

class _SpikeHomeState extends State<SpikeHome> {
  final handles = SceneHandles();
  late bool showScene = widget.config.out == null;

  @override
  void initState() {
    super.initState();
    if (widget.config.out != null) {
      // The driver runs off the clock, in the root zone: its own I/O and
      // waits are real (Process.start, for one, waits on a Timer, which in
      // the app's zone would wait for a step that never comes).
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => FrameClock.offClock(_render),
      );
    }
  }

  Future<void> _render() async {
    try {
      await SpikeRender(
        widget.config,
        handles,
        mount: () => setState(() => showScene = true),
      ).run();
      exit(0);
    } catch (e, s) {
      stderr.writeln('clock spike failed: $e\n$s');
      File('${widget.config.out}/error.txt')
        ..createSync(recursive: true)
        ..writeAsStringSync('$e\n$s');
      exit(1);
    }
  }

  /// The stage's own media: fixed, not the window's, so nothing in it
  /// (a caret snapping to physical pixels, a picture picking its
  /// resolution, text scale) follows the display the window is on.
  static const stageMedia = MediaQueryData(
    size: stageSize,
    devicePixelRatio: pixelRatio,
  );

  Widget get _stage => MediaQuery(
    data: stageMedia,
    child: RepaintBoundary(
      key: handles.stage,
      child: showScene
          ? ClockScene(
              key: handles.scene,
              handles: handles,
              cube: widget.config.cube,
              transparent: widget.config.alpha,
            )
          : SizedBox.fromSize(size: stageSize),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.config.transformedStage) {
      // The first layout, kept to show what goes wrong: the stage under the
      // window-fitting transform.
      return Scaffold(
        backgroundColor: const Color(0xFF0A0A0A),
        body: Center(
          child: FittedBox(
            child: Transform.scale(
              scale: widget.config.previewScale,
              child: _stage,
            ),
          ),
        ),
      );
    }
    // The stage sits at the view's origin, untransformed, so its pixels do
    // not depend on the window; while rendering, a panel covers it (the
    // capture reads the stage's own layer, so covering it changes nothing).
    return Stack(
      children: [
        Positioned(left: 0, top: 0, child: _stage),
        if (widget.config.out != null)
          Positioned.fill(
            child: ColoredBox(
              color: const Color(0xFF0A0A0A),
              child: Center(
                child: Transform.scale(
                  scale: widget.config.previewScale,
                  child: const Text(
                    'Rendering on the frame clock …',
                    style: TextStyle(color: Color(0xFFF5F5F5), fontSize: 18),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
