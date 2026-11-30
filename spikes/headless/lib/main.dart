// The render app's own way of drawing a film (a normal app, held and
// stepped on BlaqReel's frame clock, each frame captured), started in
// Flutter's headless runner instead of as a Mac build. `tool/run.sh` builds
// it as a plain asset bundle and launches the runner with Flutter GPU on.
//
// It draws 30 frames of the 3D phone at 1080 x 1920 with a live Flutter
// screen on its glass, writes two of them to `out/`, prints the time each
// frame took, and quits.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:blaq_reel/clock.dart';
import 'package:blaq_reel/stage3d.dart';
import 'package:flutter/material.dart';

const _size = ui.Size(1080, 1920);
const _frames = 30;
const _fps = 30;

final _stageKey = GlobalKey();
final _camera = ValueNotifier(_cameraAt(0));

StageCamera _cameraAt(int n) => StageCamera(
  yaw: 0.45 * math.cos(n / _frames * math.pi),
  pitch: 0.18,
  distance: 17,
);

void main() {
  FrameClock.run(() async {
    WidgetsFlutterBinding.ensureInitialized();
    stdout.writeln(
      'headless: ${Platform.resolvedExecutable.split(Platform.pathSeparator).last} '
      'on ${Platform.operatingSystem}',
    );
    final stage = await Stage3DScene.create();
    runApp(_Film(stage: stage));
    await FrameClock.offClock(() => _render());
    exit(0);
  });
}

Future<void> _render() async {
  final clock = FrameClock.instance..hold();
  final took = <int>[];
  Directory('out').createSync(recursive: true);
  for (var n = 0; n < _frames; n++) {
    final t = Duration(microseconds: (n * 1e6 / _fps).round());
    clock.inApp(() => _camera.value = _cameraAt(n));
    final watch = Stopwatch()..start();
    await clock.step(t);
    await clock.settle();
    final frame = await captureFrame(_stageKey);
    took.add(watch.elapsedMilliseconds);
    if (n == 8 || n == _frames - 1) await _savePng(frame, 'out/frame_$n.png');
  }
  clock.release();
  final sorted = [...took]..sort();
  stdout
    ..writeln(
      'headless: $_frames frames ${_size.width.round()}x'
      '${_size.height.round()}, ms each: $took',
    )
    ..writeln(
      'headless: median ${sorted[sorted.length ~/ 2]} ms, '
      'first ${took.first} ms',
    );
}

Future<void> _savePng(CapturedFrame frame, String path) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(frame.rgba);
  final codec = await ui.ImageDescriptor.raw(
    buffer,
    width: frame.width,
    height: frame.height,
    pixelFormat: ui.PixelFormat.rgba8888,
  ).instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(png!.buffer.asUint8List());
  image.dispose();
}

/// The stage at the film's size, whatever size the runner's own view is.
class _Film extends StatelessWidget {
  const _Film({required this.stage});

  final Stage3DScene stage;

  @override
  Widget build(BuildContext context) {
    final spec = stage.phone.spec;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: _size.width,
        maxWidth: _size.width,
        minHeight: _size.height,
        maxHeight: _size.height,
        child: RepaintBoundary(
          key: _stageKey,
          child: MediaQuery(
            data: const MediaQueryData(size: _size),
            child: Stage3D(
              stage: stage,
              camera: _camera,
              pixelRatio: 1,
              background: const ColoredBox(color: Color(0xFFEDEAE4)),
              layers: [
                StageLayer(
                  id: 'screen',
                  size: spec.screen,
                  placement: () => stage.phone.screenToWorld(),
                  clip: spec.screenPath(),
                  child: const _Screen(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A stand-in for an app's screen: real widgets, one of them animating.
class _Screen extends StatelessWidget {
  const _Screen();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        appBar: AppBar(title: const Text('Headless')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (var i = 1; i <= 6; i++)
              Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('$i')),
                  title: Text('A real widget, row $i'),
                  subtitle: const Text('drawn with no Xcode build'),
                ),
              ),
            const Padding(
              padding: EdgeInsets.all(12),
              child: LinearProgressIndicator(),
            ),
          ],
        ),
      ),
    );
  }
}
