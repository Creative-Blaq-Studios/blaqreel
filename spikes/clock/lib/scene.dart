import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'cube.dart';

/// The stage's size in logical pixels; captured at 2× it is 1280×720.
const stageSize = Size(640, 360);

/// The sliding box's lane: where it starts, how far it goes, its size.
const boxStart = 20.0, boxTravel = 400.0, boxSide = 40.0, boxTop = 10.0;

/// The box's slide: 3 s, eased in and out.
const boxDuration = Duration(seconds: 3);
const boxCurve = Curves.easeInOut;

/// The implicit animation: 60 → 160 wide, blue → green, over 1 s.
const growFrom = 60.0, growTo = 160.0, growTop = 80.0, growHeight = 40.0;
const growDuration = Duration(seconds: 1);
const growColorA = Color(0xFF0040FF), growColorB = Color(0xFF00B050);

/// The stage background (not the lane, which is white).
const stageGrey = Color(0xFFF4F4F4);

/// What the driver reaches into while rendering.
class SceneHandles {
  final stage = GlobalKey();
  final box = GlobalKey();
  final grow = GlobalKey();
  final field = GlobalKey();
  final listRow0 = GlobalKey();
  final scene = GlobalKey<ClockSceneState>();

  final expanded = ValueNotifier<bool>(false);
  final text = TextEditingController();
  final focus = FocusNode(debugLabel: 'field');
  final list = ScrollController();

  /// The clock's time, for the on-stage readout and the cube.
  final time = ValueNotifier<Duration>(Duration.zero);
}

/// The test scene: an AnimationController sliding a box, an implicit
/// animation, a text field typed into, a list scrolled, and the GPU-heavy
/// parts (blur, backdrop blur, shadow, picture, optionally a 3D cube).
class ClockScene extends StatefulWidget {
  const ClockScene({
    super.key,
    required this.handles,
    this.cube = false,
    this.transparent = false,
  });

  final SceneHandles handles;
  final bool cube;

  /// Draws no background: for the see-through clips.
  final bool transparent;

  @override
  State<ClockScene> createState() => ClockSceneState();
}

class ClockSceneState extends State<ClockScene> with TickerProviderStateMixin {
  /// Slides the box: started when the scene mounts, on frame 0.
  late final AnimationController slide = AnimationController(
    vsync: this,
    duration: boxDuration,
  )..forward();

  /// Spins the card: repeats every 2 s from frame 0.
  late final AnimationController spin = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  late final Animation<double> eased = CurvedAnimation(
    parent: slide,
    curve: boxCurve,
  );

  @override
  void dispose() {
    slide.dispose();
    spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.handles;
    final clear = widget.transparent;
    return SizedBox.fromSize(
      size: stageSize,
      // The text styles a screen gets inside an app's Scaffold.
      child: Material(
        type: MaterialType.transparency,
        child: ColoredBox(
          color: clear ? const Color(0x00000000) : stageGrey,
          child: Stack(
            children: [
              // (a) The lane and the box an AnimationController slides.
              Positioned(
                left: 0,
                top: 0,
                width: stageSize.width,
                height: 60,
                child: ColoredBox(
                  color: clear ? const Color(0x00000000) : Colors.white,
                ),
              ),
              AnimatedBuilder(
                animation: eased,
                builder: (context, child) => Positioned(
                  left: boxStart + boxTravel * eased.value,
                  top: boxTop,
                  width: boxSide,
                  height: boxSide,
                  child: child!,
                ),
                child: ColoredBox(key: h.box, color: const Color(0xFFFF0000)),
              ),
              Positioned(
                left: 500,
                top: 18,
                child: ValueListenableBuilder<Duration>(
                  valueListenable: h.time,
                  builder: (context, t, _) => Text(
                    't = ${(t.inMicroseconds / 1e6).toStringAsFixed(3)} s',
                    style: const TextStyle(
                      fontSize: 16,
                      fontFeatures: [ui.FontFeature.tabularFigures()],
                      color: Color(0xFF222222),
                    ),
                  ),
                ),
              ),
              // (b) An implicit animation, set off by the driver at 0.5 s.
              Positioned(
                left: 20,
                top: growTop,
                child: ValueListenableBuilder<bool>(
                  valueListenable: h.expanded,
                  builder: (context, on, _) => AnimatedContainer(
                    key: h.grow,
                    duration: growDuration,
                    curve: Curves.linear,
                    width: on ? growTo : growFrom,
                    height: growHeight,
                    color: on ? growColorB : growColorA,
                  ),
                ),
              ),
              // (c) A text field typed into on a schedule.
              Positioned(
                left: 20,
                top: 136,
                width: 300,
                child: Material(
                  type: MaterialType.transparency,
                  child: TextField(
                    key: h.field,
                    controller: h.text,
                    focusNode: h.focus,
                    style: const TextStyle(fontSize: 18),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                      hintText: 'Type here',
                    ),
                  ),
                ),
              ),
              // GPU-heavy parts: a card with a soft shadow and a picture,
              // spinning on the app's own controller …
              Positioned(
                left: 24,
                top: 204,
                width: 132,
                height: 132,
                child: AnimatedBuilder(
                  animation: spin,
                  builder: (context, child) => Transform.rotate(
                    angle: 0.25 * math.sin(2 * math.pi * spin.value),
                    child: child,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x66000000),
                          blurRadius: 18,
                          spreadRadius: 1,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset(
                          'assets/pattern.png',
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // … a blur whose strength follows the slide …
              Positioned(
                left: 176,
                top: 204,
                width: 72,
                height: 132,
                child: AnimatedBuilder(
                  animation: slide,
                  builder: (context, child) {
                    final sigma = 1 + 7 * slide.value;
                    return ImageFiltered(
                      imageFilter: ui.ImageFilter.blur(
                        sigmaX: sigma,
                        sigmaY: sigma,
                      ),
                      child: child,
                    );
                  },
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFFFF6B00), Color(0xFF7A00FF)],
                      ),
                    ),
                    child: Center(
                      child: Text(
                        'BLUR',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // … and, optionally, a lit 3D cube.
              if (widget.cube)
                Positioned(
                  left: 252,
                  top: 220,
                  width: 100,
                  height: 100,
                  child: SpinningCube(time: h.time),
                ),
              // (d) A list scrolled by jumpTo on a schedule.
              Positioned(
                left: 360,
                top: 76,
                width: 260,
                height: 270,
                child: ClipRect(
                  child: ListView.builder(
                    controller: h.list,
                    itemCount: 60,
                    itemExtent: 36,
                    itemBuilder: (context, i) => Container(
                      key: i == 0 ? h.listRow0 : null,
                      color: i.isEven
                          ? const Color(0xFFE3ECFF)
                          : const Color(0xFFFFFFFF),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Row $i',
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                  ),
                ),
              ),
              // A frosted panel over the list: a backdrop blur.
              Positioned(
                left: 470,
                top: 290,
                width: 140,
                height: 46,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                    child: const ColoredBox(
                      color: Color(0x55FFFFFF),
                      child: Center(child: Text('Frosted')),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
