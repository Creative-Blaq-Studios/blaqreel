// The Inspector for sound (step 5): the picked music, cue or voice line,
// to change; adding music, a voice line and the suggested cues; voicing
// the lines; and every sound of the film and of the scene being edited,
// as the script holds them, to pick. How it sounds is heard on Play.
import 'package:flutter/widgets.dart';

import '../../doc/film.dart';
import '../../script/numbers.dart';
import '../../sfx.dart';
import '../../sound/plan.dart';
import 'controller.dart';
import 'film_panels.dart';
import 'sound_edit.dart';
import 'ui.dart';

/// The voices offered for a line: Kokoro's (free, and publishable) first,
/// then a macOS voice for drafts.
const voiceChoices = [
  'kokoro:af_heart',
  'kokoro:af_bella',
  'kokoro:af_nicole',
  'kokoro:am_michael',
  'kokoro:am_fenrir',
  'kokoro:bf_emma',
  'kokoro:bm_george',
  'say:Tessa',
];

/// The sound of [ctrl]'s film and of the scene being edited.
class SoundInspector extends StatelessWidget {
  /// The sound [ctrl] shows.
  const SoundInspector({super.key, required this.ctrl});

  /// The editor.
  final EditorController ctrl;

  @override
  Widget build(BuildContext context) {
    final ed = soundEditorOf(ctrl);
    final film = ctrl.film;
    final scene = ctrl.scene;
    final picked = ed.picked, clip = ed.pickedClip;
    final missing = ed.missing;
    return Column(
      key: const ValueKey('sound-inspector'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsInspector.title(
          'Sound',
          ed.previewReady
              ? 'Play plays the mix from the playhead'
              : 'mixing the sound for Play …',
        ),
        if (picked != null && clip != null) ...[
          switch (clip) {
            final MusicClip m => _MusicEditor(ed: ed, r: picked, m: m),
            final CueClip c => _CueEditor(ed: ed, r: picked, c: c),
            final VoiceClip v => _VoiceEditor(ed: ed, r: picked, v: v),
            _ => const SizedBox(),
          },
        ],
        const Head('Add'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final f in ed.musicChoices)
              Chip(
                '+ ♪ ${f.split('/').last}',
                key: ValueKey('add-music-$f'),
                onTap: () => ed.addMusic(f),
              ),
            Chip(
              missing.isEmpty
                  ? 'Cues: all suggested'
                  : '+ ${missing.length} suggested cue${missing.length == 1 ? '' : 's'}',
              key: const ValueKey('suggest-cues'),
              enabled: missing.isNotEmpty,
              onTap: () => ed.restore(),
            ),
            Chip(
              '+ Voice line at the playhead',
              key: const ValueKey('add-voice'),
              onTap: () => ed.addVoice('Say something here.'),
            ),
            Chip(
              'Voice every line',
              key: const ValueKey('voice-all'),
              onTap: ed.voiceAll,
            ),
          ],
        ),
        if (ed.message != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              ed.message!,
              style: const TextStyle(color: St.fg2, fontSize: 10.5),
            ),
          ),
        if (film.isFilm) ...[
          const Head('Film level · the film\'s clock'),
          ..._lines(ed, film.sound, -1),
        ],
        Head('Scene · ${scene.name} · its own clock'),
        ..._lines(ed, scene.sound, ctrl.sceneIndex),
      ],
    );
  }

  static List<Widget> _lines(SoundEditor ed, DocSound s, int scene) {
    if (s.isEmpty) {
      return const [
        Text(
          'None. Lines like music "media/bed.m4a", cue sound tap at 1s and '
          'voice "…" at 2s are read, written and shown here.',
          style: TextStyle(color: St.fg3, fontSize: 11),
        ),
      ];
    }
    Widget row(SoundRef r, String a, String b) => Tap(
      key: ValueKey('sound-row-${r.id}'),
      onTap: () => ed.pick(r),
      child: _Row(a, b, on: ed.picked == r),
    );
    return [
      for (var i = 0; i < s.music.length; i++)
        row(
          SoundRef(SoundKind.music, scene, i),
          '♪ ${s.music[i].file}',
          [
            'from ${_s(s.music[i].from)}'
                '${s.music[i].to.isFinite ? ' to ${_s(s.music[i].to)}' : ''}',
            if (s.music[i].trimIn != 0 || s.music[i].trimOut != null)
              'trim ${_s(s.music[i].trimIn)}'
                  '${s.music[i].trimOut == null ? '' : ' to ${_s(s.music[i].trimOut!)}'}',
            '${fmtNum(s.music[i].gain)}dB',
            'fades ${_s(s.music[i].fadeIn)} / ${_s(s.music[i].fadeOut)}',
            if (s.music[i].duck) 'ducks under voice' else 'no ducking',
          ].join(' · '),
        ),
      for (var i = 0; i < s.cues.length; i++)
        row(
          SoundRef(SoundKind.cue, scene, i),
          '• ${s.cues[i].sound ?? s.cues[i].file} at ${_s(s.cues[i].at)}',
          [
            if (s.cues[i].gain != 0) '${fmtNum(s.cues[i].gain)}dB',
            if (s.cues[i].auto)
              'suggested from ${s.cues[i].origin}'
            else
              'placed by hand',
          ].join(' · '),
        ),
      for (var i = 0; i < s.voice.length; i++)
        row(
          SoundRef(SoundKind.voice, scene, i),
          '“${s.voice[i].text}”',
          [
            'at ${_s(s.voice[i].at)}',
            s.voice[i].voice,
            if (s.voice[i].take != null) 'take ${s.voice[i].take}',
            if (s.voice[i].gain != 0) '${fmtNum(s.voice[i].gain)}dB',
            if (s.voice[i].captions) 'captions' else 'no captions',
            if (ed.take(s.voice[i]) == null)
              'not voiced yet'
            else
              '${ed.take(s.voice[i])!.seconds.toStringAsFixed(1)} s',
          ].join(' · '),
        ),
    ];
  }

  static String _s(double t) => '${fmtNum(t)}s';
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.child);

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        SizedBox(
          width: 78,
          child: Text(
            label,
            style: const TextStyle(color: St.fg2, fontSize: 11),
          ),
        ),
        Expanded(
          child: Align(alignment: Alignment.centerLeft, child: child),
        ),
      ],
    ),
  );
}

class _MusicEditor extends StatelessWidget {
  const _MusicEditor({required this.ed, required this.r, required this.m});

  final SoundEditor ed;
  final SoundRef r;
  final MusicClip m;

  @override
  Widget build(BuildContext context) => Column(
    key: const ValueKey('music-editor'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Head('Music · ${m.file.split('/').last}'),
      _Field(
        'Level',
        NumberField(
          value: m.gain,
          unit: 'dB',
          step: 0.1,
          min: -40,
          max: 12,
          onChanged: (v) => ed.setMusicGain(r, v),
        ),
      ),
      _Field(
        'Fade in',
        NumberField(
          value: m.fadeIn,
          unit: 's',
          step: 0.02,
          digits: 2,
          min: 0,
          onChanged: (v) => ed.setFade(r, fadeIn: v),
        ),
      ),
      _Field(
        'Fade out',
        NumberField(
          value: m.fadeOut,
          unit: 's',
          step: 0.02,
          digits: 2,
          min: 0,
          onChanged: (v) => ed.setFade(r, fadeOut: v),
        ),
      ),
      _Field(
        'Plays from',
        Text(
          '${m.trimIn.toStringAsFixed(2)} s into the file · drag its ends '
          'to trim',
          style: const TextStyle(color: St.fg3, fontSize: 10.5),
        ),
      ),
      _Field(
        'Under voice',
        Wrap(
          spacing: 6,
          children: [
            Chip('Ducks', on: m.duck, onTap: () => ed.setDuck(r, true)),
            Chip('Stays', on: !m.duck, onTap: () => ed.setDuck(r, false)),
          ],
        ),
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: Chip('Delete the music', onTap: () => ed.delete(r)),
      ),
    ],
  );
}

class _CueEditor extends StatelessWidget {
  const _CueEditor({required this.ed, required this.r, required this.c});

  final SoundEditor ed;
  final SoundRef r;
  final CueClip c;

  @override
  Widget build(BuildContext context) {
    final origin = ed.originAt(r.scene, c);
    final at = ed.offset(r.scene) + c.at;
    final off = origin == null ? null : at - origin;
    return Column(
      key: const ValueKey('cue-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Head('Cue · ${c.what.split('/').last}'),
        Text(
          c.auto
              ? (origin == null
                    ? 'Suggested from ${c.origin}, which is gone.'
                    : off!.abs() < 1e-6
                    ? 'Suggested from ${c.origin}: on it.'
                    : 'Suggested from ${c.origin}: '
                          '${off.abs().toStringAsFixed(2)} s '
                          '${off > 0 ? 'after' : 'before'} it.')
              : 'Placed by hand.',
          style: const TextStyle(color: St.fg2, fontSize: 10.5),
        ),
        const SizedBox(height: 6),
        _Field(
          'Level',
          NumberField(
            value: c.gain,
            unit: 'dB',
            step: 0.1,
            min: -40,
            max: 12,
            onChanged: (v) => ed.setCueGain(r, v),
          ),
        ),
        const Head('Swap for', top: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final s in ed.cueChoices)
              Chip(
                Sfx.sources.containsKey(s) ? s : s.split('/').last,
                key: ValueKey('swap-$s'),
                on: c.what == s,
                onTap: () => ed.swapCue(r, s),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            if (origin != null && off!.abs() > 1e-6)
              Chip(
                'Back onto it',
                key: const ValueKey('cue-back'),
                onTap: () => ed.moveCue(r, origin, pps: 1e9),
              ),
            Chip(
              'Delete the cue',
              key: const ValueKey('cue-delete'),
              onTap: () => ed.delete(r),
            ),
          ],
        ),
      ],
    );
  }
}

class _VoiceEditor extends StatelessWidget {
  const _VoiceEditor({required this.ed, required this.r, required this.v});

  final SoundEditor ed;
  final SoundRef r;
  final VoiceClip v;

  @override
  Widget build(BuildContext context) {
    final take = ed.take(v);
    final busy = ed.voicing.contains(SoundSources.takeKey(v));
    return Column(
      key: const ValueKey('voice-editor'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Head('Voice line'),
        WordsField(
          key: ValueKey('voice-text-${r.id}'),
          value: v.text,
          onDone: (t) {
            if (t.trim().isNotEmpty && t != v.text) {
              ed.setVoice(r, text: t.trim());
            }
          },
        ),
        const SizedBox(height: 6),
        _Field(
          'Starts',
          NumberField(
            value: ed.offset(r.scene) + v.at,
            unit: 's',
            step: 1 / 30,
            digits: 2,
            min: 0,
            onChanged: (t) => ed.moveVoice(r, t),
          ),
        ),
        _Field(
          'Level',
          NumberField(
            value: v.gain,
            unit: 'dB',
            step: 0.1,
            min: -40,
            max: 12,
            onChanged: (g) => ed.setVoice(r, gain: g),
          ),
        ),
        _Field(
          'Captions',
          Wrap(
            spacing: 6,
            children: [
              Chip(
                'On',
                on: v.captions,
                onTap: () => ed.setVoice(r, captions: true),
              ),
              Chip(
                'Off',
                on: !v.captions,
                onTap: () => ed.setVoice(r, captions: false),
              ),
            ],
          ),
        ),
        const Head('Said by', top: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final by in voiceChoices)
              Chip(
                by.startsWith('say:') ? '$by · draft' : by.split(':').last,
                key: ValueKey('by-$by'),
                on: v.voice == by,
                onTap: () => ed.setVoice(r, by: by),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          busy
              ? 'Voicing …'
              : take == null
              ? (v.take == null
                    ? 'Not voiced yet: ${ed.voiceLength(v).toStringAsFixed(1)} s guessed.'
                    : 'Its recording has not been listened to yet.')
              : 'Voiced by ${take.source}: ${take.seconds.toStringAsFixed(2)} s, '
                    '${take.words.length} words timed'
                    '${take.publishable ? '' : ' · a draft voice, not to publish'}.',
          style: const TextStyle(color: St.fg2, fontSize: 10.5),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          children: [
            Chip(
              take == null ? 'Voice it' : 'Voiced',
              key: const ValueKey('voice-it'),
              enabled: take == null && !busy,
              onTap: () => ed.voiceIt(v),
            ),
            Chip(
              'Delete the line',
              key: const ValueKey('voice-delete'),
              onTap: () => ed.delete(r),
            ),
          ],
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.a, this.b, {this.on = false});

  final String a, b;
  final bool on;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.only(left: 6),
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(color: on ? St.accent : St.line, width: 2),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(a, style: const TextStyle(color: St.fg, fontSize: 11.5)),
        Text(
          b,
          style: const TextStyle(
            color: St.fg3,
            fontSize: 10,
            fontFamily: St.mono,
          ),
        ),
      ],
    ),
  );
}
