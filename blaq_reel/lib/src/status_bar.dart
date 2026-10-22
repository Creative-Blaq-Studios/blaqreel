// The status bar BlaqReel draws over the top of a screen on the 3D phone
// when the kit gives none of its own: the time, the camera's island and
// the signal, Wi-Fi and battery, as a phone shows them. Without it a
// screen laid out under the phone's top inset shows an empty strip there.
import 'package:flutter/widgets.dart';

/// A phone's status bar: the time at the left, the island in the middle,
/// signal, Wi-Fi and a full battery at the right, in [color].
///
/// A `.reel` draws this over every screen when [ReelKit.statusBar] is
/// null. Give the kit your own widget to draw that instead, `const
/// ReelStatusBar(color: Color(0xFFFFFFFF))` over a dark app, or `const
/// SizedBox()` for none. It fills the screen's top inset (59 points on
/// [Device.iphone]).
class ReelStatusBar extends StatelessWidget {
  /// A status bar.
  const ReelStatusBar({
    super.key,
    this.color = const Color(0xFF111114),
    this.time = '9:41',
    this.island = true,
    this.fontFamily,
  });

  /// What the time and the icons are drawn in.
  final Color color;

  /// The time shown.
  final String time;

  /// Whether the camera's island is drawn between the time and the icons.
  final bool island;

  /// The time's face; null is the platform's own.
  final String? fontFamily;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      // The island sits 11 points down, 37 tall; the time and the icons
      // share its middle line, each centred in the room either side of it.
      final mid = h >= 48 ? 29.5 : h / 2;
      const islandWidth = 125.0, islandHeight = 37.0;
      final side = (w - islandWidth) / 2;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            width: side,
            top: mid - 12,
            height: 24,
            child: Center(
              child: Text(
                time,
                textDirection: TextDirection.ltr,
                maxLines: 1,
                style: TextStyle(
                  color: color,
                  fontFamily: fontFamily,
                  fontSize: 17,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.3,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
          if (island && h >= 48)
            Positioned(
              left: side,
              width: islandWidth,
              top: mid - islandHeight / 2,
              height: islandHeight,
              child: const DecoratedBox(
                decoration: ShapeDecoration(
                  color: Color(0xFF000000),
                  shape: StadiumBorder(),
                ),
              ),
            ),
          Positioned(
            right: 0,
            width: side,
            top: mid - 7,
            height: 14,
            child: Center(
              child: CustomPaint(
                size: const Size(78, 13),
                painter: _Icons(color),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// Signal, Wi-Fi and a full battery, 78 by 13 points.
class _Icons extends CustomPainter {
  _Icons(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color;
    // Signal: four bars rising, 17 wide.
    for (var i = 0; i < 4; i++) {
      final bar = 4.0 + i * 2.6;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * 4.6, 12 - bar, 3, bar),
          const Radius.circular(1),
        ),
        fill,
      );
    }
    // Wi-Fi: a fan of three arcs and a dot, 16 wide, from x 23.
    const cx = 31.0, cy = 12.5;
    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round;
    for (final r in [4.6, 8.4]) {
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(cx, cy), radius: r),
        -2.36,
        1.57,
        false,
        arc,
      );
    }
    canvas.drawCircle(const Offset(cx, cy - 0.6), 1.7, fill);
    // Battery: a rounded body with a nub, full, from x 51.
    final body = RRect.fromRectAndRadius(
      const Rect.fromLTWH(51, 0.5, 24, 12),
      const Radius.circular(3.6),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..color = color.withValues(alpha: color.a * 0.4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(53, 2.5, 20, 8),
        const Radius.circular(2),
      ),
      fill,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(76, 4.5, 1.6, 4),
        const Radius.circular(0.8),
      ),
      Paint()..color = color.withValues(alpha: color.a * 0.4),
    );
  }

  @override
  bool shouldRepaint(_Icons old) => old.color != color;
}
