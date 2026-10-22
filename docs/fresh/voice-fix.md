# Voice-over and captions with no whisper.cpp

Date: 2026-10-22. Fixes the voice items of the fresh-install rehearsal
(F1, F2, F3, F8, F12). Test bed: a throwaway Khumio checkout, film
`khumio/app_reels/shots/promo.reel` (three scenes, a Kokoro `voice` line in
each, music, cues).

## What a new user needs now

For a film's voice lines and their captions: **Python 3.10 to 3.13 and
`dart run blaq_reel voice setup`**. Nothing else, nothing system-wide, no
Homebrew. Setup puts about 170 MB into `~/.blaqreel` (2 to 12 minutes) and
exits 0.

whisper.cpp is optional. It is needed only to time a recording someone
brings (`take`, `--audio`, `align`) and the openai, azure and `say`
voices. Without it those lines still play, with estimated captions and a
note. INSTALL.md §10 has `brew install whisper.cpp` and a user-space
build into `~/.blaqreel/bin`.

## How Kokoro times its words

Kokoro makes its sound from a duration for every phoneme: its duration
predictor gives each token a number of 25 ms frames (600 samples at
24 kHz), and the decoder makes exactly that many. The kokoro-onnx model
outputs only `audio`, but the durations are a named tensor inside it,
`/encoder/Clip_output_0`.

`synth.py` adds that tensor as a second output when it loads the model.
A protobuf message followed by another of the same type parses as the two
merged, so appending a small `ModelProto { graph { output { name, float } } }`
to the model's bytes is enough. It needs no `onnx` package and does not
change the file on disk. It then says each line as `Kokoro.create` would
(phonemise, split, run, trim) and prints, per piece, the phonemes, the
frames and how much was trimmed. It also prints each word spelled alone.

The phonemiser does not work word by word: "for a" comes out as `fɚɹə`,
"at a" as `æɾə`, and "R12,480" as three words. So `kokoroWordTimes`
(`lib/cli/voice/word_times.dart`) lines the line's phonemes up with the
words' own spellings by edit distance. Each written word then runs from
its first matched phoneme to its last. Spaces and punctuation are pauses
between words.

Proven:

- The sound is unchanged. The three promo lines voiced by the new script
  are byte-identical to the ones the rehearsal voiced (`cmp`).
- The times are tighter than whisper's. Word starts, Kokoro / whisper (s):
  `Khumio 1.34 / 0.99`, where the sound is silent from 1.01 to 1.29, so
  whisper's start falls inside the pause. `together, 0.80 / 0.99`. Most
  other words agree within 0.1 s.
- French (`ff_siwis`), Spanish (`ef_dora`) and Japanese (`jf_alpha`) lines
  report times too. A line the timing cannot handle falls back to the
  plain `Kokoro.create` and an estimate, never to a failure.

## What changed

| Item | Change |
| --- | --- |
| F1 | `KokoroProvider.timesWords` is true. Film lines, JSON reels and hooks use Kokoro's times and skip listening. `doctor` calls whisper.cpp optional and says Kokoro lines need neither it nor its models. An older `synth.py` is rewritten by the provider. |
| F2 | A line voiced but not timed plays. A recording or an openai/azure/say line with no whisper.cpp gets `estimateWordTimes`: the speech, found by loudness, shared by syllables with pauses at punctuation. It prints a `!` warning and adds a note to the report's `sound.notes`. `<key>.words.json` records `timedBy` (`voice`, `listened`, `estimate`), and an estimate is made again on the next voicing. If Kokoro itself cannot time a line, its times are estimated too and not cached. |
| F3 | `voice setup` prints what it will fetch, with sizes and a time range, before it starts. It fetches whisper.cpp's English model only when whisper.cpp is installed or `--whisper` is given (`--no-whisper` skips it), and the multilingual model only with `--multilingual`. A missing whisper.cpp is a warning, and it exits 0. |
| F8 | Every hint says `brew install whisper.cpp`. |
| F12 | `sfx --pad` writes `app_reels/music/pad-<n>s.m4a` (`--out` for elsewhere), which git keeps. The docs keep a film's music in `music/`. The old editor's music prompt starts there. |

## Proof on the test bed (whisper.cpp hidden)

`~/.blaqreel/bin/whisper-cli` was moved aside (no Homebrew one exists),
and the rehearsal's whisper-timed lines were moved out of
`app_reels/voice/film/promo/`.

- `doctor`: `✗ whisper.cpp (whisper-cli)` marked "optional: Kokoro times
  its own words…", `✓ Kokoro voice`.
- `sfx --pad 21` wrote `app_reels/music/pad-21s.m4a`. `git check-ignore`:
  `sound/pad-21s.m4a` is ignored, `music/pad-21s.m4a` is not.
- `stills app_reels/shots/promo.reel`: exit 0. Kokoro voiced the 3 lines,
  with no listening and no warnings. The contact sheet shows captions on
  each line ("Khumio writes it down.", "and see who paid what.", "a month
  at a time."), with the spoken word lit.
- `render app_reels/shots/promo.reel`: exit 0, 600 frames. ffprobe: H.264
  1080×1920 30 fps, 20.00 s; AAC 48 kHz stereo, 20.00 s. Report: 1 music,
  5 cue sounds, 3 voice lines, -16.0 LUFS, peak -1.0, `notes: []`, six
  caption phrases, three duck stretches. Mean level in the voice stretches
  is -16 to -17 dB, against -20 to -23 dB between them. Frames from the
  MP4 at 2.5 s, 8.6 s and 15.6 s: ![captions](voice-captions-no-whisper.jpg)
- `repeat --runs 2 --lock machine`: "All 2 renders match on every one of
  600 frames, byte for byte. All 2 renders sound the same."
- A fresh `voice setup` into an empty `BLAQREEL_HOME`, with no whisper.cpp:
  it printed "About 170 MB in all: 2 to 12 minutes", installed everything,
  printed "✓ Kokoro voiced a test line (1.0 s) and timed its 3 words" and
  the whisper.cpp warning, and exited 0 after 95 s (pip's cache was warm).

## Tests

`test/voice_word_times_test.dart`:

- Kokoro times for a line it says in fewer words than written, and for
  one written word said as several.
- Two pieces' offsets, and no times when there is nothing to go on.
- The script's contract.
- The estimate, and syllable counts.
- A recording with whisper.cpp hidden plays estimated, and is estimated
  again the next time.
- Setup's plan, and doctor's wording.

Existing tests now expect `timesWords` true and `whisper.cpp`.

## Not done

- whisper.cpp is not built by `voice setup` itself. Its user-space build
  is documented (INSTALL.md §10) and was proven by the rehearsal (about
  15 minutes on a busy Mac). It is now needed only for recordings and
  three hosted or draft voices.
- No one has listened to the voice. Only the levels and the report were
  checked.
