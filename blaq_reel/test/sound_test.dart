// Step 5: sound and voice. The mix on the film's clock to the sample,
// cues suggested from what happens, captions on the words, and (with
// FFmpeg) the same samples from every mix.
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:blaq_reel/editor.dart' show EditorController;
import 'package:blaq_reel/src/doc/film.dart';
import 'package:blaq_reel/src/editor/studio/film_panels.dart'
    show SettingsInspector;
import 'package:blaq_reel/src/editor/studio/sound_edit.dart';
import 'package:blaq_reel/src/editor/studio/sound_lanes.dart';
import 'package:blaq_reel/src/sound/captions.dart';
import 'package:blaq_reel/src/sound/mix.dart';
import 'package:blaq_reel/src/sound/plan.dart';
import 'package:blaq_reel/src/sound/suggest.dart';
import 'package:blaq_reel/src/sound/voice_takes.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Khumio promo as step 4 left it (no sound yet).
const promoReel = '''film "khumio-promo"
  size 1080×1920
  fps 30
  ground #F4F1EA #E4DED2

  title "Share a wallet.\\nThen just say it."
    shows from 0.8s to 13.6s
    at 0s y -350
    rise in at 0.8s for 0.6s
    fade out at 13s for 0.5s

  scene "invite" 10s
    ground #FFF6DC #FFE3A3

    camera
      at 0s turn 28° tilt 14° distance 31 fov 35° aim x 0 aim y 0.3 ease cinematic
      at 3.5s turn 12° tilt 4° distance 25 fov 35° aim x 0 aim y 0.55 ease cinematic
      at 10s turn 0° tilt 0° distance 23 fov 35° aim x 0 aim y 0.8

    phone invite
      part AppCard
        kind card
        morph appcard
        at 0s move 0 0 0

  crossfade for 0.8s

  scene "say-it" 12s
    ground #E9ECF1 #CDD2DB

    camera
      at 0s turn 0° tilt 0° distance 23 fov 35° aim x 0 aim y 0.8
      at 2.4s turn 0° tilt 0° distance 23 aim x 0 aim y 0.8
      at 4s turn -22° tilt 8° distance 22.5 fov 35° aim x 0.15 aim y 0.9 ease cinematic

    phone say-it-live
      part SayItTranscript
        kind card
        lift at 4s
        at 4s move 0 0 0 out 0 -10 120
        at 5.6s move -40 -110 170 bend 70 -60 40
        at 7.2s move 30 -200 230 in -40 30 -20
        type "Fynbos Market R842 for groceries, Kloof Street Café R186, and Sipho's salary came in, R28,500" at 4.6s for 1.8s

    phone invite
      hidden

      part AppCard
        kind card
        morph appcard
        at 0s move 0 0 300
        at 0s scale 175%
        at 1.8s move 0 0 300
        at 2.8s move 0 -1500 300 ease cinematic

  push left for 0.6s

  scene "goals" 9.4s
    ground #E6F4EC #C5E4D3

    camera
      at 0s turn -24° tilt 10° distance 27 fov 35° aim x 0 aim y 0.4 ease cinematic
      at 4s turn -8° tilt 4° distance 23 fov 35° aim x 0 aim y 0.7 ease cinematic
      at 9.4s turn 6° tilt 2° distance 22 fov 35° aim x 0 aim y 0.8

    text "Goals you reach together."
      shows from 2.4s
      at 0s y -390
      rise in at 2.4s for 0.6s

    phone goals
      part _LeadGoalCard
        kind card
        lift at 1.6s
        at 1.6s move 0 0 0 out 0 -20 80
        at 3.2s move 0 -40 150 ease spring
        at 9.4s move 0 -50 160
''';

const ffmpeg = '/opt/homebrew/bin/ffmpeg';
final hasFfmpeg = File(ffmpeg).existsSync();

void main() {
  group('Suggested cues', () {
    test('given the promo, when cues are suggested, then each join whooshes, '
        'the typing clicks and each part that lifts rises', () {
      final f = FilmDoc.fromScript(promoReel);
      final s = suggestCues(f);
      expect(
        [for (final c in s) (c.scene, c.sound, c.origin)],
        [
          (-1, 'whoosh', 'join-0'),
          (-1, 'whoosh', 'join-1'),
          (1, 'rise', 'part-0.lift'),
          (1, 'key', 'part-0.action-0'),
          (2, 'rise', 'part-0.lift'),
        ],
      );
      // The whoosh's middle on the join's middle: 9.2 s + 0.4 s - 0.375 s,
      // on a whole frame.
      expect(s.first.at, closeTo(9.233333, 1e-6));
      expect(s[2].at, 4);
      expect(s[3].at, 4.6);
      expect(s[4].at, 1.6);
    });

    test('given suggestions added, when one is deleted, then Restore offers '
        'only that one, and adding it back holds them all', () {
      final f = FilmDoc.fromScript(promoReel);
      expect(addSuggestions(f), 5);
      expect(missingSuggestions(f), isEmpty);
      f.scenes[1].sound.cues.removeWhere((c) => c.sound == 'key');
      expect(
        [for (final m in missingSuggestions(f)) m.origin],
        ['part-0.action-0'],
      );
      expect(addSuggestions(f), 1);
      expect(missingSuggestions(f), isEmpty);
    });

    test('given the cues written, when read back, then they are the same '
        'film and text', () {
      final f = FilmDoc.fromScript(promoReel);
      addSuggestions(f);
      final text = f.toScript();
      expect(text, contains('cue sound whoosh at 9.233333s auto join-0'));
      expect(text, contains('cue sound key at 4.6s auto part-0.action-0'));
      expect(FilmDoc.fromScript(text).toScript(), text);
    });

    test('given typing faster than a click can follow, when its times are '
        'worked out, then clicks land on letters and never closer than '
        'the gap', () {
      final f = FilmDoc.fromScript(promoReel);
      final typing = f.scenes[1].parts.first.actions.single;
      final t = typingTimes(typing);
      final gap = typing.length / typing.text.length;
      expect(t.first, typing.at);
      expect(t.length, (typing.text.length / 3).ceil());
      for (var i = 1; i < t.length; i++) {
        expect(t[i] - t[i - 1], closeTo(3 * gap, 1e-9));
        expect(t[i] - t[i - 1], greaterThanOrEqualTo(minKeyGap));
      }
      // Moved half a second later, every click moves with it.
      expect(typingTimes(typing, offset: 0.5).first, typing.at + 0.5);
    });

    test('given an origin, when its time is asked for, then it is the '
        'action, the lift or the join', () {
      final f = FilmDoc.fromScript(promoReel);
      expect(originTime(f, 1, 'part-0.action-0'), 4.6);
      expect(originTime(f, 1, 'part-0.lift'), 4);
      expect(originTime(f, -1, 'join-1'), closeTo(20.6 + 0.3 - 0.375, 0.02));
      expect(originTime(f, 1, 'part-9.lift'), isNull);
    });
  });

  group('The plan', () {
    late Directory dir;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('sound_test');
      Directory('${dir.path}/app_reels/sound').createSync(recursive: true);
      for (final n in ['whoosh', 'rise', 'key', 'bed']) {
        _wav('${dir.path}/app_reels/sound/$n.wav', n == 'bed' ? 40 : 0.5);
      }
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('given the promo with music and suggestions, when planned, then '
        'every sound is on a whole sample of the film\'s clock', () {
      final f = FilmDoc.fromScript(promoReel);
      f.sound.music.add(MusicClip('app_reels/sound/bed.wav'));
      addSuggestions(f);
      final plan = soundPlan(f, SoundSources(root: dir.path));
      expect(plan.length, 900 * 1600);
      final m = plan.music.single;
      expect(
        [m.start, m.length, m.fadeIn, m.fadeOut],
        [0, 1440000, 28800, 96000],
      );
      // The scene-2 rise at its 4 s: 9.2 s + 4 s on the film's clock.
      expect(plan.cues.map((c) => c.at), contains(((9.2 + 4) * 48000).round()));
      // A click a third letter.
      final keys = plan.cues.where((c) => c.file.endsWith('key.wav'));
      final typing = f.scenes[1].parts.first.actions.single;
      expect(keys.length, (typing.text.length / 3).ceil());
      expect(keys.first.at, ((9.2 + 4.6) * 48000).round());
    });

    test('given a voice line with its take, when planned, then the music '
        'ducks under its words and its captions land on them', () {
      final f = FilmDoc.fromScript(promoReel);
      f.sound.music.add(MusicClip('app_reels/sound/bed.wav'));
      final v = VoiceClip('Share a wallet.', at: 1.2);
      f.sound.voice.add(v);
      final src = SoundSources(root: dir.path)
        ..takes[SoundSources.takeKey(v)] = VoiceTake(
          file: '${dir.path}/app_reels/sound/rise.wav',
          seconds: 0.5,
          words: const [
            TakeWord('Share', 0.05, 0.25),
            TakeWord('a', 0.25, 0.3),
            TakeWord('wallet.', 0.3, 0.48),
          ],
          source: 'kokoro:af_heart',
        );
      final plan = soundPlan(f, src);
      expect(plan.voice.single.at, 1.2 * 48000);
      final d = plan.duckStretches.single;
      expect(
        [
          d.downAt,
          d.lowAt,
          d.lowUntil,
          d.upAt,
        ].map((x) => x.toStringAsFixed(2)),
        ['1.05', '1.25', '1.68', '2.18'],
      );
      final c = filmCaptions(f, src);
      expect(c.phrases.single.text, 'Share a wallet.');
      expect(c.at(1.3)!.lit, 0);
      expect(c.at(1.52)!.lit, 2);
      expect(c.at(1.0), isNull);
      expect(c.at(2.3), isNull);
    });
  });

  group('Captions', () {
    test('given a long line, when phrased, then phrases break at clauses '
        'and limits and give way to each other', () {
      final words = <TakeWord>[];
      var t = 0.0;
      for (final w
          in 'Share a wallet, then just say what you spent and where you spent it.'
              .split(' ')) {
        words.add(TakeWord(w, t, t + 0.25));
        t += 0.3;
      }
      final track = captionTrack([(start: 2.0, words: words)]);
      expect(
        [for (final p in track.phrases) p.text],
        [
          'Share a wallet,',
          'then just say what you',
          'spent and where you spent',
          'it.',
        ],
      );
      for (var i = 0; i + 1 < track.phrases.length; i++) {
        expect(
          track.phrases[i].to,
          lessThanOrEqualTo(track.phrases[i + 1].from),
        );
      }
      expect(track.at(2.0)!.opacity, closeTo(captionLead / captionFade, 1e-9));
    });
  });

  group('Voice-over, by Kokoro, which times its own words', () {
    test(
      'given a line, when voiced twice, then Kokoro says it once, every '
      'word has its time, and the second is read from where it was kept',
      () async {
        final root = Directory.systemTemp.createTempSync('voice_test').path;
        try {
          const text = 'Share a wallet with the people you live with.';
          final a = await voiceTake(
            root,
            'promo',
            text: text,
            voice: VoiceClip.defaultVoice,
            ffmpeg: ffmpeg,
            log: print,
          );
          expect(a.source, 'kokoro:af_heart');
          expect(a.timedBy, 'voice');
          expect(a.words.map((w) => w.word), lineWords(text));
          for (var i = 1; i < a.words.length; i++) {
            expect(
              a.words[i].start,
              greaterThanOrEqualTo(a.words[i - 1].start),
            );
          }
          final b = cachedTake(
            root,
            'promo',
            text: text,
            voice: VoiceClip.defaultVoice,
          )!;
          expect(b.file, a.file);
          expect(b.words.map((w) => w.start), a.words.map((w) => w.start));
        } finally {
          Directory(root).deleteSync(recursive: true);
        }
      },
      skip: Platform.environment['BLAQ_REEL_VOICE_TEST'] == '1'
          ? false
          : 'set BLAQ_REEL_VOICE_TEST=1 (needs Kokoro: '
                '`dart run blaq_reel voice setup`)',
      timeout: const Timeout(Duration(minutes: 3)),
    );
  });

  group('The editor', () {
    late Directory dir;
    late EditorController ctrl;
    late SoundEditor ed;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('sound_editor');
      Directory('${dir.path}/app_reels/sound').createSync(recursive: true);
      _wav('${dir.path}/app_reels/sound/bed.wav', 40, quiet: true);
      final path = '${dir.path}/promo.reel';
      File(path).writeAsStringSync(promoReel);
      ctrl = EditorController(path: path, film: FilmDoc.load(path));
      ed = SoundEditor(ctrl, root: dir.path, ffmpeg: ffmpeg);
    });
    tearDown(() {
      ed.dispose();
      dir.deleteSync(recursive: true);
    });

    test('given the suggestions, when a cue is dragged near its action, '
        'then it snaps onto it, else it stays where it is dropped, and '
        'undo puts it back', () {
      ed.restore();
      expect(ctrl.film.scenes[1].sound.cues.length, 2);
      final i = ctrl.film.scenes[1].sound.cues.indexWhere(
        (c) => c.sound == 'key',
      );
      final r = SoundRef(SoundKind.cue, 1, i);
      final action = 9.2 + 4.6;
      ed.moveCue(r, action + 0.05, pps: 100); // 5 points off
      expect(ctrl.film.scenes[1].sound.cues[i].at, closeTo(4.6, 1e-9));
      expect(ed.snapNote, 'its action');
      ed.moveCue(r, action + 0.5, pps: 100); // 50 points off
      expect(ctrl.film.scenes[1].sound.cues[i].at, closeTo(5.1, 1e-6));
      expect(
        ctrl.scriptText,
        contains('cue sound key at 5.1s auto part-0.action-0'),
      );
      ctrl.undo();
      expect(ctrl.film.scenes[1].sound.cues[i].at, closeTo(4.6, 1e-9));
    });

    test('given a cue swapped and one deleted, when restored, then the swap '
        'stays and only the deleted one comes back', () {
      ed.restore();
      final r = SoundRef(SoundKind.cue, -1, 0);
      ed.swapCue(r, 'chime');
      expect(ctrl.film.sound.cues[0].sound, 'chime');
      ed.delete(SoundRef(SoundKind.cue, -1, 1));
      expect(ed.missing.map((m) => m.origin), ['join-1']);
      ed.restore(ed.missing);
      expect(
        [for (final c in ctrl.film.sound.cues) (c.sound, c.origin)],
        [('chime', 'join-0'), ('whoosh', 'join-1')],
      );
    });

    test('given music, when its head is trimmed and its fades dragged, then '
        'it starts later from further into the file, and its fades hold', () {
      ed.addMusic('app_reels/sound/bed.wav');
      final r = SoundRef(SoundKind.music, -1, 0);
      expect(ed.musicEnd(-1, ctrl.film.sound.music[0]), 30);
      ed.trimMusicHead(r, 1.5);
      final m = ctrl.film.sound.music[0];
      expect([m.from, m.trimIn], [1.5, 1.5]);
      ed.trimMusicTail(r, 28);
      ed.setFade(r, fadeIn: 1.2, fadeOut: 3);
      expect([m.to, m.fadeIn, m.fadeOut], [28, 1.2, 3]);
      expect(
        ctrl.scriptText,
        contains(
          'music "app_reels/sound/bed.wav" from 1.5s to 28s\n    trim 1.5s\n',
        ),
      );
    });

    testWidgets('given music, cues and a voice line, when the lanes and the '
        'inspector are shown, then each has its row and a pick shows its '
        'editor', (tester) async {
      ed.restore();
      ctrl.film.sound.voice.add(VoiceClip('Share a wallet.', at: 1.2));
      Future<void> pump(Widget w) => tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(width: 900, height: 900, child: w),
        ),
      );
      await pump(SoundLanes(ctrl: ctrl, pps: 25, names: 86));
      expect(find.byKey(const ValueKey('lane-music')), findsOneWidget);
      expect(find.byKey(const ValueKey('cue-cue--1-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('voice-voice--1-0')), findsOneWidget);
      expect(find.textContaining('○ “Share a wallet.”'), findsOneWidget);
      expect(soundEditorOf(ctrl), same(ed));
      ed.pick(SoundRef(SoundKind.voice, -1, 0));
      await pump(SettingsInspector(ctrl: ctrl));
      expect(find.byKey(const ValueKey('voice-editor')), findsOneWidget);
      expect(find.textContaining('Not voiced yet'), findsOneWidget);
    });
  });

  group('The mix, by FFmpeg', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('mix_test'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('given a cue on a sample, when mixed twice, then it starts on that '
        'very sample and both mixes are the same to the byte', () async {
      final click = '${dir.path}/click.wav';
      final bed = '${dir.path}/bed.wav';
      _wav(click, 0.05);
      _wav(bed, 3, quiet: true);
      final plan = MixPlan(
        length: 96000,
        music: [
          MixMusic(
            file: bed,
            start: 0,
            length: 96000,
            fadeIn: 4800,
            fadeOut: 4800,
          ),
        ],
        cues: [MixCue(file: click, at: 48001)],
        voice: [MixVoice(file: click, at: 72000, length: 2400)],
        cueGain: 0,
      );
      Future<List<int>> mix(String out, {bool silentBed = false}) async {
        final p = silentBed
            ? MixPlan(length: plan.length, cues: plan.cues, cueGain: 0)
            : plan;
        final r = await Process.run(ffmpeg, mixArgs(p, out));
        expect(r.exitCode, 0, reason: '${r.stderr}');
        return File(out).readAsBytesSync().sublist(44);
      }

      final a = await mix('${dir.path}/a.wav');
      final b = await mix('${dir.path}/b.wav');
      expect(a.length, 96000 * 4);
      expect(sha256.convert(a), sha256.convert(b));
      final alone = await mix('${dir.path}/c.wav', silentBed: true);
      var first = -1;
      for (var i = 0; i < alone.length; i += 4) {
        if (alone[i] != 0 || alone[i + 1] != 0) {
          first = i ~/ 4;
          break;
        }
      }
      expect(first, 48001);
    }, skip: hasFfmpeg ? false : 'no FFmpeg');

    test('given music under a voice line, when mixed, then the music is '
        '12 dB down while the line speaks and back up after it', () async {
      final bed = '${dir.path}/bed.wav';
      final hush = '${dir.path}/hush.wav';
      _wav(bed, 4, quiet: true);
      _wav(hush, 1, silent: true);
      final plan = MixPlan(
        length: 4 * 48000,
        music: [MixMusic(file: bed, start: 0, length: 4 * 48000)],
        // A line that is silence, so what is heard is the music alone.
        voice: [
          MixVoice(
            file: hush,
            at: 48000,
            length: 48000,
            speech: [(48000, 96000)],
          ),
        ],
      );
      final out = '${dir.path}/duck.wav';
      final r = await Process.run(ffmpeg, mixArgs(plan, out));
      expect(r.exitCode, 0, reason: '${r.stderr}');
      final pcm = File(out).readAsBytesSync().sublist(44);
      double rms(double a, double b) {
        var sum = 0.0;
        var n = 0;
        for (var i = (a * 48000).round(); i < (b * 48000).round(); i++) {
          final v = (pcm[i * 4] | pcm[i * 4 + 1] << 8).toSigned(16);
          sum += v * v;
          n++;
        }
        return math.sqrt(sum / n);
      }

      final up = rms(0.2, 0.7), down = rms(1.1, 1.9), back = rms(2.8, 3.8);
      double db(double x) => 20 * math.log(x / up) / math.ln10;
      expect(db(down), closeTo(-12, 0.3));
      expect(db(back), closeTo(0, 0.3));
    }, skip: hasFfmpeg ? false : 'no FFmpeg');
  });
}

/// A 16-bit stereo 48 kHz tone of [seconds], loud enough to see.
void _wav(
  String path,
  double seconds, {
  bool quiet = false,
  bool silent = false,
}) {
  final n = (seconds * 48000).round();
  final data = BytesBuilder();
  for (var i = 0; i < n; i++) {
    final v =
        ((silent ? 0 : (quiet ? 3000 : 12000)) *
                _sin(1 + i * 2 * 3.141592653589793 * 440 / 48000))
            .round();
    final lo = v & 0xFF, hi = (v >> 8) & 0xFF;
    data.add([lo, hi, lo, hi]);
  }
  final body = data.takeBytes();
  final h = BytesBuilder()
    ..add('RIFF'.codeUnits)
    ..add(_u32(36 + body.length))
    ..add('WAVEfmt '.codeUnits)
    ..add(_u32(16))
    ..add([1, 0, 2, 0])
    ..add(_u32(48000))
    ..add(_u32(48000 * 4))
    ..add([4, 0, 16, 0])
    ..add('data'.codeUnits)
    ..add(_u32(body.length))
    ..add(body);
  File(path).writeAsBytesSync(h.takeBytes());
}

double _sin(double x) {
  // A sine without dart:math, to the precision a test tone needs.
  x = x % (2 * 3.141592653589793);
  if (x > 3.141592653589793) return -_sin(x - 3.141592653589793);
  final y = x - 3.141592653589793 / 2;
  final y2 = y * y;
  return 1 -
      y2 / 2 +
      y2 * y2 / 24 -
      y2 * y2 * y2 / 720 +
      y2 * y2 * y2 * y2 / 40320;
}

List<int> _u32(int v) => [
  v & 0xFF,
  (v >> 8) & 0xFF,
  (v >> 16) & 0xFF,
  (v >> 24) & 0xFF,
];
