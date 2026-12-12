# Speed and troubleshooting

## Speed

The studio keeps a **render worker** running: `render_test.dart` is
compiled once when the studio starts (and again when the app's code
changes), then renders job after job. Renders skip `pub get` while the
packages are up to date.

| Render | About |
| --- | --- |
| the intro or the outro | 3–6 s |
| `check`, a narrated reel | the app's build, then seconds to a minute |
| a draft (`--draft`) | a fraction of the final: half the pixels, half the frames, hardware encode |
| a 30-second narrated reel, `--quick`, wide | about a minute |
| a full 1080p final | longer: motion blur draws extra frames |
| a 4K final | about four times the 1080p one |
| a 4-second hero clip, 128 samples | 40–90 s (Apple M4) |

Some looks draw more: against Clean Studio, Macro Dark and UI Tunnel take
about 2.8 times as long a frame, Orbit Rings 2, Neon Tech 1.7.

## Things to know

- **A lifted widget is a copy drawn outside its screen**, through the host's
  wrap. Inherited widgets between the screen and it (a currency scope, say)
  are not there; a row with an InkWell needs the wrap to supply `Material`.
- **Lifts are found once**, after the scene's opening scroll and typing.
- **Native views don't draw in tests** (camera previews, maps, web views,
  video players). Stage a still in their place, or record a device clip.
- **Real I/O never finishes inside a widget test's fake clock.** Anything
  touching disk or a process in a scene goes through `tester.runAsync`.
- **The editor sketches; the renderer decides.** The editor works from flat
  shots of the screens. Use **Render** for the real thing whenever the
  app's own behaviour matters.
- **Write the script for the ear.** Numbers and money are words in `say`
  ("eight forty-two"); typed text is as the app writes it (`R842`).
- **A take is tied to its words.** Change a word and the reel falls back to
  the estimate until it is voiced again; change an action and nothing needs
  voicing.
- **Pure product.** Reels show the app: screens, type, shapes and light. No
  people, actors or characters.
- **A part from an older catalogue** may no longer exist on its screen; the
  editor flags it.

## Troubleshooting

| Problem | Fix |
| --- | --- |
| `doctor` says FFmpeg is missing or lacks libx264 | `brew install ffmpeg`, and set `ffmpeg:` in reel.yaml to its path (the Mac app uses that path too) |
| `doctor` shows Xcode with ○ | Nothing to do: films render without Xcode. It is only for the Mac editor and `--lane app` |
| A screen draws as an error box in a film, and the launch's log says `MissingPluginException` or `Failed assertion` | Films render headless by default: a debug build with no plugins' native side. For a plugin's call, `dart run blaq_reel fakes` writes stand-ins for the common plugins into `app_reels/fakes.dart` (the host calls `reelFakes()` in `prepare`); for any other, stage the screen without the plugin in the host, or render with `--lane app` (needs Xcode) |
| A render ends with a `memory:` line, or one render is far slower than the last | The Mac ran short of memory and began swapping; the line says when and how much slower the frames after it drew. Quit programs that hold a lot of memory (other dev servers, simulators, browser tabs) and render again: that speed is this Mac's own. |
| `render --lane browser` ends with `warning: the page's canvas did not match the frame read back at …` | The frames it names were read back and are right; the frames between the checks were taken from the canvas and may miss a part. Render again with `BLAQ_REEL_CAPTURE=readback` (each frame read back, slower) and report the warning with the GPU line from the log. |
| `render --lane browser` stops with `This app does not compile for the web yet: the film reaches dart:ffi…` | Something the film imports needs a library a browser does not have (a native database, say). The message names the line of your app where the chain leaves for it: give that import a web side with a conditional import, then run `dart run blaq_reel web-check` until it says the app compiles; or render with `--lane headless`. |
| `--format does nothing for a .reel` | A film's shapes are its `export` block's `format` lines: `dart run blaq_reel export <film.reel>` |
| A render hangs with no error | Something awaits real I/O inside the fake clock: wrap it in `tester.runAsync` |
| A screen draws blank or throws | The host's wrap is missing a provider, theme or demo data that screen needs; the full error is in `app_reels/out/last.log` |
| The studio's Screens are empty | Nothing is staged yet: **Screens → Add from the app**. With no `app_reels/kit.dart` at all, run `init` again (it keeps your files) or pass a kit to `blaqReelMain` |
| A part lands in the wrong place, or twice | Check the editor's ⚠ warnings; refresh the catalogue (Screens) after the app changes |
| AI buttons or `draft` fail | Install Claude Code and sign in; the studio runs `claude -p` in the app's folder |
| "Kokoro is not set up" | `dart run blaq_reel voice setup` |
| "Listening needs whisper.cpp" | `brew install whisper.cpp` (or build it into `~/.blaqreel/bin`: INSTALL.md §10), then `voice setup --whisper` |
| A tap lands on the wrong word | Open `app_reels/voice/<reel>/timing.json`: compare `heard` with the script; add misheard names to `voice.names`, then `voice` again |
| "OPENAI_API_KEY is not set" | Export it in the shell that runs BlaqReel (the studio inherits its environment) |
| A hero clip or device clip "cannot play" | Run the command the message names (`hero render …`, `clip record …`) |
| No `.chapters.txt` | YouTube needs three chapters, each at least 10 s; the render says which rule failed |
| No WebP loop | `brew install webp` (Homebrew's FFmpeg has no libwebp) |
| A preview looks out of date | The studio re-renders on save; press R, or restart it after changing BlaqReel itself |
