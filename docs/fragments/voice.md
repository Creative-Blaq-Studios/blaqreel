# Voice workstream: documentation fragment

For the integration step to merge into `reference.md` (The command line, The
spec, Output), `README.md` (The command line, Reels as data), `SKILL.md` (the
narration workflow), `INSTALL.md` (optional tools) and the changelog.

## Changelog entry

- **Narration voice and timing.** `dart run blaq_reel voice <reel>` voices a
  narrated reel's script with a free local voice (Kokoro), ElevenLabs or the
  macOS voices (drafts only), joins the lines with their holds into
  `app_reels/voice/<reel>/take.wav` and finds when every word is spoken
  (`timing.json`). `voice setup` installs the free tools once per machine,
  `align` times a recording you bring, `script` writes the voice script, the
  text for a voice tool and an estimated timing, and `doctor` reports what is
  ready. The old `voice --text/--script` placeholder keeps working.

## Commands

All run from the app's folder: `dart run blaq_reel <command>`. `<reel>` is the
name of a narrated spec, `app_reels/specs/<reel>.json` (a spec with `lines`).

| Command | What it does |
| --- | --- |
| `script <reel> [--pace N] [--tags]` | Writes `voice-script.txt` (for a person or a voice model: target times, the screen, anchors in capitals, pauses), `tts.txt` (one block to paste into a voice tool) and an estimated `timing.json`. `--pace` is words a minute (default: the spec's `voice.pace`, else 150). `--tags` writes pauses as `[short pause]` (ElevenLabs v3) instead of `<break>` (v2). It never replaces a `timing.json` that was heard for these words: only an estimate, or a timing for other words. A spec with `"timing": "read"` gets reading times. |
| `voice <reel> [options]` | Voices the script and times it (below). |
| `voice setup` | Installs the free local tools, once per machine (below). Safe to run again. |
| `voice --text "…" --out line.m4a`, `voice --script lines.yaml` | The older placeholder: one line, or a YAML map of `name: line`, through the macOS voices to `.m4a`. Options `--voice` (default `Tessa`) and `--rate` (default `172`) as before. |
| `align <reel> [--audio file]` | Listens to a recording and times the script in it. `--audio` is relative to the app's folder; without it the spec's `voice.audio`, else the take already in `app_reels/voice/<reel>/`. |
| `doctor` | Also lists, under "Narration (optional)": whisper.cpp, its model, Python, the Kokoro environment, and whether `ELEVENLABS_API_KEY` is set (never its value). Missing narration tools never make `doctor` fail. |

`voice <reel>` options:

| Option | |
| --- | --- |
| `--provider kokoro\|elevenlabs\|say\|file` | Who reads. Default: the spec's `voice.provider`, else `kokoro` (or `file` when the spec has `voice.audio`). `file` is the same as `align`. |
| `--voice <name>` | The provider's voice: `af_heart` (Kokoro, the default), a voice id (ElevenLabs), `Tessa` (say). |
| `--speed <n>` | 1 is the provider's own pace. Kokoro 0.5 to 2; ElevenLabs 0.7 to 1.2; say moves in coarse steps. |
| `--line N` | Voice line N again (counted from 1, as the log numbers them) even if it is cached, and rebuild the take. The others come from the cache. |
| `--audio <file>` | With `--provider file`: the recording. |

Options given on the command line replace the spec's `voice` values. Naming a
provider other than the spec's leaves the spec's `voice` and `speed` behind
(they were chosen for the first provider).

## Spec keys (the `voice` map)

`provider`, `voice`, `speed`, `pace`, `tone`, `audio`, `gain` are as in
`docs/narration.md`. What the voice workstream reads and adds:

| Key | |
| --- | --- |
| `provider` | `kokoro` (default), `elevenlabs`, `say` (drafts only), `file` |
| `voice` | the provider's voice (above) |
| `speed` | the provider's speed (above) |
| `pace` | words a minute, for the voice script's target times. **For Kokoro with no `speed`, the speed is `pace / 200`**, so `"pace": 150` reads at 0.75 and the take comes out about as long as the estimate (Kokoro at speed 1 reads about 200 words a minute, brisk for a walkthrough). Other providers ignore it when voicing. |
| `audio` | a recording to time (`timing: "audio"`); makes the provider `file` |
| `names` | **new.** A list of names and brands the script says (`["Khumio", "Checkers"]`). They prompt the listening model so it spells them right; it hears "Checkers" as "Chequers" and "Khumio" as "Cumeo" otherwise. The app's name (from `pubspec.yaml`) is always included. Only names: the model skips text it is given as if already said. |

## Files

```
app_reels/voice/<reel>/
  take.wav            the voice, holds included: mono, 16-bit PCM
  timing.json         every word's time (Timing in model.dart)
  lines/<hash>.wav    one voiced line, trimmed
  lines/<hash>.json   what it is (text, provider, voice, speed), and for ElevenLabs its word times
  voice-script.txt    from `script`
  tts.txt             from `script`
```

- **The take** is 24 kHz for a voiced script (Kokoro's own rate), 48 kHz for a
  recording brought to `align` (the original is converted, not moved). Its
  loudest sample is at -1 dB. It is `0.35 s` of silence, then each line followed
  by `0.18 s` plus the line's `hold`.
- **Cache key** of a line: a hash of its words (no brackets), provider, voice
  (for ElevenLabs, voice and model) and speed. Changing the bracketing or an
  action does not voice a line again; changing a word does. The folder can be
  deleted at any time.
- Each line is trimmed of the silence its engine leaves (10 ms stay before the
  first sound, 100 ms after the last) so `hold` means what it says.
- `timing.json`: `source` is `kokoro:<voice>`, `elevenlabs:<voice>`,
  `say:<voice>` or `file:<name>`; `audio` is `app_reels/voice/<reel>/take.wav`;
  `length` is the take's length; `matched` of `total` words were found in what
  was heard, the rest are spread between their neighbours inside their own
  line; `heard` is what the listening model wrote.

## How the times are found

1. **ElevenLabs** reports when each character is spoken; the characters are
   grouped into words. No listening pass.
2. **Kokoro and say**: the finished take is listened to with whisper.cpp at
   16 kHz, English, with the names as a prompt and token times from dynamic
   time warping (`-dtw base.en`, which needs `-nfa`; the default token times
   can be a third of a second out).
3. The times are fitted to the sound: each word starts at the sharpest rise in
   loudness just before the model's time and ends where the sound dies away.
   Without this the model's times run about a tenth of a second behind the
   first consonant.
4. Numbers heard as digits ("760") are written out ("seven hundred and
   sixty") so they match the script's words.
5. The script is matched to the heard words one line at a time (the take's
   line boundaries are known), with `alignToHeard`. A misheard word is spread
   across its own line only.

Recordings (`align`) go through steps 2 to 4, then a whole-script match, as
their line boundaries are not known.

Checked on a 7-line, 67-word script, Kokoro `af_heart`: 63 to 67 of 67 words
matched; the whole-take and the one-line-at-a-time paths agreed on word starts
to within 0.02 s on average.

## Setting up: `voice setup`

Idempotent; it prints what it did and does only what is missing.

1. Finds Python 3.10 to 3.13 (`python3`, else `python3.13` to `python3.10`).
   Python 3.14 is not supported by kokoro-onnx yet.
2. Creates `~/.blaqreel/kokoro/venv` and installs `kokoro-onnx==0.5.0`,
   `soundfile==0.14.0`, `phonemizer-fork==3.3.2`, `espeakng-loader==0.2.4`.
   (`kokoro-onnx` 0.6 asks for `phonemizer` 3.4 instead of the fork; that also
   worked, but installing both side by side overlaps their files, so the pinned
   set keeps to one.)
3. Writes the synthesis script `~/.blaqreel/kokoro/synth.py`.
4. Copies espeak-ng's data to `~/.blaqreel/kokoro/esd`: espeak-ng ignores a data
   path over 160 characters and silently uses its built-in one, and the
   phonemizer resolves symbolic links, so it is a short real directory.
5. Downloads `kokoro-v1.0.int8.onnx` (about 90 MB) and `voices-v1.0.bin` (about
   28 MB) from the `thewh1teagle/kokoro-onnx` release `model-files-v1.0`, and
   `ggml-base.en.bin` (about 150 MB) to `~/.blaqreel/models/`.
6. Voices a test word through Kokoro.
7. Checks `whisper-cli` is installed. BlaqReel does not install it:
   `brew install whisper-cpp`. If it is missing, setup finishes the rest and
   then reports it as an error.

Where things are looked for, in order:

- `whisper-cli`: `WHISPER_CLI` (a path or a name), `~/.blaqreel/bin`, the
  `PATH`, then `/opt/homebrew/bin` and `/usr/local/bin`. A build from source
  works: put the binary in `~/.blaqreel/bin`.
- `BLAQREEL_HOME` moves `~/.blaqreel` elsewhere (keep it short: see step 4).
- `ELEVENLABS_API_KEY` (required for ElevenLabs) and `ELEVENLABS_MODEL`
  (default `eleven_multilingual_v2`) come from the environment only.

## Providers: what to know

| Provider | Cost and licence |
| --- | --- |
| **Kokoro** | Free, runs on the machine, Apache-2.0: reels made with it can be published. 54 voices; British ones start with `b` (`bf_emma`) and are phonemised as British English. |
| **ElevenLabs** | Needs `ELEVENLABS_API_KEY`; characters are billed to the account. **The free plan does not allow commercial use**; a paid plan does. `voice` is a voice id; the default is the premade "Rachel" (`21m00Tcm4TlvDq8ikWAM`), so name your own for a real reel. The key is read from the environment and sent only to `api.elevenlabs.io` as a header; it is never written to a file, a log or an error message. |
| **say** (macOS) | Apple's licence limits system voices to personal, non-commercial use, so these are **drafts only**: the command prints that, and the timing's source (`say:Tessa`) keeps saying it. Voice the final with Kokoro or a licensed voice. |
| **file** | A recording you bring (a person, a client's voice-over): `align`. |

## Errors worth knowing

- "Kokoro is not set up (missing …)": run `voice setup`.
- "Listening needs whisper.cpp …": `brew install whisper-cpp`, then `voice setup`
  for the model.
- A low `matched` count (the log shows "N of M words matched"): open
  `timing.json` and compare `heard` with the script. Add the names it
  misspelled to `voice.names`; if it skipped a sentence, voice again.
- ElevenLabs: 401 is a bad key, 404 a voice id the account does not have, 429 a
  rate limit (lines already voiced are kept, so run it again).
