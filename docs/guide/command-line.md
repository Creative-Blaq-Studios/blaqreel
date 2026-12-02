# The command line

Run from the app's folder: `dart run blaq_reel <command>`. `<reel>` is a
spec's name (or a Dart reel's); a variant is named with dots (`say-it.fr`,
`say-it.hook2`). `<film.reel>` is a scene script's path; the app and its
build are found from it. `--help` groups the commands: setting up,
films, sound and voice, the older JSON reels.

| Command | What it does |
| --- | --- |
| `init` | Write `app_reels/` and, on a Mac or Linux, the film package and the starter film (`--no-mac` skips them, `--no-pub` skips their `pub get`). `--force` overwrites. Prints where the app's tests already draw its screens with fakes: what the host is written from. |
| `screens [--kit] [<word> …]` | The app's screens, read from its code: with no words, each with its constructor; with words, each matching screen's providers (with their types and where the app's tests already override them), the words on it, its parts (the app's own cards, tiles, rows, charts and buttons a film can lift or show alone, in order, counted), the dialogs it can open, and the constructors of its data types. It names the override lists the app's tests share and which reads they fake. `--kit` takes each word as a kit id and drafts the kit's `screens:` map, with only the providers still to fake. One read for writing the host and the kit. |
| `build` | Make the build a film renders in when it is missing or stale, and nothing else: start it in the background after `init`, so later builds are incremental. The headless build by default; `--lane app` (or `--mode`) makes the Mac app, `--lane browser` the web build. The same build options as `render`. |
| `brief` | Print and check `app_reels/brief.md`, the answers the agent asks for before a film (exit 1 when missing or wrong); `--features` lists the app's screens by area, named in plain words with a line each, from its source (nothing is built); `--json`. |
| `setup` | Run first, before anything installs: this machine, how a film draws here (on the GPU or the CPU, and roughly how long a frame and a 30-second film take), only what is missing with its download and disk size and install command, the totals and the wait (from a short speed check; `--offline` skips it). It asks once and installs with the machine's package manager on a yes; `--yes` skips the question (for an agent that asked), `--json` gives the plan. |
| `doctor` | Check what a film needs (macOS, a Metal GPU, the command line tools; on Linux, how it renders there and a font; Flutter and its headless runner, FFmpeg), `app_reels/` and the film package in `app_reels/editor/`, what only the Mac app is built with (Xcode: optional, ○ when missing), and the optional tools: narration (whisper.cpp, its models, Python, Kokoro, whether each API key is set; not needed when the brief has no voice-over, Python and Kokoro required when it has one), loops, Chrome, Maestro and the simulators. ✓ there, ✗ required and missing (exit 1), ○ optional or made later. `--json`. |
| `list` | The reels, their scenes and lengths. |
| `render <reel>` | Render to MP4 and print where each video and what sits beside it went. `-f vertical,wide` or `-f all`, `--fps`, `--no-audio`, `--open`, `--reveal` (show it in Finder), `--quick`, `--half`, `--draft`, `--jobs N`, `--4k`, `--loudness <LUFS\|social>`, `--[no-]chapters`, `--[no-]thumbnail`, `--loop <FROM-TO\|off>`, `--loop-width` (800), `--loop-fps` (20), `--lang <fr\|fr,pt\|all>`, `--hooks`. |
| `stills <reel> --at 1,3.5` | PNG stills at those seconds. `-f`, `--fps`, `--open`, `--lang`, `--hooks`. |
| `render <film.reel>` | A scene script (the Mac editor's `.reel`) rendered without opening the editor: the app's build is found (in `app_reels/editor/`, the package `init` makes, else the app's own `build/`), or built there when missing or older than its sources. The build is one of three lanes (`--lane headless\|app\|browser`; default `$BLAQ_REEL_LANE`, else `lane:` in `app_reels/reel.yaml`, else headless): **headless**, the app's Dart and assets started in Flutter's own runner on the Mac's GPU, with no Xcode build and no window; **app**, the app's Mac build, made with Xcode (`--mode debug\|profile` picks which, and given alone means this lane); or **browser**, the app's web build opened in headless Chrome, which draws on the GPU where Chrome reaches one (off a Mac the headless lane draws on the CPU): a film and its draft only, for an app that compiles for the web, with Chrome installed; not yet tried on Windows. `--app` launches a build as it is, `--no-build` uses the one that is there; a build that does nothing for `--build-stall` seconds, 300, is stopped and made once more; on a Mac other programs keep busy a final render stops first and says what they are, unless `--busy go`; a `--draft` only notes it), launched (the Mac app's window out of sight; `--visible` shows it), under the machine's render lock (`--lock <dir>\|none`; default `$BLAQ_REEL_RENDER_LOCK`, else the folder named in `~/.blaqreel/render-lock`, else `~/.blaqreel/rendering`) and a watchdog (`--start-timeout`, default 120 s to the first frame, one more launch if missed; `--stall-timeout`, default 180 s without progress). Writes `app_reels/out/render/<film>/<film>.mp4` with the film's sound (`--out` elsewhere) and prints its path, frames, length, time taken and speed. While it runs, a progress line (the stage, frames done, the share, frames a second, the time left) stays up to date, also kept in `progress.json` beside the MP4. `--no-audio`, `--open`, `--reveal`. `--stills` draws the film's stills sheet first in the same launch (the moments `stills --also actions` draws, into `app_reels/out/stills/<film>/`), ready about 20 s in while the film renders on, and with `--draft` draws the sheet and then the draft. Every render or draft that finishes writes the film's review page again (`review` below); a film with a storyboard page gets it written again too. A film keeps its frames between renders, in segments cut where scenes start and end, so the next render draws only the scenes that changed (`BLAQ_REEL_SEGMENTS=0` draws them all). `--cancel` stops this film's render that is running now (its app and the lock with it). `--draft` makes a quick look instead, for the person's notes on the review page: the whole film at half size, 15 frames a second, no motion blur, into `app_reels/out/drafts/<film>/` (about 30 s for a 60-second film). The JSON reels' other options do nothing for a `.reel` and it says so for each: other shapes come from `export`. |
| `review <film.reel>` | The page the person watches the film on, and the script's check, in a moment (nothing built or launched). Writes `app_reels/out/review/<film>.html`: the newest draft or render newer than the script (else the command that draws a draft) over one timeline of the sound's waveform, the scenes as named bands and a pin for each note; scrub, step a frame or a second, play at ½× or ¼×, mute (M) or set the volume, watch full screen (F), hover for the time, scene and that frame. The film plays on a stage of a shape picked over it (16:9 on a wide screen, where any film plays whole; 9:16, 4:5, 1:1; an export in that shape plays when there is one). A note is pinned to the moment the film is paused at, to a spot or a box on the frame (C), or to a stretch between a green and a red handle (R); a box takes notes about the whole film, each added with Enter; notes are kept in the browser a list for each render, the last render's shown beside the new. **Copy notes** gives the agent every note, numbered, with its time or stretch, its scene and its place on the frame; `--notes <file>` (or `-`) draws each one's moment from the render the page plays, its spot or box marked, into `app_reels/out/review/<film>-notes/`, instead of writing the page. The check prints, for the agent (never on the page), what would not work as written (typing with no field to land in, a scroll past the top, words over the phone or off the frame, the phone out of the frame, in each shape) and the film's shape: one line of numbers (beats and their length, words or parts alone, a phone as the subject, words over a phone, how many changes carry, whole-frame joins, how far apart the grounds' colours are), then what to fix against the brief's pace and style: no plan remarks (`// Idea:`, `// Act`), beats too long on average, a phone the subject 75 % of the film or words over one 55 %, under 60 % of changes carrying, a phone holding still over 1.5 s, a moving ground under 15 L* apart. It exits 1 until they are fixed. The page shows the plan's idea, first moment and thread above the film, and its acts as bands on the timeline. `render` writes the page again whenever a render or draft finishes. `--serve` shows it on an iPad or a phone: it serves `app_reels/` (only that, read-only, with the byte ranges Safari needs to play the draft) to every network the Mac is on, prints a link for each (the Mac's Tailscale name first), and runs until stopped; `--port` sets the port (4457). `--open`, `--out`, `--notes`. |
| `storyboard <film.reel>` | Optional: a plan on paper before anything is built, when a person asks for one. The film's plan as one page that plays, from its script alone in a moment (nothing built or launched): a player for the whole film and a panel a shot that plays when clicked (the camera, the phones, the words, the app's actions on the screens, the joins, the voice as captions), each saying what the app does, the camera, the words, the voice, the sounds and the join; a switch for each shape of its `export`; a note on every panel and a button to copy them all. Until the app's real frames are drawn the screens are placeholders (or the agent's sketches in `app_reels/screens.json`, when there are any); once the film has a draft (`render --draft`) and a stills sheet newer than its script, the player plays the draft and each panel shows its nearest still. A check prints, for the agent (never on the page), what would not work as written (an action on a widget the screen does not have, typing with no field to land in, a scroll past the top, words over the phone or off the frame, in each shape) and exits 1 until it is fixed. Writes `app_reels/out/board/<film>.html`. `--open`, `--out`. |
| `stills <film.reel>` | Stills of a scene script: `--at 2s,4.5,45f`, `--every 1s`, or by default four a scene and the middle of each join. Only the frames it takes are drawn (each scene replayed from its first frame). Writes the PNGs, `contact.png` (every still in a labelled grid: one picture to judge the film by) and `stills.json` to `app_reels/out/stills/<film>/` (`--at` to `<film>/at/`, leaving the sheet whole; `--also <moments>` adds moments to the default sheet in the same run, `--also actions` each of the app's actions at its best moment). `--changed` keeps the stills of the last sheet whose scene, joins and film level are unchanged and draws only the rest; a still whose words (a `text` or `title`) run onto a phone's screen gets a warning under it (`wordsOverScreen` in `stills.json`); the render app stays up out of sight for `--warm` minutes (10; `off` for none) so the next call skips its start. The same build, lock, watchdog and window options as `render`; the build is a profile one unless `--mode` says otherwise. |
| `repeat <film.reel>` | Render it in several fresh launches (`--runs`, default 6) and exit 1 if any frame or the sound differs. Makes the build first when it is stale. `--job <id>` for one export file, `--lane`, `--mode`, `--app`, `--no-build`, `--out`, `--preset`, `--lock <dir>\|machine`, `--start-timeout`, `--stall-timeout`, `--visible`. |
| `export <film.reel>` | Make every file the film's `export` block lists, one launch each, checked with ffprobe. Makes the build first when it is stale. `--list`, `--only`, `--out`, `--lane`, `--mode`, `--app`, `--no-build`, `--lock`, `--start-timeout`, `--stall-timeout`, `--visible`. |
| `edit <film.reel>` | Open the Mac editor on that film, building the Mac app first when it is missing or stale (the editor has a window, so it is always the Mac app, made with Xcode). A film not there yet starts as the starter. `--wait` stays attached; `--mode`, `--app`, `--no-build`. |
| `check <reel>` | Stills at every action's word, the first and last frames, and what the engine finds wrong in them (a tap that misses, a press that changes nothing, a focus off screen, the app on its splash), in `out/check/<reel>-<format>/` with an `index.html`. Exits 1 on a problem. `-f`, `--fps`, `--open`. See *Iterate fast*. |
| `studio [<reel>]` | [The studio](studio.md). `-f`, `--port`, `--[no-]watch`, `--[no-]open`, `--old-editor`. |
| `draft <reel> "<brief>"` | Draft a narrated reel with Claude Code. `--brief`, `--arc walkthrough\|explainer`, `--length` (30), `--pace` (150), `--tone`, `--format`, `--from <reel>` (revise), `--force`, `--hooks <N>`. |
| `script <reel>` | Write the voice script, the TTS text and an estimated timing. `--pace`, `--tags` (ElevenLabs v3 pauses), `--lang`. |
| `voice <reel>` | Voice a narrated reel and time every word. `--provider kokoro\|openai\|azure\|elevenlabs\|say\|file`, `--voice`, `--model` (OpenAI), `--speed`, `--line <N>`, `--audio` (with `file`), `--lang`, `--hooks`. |
| `voice setup` | Install the free local tools once per machine: Kokoro and the listening models in `~/.blaqreel`. |
| `voice --text "…" --out line.m4a` | The placeholder voice-over for promos, with the macOS voices: `--text` and `--out`, or `--script lines.yaml`; `--voice`, `--rate` (172). |
| `align <reel>` | Listen to a recording and time the script in it. `--audio <file>`, `--lang`. |
| `translate <reel> --to fr,de,pt` | Translate a narrated reel with Claude Code into `<reel>.<lang>.json` files. `--force` translates again. |
| `beats <track or reel>` | Find a track's tempo, beats and bars and keep them. `--force`, `--json`. |
| `map <reel>` | Every screen in a reel with each part that could be featured, numbered, on a page. `-f`, `--fps`, `--open`. |
| `looks <reel> --at 4.2` | That moment on every Glass Layers ground, side by side. `--looks` picks some; `--narrated` compares a narrated reel's looks instead, and with no reel lists them (`--json`). `-f`, `--fps`, `--open`. |
| `storyboard <reel>` | A rendered frame per scene of a JSON reel with its timing, words and sounds, and room for notes. `-f`, `--fps`, `--open`. (A `.reel` gets its page from its script: `storyboard <film.reel>`.) |
| `inventory` | The app's screens, sheets and dialogs worth showing, found with Claude Code, into `app_reels/inventory.json`. `--find "the settings sheet"` looks for one. |
| `hero new <name>` | Start a 3D hero scene from a mood. `--mood studio\|orbit\|desk\|macro`, `--force`. |
| `hero render <name>` | Render it in headless Chrome to frames and an MP4. `--draft`, `-f`, `--spp`, `--frames 0,60,119`, `--catalogue <dir>`, `--out <dir>`, `--open`. |
| `hero list` | The hero scenes and whether each is rendered. `-f`. |
| `clip new <name> --from <reel> --line <n>` | Start a device clip's Maestro flow from a line of the script. `--app-id`, `--force`. |
| `clip record <name>` | Record it on a simulator or emulator. `-d ios\|android`, `--app <build or id>`, `--on <simulator>`, `--by-hand`, `--force`, `--keep-raw`, `--open`. |
| `clip import <video>` | Make a clip of a video recorded by hand. `--no-trim`. |
| `clip list` | The device clips and whether each is recorded. |
| `sfx` | Write the built-in sounds; `--pad 30` also writes a 30-second placeholder pad. |
| `media frames <video>` | Turn a clip into frames a reel can play, in `app_reels/media/<name>/`: `--name`, `--fps`, `--width`. |
| `media cutout <photo>` | Cut a hand, person or object out of a photo into a transparent PNG in `app_reels/media/`: `--name`, `--subject person\|object`, `--region` (keep only this polygon), `--[no-]solid`, `--fade rb` (soften cut-off edges), `--drop-dark`, `--tip left` (find the fingertip for a hand), `--credit`. Uses Apple's Vision on macOS, `rembg` elsewhere. |
| `lsp` | The scene script's language server, on stdin and stdout: problems, autocomplete, hover help and quick fixes for the Mac editor's `.reel` scene files, in any editor that speaks the Language Server Protocol (`editors/vscode/` sets up VS Code). `--check <file.reel> …` prints the problems instead (with any `phone` whose screen `kit.dart` does not stage) and exits 1 on an error. The format is in [`docs/scene-script.md`](../scene-script.md). |
| `clean` | Clear out `app_reels/out/`: scratch previews, stills, pages, thumbnails, stray files. `--finals` also removes older finished videos with their captions, posters and loops, keeping the newest (`--keep 3` keeps three); `--dry-run` lists what would go. |
| `remove` | Take BlaqReel back out of the app: `app_reels/`, the `blaq_reel` dependency and its overrides, BlaqReel's `.gitignore` lines, the render app still running; then `flutter pub get`. Lists it all and asks first. `--dry-run`, `--yes`, `--keep-films` (keeps the brief, scripts, sketches, copy and music), `--no-pub`. `~/.blaqreel` stays. |

## Output

Everything goes to `app_reels/out/` (git-ignored):

| File | |
| --- | --- |
| `<reel>.mp4` | the final, in reel.yaml's format |
| `<reel>-<format>.mp4` | finals in the other formats; `-4k` for a 4K render, `.fr` for a language, `-hook1` for a hook |
| `<video>.srt`, `.vtt`, `.chapters.txt`, `.jpg` | captions, chapters, the poster image |
| `<video>-loop.webp`, `.gif`, `.mp4` | the silent loop |
| `stills/` | stills |
| `review/<film>.html` | a scene script's review page: its newest draft or film, and the notes on it |
| `board/<film>.html` | a scene script's storyboard, when asked for |
| `beats/`, `hero/`, `clips/` | a track's beats, hero clips' frames, device clips |
| `studio/` | previews, the catalogue of screens and logos, the render worker's jobs |
| `last.log` | the last render's full log |

A narrated reel's voice lives in `app_reels/voice/<reel>/` (`take.wav`,
`timing.json`, the voice script and the cached lines).

A new render of the same reel and format replaces the old file; `clean`
clears out the rest. Finals are 1080p H.264 with motion blur and a little
grain against banding; previews are full size at a quicker encode. Sound is
mixed to -16 LUFS (-14 for social).

## Length, pace and sound

For promos:

- **Length.** Say how long the video should be. Every beat stays; the beats
  play faster or slower to fit. The intro and the end card keep exactly the
  seconds they are given, so a 30-second reel with a 2-second intro and a
  4-second end card gives the beats the other 24. Music and voice-over keep
  their speed; sound effects move with their moments.
- **The intro and outro** are timed to the second, and the logos play their
  own animation from when they appear.
- **Sound.** Music & effects, Effects only, or Silent (no audio track).
  Effects are made by FFmpeg: taps, ticks, pops, whooshes, a chime, a rise.
  The music is a synthesized pad until `music:` in reel.yaml points at a
  track. `"beatSync": true` puts the scene changes on its beats.

A narrated reel's length is its voice; see [Sound](narrated.md#sound).
