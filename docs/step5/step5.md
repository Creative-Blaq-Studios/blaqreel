# Step 5: sound and voice

Date: 2026-10-22. Worktrees: BlaqReel `step5-sound` (`/Volumes/BlaqSSD/work/code/blaqreel-s5-sound`), Khumio `step5-sound` (`/Volumes/BlaqSSD/work/code/khumio-s5-sound`), both branched from `flutter-bridge` after the shared pass (BlaqReel `ba187c2`, Khumio `642e499`).

**Result: done.** This is the owner's Q12 choice ("Tracks B · Cues A"), built:

- music, cues and voice-over from the start, at the film level and per scene;
- music with level, trim and fades, and **ducking under the voice**;
- **cues suggested** from what happens: a tap is a soft tick, each typed letter a key click, a join a whoosh, a part lifting off the glass a rise. Each one can be moved, swapped, deleted and restored;
- **voice-over** from text, with **Kokoro** as the default voice. A recorded file can stand in for any line, and **captions** land on the words.

The "done when" list:

1. **The promo renders with sound** (`khumio-promo.mp4` here, 30 s, H.264 + AAC 48 kHz stereo):
   - a music bed (`app_reels/sound/pad-31s.m4a`) that dips 12 dB under one voice-over line;
   - the line, "Share a wallet with the people you live with.", from 1 s, said by **Kokoro `af_heart`**;
   - captions on its words;
   - five suggested cues: two whooshes on the joins, two rises on the lifts, and the typing in Say it as 31 key clicks.
   - The mix comes out at exactly **-16.0 LUFS**, peaking at -1.5 dBTP.
2. **`blaq_reel repeat app_reels/shots/promo.reel --runs 3` passes**, under the render lock (`repeat.json`):
   - all 3 launches match on every one of 900 frames, byte for byte;
   - all 3 sound the same: the PCM decoded back from each MP4 has the same SHA-256, `2f4b9bae707c…`;
   - the render made before the repeat (`render/khumio-promo.report.json`) has that same sound hash and the same frame 0, so that is four launches in all.
3. **Tests and analysis.** All 1,256 tests pass, with one skipped. `test/sound_test.dart` has 15 new tests; the skipped one is its Kokoro test, which runs only when asked. `dart analyze` is clean on `blaq_reel` and on the Khumio workspace.

## How the sound is made

Everything is in `blaq_reel/lib/src/sound/`.

| File | What it does |
| --- | --- |
| `mix.dart` | The FFmpeg mix. `MixPlan` holds the music, cues and voice, each placed **in whole samples** at 48 kHz. `mixGraph` builds the filter graph; `measureArgs` / `mixArgs` / `muxArgs` / `decodeArgs` run nothing themselves, they only build arguments. |
| `plan.dart` | Turns a film's sound (`FilmDoc.sounds`, from the shared pass) into a `MixPlan`. It finds the files, spreads a typing cue into one click per letter, and reads where the voice is speaking from its word times. |
| `suggest.dart` | The suggested cues, and Restore. |
| `voice_takes.dart` | Voices a line with Kokoro (or another provider), or reads its recording, and times each word: as Kokoro or ElevenLabs report it, else with whisper.cpp, else estimated from the sound. |
| `captions.dart`, `caption_view.dart` | The caption phrases and the lit word at any moment, and how they are drawn on the frame. |
| `film_sound.dart` | What the render calls: `prepare` before the first frame, `lay` after the last. |

**The mix, step by step:**

1. Each file is opened once and turned into 48 kHz stereo. A file used many times (31 key clicks) is split with `asplit`, rather than opened 31 times.
2. Music is cut with `atrim start_sample/end_sample`, faded with `afade ss/ns` (in samples), set to its level, and placed with `adelay …S` (in samples).
3. Music that ducks gets a gain worked out every 5 ms on the film's clock. It falls 12 dB from 0.2 s before the first word, and comes back over 0.5 s after the last. Gaps between words shorter than about a second stay ducked, so the bed does not pump. This reuses `audio.dart`'s duck expression.
4. Everything is summed (`amix normalize=0`), then padded and cut to exactly the film's length: 900 frames is 1,440,000 samples.
5. **Loudness takes two passes:**
   - first, `ebur128` measures the mix;
   - then one steady gain brings it to -16 LUFS, and a limiter at -1 dB catches the peaks. The limiter is set with `latency=1`, so it does not shift the sound in time.
6. The mix is written as 16-bit PCM (`<name>.sound.wav`, kept beside the MP4), then muxed under the frames as AAC 192k. The frames are copied untouched, so their hashes do not change.
7. The report gains a `sound` section:
   - counts of music, cues and voice lines;
   - the duck stretches;
   - the captions;
   - which voice said each line;
   - loudness before and after;
   - the SHA-256 of the mix's PCM and of the PCM decoded back from the MP4.

**Sample-exact, and the same on every run:**

- A test places a cue on sample 48,001 and finds it starts on sample 48,001 exactly.
- Two mixes of the same plan are byte-identical.
- Another test measures the ducking: the music is 12.0 dB down while the line speaks, and back to 0 dB after it.
- The built-in `whoosh` now uses a fixed noise seed, so a freshly made whoosh is the same every time. Before, it was random.

**Where sounds come from:**

- A cue names a built-in sound (`Sfx.sources`; the new one is `key`, a dry key click) or a file.
- If the app has its own `app_reels/sound/<name>.wav`, that file plays instead of the built-in. Khumio has tick, whoosh, rise and chime there.
- Built-ins that are missing are made by FFmpeg into `app_reels/out/sound/<hash of the recipe>/`.

## Suggested cues

`suggestCues(film)` reads the film:

| Moment | Sound | Origin written | Where it lands |
| --- | --- | --- | --- |
| A tap action | `tick` | `<layer>.action-<n>` | the tap's start |
| A type action | `key` | `<layer>.action-<n>` | the first letter, then one click per letter |
| A part that rises off the glass | `rise` | `<part>.lift` (new) | its lift time |
| A join (not a cut) | `whoosh` | `join-<n>` | centred on the join's middle, on a whole frame |

The rules:

- **Typing.** Say it types 93 characters in 1.8 s, a letter every 19 ms, which would buzz. So clicks never come closer than 45 ms: here that is one click every third letter, 31 clicks.
- **Moving a typing cue** moves its whole run of clicks with it.
- **Morphs.** A part that arrives by a morph gets no rise: the join's whoosh is its sound.
- **Placement.** Scene cues sit on the scene's clock and move with the scene. Join cues sit on the film's clock.
- **Restore.** `missingSuggestions` lists the suggestions the film does not hold, which is what Restore offers back. A cue that was moved or swapped still counts as held, because it keeps its origin.

The promo now holds these, as the editor saved them:

```
  music "app_reels/sound/pad-31s.m4a"
    fade in 1.6s

  cue sound whoosh at 9.233333s auto join-0
  cue sound whoosh at 20.533333s auto join-1

  voice "Share a wallet with the people you live with." at 1s
  …
  scene "say-it" 12s
    cue sound rise at 4s auto part-0.lift
    cue sound key at 4.6s auto part-0.action-0
  …
  scene "goals" 9.4s
    cue sound rise at 1.6s auto part-0.lift
```

## Voice-over and captions

- **Who says a line.** A `voice` line is said by its `by` voice: `kokoro:af_heart` unless it names another. It goes through the narration pipeline's own providers and line cache (`lib/cli/voice/`).
- **Where lines are kept.** In `app_reels/voice/film/<film>/lines/<key>.wav` (mono, 16-bit, 24 kHz, trimmed). The key comes from the words, the provider and the voice, so a line is voiced again only when one of those changes.
- **Word times.** Kokoro reports them as it speaks: `synth.py` asks the model for its phoneme durations (25 ms frames) and `kokoroWordTimes` lines its phonemes up with each word's spelling. Another voice, or a recording, is listened to by whisper.cpp; without whisper.cpp its times are estimated from the sound (`estimateWordTimes`) and the report's `sound.notes` says so. Either way the narration's matcher fits the words to the written ones. The times go in `<key>.words.json`, with `timedBy` (`voice`, `listened` or `estimate`).
- **Recordings.** A line with a `take` plays that recording instead, and is listened to the same way. Its word times are keyed by a hash of the file's contents.
- **Licences.** `say:` voices still work, but the render report and the inspector call them drafts, since Apple's licence is for personal use only.
- **When voicing happens.** The render voices any line not yet voiced before its first frame. A line that cannot be voiced is left silent, and the report says why; the render does not stop.
- **For the promo,** Kokoro voiced the line in 4.5 s (2.19 s of speech, 9 words timed). That line is committed in Khumio, so a render does not need Kokoro installed.

**Captions** (`captions.dart`):

- Each line is split into phrases of at most 5 words and 30 letters, broken after a comma or a full stop.
- A phrase shows from 80 ms before its first word until the next phrase starts, or 0.5 s after its last word. It fades over 0.12 s.
- The word being said is lit from its start until the next word starts.
- They are drawn on the frame by `CaptionOnFrame`: the app's body face (Plus Jakarta Sans for Khumio), white on a dark pill, the spoken word in Butter, 150 points above the foot of the frame.
- They are drawn flat, with no camera, so they repeat to the byte.
- The render and the editor both draw them through `FilmStage`'s new `captions` input.

`contact-captions.png` shows frames 27, 36, 50, 62, 75 and 95:

- no caption yet;
- "Share **a** wallet with the";
- "Share a **wallet** with the";
- "Share a wallet with **the**";
- "**people** you live with.";
- "people you live with." (after the last word, so nothing is lit).

## The editor

**The Sound lanes** (`sound_lanes.dart`) sit on the film timeline, which grew from 128 to 186 points to fit them:

- **Music.** Each clip shows its waveform, read in the background with FFmpeg (a peak every 10 ms).
  - A butter line shows its level, with the fade ramps and the dips under the voice drawn in.
  - Drag the clip to move it, an end to trim it, and the small square at either top corner to set that fade.
- **Cues.** Each cue is a marker; a typing cue's clicks show as ticks after it.
  - A suggested cue has a **dashed guide** at the moment it came from, and a dashed line back to that moment once it has been moved off it.
  - Dragging a cue to within 8 points of its moment snaps it on ("Snapped to its action · ⌘ to place freely").
  - A suggestion the film does not hold shows as a hollow marker. Click it to restore it.
- **Voice.** Each line is a bar as long as its take, with its words ticked in it.
  - Before it is voiced, the bar is dimmed, marked ○, and as long as a guess from its words.
  - Drag the bar to move the line.

**The Sound inspector** (`sound_panel.dart`) is editable now:

- **Music:** level, fade in, fade out, where in the file it plays from, and whether it ducks or stays under the voice. Delete.
- **Cue:** where it was suggested from, and how far it sits from that moment; its level. It can be swapped for any built-in or any short file in `app_reels/sound/`. "Back onto it" and Delete.
- **Voice line:** its words, its start, its level and its captions. Who says it: seven Kokoro voices, or `say:Tessa` marked as a draft. "Voice it", and the take's details. Delete.
- **Add:** music (from `app_reels/sound`, `media` or `music`), "+ N suggested cues", a voice line at the playhead, and "Voice every line".
- **Lists:** every sound of the film and of the scene, each row picking its sound.

**How the edits work:**

- Every edit is one undo step, through the controller's new `editSound`.
- The script follows each edit, and a drag is one step.
- `SoundEditor` (`sound_edit.dart`) keeps what is picked, the takes and waveforms it has found, and the preview.

**Hearing it in the editor:**

- After each edit settles (0.7 s), the mix is made again in the background, to `app_reels/out/sound/preview.wav`.
- **Play** then plays it from the playhead through FFmpeg's `ffplay` (no window) while the picture plays; Pause stops it.
- The tour checked that `ffplay` was running during Play (`sounding: true`).
- Two things are not handled:
  - the sound may start a moment after the picture, by however long `ffplay` takes to start;
  - nothing keeps the two locked after that.
- If the mix is not ready yet, the inspector says "mixing the sound for Play …".

**The tour** (`BLAQ_REEL_SOUND_TOUR=<folder>`, `sound_tour.dart`) uses real pointer events and typed words. The 15 pictures are in `tour/`, and what it found is in `sound-tour.json`:

1. Opened the promo.
2. Picked the Sound row in Layers.
3. Added the bed.
4. Dragged its fade-in square 1 s to the right (0.6 s became 1.6 s).
5. Took the 5 suggested cues.
6. Dragged the key clicks off their action (to 4.93 s): the dashed line shows.
7. Dragged them back to within 3 points: they snapped to 4.6 s.
8. Swapped the second whoosh for a chime, then back.
9. Deleted that whoosh: its hollow marker appears.
10. Restored it from the marker.
11. Added a voice line at 1 s and typed its words.
12. Clicked "Voice it": Kokoro, 4.5 s.
13. Moved the playhead onto "wallet": the caption shows, with that word lit.
14. Played: the sound played.
15. Saved: the file read back equals the film edited.

## Problems

1. **Whisper's word times are rough on short words.** It heard "a" from 0.11 s to 0.61 s, which is too long, so "a" stays lit a little long in the caption. The phrases are still right. A recorded take, or ElevenLabs (which reports its own word times), would be tighter.
2. **The decoded sound is 768 samples longer than the film** (1,440,768 against 1,440,000): this is AAC's padding at the end. The mix itself is exact, and the stream's duration reads 30.000 s. The hash covers what a player decodes, padding included, and it repeats.
3. **Preview sync** is loose, as described under the editor: no lock between picture and sound, and the sound may start late by `ffplay`'s start-up time.
4. **Typing clicks are thinned** to at most one every 45 ms (one every third letter in Say it). That is a choice, not quite "each letter". `minKeyGap` in `suggest.dart` changes it.
5. **Khumio's `app_reels/.gitignore` ignored `sound/`.** I un-ignored it and committed the five sounds the promo uses (1.5 MB), plus the promo's one voice line (105 KB), so the promo renders the same on another checkout without Kokoro.
6. **Shared files I touched outside my fenced parts.** Each change is small; listed here for the merges:
   - `controller.dart`: a new fenced "Sound (step 5)" section holding `editSound`.
   - `studio_app.dart`: the film timeline's height, captions passed to the stage, sound on Play and Pause, and the sound tour's switch.
   - `film_stage.dart`: a `captions` input and its layer.
   - `shot_app.dart`: `prepare` and `lay`, `BLAQ_REEL_SOUND=0`, and the report's `sound` section.
   - `film_panels.dart`: the Sound lane line in `build` now calls my `_sound`.
   - `sfx.dart`: the `key` sound and the whoosh's seed.
   - `cli/repeat.dart`: it now compares sound as well as frames.
   - `test/slots_test.dart`: two expected lists of sound names gained `key`.
7. **Step 6's export render ran while I held the render lock.** During my repeat, an export render of `khumio-s6-export` was running at the same time. It did not break the repeat (frames and sound matched), but it slowed every launch to about 9 minutes.
8. **The Kokoro test is gated** (`BLAQ_REEL_VOICE_TEST=1`), because it needs Kokoro set up on the machine (whisper.cpp no longer: Kokoro times its own words). It passes here.

## Files

| Path | What |
| --- | --- |
| `blaq_reel/lib/src/sound/` | `mix.dart`, `plan.dart`, `suggest.dart`, `voice_takes.dart`, `captions.dart`, `caption_view.dart`, `film_sound.dart` |
| `blaq_reel/lib/src/editor/studio/sound_edit.dart`, `sound_lanes.dart`, `sound_panel.dart`, `sound_tour.dart` | The editor's sound |
| `blaq_reel/lib/src/shot/shot_app.dart`, `film_stage.dart` | The render's sound and captions |
| `blaq_reel/lib/cli/repeat.dart` | Compares the decoded sound too |
| `blaq_reel/test/sound_test.dart` | The tests |
| `docs/scene-script.md` | The Sound section, brought up to date |
| Khumio `khumio/app_reels/shots/promo.reel`, `app_reels/sound/`, `app_reels/voice/film/khumio-promo/lines/` | The promo with its sound |
| `docs/step5/` | This report, `khumio-promo.mp4`, `contact-captions.png`, `soundtrack.png`, `repeat.json`, `render/khumio-promo.report.json` (without its per-frame checks), `tour/` |

To run the tour, then check the render (from `khumio/`, render lock held):

```bash
flutter build macos --debug -t app_reels/editor_main.dart
BLAQ_REEL_ROOT=$PWD BLAQ_REEL_SOUND_TOUR=<folder> BLAQ_REEL_WINDOW=1800x1030 \
  build/macos/Build/Products/Debug/khumio.app/Contents/MacOS/khumio
dart run blaq_reel repeat app_reels/shots/promo.reel --runs 3
```

## Commits

- BlaqReel `step5-sound`:
  - `80b78ab` Hear a film: music, suggested cues and Kokoro voice-over mixed to the sample under the frames, with captions on the words
  - `59deb5c` Tidy the sound test's imports
  - `ac788e1` Edit sound in the editor: Music, Cues and Voice lanes, the sound inspector, captions on the frame, and Play with sound
  - `743d35b` Put sound on the promo in a scripted editor run, and give the Sound lanes their room
  - `66d375a` Compare renders' sound in repeat, measure the ducking, and report step 5
  - and the commit that adds this list.
- Khumio `step5-sound`: `71fd464` Give the promo its sound: a music bed that ducks under a Kokoro voice-over line with captions, and the suggested cues.

Nothing is pushed. Khumio's `pubspec_overrides.yaml` stays local.
