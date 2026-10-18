import 'package:blaq_reel/blaq_reel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _Card extends StatelessWidget {
  final String label;

  const _Card(this.label);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    color: const Color(0xFFFFFFFF),
    child: Text(label),
  );
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) => const Text('launching');
}

/// The widget that holds a screen that is the app: a stand-in for a whole
/// app that is on its splash.
class _App extends StatelessWidget {
  final Widget child;

  const _App(this.child);

  @override
  Widget build(BuildContext context) => child;
}

final host = ReelHost(
  wrap: (screen) => Directionality(
    textDirection: TextDirection.ltr,
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 14, color: Color(0xFF000000)),
      child: screen,
    ),
  ),
);

/// A reel of one 3-second scene whose screen is [screen], with [taps] and
/// [spots] on it.
Reel _reel(
  Widget screen, {
  List<Tap> taps = const [],
  List<Spotlight> spots = const [],
}) => Reel(
  name: 'check',
  backdrop: const Backdrop(top: Color(0xFF101010), bottom: Color(0xFF000000)),
  format: const Format('small', Size(360, 640), pixelRatio: 1),
  scenes: [
    Scene(
      name: 'one',
      length: 3.s,
      camera: Camera.still(const CameraPose(zoom: 0.5)),
      layers: [Layer.screen(screen, taps: taps, spotlights: spots)],
    ),
  ],
);

Spotlight _spot(Pick where) => Spotlight(
  where: where,
  at: 1.s,
  until: 2.s,
  zoom: 1,
  dim: 0,
  cut: false,
  color: const Color(0xFF000000),
);

void main() {
  testWidgets('Given a press whose part is not on its screen, when the clock '
      'passes it, then the renderer says it found nothing and made no '
      'press', (tester) async {
    // Given a real press on a part the screen does not have
    final reel = _reel(
      const Center(child: _Card('Go')),
      taps: [Tap(where: Pick.text('Nowhere'), at: 1.s, press: true)],
    );
    final r = ReelRenderer(tester, reel, host: host);
    await r.mount();
    // When the clock passes its moment
    for (var t = 0; t <= 1500; t += 100) {
      await r.seek(Duration(milliseconds: t));
    }
    // Then it is on record, at its moment
    expect(r.missedPresses, [1.s]);
    await r.close();
  });

  testWidgets('Given taps and focuses, when the parts are checked at their '
      'moments, then each is found, missing or off the screen', (tester) async {
    // Given a card on the screen, one far off it, and picks for those and
    // for a part that is nowhere
    final reel = _reel(
      Stack(
        clipBehavior: Clip.none,
        children: const [
          Positioned(left: 20, top: 100, child: _Card('Here')),
          Positioned(left: 4000, top: 100, child: _Card('Far')),
        ],
      ),
      taps: [
        Tap(where: Pick.text('Here'), at: 1.s),
        Tap(where: Pick.text('Gone'), at: 1.s, press: true),
      ],
      spots: [_spot(Pick.text('Far')), _spot(Pick.text('Missing'))],
    );
    final r = ReelRenderer(tester, reel, host: host);
    await r.mount();
    await r.seek(900.ms);
    // When they are checked at their moment
    final checks = r.stage.checkParts(1.s);
    PartCheck of(String kind, {bool? press}) => checks.firstWhere(
      (c) => c.kind == kind && (press == null || c.press == press),
    );
    // Then the visible tap is found and on screen
    expect(checks, hasLength(4));
    final here = checks.firstWhere((c) => c.kind == 'tap' && !c.press);
    expect(here.found && here.onScreen, isTrue);
    // And the press on nothing is not found
    expect(of('tap', press: true).found, isFalse);
    // And one focus is found but off the screen, the other not found
    final focuses = checks.where((c) => c.kind == 'focus').toList();
    expect(focuses.where((c) => c.found && !c.onScreen), hasLength(1));
    expect(focuses.where((c) => !c.found), hasLength(1));
    // And nothing is reported for a moment with no action
    expect(r.stage.checkParts(2.s), isEmpty);
    await r.close();
  });

  testWidgets('Given an app that sits on its splash, then it is reported, '
      'and a splash that is itself the reel\'s screen is not', (tester) async {
    // Given a screen that is an app showing its splash
    final stuck = ReelRenderer(
      tester,
      _reel(const _App(Center(child: _Splash()))),
      host: host,
    );
    await stuck.mount();
    await stuck.seek(500.ms);
    // When the stage is asked
    final found = stuck.stage.splashLayers(500.ms);
    // Then it names the layer
    expect(found, hasLength(1));
    expect(found.single, contains('_App'));
    await stuck.close();

    // And a screen that is the splash by design is left alone
    final planned = ReelRenderer(tester, _reel(const _Splash()), host: host);
    await planned.mount();
    await planned.seek(500.ms);
    expect(planned.stage.splashLayers(500.ms), isEmpty);
    await planned.close();
  });

  testWidgets('Given a screen, when something on it changes, then its '
      'structure number changes, and it does not otherwise', (tester) async {
    final label = ValueNotifier('one');
    final r = ReelRenderer(
      tester,
      _reel(
        ValueListenableBuilder<String>(
          valueListenable: label,
          builder: (_, v, _) => Center(child: _Card(v)),
        ),
      ),
      host: host,
    );
    await r.mount();
    await r.seek(100.ms);
    final before = r.stage.structureOf((0, 0));
    await r.seek(200.ms);
    expect(r.stage.structureOf((0, 0)), before);
    label.value = 'two';
    await r.seek(300.ms);
    expect(r.stage.structureOf((0, 0)), isNot(before));
    await r.close();
  });
}
