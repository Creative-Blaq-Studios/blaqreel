import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../layer.dart';
import '../reel.dart';
import '../spec.dart';
import '../steady_ink.dart';

/// One of an app's screens, mounted live: what a reel's phone shows, drawn
/// in a running app instead of inside `flutter test`. The screen goes
/// through the host's [ReelHost.wrap] (the app's theme, fonts and demo
/// data) at the device's logical size, with the device's [MediaQuery] and
/// the kit's status bar over its top, exactly as the stage draws a screen
/// layer, and the whole of it sits in one [RepaintBoundary] so it can be
/// captured as the catalogue captures it.
///
/// The host's scopes are built once per [screen]: give a new key to mount
/// it afresh.
class ScreenMount extends StatelessWidget {
  /// How the app's screens are drawn.
  final ReelHost host;

  /// The screen, as the kit stages it.
  final ReelScreen screen;

  /// The phone it is drawn on.
  final Device device;

  /// Drawn over the screen's top inset, as on the phone; none for a
  /// component.
  final Widget? statusBar;

  /// The boundary [capture] reads.
  final GlobalKey boundary;

  /// A mount.
  const ScreenMount({
    super.key,
    required this.host,
    required this.screen,
    required this.device,
    required this.boundary,
    this.statusBar,
  });

  /// The size the screen is laid out at, in logical pixels.
  Size get size => screen.size ?? device.size;

  @override
  Widget build(BuildContext context) {
    final component = screen.size != null;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox.fromSize(
        size: size,
        child: RepaintBoundary(
          key: boundary,
          child: Stack(
            children: [
              Positioned.fill(
                child: MediaQuery(
                  data: component
                      ? device.media.copyWith(
                          size: size,
                          padding: EdgeInsets.zero,
                          viewPadding: EdgeInsets.zero,
                        )
                      : device.media,
                  child: steadyWrap(host, screen.widget),
                ),
              ),
              if (!component && device.frame && statusBar != null)
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: device.padding.top,
                  child: statusBar!,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Writes what [boundary] (a [ScreenMount]'s) shows to [path] as a PNG, at
/// [pixelRatio] pixels per logical pixel. Call it after a frame has been
/// painted.
Future<File> captureBoundary(
  GlobalKey boundary,
  String path, {
  double pixelRatio = 4,
}) async {
  final ro = boundary.currentContext?.findRenderObject();
  if (ro is! RenderRepaintBoundary) {
    throw StateError('Nothing is mounted to capture');
  }
  final image = await ro.toImage(pixelRatio: pixelRatio);
  try {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File(path);
    file.parent.createSync(recursive: true);
    return await file.writeAsBytes(png!.buffer.asUint8List(), flush: true);
  } finally {
    image.dispose();
  }
}
