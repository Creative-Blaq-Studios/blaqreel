import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// A 357 x 98 card that changes every frame: a counter that ticks per frame,
/// a clock and a sweeping bar, so liveness shows in every capture.
class LiveCard extends StatefulWidget {
  const LiveCard({super.key, this.ticking = true});

  /// False freezes it (the "baked but static" measurement).
  final bool ticking;

  static const size = Size(357, 98);

  @override
  State<LiveCard> createState() => _LiveCardState();
}

class _LiveCardState extends State<LiveCard>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  int _frames = 0;
  Duration _elapsed = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(
      (e) => setState(() {
        _frames++;
        _elapsed = e;
      }),
    );
    if (widget.ticking) _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = _elapsed.inMilliseconds / 1000;
    final sweep = (s / 2) % 1;
    final cents = 123456 + _frames * 7;
    final amount =
        '${(cents ~/ 100).toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]},')}'
        '.${(cents % 100).toString().padLeft(2, '0')}';
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        width: LiveCard.size.width,
        height: LiveCard.size.height,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFD97A),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '${_frames % 100}',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF15161A),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Live widget',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF15161A),
                        ),
                      ),
                      Text(
                        'frame $_frames · ${s.toStringAsFixed(2)} s',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF6B6E78),
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  amount,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF15161A),
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const Spacer(),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: Stack(
                  children: [
                    const Positioned.fill(
                      child: ColoredBox(color: Color(0xFFEDEEF1)),
                    ),
                    FractionallySizedBox(
                      widthFactor: sweep,
                      child: const ColoredBox(color: Color(0xFF15161A)),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
