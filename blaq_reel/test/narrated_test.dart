import 'dart:convert';
import 'dart:io';

import 'package:blaq_reel/blaq_reel.dart';
import 'package:blaq_reel/packs.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// ── A fake app: four screens with named parts ────────────────────────────

const _ink = Color(0xFF17181A);

/// A row of a draft: a label and its value.
class DraftRow extends StatelessWidget {
  /// What the row is.
  final String label;

  /// What it holds.
  final String value;

  /// A row.
  const DraftRow(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    height: 46,
    margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 2),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    color: const Color(0xFFF2F2F4),
    child: Row(
      children: [
        Text(label),
        const Spacer(),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

/// A wallet in a list.
class WalletRow extends StatelessWidget {
  /// Its name.
  final String name;

  /// A wallet row.
  const WalletRow(this.name, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    height: 54,
    margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
    padding: const EdgeInsets.symmetric(horizontal: 14),
    alignment: Alignment.centerLeft,
    color: const Color(0xFFFFE9B0),
    child: Text(name),
  );
}

/// A note field on the draft.
class NoteField extends StatefulWidget {
  /// The field's text, for the test to read.
  final TextEditingController controller;

  /// A note field.
  const NoteField(this.controller, {super.key});

  @override
  State<NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<NoteField> {
  final focus = FocusNode();

  @override
  void dispose() {
    focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
    padding: const EdgeInsets.all(12),
    color: const Color(0xFFEDEDF0),
    child: EditableText(
      controller: widget.controller,
      focusNode: focus,
      style: const TextStyle(fontSize: 16, color: _ink),
      cursorColor: _ink,
      backgroundCursorColor: const Color(0xFF888888),
    ),
  );
}

/// A round button at the foot of a screen.
class FootButton extends StatelessWidget {
  /// What it says.
  final String label;

  /// A button.
  const FootButton(this.label, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: 120,
    height: 52,
    alignment: Alignment.center,
    color: _ink,
    child: Text(label, style: const TextStyle(color: Color(0xFFFFFFFF))),
  );
}

Widget _page(String title, List<Widget> children, {Widget? foot}) => ColoredBox(
  color: const Color(0xFFFFFFFF),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 70),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
        child: Text(title, style: const TextStyle(fontSize: 28)),
      ),
      ...children,
      const Spacer(),
      if (foot != null) Center(child: foot),
      const SizedBox(height: 26),
    ],
  ),
);

/// The fake app's kit; [note] is the draft's note field.
ReelKit narratedKit(TextEditingController note) => ReelKit(
  screens: {
    'home': ReelScreen(
      _page('Home', const [
        DraftRow('Total', 'R12,480.00'),
      ], foot: const FootButton('Mic')),
      label: 'Home',
    ),
    'say': ReelScreen(
      _page('Say it', const [
        SizedBox(height: 120),
        Center(child: Text('Listening')),
      ], foot: const FootButton('Done')),
      label: 'Say it',
    ),
    'draft': ReelScreen(
      _page('Check', [
        const SizedBox(height: 100),
        const DraftRow('Amount', 'R760.00'),
        const DraftRow('Shop', 'Checkers'),
        const DraftRow('Date', 'Yesterday'),
        const DraftRow('Wallet', 'Our money'),
        NoteField(note),
      ], foot: const FootButton('Save')),
      label: 'Check before saving',
    ),
    'wallet': ReelScreen(
      _page('Wallets', [
        SizedBox(
          height: 700,
          child: ListView(
            children: [
              for (var i = 0; i < 8; i++) WalletRow('Older $i'),
              for (final w in ['Shared wallet', 'Groceries', 'Rent', 'Fuel'])
                WalletRow(w),
            ],
          ),
        ),
      ]),
      label: 'Our money',
    ),
  },
  logos: {
    'wordmark': (t, color) => Center(
      child: Text('Khumio', style: TextStyle(fontSize: 60, color: color)),
    ),
  },
  logoSizes: const {'wordmark': Size(340, 110)},
  url: 'example.com',
);

/// The fake app's brand.
const narratedConfig = ReelConfig(
  name: 'test',
  colors: {
    'ink': _ink,
    'accent': Color(0xFFFFD97A),
    'paper': Color(0xFFF5ECD9),
  },
  fonts: {'display': 'Roboto', 'text': 'Roboto'},
);

final narratedHost = ReelHost(
  wrap: (screen) => Directionality(
    textDirection: TextDirection.ltr,
    child: DefaultTextStyle(
      style: const TextStyle(fontSize: 15, color: _ink, fontFamily: 'Roboto'),
      child: screen,
    ),
  ),
);

/// The example spec (the Say it run), on the fake app's screens.
Map<String, Object?> exampleSpec() =>
    jsonDecode(File('../docs/narration-spec.example.json').readAsStringSync())
        as Map<String, Object?>;

/// The times a Kokoro take gave the example spec.
Timing exampleTake() {
  final plan =
      jsonDecode(File('../docs/narration-plan.example.json').readAsStringSync())
          as Map<String, Object?>;
  return Timing(
    source: 'kokoro:af_heart',
    audio: 'app_reels/voice/say-it/take.wav',
    length: 27.3,
    matched: 61,
    words: [
      for (final l in (plan['lines']! as List).cast<Map<String, Object?>>())
        for (final (i, w)
            in (l['words']! as List).cast<Map<String, Object?>>().indexed)
          WordTime(
            '${w['w']}',
            (w['s']! as num).toDouble(),
            (w['e']! as num).toDouble(),
            l['i']! as int,
            i,
          ),
    ],
  );
}

/// A spec that names parts rather than places: a focus on a row, a lift of
/// a wallet, typing into the real field, a real press, a scroll.
Map<String, Object?> partsSpec() => {
  'format': 'wide',
  'lines': [
    {
      'screen': 'draft',
      'say': 'Check the [shop], add a [note], and tap [save].',
      'chapter': 'Check it',
      'do': {
        'shop': {
          'focus': {'type': 'DraftRow', 'text': 'Shop'},
        },
        'note': {
          'type': {
            'text': 'Milk too',
            'into': {'type': 'NoteField'},
          },
        },
        'save': {
          'tap': {'type': 'FootButton', 'text': 'Save', 'press': true},
          'go': 'wallet',
        },
      },
    },
    {
      'screen': 'wallet',
      'say': 'It lands in [groceries], and the list [moves on].',
      'hold': 0.4,
      'do': {
        'groceries': {
          'lift': {'type': 'WalletRow', 'text': 'Groceries'},
        },
        'moves on': {'scroll': 240},
      },
    },
  ],
  'end': {'logo': 'wordmark', 'line': 'Spend, say it, done.'},
};

Reel _build(
  Map<String, Object?> spec,
  Format format, {
  Timing? timing,
  TextEditingController? note,
}) => NarratedReel(
  spec: spec,
  kit: narratedKit(note ?? TextEditingController()),
  brand: Brand.from(narratedConfig),
  format: format,
  timing: timing,
  end: GlassEnd(
    logo: (t) => const Text('Khumio'),
    logoSize: const Size(340, 110),
    line: 'Spend, say it, done.',
  ),
).build('say-it');

double _sec(Duration d) => d.inMicroseconds / 1e6;

void main() {
  group('a narrated reel', () {
    test('plays the take at the spec\'s voice.gain', () {
      // Given a spec that asks for the voice 3 dB down
      final spec = exampleSpec();
      spec['voice'] = {...(spec['voice']! as Map), 'gain': -3};
      // When it is built
      final reel = _build(spec, Format.wide, timing: exampleTake());
      // Then the take is mixed 3 dB down; with no gain, as voiced
      expect(reel.soundtrack.voice.single.gain, -3);
      expect(
        _build(
          exampleSpec(),
          Format.wide,
          timing: exampleTake(),
        ).soundtrack.voice.single.gain,
        0,
      );
    });

    test(
      'plays the voice, then the end card, with the take and its sounds',
      () {
        // Given the Say it spec and a take that fits it
        // When it is built
        final reel = _build(exampleSpec(), Format.wide, timing: exampleTake());
        // Then the voice's stretch hands over to the end card on go "end"
        expect(reel.scenes.map((s) => s.name), ['voice', 'end']);
        expect(_sec(reel.timeline[1].start), closeTo(25.089, 1e-3));
        expect(_sec(reel.length), closeTo(25.089 + endCardMin, 1e-3));
        // And the take plays from the start, the music ducking under speech
        expect(reel.soundtrack.voice.single.path, exampleTake().audio);
        expect(reel.soundtrack.speech, hasLength(8));
        // And the plan's cues sound where it says
        final cues = [for (final c in reel.cues) (_sec(c.at), c.sound)];
        expect(cues.first.$1, closeTo(4.46, 1e-3));
        expect(cues.first.$2, 'tap');
        expect(cues.map((c) => c.$2), contains('chime'));
        expect(cues.where((c) => c.$2 == 'whoosh'), hasLength(3));
        // And the captions are the plan's
        expect(reel.captions.first.text, 'Paid for the groceries again?');
      },
    );

    test(
      'a take that no longer fits is left out, and the estimate paces it',
      () {
        final spec = exampleSpec();
        final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
        lines[0] = {...lines[0], 'say': 'Bought the groceries again?'};
        final reel = _build(spec, Format.wide, timing: exampleTake());
        expect(reel.soundtrack.voice, isEmpty);
        expect(reel.captions.first.text, 'Bought the groceries again?');
      },
    );

    test('an intro comes before the voice', () {
      final spec = {
        ...exampleSpec(),
        'open': {'logo': 'wordmark', 'length': 2.0},
      };
      final reel = _build(spec, Format.wide, timing: exampleTake());
      expect(reel.scenes.map((s) => s.name), ['open', 'voice', 'end']);
      expect(_sec(reel.timeline[1].start), closeTo(2.0, 1e-3));
      expect(_sec(reel.soundtrack.voice.single.at), closeTo(2.0, 1e-3));
    });

    testWidgets('draws every format at every kind of moment', (tester) async {
      // Given the Say it reel in each format
      final dir = Directory.systemTemp.createTempSync('blaq_reel_narrated');
      addTearDown(() => dir.deleteSync(recursive: true));
      for (final format in Format.all) {
        final reel = _build(exampleSpec(), format, timing: exampleTake());
        final r = ReelRenderer(tester, reel, host: narratedHost);
        await r.mount();
        // When it is drawn: a line, a tap, a push, typing, focus, a lift,
        // the end card
        for (final t in [2.0, 4.5, 4.95, 9.0, 14.7, 15.5, 22.3, 26.5]) {
          await r.seek(t.s);
        }
        // Then a still saves at the format's size
        final path = '${dir.path}/${format.name}.png';
        await r.still(14.7.s, path);
        final data = File(path).readAsBytesSync().buffer.asByteData();
        expect(data.getUint32(16), format.pixels.width);
        expect(data.getUint32(20), format.pixels.height);
        await r.close();
      }
    });

    testWidgets('acts on named parts: types into the field, lifts the row, '
        'presses for real', (tester) async {
      // Given a spec that names its parts, with the estimate for times
      final note = TextEditingController();
      final reel = _build(partsSpec(), Format.wide, note: note);
      final plan = NarratedReel(
        spec: partsSpec(),
        kit: narratedKit(note),
        brand: Brand.from(narratedConfig),
        format: Format.wide,
      ).plan('parts');
      double at(String kind) =>
          ((plan['actions']! as List).cast<Map<String, Object?>>().firstWhere(
                    (a) => a['kind'] == kind,
                  )['t']!
                  as num)
              .toDouble();
      final r = ReelRenderer(tester, reel, host: narratedHost);
      // When it is mounted (the lift's row must be found) and played
      await r.mount();
      for (var t = 0.0; t < _sec(reel.length); t += 0.25) {
        await r.seek(t.s);
      }
      // Then the real field holds what was typed
      expect(note.text, 'Milk too');
      // And the press, the focus and the lift came on their words
      expect(at('tap'), lessThan(at('lift')));
      expect(at('focus'), lessThan(at('type')));
      // And the wallets' list scrolled
      final lists = tester.stateList<ScrollableState>(
        find.byType(Scrollable, skipOffstage: false),
      );
      expect(lists.any((l) => l.position.pixels > 100), isTrue);
      await r.close();
    });

    testWidgets('pushes the next screen in whole, the bar held still', (
      tester,
    ) async {
      // Given the parts spec on a kit with a status bar
      final base = narratedKit(TextEditingController());
      final kit = ReelKit(
        screens: base.screens,
        logos: base.logos,
        logoSizes: base.logoSizes,
        url: base.url,
        statusBar: const Text('9:41'),
      );
      final narrated = NarratedReel(
        spec: partsSpec(),
        kit: kit,
        brand: Brand.from(narratedConfig),
        format: Format.vertical,
      );
      final reel = narrated.build('parts');
      final go = (narrated.plan('parts')['actions']! as List)
          .cast<Map<String, Object?>>()
          .firstWhere((a) => a['kind'] == 'go');
      final at = ((go['t']! as num).toDouble() + pushLength / 2).s;
      // When it is halfway through the push
      final voice = reel.scenes.first;
      final screens = [
        for (final l in voice.layers)
          if (l.isScreen) l,
      ];
      // Then both screens are wholly opaque: no crossfade
      expect(screens[0].motion.at(at).opacity, 1);
      expect(screens[1].motion.at(at).opacity, 1);
      // And the next comes in from the right as the last moves left
      expect(screens[1].slide!.at(at), inExclusiveRange(0, 1));
      expect(screens[0].slide!.at(at), inExclusiveRange(-0.3, 0));
      // And the last is dimmed beneath it
      expect(
        screens[0].spotlights.where((s) => s.zoom == 1).single.shownAt(at),
        greaterThan(0),
      );
      // And no screen draws its own status bar: one is drawn over them all
      expect(screens.every((l) => l.statusBar == null), isTrue);
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      await r.seek(at);
      expect(find.text('9:41'), findsOneWidget);
      await r.close();
    });

    test('draws each line in its reveal, a swap in a readable accent', () {
      // Given the parts spec, typed by default, its second line swapped
      final spec = partsSpec()..['reveal'] = 'type';
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      spec['lines'] = [
        lines[0],
        {...lines[1], 'reveal': 'swap'},
      ];
      // When it is built
      final reel = _build(spec, Format.wide);
      final spoken = [
        for (final w in reel.scenes.first.words)
          if (w.reveal == Reveal.spoken) w,
      ];
      // Then each line arrives its own way
      expect(spoken.map((w) => w.spokenReveal), [
        SpokenReveal.type,
        SpokenReveal.swap,
      ]);
      // And the swapped anchors turn to the accent, darkened to read
      final accent = Brand.from(narratedConfig).accent;
      expect(spoken.last.accent, isNot(accent));
      expect(spoken.first.accent, _ink);
    });

    test('moves, widens, sizes and colours the spoken line by its words', () {
      // Given the parts spec, and the same with its spoken words set for wide
      final plain = _build(partsSpec(), Format.wide);
      final spec = partsSpec()
        ..['words'] = {
          'scale': 1.5,
          'weight': 800,
          'color': '#112233',
          'places': {
            'wide': {'dx': 4, 'dy': -10, 'width': 60},
          },
        };
      // When it is built
      final reel = _build(spec, Format.wide);
      List<Words> spokenOf(Reel r) => [
        for (final w in r.scenes.first.words)
          if (w.reveal == Reveal.spoken) w,
      ];
      final before = spokenOf(plain).first, after = spokenOf(reel).first;
      // Then the line is moved from where the look puts it, narrower, larger,
      // heavier and in its colour, and marked for the studio
      expect(after.offset.dx - before.offset.dx, closeTo(0.04, 1e-9));
      expect(after.offset.dy - before.offset.dy, closeTo(-0.10, 1e-9));
      expect(after.maxWidth, closeTo(0.6, 1e-9));
      expect(after.style.fontSize, closeTo(before.style.fontSize! * 1.5, 1e-6));
      expect(after.style.fontWeight, FontWeight.w800);
      expect(after.style.color, const Color(0xFF112233));
      expect(after.mark, 'words');
      expect(before.mark, 'words');
    });

    test('takes the highlighted words in the text\'s colour, and drops the '
        'box behind the line when the words say so', () {
      // Given the parts spec in vertical, where the line sits on a plate
      final plain = _build(partsSpec(), Format.vertical);
      final spec = partsSpec()
        ..['words'] = {'color': '#112233', 'plate': false, 'marker': '#00FF00'};
      // When it is built
      final reel = _build(spec, Format.vertical);
      List<Words> spokenOf(Reel r) => [
        for (final w in r.scenes.first.words)
          if (w.reveal == Reveal.spoken) w,
      ];
      final before = spokenOf(plain).first, after = spokenOf(reel).first;
      // Then the line had a box, and has none now
      expect(before.plate, isNotNull);
      expect(after.plate, isNull);
      // And its highlighted words follow its colour, over a green band
      expect(after.accent, const Color(0xFF112233));
      expect(after.markerColor, const Color(0xFF00FF00));
    });

    test('wears the reel\'s own colours over its look: a dark ground turns '
        'the type light, and the box is the reel\'s', () {
      // Given the parts spec on a near-black ground, with a red box
      final spec = partsSpec()
        ..['colors'] = {
          'ground': ['#101010', '#000000'],
          'plate': '#CC0000CC',
        };
      // When it is built in vertical
      final reel = _build(spec, Format.vertical);
      final spoken = [
        for (final w in reel.scenes.first.words)
          if (w.reveal == Reveal.spoken) w,
      ];
      // Then the reel sits on the ground, which is dark
      expect(reel.backdrop.top, const Color(0xFF101010));
      expect(reel.backdrop.light, isFalse);
      // And the line is set to read on it, on the red box
      expect(spoken.first.style.color, Brand.from(narratedConfig).paper);
      expect(spoken.first.plate, const Color(0xCCCC0000));
    });

    test('sets the line to read on a light box given on a dark ground, and '
        'keeps the phone\'s body when the type is given its own colour', () {
      // Given a dark ground with a butter box and no colour for the type
      final boxed = partsSpec()
        ..['colors'] = {'ground': '#101010', 'plate': '#FFD97A'};
      final spoken = [
        for (final w in _build(boxed, Format.vertical).scenes.first.words)
          if (w.reveal == Reveal.spoken) w,
      ];
      // Then the line is dark, to read on the box
      expect(spoken.first.style.color, Brand.from(narratedConfig).ink);
      // Given the type a colour of its own instead
      final inked = partsSpec()
        ..['colors'] = {'ground': '#101010', 'ink': '#FDE68A'};
      final line = [
        for (final w in _build(inked, Format.vertical).scenes.first.words)
          if (w.reveal == Reveal.spoken) w,
      ].first;
      // Then the line wears it
      expect(line.style.color, const Color(0xFFFDE68A));
    });

    testWidgets('morphs between screens and folds into the end card', (
      tester,
    ) async {
      // Given the parts spec going to the wallets by morph, and an end
      // card the phone folds into
      final spec = partsSpec();
      final lines = (spec['lines']! as List).cast<Map<String, Object?>>();
      final save = ((lines[0]['do']! as Map)['save']! as Map)
          .cast<String, Object?>();
      spec['lines'] = [
        {
          ...lines[0],
          'do': {
            ...(lines[0]['do']! as Map).cast<String, Object?>(),
            'save': {
              ...save,
              'go': {'screen': 'wallet', 'via': 'morph'},
            },
          },
        },
        {
          ...lines[1],
          'do': {
            ...(lines[1]['do']! as Map).cast<String, Object?>(),
            'moves on': {'scroll': 240, 'go': 'end'},
          },
        },
      ];
      spec['end'] = {'line': 'Spend, say it, done.', 'morph': true};
      final narrated = NarratedReel(
        spec: spec,
        kit: narratedKit(TextEditingController()),
        brand: Brand.from(narratedConfig),
        format: Format.wide,
        end: GlassEnd(
          logo: (t) => const Text('Khumio'),
          logoSize: const Size(340, 110),
          line: 'Spend, say it, done.',
        ),
      );
      final plan = narrated.plan('m');
      final reel = narrated.build('m');
      final scenes = (plan['scenes']! as List).cast<Map<String, Object?>>();
      final cut = (scenes[1]['s']! as num).toDouble();
      final end = (scenes.last['s']! as num).toDouble();
      // Then the reel runs as long as the plan says
      expect(_sec(reel.length), closeTo((plan['length']! as num), 1e-3));
      // And mid-morph neither screen shows: the shape covers the phone
      final voice = reel.scenes.first;
      final screens = [
        for (final l in voice.layers)
          if (l.isScreen) l,
      ];
      final mid = (cut + morphLength / 2).s;
      expect(screens[0].motion.at(mid).opacity, 0);
      expect(screens[1].motion.at(mid).opacity, 0);
      expect(screens[1].slide!.at(mid), 0);
      expect(screens[1].motion.at((cut + morphLength).s).opacity, 1);
      // And the shape the phone folds into is carried through the fade into
      // the end card, where its logo waits under the same shape
      expect(voice.layers.last.carry, isTrue);
      expect(screens.any((l) => l.carry), isFalse);
      expect(_sec(voice.length), closeTo(end + endMorphLength, 1e-3));
      final card = reel.scenes.last;
      expect(card.layers.last.builder, isNotNull);
      // And every moment draws
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      for (var t = cut - 0.1; t < cut + 0.8; t += 0.1) {
        await r.seek(t.s);
      }
      for (var t = end - 0.1; t < end + 1.4; t += 0.1) {
        await r.seek(t.s);
      }
      await r.close();
    });

    testWidgets('gives the end card a button, the address under it', (
      tester,
    ) async {
      // Given an end card with a button and its own address
      final spec = partsSpec()
        ..['end'] = {
          'line': 'Spend, say it, done.',
          'cta': {'text': 'Get Khumio', 'url': 'example.com/get'},
        };
      final narrated = NarratedReel(
        spec: spec,
        kit: narratedKit(TextEditingController()),
        brand: Brand.from(narratedConfig),
        format: Format.vertical,
        end: GlassEnd(
          logo: (t) => const Text('Khumio'),
          logoSize: const Size(340, 110),
          line: 'Spend, say it, done.',
          url: 'example.com',
        ),
      );
      final plan = narrated.plan('c');
      final reel = narrated.build('c');
      // Then it runs as long as the plan says, long enough for the press
      expect(_sec(reel.length), closeTo((plan['length']! as num), 1e-3));
      // And the card draws the button, and the button's address once,
      // after the button rises
      final card = reel.scenes.last;
      final urls = [
        for (final w in card.words)
          if (w.plain.startsWith('example.com')) w,
      ];
      expect(urls.single.plain, 'example.com/get');
      expect(_sec(urls.single.at), greaterThan(ctaRise));
      // And the press taps
      final cta = ((plan['end']! as Map)['cta']! as Map);
      final press = (cta['press']! as num).toDouble();
      expect(
        reel.cues.any(
          (c) => c.sound == 'tap' && (_sec(c.at) - press).abs() < 1e-3,
        ),
        isTrue,
      );
      // And every moment of it draws
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      final s = (plan['end']! as Map)['card']! as num;
      for (var t = s + 1.8; t < _sec(reel.length); t += 0.15) {
        await r.seek(t.s);
      }
      await r.close();
    });

    testWidgets('sets chips orbiting the phone and a part, found on screen', (
      tester,
    ) async {
      // Given a line whose anchors orbit the phone and a row of the draft
      final spec = {
        'format': 'wide',
        'lines': [
          {
            'screen': 'draft',
            'say': 'Cash, cards and [banks], all in [one draft].',
            'do': {
              'banks': {
                'orbit': {
                  'items': [
                    'Cash',
                    {'text': 'Card', 'icon': 'card'},
                    {'text': 'Bank', 'icon': 'bank'},
                  ],
                },
              },
              'one draft': {
                'orbit': {
                  'items': ['Shop', 'Date'],
                  'lines': 'solid',
                  'around': {'type': 'DraftRow', 'text': 'Shop'},
                  'hold': 1.5,
                },
              },
            },
          },
        ],
      };
      final reel = _build(spec, Format.wide);
      final orbits = [
        for (final l in reel.scenes.first.layers)
          if (l.builder?.call(Duration.zero) is OrbitView) l,
      ];
      // Then each orbit is a layer over the phone
      expect(orbits, hasLength(2));
      // And it draws through its whole life, the row found on screen
      final r = ReelRenderer(tester, reel, host: narratedHost);
      await r.mount();
      for (var t = 0.0; t < _sec(reel.length); t += 0.2) {
        await r.seek(t.s);
      }
      final views = tester.widgetList<OrbitView>(
        find.byType(OrbitView, skipOffstage: false),
      );
      final row = views.map((v) => v.orbit).where((o) => o.around != null);
      expect(row.single.found, isNotNull);
      expect(row.single.found!.width, greaterThan(300));
      await r.close();
    });

    test('reads its times from app_reels/voice/<reel>/timing.json', () {
      final dir = Directory.systemTemp.createTempSync('blaq_reel_timing');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/timing.json')
        ..writeAsStringSync(jsonEncode(exampleTake().toJson()));
      expect(timingPath('say-it'), 'app_reels/voice/say-it/timing.json');
      final t = loadTiming('say-it', path: file.path)!;
      expect(t.source, 'kokoro:af_heart');
      expect(t.words, hasLength(67));
      expect(loadTiming('nothing-here', path: '${dir.path}/none.json'), isNull);
    });

    test('a spec with lines builds narrated through ReelSpec', () {
      final reel = ReelSpec(exampleSpec()).build(
        name: 'no-such-reel',
        kit: narratedKit(TextEditingController()),
        config: narratedConfig,
        format: Format.vertical,
      );
      expect(reel.scenes.map((s) => s.name), ['voice', 'end']);
      // No timing.json: the estimate, and no voice yet
      expect(reel.soundtrack.voice, isEmpty);
    });
  });
}
