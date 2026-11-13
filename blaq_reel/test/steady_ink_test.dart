// The app's ink drawn the same in every launch: a theme with Material's
// sparkle (random per splash outside a debug build) gets its fixed-seed
// twin under the host's wrap; any other ink is left alone.
import 'package:blaq_reel/src/reel.dart';
import 'package:blaq_reel/src/steady_ink.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// What [factory] becomes under a host whose theme uses it.
Future<InteractiveInkFeatureFactory> _inkUnder(
  WidgetTester tester,
  InteractiveInkFeatureFactory factory,
) async {
  late InteractiveInkFeatureFactory seen;
  final host = ReelHost(
    wrap: (screen) => MaterialApp(
      theme: ThemeData(splashFactory: factory),
      home: screen,
    ),
  );
  await tester.pumpWidget(
    steadyWrap(
      host,
      Builder(
        builder: (context) {
          seen = Theme.of(context).splashFactory;
          return const SizedBox();
        },
      ),
    ),
  );
  return seen;
}

void main() {
  testWidgets('given an app theme with sparkle ink, when a screen is put in '
      'the app, then its ink is the fixed-seed sparkle', (tester) async {
    expect(
      await _inkUnder(tester, InkSparkle.splashFactory),
      same(InkSparkle.constantTurbulenceSeedSplashFactory),
    );
  });

  testWidgets('given an app theme with ripple ink, when a screen is put in '
      'the app, then its ink is left as it is', (tester) async {
    expect(
      await _inkUnder(tester, InkRipple.splashFactory),
      same(InkRipple.splashFactory),
    );
  });
}
