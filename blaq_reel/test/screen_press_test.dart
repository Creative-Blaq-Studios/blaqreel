import 'package:blaq_reel/src/shot/press.dart';
import 'package:blaq_reel/stage3d.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A screen with a keypad of three keys, the last far down it, each
/// counting its presses.
class _Screen extends StatelessWidget {
  const _Screen(this.pressed);

  final List<String> pressed;

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFFFFFFF),
    child: Stack(
      children: [
        for (final (key, top) in [('1', 40.0), ('2', 120.0), ('9', 700.0)])
          Positioned(
            left: 40,
            top: top,
            width: 120,
            height: 56,
            child: InkWell(
              onTap: () => pressed.add(key),
              child: Center(child: Text(key)),
            ),
          ),
      ],
    ),
  );
}

/// The stage as a render lays it out: the screen (in a boundary, as
/// ScreenMount has it) tilted by the camera at the view's origin, bigger
/// than the window, and the "Rendering …" panel over all of it.
Widget _render(GlobalKey screen, List<String> pressed, {bool hidden = false}) {
  Widget mount = RepaintBoundary(
    key: screen,
    child: SizedBox(width: 393, height: 852, child: _Screen(pressed)),
  );
  if (hidden) mount = Offstage(child: mount);
  return MaterialApp(
    home: Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          child: SizedBox(
            width: 540,
            height: 960,
            child: FlatTransform(
              transform: Matrix4.identity()
                ..setEntry(3, 0, 0.0002)
                ..translateByDouble(60, 40, 0, 1)
                ..rotateZ(0.05),
              child: Align(alignment: Alignment.topLeft, child: mount),
            ),
          ),
        ),
        const Positioned.fill(child: ColoredBox(color: Color(0xFF0A0A0A))),
      ],
    ),
  );
}

RenderBox _box(WidgetTester tester, String text) =>
    tester.renderObject<RenderBox>(find.text(text, skipOffstage: false));

void main() {
  testWidgets('Given the render panel over the stage, when a tap is sent '
      'to the window where its key is drawn, then the panel takes it and '
      'the app never hears it', (tester) async {
    // Given the stage under its panel, as a render lays it out
    final pressed = <String>[];
    await tester.pumpWidget(_render(GlobalKey(), pressed));
    final key = _box(tester, '1');
    final at = key.localToGlobal(key.size.center(Offset.zero));

    // When a press goes to the window there (the old way)
    GestureBinding.instance.handlePointerEvent(
      PointerDownEvent(pointer: 7, position: at),
    );
    GestureBinding.instance.handlePointerEvent(
      PointerUpEvent(pointer: 7, position: at),
    );
    await tester.pump();

    // Then nothing was pressed: the cause of section 2.1
    expect(pressed, isEmpty);
  });

  testWidgets('Given the render panel over the stage, when keys are pressed '
      'into the screen, then the app hears each, even one below the window', (
    tester,
  ) async {
    // Given the stage under its panel, its last key past the window's edge
    final pressed = <String>[];
    final screen = GlobalKey();
    await tester.pumpWidget(_render(screen, pressed));
    final root = screen.currentContext!.findRenderObject()! as RenderBox;
    final presses = ScreenPresses();

    // When each key is pressed into the screen and let go
    for (final k in ['1', '2', '9']) {
      expect(presses.down(k, root, _box(tester, k)), isNotNull);
      await tester.pump(const Duration(milliseconds: 50));
      presses.up(k);
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Then the app's own taps ran, in order
    expect(pressed, ['1', '2', '9']);
  });

  testWidgets('Given a hidden phone, when a key is pressed into its screen, '
      'then the app still hears it', (tester) async {
    // Given the screen offstage (a scene's hidden phone still runs)
    final pressed = <String>[];
    final screen = GlobalKey();
    await tester.pumpWidget(_render(screen, pressed, hidden: true));
    final root = screen.currentContext!.findRenderObject()! as RenderBox;
    final presses = ScreenPresses();

    // When a key is pressed and let go
    presses.down('tap', root, _box(tester, '2'));
    await tester.pump(const Duration(milliseconds: 50));
    presses.up('tap');
    await tester.pump();

    // Then it was pressed
    expect(pressed, ['2']);
  });

  testWidgets('Given a press held when the scene starts again, when every '
      'finger is lifted without pressing, then nothing is pressed', (
    tester,
  ) async {
    // Given a key held down
    final pressed = <String>[];
    final screen = GlobalKey();
    await tester.pumpWidget(_render(screen, pressed));
    final root = screen.currentContext!.findRenderObject()! as RenderBox;
    final presses = ScreenPresses()..down('tap', root, _box(tester, '1'));
    await tester.pump(const Duration(milliseconds: 50));

    // When every finger is lifted without a press
    presses.cancelAll();
    await tester.pump();

    // Then the key was never pressed, and nothing is held
    expect(pressed, isEmpty);
    expect(presses.isDown('tap'), isFalse);
  });

  testWidgets('Given a widget outside the screen, when it is pressed into '
      'the screen, then nothing is sent', (tester) async {
    // Given a target that is not under the screen's box
    final pressed = <String>[];
    final screen = GlobalKey();
    await tester.pumpWidget(_render(screen, pressed));
    final root = screen.currentContext!.findRenderObject()! as RenderBox;
    final outside = tester.renderObject<RenderBox>(
      find.byType(ColoredBox).last,
    );

    // When it is pressed
    final at = ScreenPresses().down('tap', root, outside);

    // Then there was nowhere to press
    expect(at, isNull);
  });
}
