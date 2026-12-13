# Changelog

## Unreleased (render-3d)

### A film drawn in a browser, on the GPU

- **`render --lane browser`.** Off a Mac, Flutter's own runner draws on
  the CPU, so a film there takes minutes. The new lane builds the film
  package for the web and draws the film in headless Chrome, on the GPU
  wherever Chrome reaches one, with the same film stage stepping the same
  frames. On an Apple M4 (Chrome on its Metal GPU) Khumio's 996-frame
  film drew at 55 ms a frame, 68 s for the whole command with its sound,
  and its draft in 25 s; the CPU on Linux took 765 s for the same frames.
  0.984 SSIM against the headless lane's film. A film, its draft and its
  stills: `export`, `repeat`, motion blur and the warm-up pass stay in
  the headless lane. Run on a Mac's GPU, and on Linux in a container
  with no graphics card (Chromium's software renderer: the runner's pace
  there, 0.988 SSIM against the runner's draft); not yet on Windows, or
  on Linux with a graphics card.
- **A hidden phone is no longer drawn.** Each phone in a scene has a 3D
  view the size of the frame; a `hidden` phone's (there for its parts to
  converge from) still rendered and laid a whole frame of nothing over the
  picture. Khumio's launch film, three hidden phones in one scene, drew in
  23 s against 32 s in the browser lane, every frame the same. In every
  lane.
- **The canvas is checked every five seconds of film**, not every two:
  each check reads a whole frame back (about 45 ms), and it mends only
  the frame it checks, so it is a canary; six checks in a 30 s film
  still find a part missing from the canvas. 0.4 s off Khumio's film.
- **The sound host is built once.** Whether it needed building again was
  judged by its kernel's date against BlaqReel's files, but Flutter leaves
  the kernel untouched when nothing it is made from changed: once any
  BlaqReel file was newer (the 3D stage, the page), every render after
  built it again, a minute or more each time. It is now judged against
  the time of its last build, and only by the files the build read (its
  depfile); Flutter's own files are left to the version check.
- **Two stalls out of every browser frame.** Profiling the page showed
  most of a frame was spent waiting, not drawing. The GPU pacing every
  lane uses (a one-pixel picture read back) stalled the page until the
  GPU had finished and made the browser's engine resize its offscreen
  surface to one pixel and back; a frame there already waits to be on the
  canvas, so the page no longer paces. And a moving ground (silk, mesh)
  was drawn into an image and drawn up, which in a browser means drawing
  offscreen, reading it back and sending it up again; there it is now
  drawn straight onto the canvas, worked out at every pixel (52 to 61 dB
  against the old frames, no difference to see). Khumio's launch film
  drew in 17 s against 24 s, alternating runs of each.
- **A lighter 3D phone.** The phone's shadow map is 1024 pixels a side,
  not 2048 (the shadow is soft, and draws the same), and the 3D stage
  draws no contact shadows (they shade where surfaces nearly touch; the
  phone stands well clear of its floor). Each was a tenth of a browser
  frame's GPU time; a whole film is 59 dB from its frames before, with no
  difference to see. Khumio's launch film drew in about 14.5 s against
  17 s under the same load. In every lane.
- **More room for the browser engine's GPU textures.** A frame draws many
  layers offscreen at its full size (an opacity, a blur, a tilted layer),
  8 MB each at 1080×1920, and the browser engine kept 256 MB of them,
  Skia's default: it let textures go and made them again every frame
  (5.0 made a frame on Khumio's launch film). The page now lets it keep
  up to 1 GB (3.1 made a frame; the rest are pictures new each frame).
  Every frame is the same (SSIM 1.0000); the film drew in 14.0 s against
  15.3 s, faster in each of seven pairs of alternating renders.
- **A launcher that starts the command line in 0.2 s.** With BlaqReel as
  a path dependency (as INSTALL sets it up), `dart run blaq_reel`
  compiles it again on every call and writes the 9 MB result to disk:
  1.7 to 2.6 s before a command does anything on an external disk, more
  when the machine swaps. `init` now writes `app_reels/blaq_reel` (and
  `blaq_reel.cmd` for Windows), which runs what `dart run` compiled last
  time, straight, while nothing it is made from has changed: 0.16 s for
  `--help` against 1.65 to 2.55 s. When BlaqReel's files, a pubspec, the
  lock, the package config or the Dart version have changed, the program
  says so before doing anything and the launcher hands over to `dart run`,
  which compiles it again. The skill uses it for every command after
  `init`. The Windows one is not yet tried on Windows.
- **A BlaqReel update rebuilds only what it changed.** The headless and
  web builds were made again whenever any file of a BlaqReel taken by
  path was newer than them, its command line included, which neither
  reads: 40 to 150 s for nothing after most updates. Each build (and the
  browser lane's sound host) now keeps the list of files it read, from
  Flutter's own depfiles, by package, with a hash of each, and is made
  again only when one of them holds something new, a package is added or
  taken away, or Flutter changes. A change to the command line, the Mac
  editor's code, or a file saved again unchanged (a branch switched and
  back) leaves the build as it is; on Khumio an edit to the command line
  went from a 29 s web build to none, and the check takes under 0.1 s.
  The web page no longer reaches the command line's voice code at all
  (the words' times moved to `take_words.dart`), so the web build reads
  200 of BlaqReel's files and none of `lib/cli/`. A BlaqReel taken from
  git moves to a new folder at each revision: the sound host, which
  checked the files where its last build found them, never saw an update;
  it is now checked by what the files hold, wherever the package lies.
- **Chrome starts warm.** The browser lane gave Chrome a new profile on
  every render, so it compiled the page's code, CanvasKit and the 3D
  shaders again each time. The profile is now kept beside the web build
  (`app_reels/editor/build/chrome_profile/`), the page is served on the
  same port and its files are marked so Chrome keeps what it compiled
  and only asks whether they changed. Six pairs of alternating renders of
  Khumio's launch film: Chrome and the page were ready 1.5 to 3.0 s
  sooner in every pair (0.65 s and 0.38 s against 1.21 s and 1.94 s), the
  whole command 2.5 s sooner, the films identical. A second render of the
  same app at the same time, or a Chrome an earlier render left running,
  gets a new profile and says why; `BLAQ_REEL_CHROME_PROFILE=fresh` asks
  for one.
- **The browser lane starts the film sooner.** The page waited a fixed
  600 ms before the first frame for the first screen's pictures to load;
  it now waits a few frames and then only while a picture is loading,
  600 ms at most (0.2 s on Khumio's launch film). The render's time line
  shows it as `settle`.
- **The browser lane's film is finished sooner after its last frame.**
  Chrome's frames reached FFmpeg as bare H.264, which carries no times,
  so FFmpeg held the sound back and wrote the last ten seconds or so of
  the film only when the stream ended. Each frame now goes in an MPEG
  transport stream stamped with its time, so the sound is written beside
  the frames as they come: the step after the last frame took 1.5 to
  2.5 s on a slow external disk and now takes 0.2 s. The frames and the
  sound are the same as before.
- **The sound is mixed while the frames are drawn.** In the browser lane
  the film is written once, its frames and its mix together, with room
  for the index at its head: laying the sound in after the last frame
  took 4 to 6 s for a 30-second film on a busy external disk, and now
  takes none. The headless lane mixes early too, and lays the mix as
  before.
- **The browser lane's report has `frameMs`,** each frame's milliseconds,
  to find where a film is slow.
- **The browser lane takes each frame from the page's canvas.** A frame
  read back off the GPU and sent to FFmpeg as pixels spent over a third of
  its time on that. Now the frame is handed, where it is, to Chrome's own
  hardware H.264 encoder, and its stream goes into the MP4 as it is.
  Khumio's 900-frame film drew in 33 s against 48 s, its draft in 10 s
  against 14 s, and the film is closer to the frames drawn (52.5 dB
  against 49.6 dB, measured against a near-lossless encode) at four times
  the size (64 MB against 16 MB). A layer the canvas may not show whole is
  read back, the canvas is checked against the frame read back every two
  seconds of film, and a browser with no hardware encoder reads every
  frame back as before; `BLAQ_REEL_CAPTURE=readback` asks for that.
- **Lifted parts and a phone's edges on a browser's canvas.** Chrome's
  compositor cut what is under a tilted layer to where the layer lands
  while measuring it where it is drawn, so a lifted part, a phone's status
  bar and its lower buttons were left off the canvas. Each tilted layer
  is now given room for both.
- **A part that matches nothing no longer stops the film.** After ten
  seconds (and 30 drawings) it is left out with a warning that says what
  the screen draws instead, and the render goes on, so every such part of
  a film is named in one render, once each (the summary's `part … was
  never found` line is kept for a part nothing else named). It stopped
  the render before, so a film with three wrong parts took three failed
  renders to find them.
- **A part is found in a browser by the name its code gives it.** A
  browser build tells two classes of one name apart with a number
  (`BudgetRow`, `BudgetRow0`), so `part BudgetRow` matched nothing there
  when the screen's own class was the numbered one. A name followed only
  by digits now answers to the name in a browser build, as both classes
  do in every other build.
- **Stills from the middle of a film no longer wait on the scene before.**
  A stills run starts where its scene first shows, while the scene before
  is still leaving; that one is mounted without its own actions having
  played, so a part its screen draws only after them (a row made by what
  was typed) was waited for (ten seconds, then a warning that it was left
  out of the film, which it is not; before that, an error). It is now
  left out of those frames at once and without a word: no still is taken
  of them.
- **`init --lane <lane>`** writes `lane:` in `app_reels/reel.yaml`, so
  the starter build is made in the lane the film renders in (off a Mac,
  `auto`), not in the headless lane by default and then again.
- **Stills in the browser lane.** `stills --lane browser` and `render
  --draft --stills --lane browser` draw the stills in the page the way
  the render app does (each scene replayed from its mount) and leave the
  same PNGs, contact sheet and `stills.json`, so a film kept in the
  browser needs one build, the web one, where it needed the headless
  build as well for its sheets. Khumio's 29-still sheet: 29 s of drawing
  on an M4. Stills drawn alone carry no voice-over captions.
- **A first install downloads 30 MB, not twice the whole history.** The
  install guide clones `~/.blaqreel` with `--depth 1` (the history is
  about 500 MB), and points the app's `blaq_reel` at that clone with an
  override in `pubspec_overrides.yaml`, kept out of git, so pub reads it
  from disk instead of fetching the history again. On a slow line the
  two downloads were 11 minutes of a 42-minute first film.
- **A lighter check after giving an import a web path.** The skill runs
  `dart analyze` and one test file that calls the moved code, before and
  after, not the whole folder (a trial's database tests took over seven
  minutes and slowed every build beside them). When the person is asked,
  the other way is said as this machine has it: on a Mac the headless
  lane on the GPU, off one the CPU.
- **An app that does not compile for the web is told why, in a second.**
  `dart run blaq_reel web-check` reads the film's imports as a web compile
  follows them (the web side of every conditional import; only what the
  film reaches, not the whole app) and names the line of the app's own
  code where the chain leaves for something a browser lacks, such as a
  native database's `dart:ffi`: that line is where a web path goes.
  `render --lane browser` reads them before a web build, so a blocked app
  stops in a second and not a minute and a half into a compile, and
  `setup` says, off a Mac, whether this app compiles for the web. On
  Khumio: 4,600 files read in one to two seconds, one line named, the one
  the compiler names. What it reads of the packages is kept until they
  change, so a later run opens only the app's own files: 600 of them, in
  0.1 s, where a cold disk took 6 to 97 s to open them all. It also lists the app's lines that read `dart:io`'s
  `Platform`, which compile and then throw in a browser.
- **And how to give that line a web path.** For each blocker `web-check`
  also says which names the file takes from the blocked import, with
  their lines (what a web side has to give), and what is known about a
  web side (drift and sqlite3 have one). The skill has the steps an agent
  follows, asking the person first since the fix edits their app, and the
  reference shows the three small files of a conditional import.
- **Stand-ins for the app's plugins: `dart run blaq_reel fakes`.** A film
  has no phone behind it: headless and in a browser a plugin's native side
  is not there, and in a Mac build it would open a real dialog. The
  command lists the plugins the app has and writes `app_reels/fakes.dart`,
  one function (`reelFakes()`) the host calls in `prepare`, with an answer
  behind each plugin it knows: `permission_handler` (every permission
  granted), `connectivity_plus` (online), `local_auth` (biometrics pass),
  `shared_preferences` and `flutter_secure_storage` (in memory),
  `url_launcher` and `share_plus` (counted as done, nothing leaves the
  film), `image_picker` (nothing picked), `package_info_plus` (the app's
  version). Each replaces the plugin's own platform instance, so it holds
  in every lane, a browser's included, and the file is the app's to edit
  for another state (a permission denied, offline). `init` says when the
  app has plugins it covers, and a render that meets a plugin with
  nothing behind it now says which plugin and what to do.
- **A headless render no longer ends at an error nothing caught.** A
  plugin called with nothing behind it, its answer never awaited, ended
  Flutter's headless runner mid-film, where a Mac build only logged it.
  The render now logs it (`error: … (not caught by the app)`), names the
  plugin, and goes on.
- **`--lane auto`: the lane that fits the machine, with the runner as
  the one that always draws.** It looks first: on a Mac, Flutter's runner
  (on the GPU there); off a Mac, the browser when Chrome is here, Chrome
  really draws on a GPU, and the app compiles for the web; else the
  runner on the CPU, saying which of the three is missing and what would
  change it. A final whose script asks for motion blur stays in the
  runner, since a browser draws none; stills, `export` and `repeat` too.
  What Chrome draws with is asked (headless Chrome for a second and a
  half, kept for a day), not assumed: a container or a remote desktop
  gives it a software renderer, or none. `setup` says which lane a film
  takes here and why (`draws.lane`), and `lane: auto` in reel.yaml keeps
  it. Tried on a Mac, and in a Linux container with no graphics card,
  where it fell back to the runner and drew the draft; not yet on a
  Linux or Windows machine with a GPU, so it is not the default.
- **The browser lane's sound builds on Linux, and on a Mac with no
  Android SDK.** Its sound host was built for Flutter's default platform
  (Android), so the build ran the packages' build hooks for Android and
  stopped where there is no Android SDK. It is built for the machine it
  runs on now, as the headless bundle is.
- **Chrome starts in a container.** As root on Linux Chrome refuses to
  run with its sandbox on; the lane and the probe add `--no-sandbox`
  there.
- **A build that fails says why and stops there.** `render`, `stills`,
  `export` and `build` printed the command's whole usage after the
  reason (an app that does not compile for the web, a compile error), so
  the reason scrolled away; they now print the reason alone and exit 1.
- **The browser lane's time line names its start.** Chrome starting and
  the page loading the app were counted as `quit`; they are `Chrome` and
  `page` now, and the quit is the few milliseconds it takes.
- **`setup` offers the lane** on Linux and Windows, and says whether
  Chrome is there.
- **The frame clock no longer waits on a browser's own messages**, and
  one frame stepper (`FilmFrames`) now steps a film for every lane. The
  headless lane's frames are unchanged, byte for byte.

### Before Flutter is there

- **`check-machine.sh` says what a bare machine needs, and how long it
  takes, before anything installs.** `setup` is a BlaqReel command, so it
  could not run until Flutter, Dart and git were there, and the biggest
  download (Flutter, 2.3 GB) and Apple's command line tools came with no
  size, no wait and no question. The new check is plain shell (`sh`,
  `curl`, `df`, `uname`) at the repository's root: it measures the
  connection from the first 4 MB of the Flutter archive the machine would
  fetch, lists what is missing with its download and disk size, minutes
  to download and to install, and its command, and totals them (`2.3 GB
  to download, 4.1 GB on disk: about 11 minutes in all`). It never calls
  `git` (on a bare Mac that opens Apple's installer) and installs nothing:
  `INSTALL.md` step 1 now runs it and asks the person before any of it.
  Its sizes are `setup`'s, and a test keeps them the same.
- **`setup` counts Flutter's archive at its real size,** 2,260 MB, not
  2,160.

### Found in a clean-slate trial

- **`stills --changed` keeps stills in the browser lane.** It drew every
  still again there. Now the command checks the last sheet's PNGs against
  their hashes and hands the page the keys it may keep; the page draws
  only the rest and fetches the kept ones for the contact sheet. `render
  --draft --stills` keeps them the same way.
- **The web build is a quarter faster.** It is built with `-O1`, dart2js's
  lightest optimising, where Flutter's default is 4: Khumio's built in
  113 s against 152 s, the film drew at 41 ms a frame against 43 in three
  alternating renders, and every still came out the same to the byte. A
  web build made before keeps working; the next one made is quicker.
- **Memory running short during a render is said.** The check before a
  render cannot see the Mac start swapping halfway: in a trial a final
  drew 526 frames at 34 a second, then took 77 s for the last 398, with
  nothing said. A `render` now reads macOS's memory pressure every five
  seconds while it draws, says the note the first time it is short, and
  adds a `memory:` line under the speed: when, how many frames were drawn
  by then, and how much slower the rest drew.
- **A part its screen never builds is caught before a render.** `lsp
  --check` warns, and `review` gives it to fix, when a `part`'s screen
  does not build its widget, and names the file of the app that does. It
  reads the code the kit's widget for that screen imports, so nothing is
  built. Before, only the render said so, after the film was drawn
  without it.
- **`screens` no longer offers a static method call as a part.** A
  screen that calls `SayItSummary.word(…)` listed `SayItSummary ×3`
  among its parts, and a film that lifted it found nothing there. A
  widget named in a comment is not counted either.
- **`setup` reports the lane a film takes.** It said `headless` on a Mac
  whose `reel.yaml` names `lane: browser`. It now reports the named lane,
  as `render` takes it, and what `--lane auto` would take instead. Its
  report prints the lane too, not only `--json`.
- **The brief stops warning once the features are grouped.** With more
  features than one per 6 s, `brief` warned to group them into acts, and
  kept warning after the film did. It now counts the film's scenes and
  warns only while there are more than the acts and one more.
- **`review` names the phone** that is out of the frame or small.
- **The skill waits for the app's test before a build.** Run beside the
  web build, an 8-second test took 13 minutes, and the build waited 8 of
  them for Flutter's lock. Both now run one after the other.
- **`screens` leaves out the screens a screen opens.** Receipt review
  imports scan review to open it, and `screens` listed scan review's
  `_RecordCard` among receipt review's parts; a film lifted it and the
  part check had to catch it. A file in a `screens/` or `pages/` folder,
  or named `…_screen.dart` or `…_page.dart`, is another screen to both.
- **The skill runs the app's test once, after the change.** The run
  before it, a baseline, compiled the app's tests from cold for four
  minutes, and a passing run after made it pointless. It runs only when
  the test fails after.
- **`doctor` counts the web build.** It said `not built yet` on an app
  whose web build was there and current.
- **`review` is sure before it says words run off the frame.** It
  reckoned every letter 0.56 of the size wide, so "Spend. Say it. Done."
  at 52 wrapped onto two lines and ran off the top, though it fits on one
  in the render. It now reckons letters by their shapes for that, and
  gives words that leave the frame only if they wrap as a thing to look
  at.

### Check first, then ask

- **`setup`, before anything installs.** It says how a film will draw on
  this machine, on the GPU (a Mac with Metal) or the CPU (Linux), with the
  time a frame and a 30-second film take: from the app's last render here,
  else from machines we measured, scaled by the cores. Then it lists only
  what is missing for a film, each with its download and disk size
  (measured against each installer: the command line tools 852 MB and
  1.9 GB; FFmpeg from Homebrew up to 47 MB and 152 MB, from apt up to
  162 MB and 546 MB, from winget 110 MB and 314 MB), the totals and the
  wait from a 4 MB speed check. It asks once and installs with the
  machine's own package manager on a yes; `--yes` is for an agent that
  asked the person, `--json` gives the plan. A step that needs a password
  runs only from a terminal the person is at. Tried in a Debian container
  with FFmpeg and fonts removed: one yes put both back.
- **The skill and `INSTALL.md` ask once.** The agent reads the plan while
  the first questions are on screen, tells the person what is missing and
  what it costs, and asks one question before installing anything.
- **Off the Mac, films draw on the CPU, graphics card or not.** Flutter's
  headless runner on Linux and on Windows has SwiftShader built in and
  does not load the system's Vulkan, so `doctor`, `init` and the docs no
  longer say a Vulkan GPU is used where there is one.

### A film renders with no Xcode build

- **A headless lane, and it is the default.** `render`, `stills`,
  `export`, `repeat` and `build` now draw a film in the app's headless
  build unless told otherwise: the app's Dart and assets as a bundle
  (`flutter build bundle`), started in the runner every Flutter SDK
  carries with Impeller, Metal and Flutter GPU on. No Xcode project is
  built, nothing is signed and there is no window. Khumio's headless
  build takes about half a minute where its Mac app takes two; its launch
  film (996 frames, sound) renders in under a minute once built, and
  two renders match on every frame, byte for byte. Stills, the warm app,
  drafts, motion blur, every kind of export (shapes, clips, see-through
  ProRes and WebM, layers) and `repeat` all run in it.
- **`--lane headless|app`** picks, on `render`, `stills`, `export`,
  `repeat` and `build`. Without it: `--mode` alone means the Mac app (a
  mode names one of its builds), then `BLAQ_REEL_LANE`, then `lane:` in
  `app_reels/reel.yaml`, then headless. `edit` always uses the Mac app:
  the editor has a window. Scripts that pass `--mode` render as before.
- **What differs headless.** It is a debug build (frames took the same
  time; assertions are on). A plugin's native side is not there, as in a
  widget test. Frames are alike but not the same bytes as the Mac app's
  (0.995 SSIM on average over a 996-frame film), so keep one film in one
  lane. A package with native code still needs a C compiler during the
  build (the Command Line Tools have one). The reference has each of
  these under "The build, the lock and the watchdog".
- **Shaders are made right for a Mac.** A bundle build packs its assets
  as Android's whatever platform is named. After it, the headless build
  copies flutter_scene's Metal shaders in from the package and compiles
  every fragment shader again for Metal with Flutter's own compiler, and
  says how many; one whose source it cannot find is named.
- **A warm app is told apart by its build in both lanes.** A headless
  build's launcher names its build, and the render app reads that name
  (its own executable is Flutter's runner, the same for every app).

### Xcode is optional

- **`doctor` no longer fails without Xcode.** Its first heading is now
  "Rendering a film on this Mac": macOS, a Metal GPU and the command line
  tools. Xcode, its first launch and CocoaPods have a heading of their
  own, "The Mac app: the editor and --lane app", and are ○ when missing,
  never ✗. In `--json` those checks are in the group `mac-app` with
  `required: false`; their ids are the same.
- **`doctor` checks the headless runner.** A new required line under
  "This machine" says whether this Flutter holds `flutter_tester` (and on
  a Mac the shader compiler), with `flutter precache --universal` as its
  fix.
- **"built" counts either lane.** The film package's last line is ✓ when
  the headless build or the Mac app's profile build is there, and its fix
  is `dart run blaq_reel build`.
- **The setup guides say what a film needs.** INSTALL.md, the README, the
  quick start, the setup guide, the skill and the reference now ask for a
  Mac with a Metal GPU, the command line tools, Flutter and FFmpeg, and
  name Xcode as optional: for the editor and `--lane app`. Rendering
  without Xcode has so far been run on Macs that also have Xcode;
  INSTALL.md says so.

### A film renders on Linux

- **Linux renders films.** `init` writes the film package there, and
  `render`, `stills`, `export` and `repeat` run in the headless lane on
  the CPU: Flutter's runner carries its own software GPU (SwiftShader) and
  does not use a graphics card off the Mac, on Linux or Windows. Khumio's launch film (996 frames,
  music) rendered whole in a Debian container with no GPU: about 13
  minutes of drawing (0.8 s a frame), 0.992 SSIM against the Mac's film; there the command line set
  the app up with `init` and drew its stills and a draft. The
  editor and `--lane app` still need a Mac; Windows is not done yet.
- **The warm-up pass no longer renders the phones.** What it is for (the
  app's screens played through once, their pictures and icons loaded)
  happens in the app; rendering the 3D phones was nearly all of its time
  on a machine with no GPU. Khumio's film on Linux: 584 s of warm-up
  became 9 to 16 s, every frame after it the same to the byte. On a Mac
  the pass is a little shorter, and a few frames can differ from one
  rendered before by a pixel at a phone's edge (one step of 255).
  `BLAQ_REEL_WARMUP=full` still renders them.
- **`doctor` on Linux** says how films render there and whether a font
  is installed (text an app does not bundle draws blank without one),
  and checks the film package as on a Mac. `init`'s next steps there
  leave the editor to a Mac.
- **A `reel.yaml` written on a Mac works elsewhere.** Its `ffmpeg:`
  path is passed over where it is not there (Linux, a CI runner), as the
  Mac app already did, so `doctor` and every command find the FFmpeg on
  the PATH.
- **No `ps`, `kill` or `pgrep` needed.** A slim Linux container has none:
  the build's watchdog then watches its output alone, and the build lock
  and the render's stop read `/proc`. `render --open` and `--reveal` use
  the system's opener (`xdg-open` on Linux) instead of the Mac's `open`.

### Found by rendering a film in a debug build

- **A scene with a pointer over a screen draws in a debug build.** The
  stage asked what shape the pointer takes with `visitChildElements`
  while it was building, which a debug build's framework refuses: the
  whole scene drew as an error box (Khumio's sharing scene, at
  `--mode debug` and in the headless runner). It walks with
  `visitChildren` now. The profile build never checked, so its films are
  the same.
- **A render says why a screen drew as an error.** Flutter prints its
  errors through a throttled printer that waits on a timer, and a render
  holds the clock, so the error never reached the log. A render and an
  export job now write each kind of framework error to the log at once,
  as `blaq_reel shot: error: …` with its stack.
- **A slow GPU no longer stalls a render.** Each frame's 3D drawing goes
  to the GPU without waiting, and reading pixels back (a frame captured,
  the colour under a part) waits behind everything sent before it. On a
  software GPU (Linux with no graphics card) the warm-up pass sent
  frames far faster than they were drawn, so the next reading waited
  minutes and the render stopped with "a scene never found its parts in
  20 s" (Khumio's sharing scene, after the three-phone scene before it).
  The frame clock now lets at most two frames' drawing wait on the GPU
  before the next frame starts. Khumio's film now renders whole on
  Linux; on a Mac its frames are the same bytes as before.

### Ready for a public repository

- **Installing needs no GitHub sign-in.** INSTALL.md step 2 now only
  checks that GitHub can be reached, the GitHub CLI is no longer needed,
  and the README, the quick start, the skill and the reference no longer
  ask for access to a private repository.
- **A licence, a security policy and a contributing guide** at the top of
  the repository (`LICENSE`, `SECURITY.md`, `CONTRIBUTING.md`), and the
  package's pubspec names its repository, home page and issue tracker.
- The build reports in `docs/` no longer name folders on one machine.
- **The agents' build notes are gone from the tree** (`docs/HANDOFF.md`,
  `docs/fresh/`, `docs/step1/` to `step7/`): about 135 MB of reports and
  test media on how the Mac path was built, written for the agents doing
  it. The history keeps them; the guides and the skill never needed them.
- The docs site's packages are updated (`npm audit fix`).

### A render that keeps segments starts each again as a still does

- **Renders repeat after a tap.** Material's sparkle ink seeds each
  splash from a random number outside a debug build, so three renders of
  a Khumio keypad scene differed in the pressed key for a quarter second
  after every tap, and `repeat` failed. Every screen and part BlaqReel
  draws now gets Flutter's sparkle from a fixed seed (`SteadyInk`, under
  the app's theme in the host's wrap): the same look, the same every
  launch. An app on `package:material_ui` has its own copy, out of
  BlaqReel's reach: `init` now writes `steadyInk(…)` round its host's
  theme. With it, three renders of that scene came out byte for byte.

- **Two failures on a render that redraws only some segments are gone.**
  After kept frames, the render took the stage down and put it back but
  held on to the clock, still at the last drawn frame's time. When the
  next scene to draw had begun before that time (a join across the kept
  frames' edge, as when two scenes apart were changed), it was replayed
  backwards and the render stopped with "before the last frame"; and what
  a scene set going as it mounted (a seam's typing) ran from the stale
  time, so a part due on it "matched no widget" though the whole render
  found it. The clock is now let go and held again from zero there, as a
  still's run does.
- **A segment redraw now matches a whole render, byte for byte.** It
  warmed only the frames it drew, which left the app's own state (what
  its screens had been through) elsewhere than a whole render leaves it,
  and the first frames of a redrawn join came out unlike a whole
  render's. It now warms the whole film first, as a whole render does
  (about 8 s on 60 s): with two scenes apart changed, 19 of 25 segments
  kept, all 1,800 frames matched a whole render's (21 s against about
  2.5 minutes).

### Films planned in acts and beats, not a scene a feature

A regression study found every agent writing one template: a caption at
the top over an upright phone, a scene for each feature, a new join
between every pair of scenes, nothing carried from one to the next. Old
and new versions of the skill wrote it alike when judged blind; it came
from the defaults. This changes them.

- **The brief.** `titles: words lead` (the default): words as beats of
  their own, alone or holding a part, a label over a phone 1.5 s at
  most. `joins: carry` (the default): each change grows out of what is on
  screen, whole-frame joins only between acts. An agent's `words each
  scene` and `varied` read as these, with a warning; a person's own choice
  is kept. The pace counts beats and acts (`about 30 beats in 4 acts in
  60 s`), and `brief` warns at more than one feature per 6 s and at a
  reference with no `reference motion:` note.
- **The plan in the script.** A film opens with `// Idea:`, `// Hook:`,
  `// Thread:` and `// Act …` remarks with a row a beat saying what it
  hands to the next. The skill gives it the time it needs, unhurried:
  two to four minutes for 30 s, five to ten for 60 s of many features
  (what four cold starts took).
  The words are drafted from it, never one per feature.
- **`review` measures the film's shape**, sampled every 0.1 s: what fills
  the frame (the mark, a part, a flat screen, phones, words, the ground),
  how long beats last, how many changes carry, what parks, how far apart
  a moving ground's colours are. It prints the numbers in a line and
  fails a film with no plan, beats longer on average than the pace
  allows, a phone the subject 75 % of the film or words over one 55 %,
  under 60 % of changes carrying, a phone holding still over 1.5 s with
  the camera still, or a moving ground under 15 L* apart. The thresholds
  pass the best film a person approved and fail every template film
  measured. The house reference's shares are warnings.
- **A favourite move, and one set of joins.** Two more cold starts with
  the skeleton fixes scored 4.2 and 4.3 of 5 blind, each with its own
  opening, act order and ending, but all four recent films used the same
  three joins between acts (the ones SKILL.md listed), and a favourite
  move shifted to whatever the counter did not count (a part alone eight
  times, the camera into a part five). The joins between acts are now
  one each, chosen from what ends the act, from a wider list; `review`
  warns at any one technique used more than four times.
- **Beats counted as a viewer counts them.** Two parts of one type
  (`AppCard`, then `AppCard #2`) were one subject to `review`, so a film
  of card after card read as long beats; a part is now its own subject.
  The "alone at its size" look no longer fires on a part the camera goes
  `into`.
- **A part alone that reads small: the camera, or a scale.** The check
  asked for `scale` 250 % to 300 % on every part shown alone, which the
  guard below counts as the one move to use twice a film: it now offers
  bringing the camera in first, and a scale of 150 % to 250 %.
- **A guard against a new formula.** Two cold-start agents given the new
  skill broke the template (scored 3.5 and 3.6 of 5 blind, against 2.7
  and 2.9) but wrote nearly the same film as each other: the same
  opening question, act order and one lift move used six and nine times.
  The plan now gives each act its own shape (a words-led chain, a
  device-led act, a held moment), one held beat and one quick run an
  act, and no move more than twice; hand-ons, no kind over a third.
  `review` warns at beats all of a length and at a part going alone and
  growing a third time. Two more cold starts with the guard scored 4.0
  and 3.7 (moves and beat lengths varied like the house reference's) but
  still shared one skeleton, from the brief's order, the tunnel recipe's
  camera keys and the examples' joins: the plan now orders acts by the
  story, picks each join from what ends the act, ends on the idea's
  payoff and keeps the person's notes on earlier films; the tunnel recipe
  says to bring the words in first and to work out its own camera.
- **The review page shows the plan**: the idea, the first moment and the
  thread above the film, the acts as bands on the timeline.
- **`screens` lists each screen's parts**: the app's cards, tiles, rows,
  charts and buttons a film can name, in order and counted, so component
  beats are planned, never guessed.
- **The lints no longer reward rotation.** The warnings at a third join
  of one kind in a row and at one reveal in three scenes running are
  gone: a film keeps one reveal language and carries its changes. The
  check no longer calls a beat of words alone or a part alone empty.
- **Two worked examples, of different shapes**, replace the one that
  taught six beats as six scenes and a different join each time: a
  words-led chain (16 s, every change carried, a phone the subject for
  1.6 s) and a device-led film (20 s, phones as angled scenery, a flat
  screen tilted, a pull-back), each drawn on Khumio, each "the method,
  not a shape to copy". A test reads both from `TECHNIQUES.md` and checks
  they parse and pass `review`. The scene-script guide's and SKILL.md's
  example scripts are the words-led chain's first act.
- **The check reads words against the phones of their own moment.** It
  compared every line with the phones as the shot ended, so words that
  left before a phone rose into their place "covered" it, and a phone
  whose part had gone `alone` still counted as seen: two cold starts
  added camera and opacity keys only to satisfy it. Words are now judged
  at the last moment they show in the shot, and a part alone fades its
  phone for the check.
- **The check reads a phone turned edge-on as scenery.** It placed every
  phone as if it faced the camera, so the tunnel recipe failed `review`
  as written: its walls "mostly out of the frame", its words "over the
  phone's screen". A phone turned 55° or more (`turn x` or `turn y`) is
  now left out of those checks; one facing the camera off to the side is
  still caught. A test runs the recipe's own lines.
- **The skill's text.** Framing's "titles go above the phone" is now
  "words lead beats of their own"; TECHNIQUES.md → Variety is about the
  subject, not the trim; MOTION.md's default join is carry; the fault
  list fixes a beat instead of swapping it for something safe.

### A draft first, and notes pinned to its moments

- **The person now sees a draft before the final, not a storyboard.**
  The skill's flow checks the script (`review`), draws its stills and a
  draft (`render --draft --stills`: the sheet first for the agent, then
  the whole film at half size and 15 fps with its sound, about 30 s for a
  60-second film), and shows the draft on a review page. The final is
  rendered after the person's yes to a draft. The storyboard's sketch of
  each shot, played in the browser from the script, could look unlike
  the film; the draft is the film.
- **`review <film>.reel`: the review page**, `app_reels/out/review/
  <film>.html`. The newest draft or render plays over one timeline: the
  sound's waveform, the scenes as named bands and a pin for each note.
  Pause anywhere, write a line, and it is pinned to that moment; a note
  comes up over the timeline as the film passes it. Step a frame or a
  second, play at ½× or ¼×, hover for the time, scene and nearest still.
  Mute (M), set the volume (kept in the browser; an iPhone or iPad sets
  it with its own buttons) or watch full screen (F).
- **The review page is laid out like an editor.** The film plays on a
  stage: 16:9 on a wide screen, so a film of any shape plays on it whole,
  or 9:16, 4:5 or 1:1 from the switch over it, the film always whole and
  a blur of it round the edges (an export in that shape plays when there
  is one). The timeline is a strip of the film's frames, cut into its
  scenes, with a slim waveform under it and the acts as chips; the plan
  sits in a tab beside the notes. Light or dark follows the system, with
  a switch. Full screen keeps the controls over the picture.
- **Notes on the frame and on a stretch.** Comment on the frame (C):
  click a spot or drag a box over what you mean, and its numbered pin
  shows on the film at that moment. Clip a stretch (R): drag a green and
  a red handle on the strip and write one note for all of it. Copy notes
  numbers them and gives each its place on the frame.
- **Copy notes works on a page opened from another device** (served
  over plain http, where the clipboard API is off): it copies the older
  way, and only if that is blocked too do the notes open in a box to copy
  by hand, which its ×, Close, Esc or a click outside closes.
- **`doctor` passes on a new app before `init`.** It counted `app_reels/`
  and the editor package, which `init` makes, as required and missing, so
  it exited 1 with "2 required things are missing" on the first run in an
  app, where `INSTALL.md` says it exits 0. Before `init` they show ○ with
  `init` as their fix; after it, a missing editor package still fails.
- **`review <film>.reel --serve` shows the page on an iPad or a phone.**
  It serves the app's `app_reels/` folder (nothing else, read-only) to
  every network the Mac is on and prints a link for each: its Tailscale
  name first when it has one, then its addresses on the Wi-Fi. It answers
  byte ranges, which Safari on an iPhone or iPad needs to play the draft
  (a plain `python -m http.server` does not, so the page loaded and the
  film never played). Leave it running for the whole review: when
  `render` writes the page again, reloading it there shows the new draft.
  `--port` picks the port (4457 by default; the next 20 are tried when it
  is taken).
- **A draft draws the parts of a phone with an id of its own.** A draft
  draws a 30 fps film at 15 fps from a copy of it, and the copy dropped
  the first phone's own id (`id track`): its parts named a phone no
  longer in the scene, were never looked for, and never drawn, so a
  draft could show only the ground where a card goes alone (seconds of
  it in one test). The id is now kept. The film itself, drawn at its
  own rate, was never affected.
- **A render names a part it never found.** Its report now says, frame
  by frame, whether each part was found on its screen, and `render`
  prints a `warning:` for a part found on no frame of its scene: it is
  never drawn.
- **The render app's BlaqReel follows the app's.** The editor package
  (`app_reels/editor/`) keeps a lock of its own, which `flutter pub
  upgrade blaq_reel` in the app never touched, so the render app went on
  being built with the BlaqReel it was first given: a fix pulled into the
  app never reached its renders. Before every build check, a command that
  uses the build now upgrades the editor package's BlaqReel when its git
  revision differs from the app's, and says so.
- **`render --draft --stills` writes its stills again.** The stills were
  written as if at the film's full size while a draft draws at half of
  it, so FFmpeg had a quarter of the pixels it was told to expect and
  every still failed (`FFmpeg could not write …`). Each still is now
  written at the size it was drawn, and a still FFmpeg cannot write says
  why.
- **Notes about the whole film are notes.** Enter adds each one to the
  list (Shift+Enter starts a new line), where it can be edited or
  deleted; before, Enter only broke the line and nothing showed the note
  was kept. Copy notes takes in words still typed in either box, and says
  what it copied (`Copied 3 notes + 1 on the whole film`). On Safari the
  older copy now goes through a full-size box off the screen: from an
  invisible one-pixel box Safari copied nothing yet said it had.
- **`review <film>.reel --notes <file>`** draws each copied note's
  moment from the draft, its spot or box marked (a stretch as three
  frames), so the agent sees what the person meant before it edits.
  **Copy notes** gives the agent every note with its time, its scene and
  how far into it. Notes are kept in the browser, a list for each render,
  and the last round's stay beside the new one to check against. The
  command also runs the script's check (what the storyboard checked) and
  exits 1 while something is left to fix.
- **`render` writes the review page** whenever a draft or the film
  finishes. `render --draft --stills` draws the sheet and then the
  draft. A film's storyboard page is written again only if it has one.
- **`storyboard` stays**, for a person who asks for a plan on paper
  before anything is built; it is no longer a step of the flow.
- **The check, the review page's scenes and `--also actions` place joins
  as the film plays them.** They paired the n-th join line with the n-th
  scene, so a scene with no join after it (a cut) moved every later join
  one scene early, with the scenes' starts and the action moments after
  it. A join now belongs to the scene before it in the script, as the
  render has always read it.

### Screens seen steeply draw whole

- **A new recipe: phones line a tunnel.** Four phones as the walls of a
  tunnel, each pointing at the frame's centre (the vanishing point), the
  words in the hole and the camera doing the moving: in `TECHNIQUES.md`
  with how it is built (the turns from upright, depth and size, rolling
  the set as one, turning a wide plan into a tall frame and its lens) and
  how to fit it to a reference film, and in the docs site's gallery.
  `docs/scene-script.md` now says which way `turn x` and `turn z` go and
  the order the turns are applied.

- **A phone turned steeply away from the camera keeps its whole screen.**
  From about 68° (a phone lying along the wall of a tunnel, say) most of
  its screen dropped out and the phone's back showed instead: the engine
  sizes a perspective layer's offscreen pass by mapping the clip back
  through the matrix, which goes wrong once the screen's horizon crosses
  the stage. Such a layer is now clipped clear of its horizon (and, when
  that clip would miss the flat picture, laid into a pass of its own,
  moved by whole points and turned level); layers at ordinary angles draw
  exactly as before, and renders stay identical from launch to launch.

### Tall screens draw whole in wide films

- **A phone screen taller than the stage draws all of it.** In a 16:9
  film (a 540-point-high stage) the lower part of an 852-point screen
  came out empty, its cards drawn as blank boxes, at any angle and even
  facing the camera: inside the pass a perspective layer is drawn into,
  the engine culls every nested picture and pass to the stage's rect, and
  the screen is drawn flat there before it is laid on the camera. A layer
  that would run past the stage is now drawn smaller, by the most that
  fits (a whole number of 200ths, so its text still snaps to pixels), and
  moved by whole points so the part the camera shows lies on the stage
  (a screen brought close, only part of it shown, keeps its full detail).
  Layers that fit, and so every vertical film, draw byte for byte as
  before, and renders stay identical from launch to launch.

### A first film in less time: the storyboard sooner, then real

- **INSTALL links the skill into every agent's skills folder** (Claude
  Code, Codex, Gemini CLI, Copilot CLI, Cursor, OpenCode and the shared
  `~/.agents/skills`), all to the one `~/.blaqreel` clone, so one pull
  updates them all.

- **`remove` stops a build or render of the app still running** before
  it deletes `app_reels/`, not only the warm stills app: one would have
  written on into the folder it took away. After `remove --yes`, git
  shows the app as it was before BlaqReel, lock file included.
- **A first film under ten minutes, and a second in four.** From a clean
  slate, Khumio's 60-second film took 8 min 20 s to its MP4 (the
  storyboard at 6:58, one fix redrawn in 16 s), where the October run
  took 98 minutes; a second, 30-second film on the same app took 3 min
  54 s. The skill now has a short path for a new film on an app that is
  set up already.
- **A film keeps its frames between renders.** Its MP4 is drawn in
  segments cut where scenes start and end, each kept under the key of
  what draws it; the next render draws only the segments that changed,
  from their scenes' first frame (byte for byte what a whole render
  draws), and joins the rest without encoding again. One title changed:
  19 s where every frame took 114 s; nothing changed: 12 s.
  `BLAQ_REEL_SEGMENTS=0` draws every frame.
- **`render --stills` keeps the board up to date itself**: it writes the
  board when the sheet is drawn and again when the film is done, where
  the agent had to watch the log and run `storyboard` twice.
- **The skill gives the setup as one line** (pub get, doctor, init and
  the starter build, in the background).
- **The kit draft says how to keep a dialog shut.** For each dialog a
  screen opens on its own unless a condition holds, `screens --kit`
  writes a `// KEEP SHUT:` line in that screen's scope with the provider
  the condition comes from (`fake intelligencePrefsProvider so it
  holds`). The same consent dialog had cost three timed runs a fix round.
- **`render --stills` prints the stills' warnings**, as `stills` does.
- **The storyboard check reckons words wider** (0.56 of their size a
  letter, from 0.5), and flags words over a tenth of whose box lies on a
  phone's screen (a quarter before): a bold title it took for one line
  wrapped onto the top of the phone in the render.
- **The kit draft names what the shared lists leave in one comment**,
  marked as a hint: in two timed runs none of them needed a fake.
- **A lifted part follows the screen when a seam mounts it afresh.** A
  seam that keys its screen's scope (as the reference advises for a value
  that must arrive) left a part lifted before then showing the old screen
  ("Getting a code…"); the live copy now follows the part as it is found
  again, and keeps the last thing it drew while it is gone.
- **The storyboard check flags two phones that overlap, and a part shown
  `alone` with no `scale`** (a card alone reads small): both cost a fix
  round on a first sheet. They are looks, as a stack in depth or a big
  part can mean them.
- **`screens` gives the app's example text first.** A screen's words now
  open with its example sentences (in quote marks, or a sentence with a
  figure) and phrases, before single words, up to 90 characters: ten
  month names had filled the list and hidden "Spent 760 at …", which
  named a real shop. Its header asks for each word to be read for a real
  company's name.
- **`screens --kit` drafts the kit.** Each word names one screen, and a
  kit to start from follows: the imports and the `screens:` map, each
  screen under its id and labelled, inside a `ProviderScope` that lists
  only what is still to fake. `screens` now finds the override lists the
  app's tests share (Khumio's `appOverrides` fakes 52 providers) and marks
  the reads they fake; of the rest it gives only the providers at the
  root (a clock, a store), not the ones worked out from them. In the timed
  runs the host and kit were 4.4 of a first film's ten minutes.
- **Builds run at the Mac's ordinary priority.** At a low one they gave
  way to everything else on a busy Mac, while every render waited on
  them.
- **A Mac short of memory is named.** When macOS says memory is short,
  the busy check and `build` say so first: in two timed runs the Mac was
  swapping and a one-minute build took 4 to 15 minutes, which the CPU
  check did not see.
- **One Mac build of an app at a time.** Whatever uses the build
  (`render`, `stills`, another `build`) waits while one runs, even when
  the bundle looks current (a render had launched a half-built app, which
  broke the build's signing), and a build that failed or was stopped is
  never taken as current. A second build builds only what the first left
  out; a lock left by a stopped
  build is taken over, and a stopped build stops its `flutter` and
  `xcodebuild` with it. On a busy Mac the skill's second build had started
  beside the starter build, and one of the two was killed with its
  `xcodebuild` left running.
- **`render --cancel` is never held back by the busy check**: it stopped
  on it and cancelled nothing.
- **`screens` says what keeps a dialog shut**: the function it is opened
  in and the conditions that return before it (`not when
  prefs.sharesFigures`), the fake to set; the same consent dialog cost a
  fix round in two runs. It gives eight of a screen's reads in full and
  the rest by name, and the types one level deep: eleven screens came to
  505 lines (about 26k tokens), now under half that.
- **`render --stills`: the board's real frames and the film in one
  launch.** The stills sheet `stills --also actions` draws is drawn first,
  in the same launch, then the film: the sheet is ready about 20 s in and
  is checked while the film renders on, where a separate stills run and a
  draft took about 45 s before the film could start. The storyboard plays
  the film itself once its render has finished (and none is running),
  else the draft. The skill draws the film this way once the board is
  shown.
- **The skill's order waits less on the person's side.** The dependency,
  `doctor` and `init` run while round 1 is asked; straight after the last
  answer come the host and the kit, the build started in the background,
  the script written while it builds (with a beat plan, so the first
  board is varied), and the storyboard, shown at once. While the person
  reads it, the real stills and a draft are drawn and the board fills in.
  Hand-overs are a link and three lines, never the beats again.
- **No screen sketches.** The storyboard no longer needs
  `app_reels/screens.json`: a screen is a placeholder until the app's real
  frames replace it (sketches still work when there are some).
- **The storyboard shows the real app** once the film has a draft and a
  stills sheet newer than its script: its player plays the draft, each
  panel shows its nearest still, and a click plays that shot.
- **`render --draft` for a film**: the whole film at half its size, 15
  frames a second, no motion blur and the encoder's quick settings, with
  its sound, into `app_reels/out/drafts/<film>/` (about a third of the
  time). It did nothing for a `.reel` before.
- **`stills --at` keeps the sheet.** Its few moments go to
  `<film>/at/`, where they wiped the film's sheet, so the next `--changed`
  drew everything again.
- **The busy check stops only a full Mac**: half its cores, or three,
  where it was 30 % or two; renders now lean on the GPU. Its report adds
  up everything it counted, where it listed only the biggest programs.
  It stops only a final render, an export or a repeat now: `stills` and
  `render --draft` take seconds, so they print a one-line note and go on
  (one stopped a board half drawn while Spotlight indexed).
- **`init` in a workspace** carries a `pubspec_overrides.yaml` in the
  app's own folder to the editor, over the root's. The editor had quietly
  built against BlaqReel's repository instead of a local copy.
- **The brief's notes**: a line under `## Notes` that starts like an
  answer (`- Music: from Mixkit`) is a note, not a mistake. `joins:
  varied` is an answer: a different join each time, from the beat plan.
- **A field that takes the focus no longer stops a render.** A phone that
  faded in or out remade the app's screen (losing its state), and a text
  field that takes the focus as it opens asked the platform whether the
  clipboard held text, an answer the hidden render app never got: the
  frame never settled and the run stopped. The screen now keeps its place
  and state whatever is wrapped round it, and the clock answers the
  platform's own calls (the clipboard, haptics, system sounds) itself, as
  it does the text input. A frame that does not settle names the channel
  it waits on.
- **The storyboard comes before the screens.** The skill writes the
  script straight after the brief and shows the board, then writes the
  host and kit while the person reads it. `init && build` starts the
  starter's Mac build during the questions, so the build after the host
  is an incremental one.
- **`build`**: the Mac build alone, for the background.
- **The final render starts while the person reviews the board**, so the
  film is ready at their yes. **`render --cancel`** stops a film's
  running render in a second or two, its app and the render lock with it,
  for when notes come instead. Stopping a render (Ctrl-C, a kill) now
  stops its render app too, which kept drawing before.
- **`stills --also <moments>`**: the default sheet and those moments in
  one run (the action moments with one warm-up). **`--also actions`**
  works out each of the app's actions' best moment from the script (just
  into a tap, the end of typing), so nobody adds up scene lengths.
- **The script is written while the host's build runs**, and the final
  render starts as soon as the sheet and draft are drawn, running while
  the agent checks them; the skill lists the first sheet's usual faults
  to write out before anything is drawn. (A second agent for the host and
  kit was tried and dropped: starting cold, it took three times as long.)
- **The storyboard check** no longer counts a faded-out phone as out of
  the frame, and counts an action in every shot it runs through.
- **`doctor`** takes the starter film on a screen the kit does not stage
  as a note, not a failure.
- **A fresh app builds once**: the check for edits during a build ignores
  the files the build writes itself (Swift packages resolved, the plugin
  registrant, locks), which made every first build run twice.
- **`init` points at the app's fakes**: it prints the files where the
  app's tests already draw its screens with fakes and demo data, best
  first, which the host is written from.
- **An edit made during a build is never left out.** A build ends newer
  than a file edited while it ran, so the next command took it as
  current though it may not hold the edit. The build now checks its
  sources again when it ends and builds once more if any changed.
- **The storyboard check** no longer asks you to look at the film's
  opening and closing shots for doing nothing in the app when they hold
  words (a title, the end card).

- **A mark finds a row below the fold.** A ring, a pulse or any other
  mark on a widget in a list that sits under the status bar or tab bar,
  or off the screen, scrolls the list to bring it to the middle as the
  mark starts (0.45 s), so it no longer lands on the tab bar.
- **`init` no longer notes that the starter shows `home`**: staging the
  kit is its next step on every fresh app anyway.
- **`screens`: what staging a screen takes, in one read.** `dart run
  blaq_reel screens wallet budgets` prints each matching screen's
  constructor, the providers it and its widgets read (with their types),
  where the app's own tests already override each one, the words on it,
  the dialogs it can open (to keep shut: a consent dialog over a film's
  answer cost a fix round), and the constructors of the data types. A first film's host and kit
  took about thirty reads of one fact each, most of five minutes.
- **A host written from the app's fakes builds at once.** The first
  `init` gives the editor package the test packages those fakes import
  (`flutter_test`, `mocktail`, `mockito`, `fake_async`), where a second
  `init` had to add them after the host was written.

### Faster renders: motion blur on the GPU, the Mac's own encoder

- **Motion blur draws a slow frame once.** A frame where nothing changed
  since the one before, or whose first two drawings look the same while no
  phone or part moves 2 pixels across the shutter, is its first drawing:
  a smear that small cannot be seen. A 60 s film's frames took 76 s
  where they took 123 s (4.9 drawings a frame on average, not 8.4), and
  frames where something jumped or popped mid-shutter are clean where
  eight drawings had left a double image.
- **Accent words read on any ground.** Words in `{braces}` take the
  kit's accent deepened (or lifted) until it reads where they sit, as the
  pointing marks already did: a butter yellow on a light ground was
  unreadable and cost a fix round. An `accent` the words name, and the
  box of `emphasis box`, keep the colour as it is.
- **Motion blur is blended on the GPU.** A blurred frame's 8 or more
  drawings stay GPU images, a shader averages them eight at a time, and
  the frame is read back once, where each drawing was read back (8 MB at
  1080×1920) and averaged in Dart. Within one rounding step of the old
  average (two above eight drawings). Khumio's 60-second blurred film
  renders in about 3 min, where the old average took 7 min on the same code
  and the same busy Mac (13 min 24 s in October).
  `BLAQ_REEL_BLUR_BLEND=cpu` keeps the old way; `BLAQ_REEL_BLUR_CHECK=<n>`
  measures the two against each other every n frames.
- **The warm-up pass takes about a third of the time.** It played the
  film once with a 12 ms pause on every frame; it now plays it straight
  through and waits once at the end. The frames come out the same (Khumio's
  60-second film, whose icons are SVGs parsed off the main isolate: three
  renders, one with the Mac deliberately overloaded), with the pass at 9 to
  13 s where it took 35. Stills gain the most: the pass was most of a
  sheet's time. `BLAQ_REEL_WARMUP=full` keeps the old pass.
- **The Mac can encode a film itself**: `BLAQ_REEL_ENCODER=native` hands
  each frame to macOS's own H.264 encoder (AVAssetWriter, on the chip's
  media engine) inside the render app, in place of raw frames piped to
  FFmpeg's libx264. The encoder is a small Swift library compiled once into
  `~/Library/Caches/blaq_reel/`; no change to the app or its runner. At most
  eight frames wait for it, so a slow encoder slows the render rather than
  filling memory. libx264 stays the default: with the blur on the GPU it
  keeps up just as well, and the Mac's files are bigger for the same picture
  (it needs about 14 Mb/s to match x264's CRF 18). `BLAQ_REEL_BITRATE` sets
  its rate. FFmpeg still mixes the sound and writes the see-through formats.

### From making a film end to end with the skill

- **A swap can stay on its last word**: `swap each 3.4s at 1.8s then stay`
  goes through the words once and holds the last (`then loop`, the
  default, goes round again). A swap shown word by word with its own beats
  no longer comes back round to its first word.
- **The storyboard shows swaps**: the player swaps a `{A|B|C}` slot on the
  render's timing (and stays, with `then stay`), and a panel's words read
  `Say it / Snap it / Type it.`, not the slot as written.
- **The brief keeps the sound effects**: `cues: taps` (the default, a tick
  on each tap and nothing else), `some`, `full` or `none`. The skill writes
  cues from it, and no longer puts a whoosh on every join and a rise on
  every lift unless the brief asks for them.
- **More features than scenes**: the skill makes a beat of each area, its
  features together, with the techniques made for several things at once.
- **The docs site's gallery matches the review gallery**: how many
  techniques there are, how many are rendered on Khumio and in how many
  kinds; a live count of what the filters and search show; a tap plays or
  pauses a clip; and with reduced motion, clips hold a still instead of
  playing.

### Nineteen more techniques: the last of the library

- **Words**: `reveal cloud` (the line's lines hang in depth and the cloud
  flies by, each sharp as it passes), `reveal loader` (squares bounce like
  a loader, then become the letters) and `reveal light` (a point of light
  falls and the words open from it; once a film, the script warns at a
  second).
- **Joins**: `pour right #FFD97A #F5C842 #B07D00` (a glossy band of colour flows across
  and leaves the next scene) and `rings left` (thin rings slide across and
  the next scene rides in on one, tilted). A `wipe … from` may name words:
  the shape grows out of their `✦`.
- **Grounds**: `set` (a small built set: an arch, a sphere and a plinth in
  the moving colours) and `stage` (a bright edge of light on dark):
  twenty-two patterns.
- **Parts**: `converge on <part>` (parts fly in from off the frame to a
  ring round a hub, each in its own place, whichever phone they are on),
  `flows into <layer>` and `flows out of <layer>` (into the mark over the
  frame along a dashed line, shrinking, or out of it to their place), and
  `becomes … as drag` (the pointer's hand grabs a part and carries it).
- **A phone's `wireframe`**: its screen dissolves into a glowing blueprint
  of its own shapes, and comes back from `until`.
- **Over the frame**: `ribbon` with `into <part>` (a ribbon of the accent
  straightens onto a progress bar), and on a logo `appear from <layer>`
  (it grows out of an icon, words or a part) and `dock into <part>` (it
  flies into the app's own mark on its screen).
- **A layer on another phone is found**: words, a logo and a flow's target
  are drawn by the top phone's stage alone; a part on another phone now
  finds them there.
- **Recipes**: rising over the horizon, a burst out of a moment, cards
  fanning up, and paper into the app.
- **A lifted part is aimed at as itself**: a ribbon, a docking logo, a
  callout and a flow's line went to the box its copy is laid out in,
  which is taller than the part, and so landed below it. A ribbon now
  lies on its part at the part's own height, then fades into it.
- **A part fades with its phone**: a phone fading in (`opacity`) brings
  its lifted parts in with it, instead of showing them from the start.
- From the gallery's review: the burst's screens land in a row with clear
  gaps above the screen they came from, and the paper recipe turns the
  slip alone (a part gone `alone`), the phone kept unseen until it turns.
- The gallery has them, each with its clip: 140 techniques, 143 of the
  library's 145 built. A wall of other apps' logos is left out: the app it
  would be shown on connects to no other apps, and other apps' logos are
  not ours to show.

### Twenty-two more techniques: words, grounds, pointing, pieces of the app

- **Words**: `reveal impact` (one word lands big on a spring, a ring
  spreading from it once), `reveal lead` (the accent words arrive first,
  huge and soft, then shrink into the line as the rest builds), `emphasis
  frame` (an outline draws round them), `stretch "o" to 6` (one letter
  repeats and its word grows longer), `count` on words (their figure
  counts, in figures of one width), and `callout part-0` (a dashed line
  from the words to the part they name, wherever it is drawn).
- **Grounds**: `bloom` (an orb on dark that blooms, at its `at`, into the
  light act), `sky` (a saturated sky with slow clouds) and `frost` (pale
  colours under frosted glass): twenty patterns.
- **Pointing**: `select` (a selection grows across words; the text cursor
  drags), `redact` (bars over figures while the app changes them),
  `wave` (a voice message plays beside a field), `timer` (the action's
  own seconds on a widget's corner), `hover` (the pointer rests on a
  widget and it rises), `glow` (a press answered), and `touches cursor
  label "You"` (a pointer that carries a label).
- **Parts**: `step in from top` (a part arrives over its screen from off
  the frame's edge: one of the app's own cards stepping in) and `label
  "…" at …` (a small label pops onto a part and moves with it).
- **Drawn layers**: `icon <name>` (the app's own icons, from the kit's
  new `icons`; `working` turns a ring round one, `light` lights a row in
  turn), `clock` (`run` races its hands) and `curve "A|B|C"` (`draw`
  draws it through its labelled points).
- **A phone's fade takes its body**: its `opacity` (a `rise in`) fades the
  whole phone, not a screen inside a solid black body.
- **A mark keeps its widget** while the words in it change (a field whose
  placeholder gives way to what is heard).
- **A moving ground is kept in a scene's JSON**: it was written as its
  colours alone, so a render lost its pattern's settings.
- The script warns at a figure's play on another kind of layer, a stretch
  of a letter the words lack, and a callout to no layer. The storyboard
  plays every new line.
- The gallery has them, each with its clip: 121 techniques. A flood of
  notifications is left out: the app it would be shown on sends none.

### Ten recipes

- **`TECHNIQUES.md` → Recipes**: ten techniques made only of lines that
  already exist, each worked through on Khumio: short lines as beats,
  cards like an open book, variants side by side, phones ringing the
  frame, two devices side by side, a phone turning in from its edge,
  screens cascading in, the palette turning between acts, the opening
  returning at the end, and the call to action writing out.
- The gallery has them, each with its clip: 99 techniques.

### A docs site, and a README with examples

- **The README is short and shows films**: a launch film of Khumio, six 3D
  techniques and four ways words arrive, as moving pictures; how a film
  gets made in five stages; the quick start; a piece of script; and a map
  of the documentation.
- **The rest of the old README is in `docs/guide/`**, a page a subject:
  quick start, how it works, making a film (new: the brief, the
  storyboard, stills, the render and the rest, and how the Mac is looked
  after), setting it up, the command line, troubleshooting, and the older
  JSON reels' narration, studio, specs and packs.
- **`docs-site/`, the docs site** (Astro Starlight, in the Creative Blaq
  theme): it renders the guides, the skill's files, `INSTALL.md` and this
  changelog as pages, with search, so each is written once. Its own pages
  are the home, the examples and **the technique gallery**: 121 techniques,
  each with a clip rendered on Khumio and the lines that make it,
  filtered by kind or searched. A test parses every line on the gallery,
  so it never shows one that does not work.

### Progress while it renders

- **`render`, `stills` and `export` say how far they have got**: the
  stage (starting, warming up, drawing, finishing), frames done of all,
  the share, frames a second, the time left and the time so far. One line
  kept up to date on a terminal; out of one, a line every 15 s and at each
  new stage. The same is kept in `progress.json` beside the output, for an
  agent to read while it runs out of sight. An export counts the frames of
  all its files and names the one being made.
- A Mac build says it is still going every 30 s.
- The render's summary adds its speed: frames a second, ms a frame, ×
  real time.

### A busy Mac is caught before a render

- **`render`, `stills`, `export` and `repeat` check the Mac first**: when
  other programs use 30 % of its cores (or two), they stop before
  building or drawing anything (exit 3) and say what those programs are
  in plain words (an editor's Dart language server, its Flutter daemon,
  another build or render, Spotlight, a browser tab), how much each uses
  and for how long, and what frees it. They stop nothing themselves.
  `--busy go` goes on anyway. A render once crawled for half an hour
  while an editor's Dart tools held seven of ten cores.

### Taking BlaqReel out

- **`remove`**: everything BlaqReel added to an app, taken back out:
  `app_reels/` (or all but the films' own files with `--keep-films`), the
  `blaq_reel` dependency and its overrides (an overrides file left empty
  is deleted), BlaqReel's `.gitignore` lines, and the render app still
  running; then `flutter pub get`. It lists everything and asks first
  (`--dry-run`, `--yes`). `~/.blaqreel` is left alone.

### The build's watchdog

- **A stuck Mac build is caught.** `render`, `stills`, `export`, `repeat`
  and `edit` watch the build: one that spends no CPU in any of its
  processes and prints nothing for `--build-stall` (300 s) is stopped,
  whole, and made once more; stuck twice, the command gives up and says
  where it stood. A build once sat 45 minutes in Flutter's icon-font step.
- Builds leave the icon fonts whole (`--no-tree-shake-icons`): the render
  app needs no smaller one, and the step that shrinks them is the one that
  hung.

### The storyboard

- **`storyboard <film>.reel`**: the film's plan as one page, from its
  script alone in a moment, with nothing built or launched. A panel a shot
  (each scene cut at its camera's keys), each with a sketch of its framing
  and the camera's move drawn on it, what the app does, the camera, the
  words, the voice, the sounds and the join. A switch shows each shape of the
  film's `export`; every panel has a note, and one button copies them all
  for the agent. Writes `app_reels/out/board/<film>.html`. A JSON reel by
  name still gets its rendered frames.
- The skill shows the person the storyboard before anything renders, for
  a new film and for an edit, under every `asks` ("decide everything for
  me" included), and turns their notes into script edits until they
  approve it. It comes straight after the questions, before the screens
  are set up or anything is built; the first build runs in the background
  while they read it.
- **The storyboard plays.** A player at the top runs the whole film
  (play, pause, scrub, each shape) and each panel plays its shot: the
  camera's keys and eases, moves into the screen and dolly zooms, the
  phones' keys and presets, lifted parts and their paths, the words and
  their reveals, the app's actions drawn on its screen (typing, taps,
  scrolls, pills, rings, counts, scans and the rest), the joins, and the
  voice as captions. All from the script, in the browser.
- **Screen sketches**: `app_reels/screens.json`, written by the agent
  from each screen's code (its blocks, words, demo values, the lifted
  widgets' names, the typing seams), draws the screens on the storyboard
  so they look like the app. A screen with no sketch is a placeholder, and
  `storyboard` names it.
- **The storyboard checks itself** before anyone sees it: an action on a
  widget the screen's sketch does not have, typing with no field to land
  in, a lifted part with no block of its name, a scroll up past the top,
  words over the phone's screen or off the frame, the phone out of the
  frame, in every shape (to fix: `storyboard` exits 1), and shots where
  nothing happens, small phones, screens with no sketch (to look at). The
  findings are printed for the agent and never shown on the page: the
  person sees only the film. The skill never shows a
  board with something left to fix.
- **Music in the brief**: `music: find` has the agent find a free track
  for the film (free to use in an advert, its licence read on the track's
  own page, a tempo for the pace) and keep its licence in
  `app_reels/music/CREDITS.md`; a path is the person's own file; `pad` the
  placeholder. Round 2 asks where the music comes from. `reference.md` →
  Finding music lists the sources and their limits.
- **The storyboard plays the film's music** with the player, trimmed,
  faded and at its level, so the person hears the track before anything
  renders.
- **The words are never asked about in a question picker**, which shows
  no words: with "key choices" they go straight into the film and the
  person reads and changes them on the storyboard; with "everything",
  they are written out in a plain message the person replies to.

### The skill: techniques, styles, variety

- **`skill/blaq-reel/TECHNIQUES.md`**: every technique a film can use, the
  moment each suits, its lines, variations and what spoils it; the styles
  as mixes; the variety rules; and a worked example (a 17-second words-led
  launch, rendered as written).
- **`style`** in the brief (`device showcase`, `words-led launch`,
  `component story`, `walkthrough`, `mixed`): the mix of beats; `brief`
  says what it means. Round 2 asks it.
- **Variety warnings** in the script: a join of one kind a third time in a
  row, a second dolly zoom, words revealed the same way in three scenes in
  a row.

### Rhythm and the end

- **`whip left|right|up|down`**, a join: a smeared whip pan.
- **`into <phone>`** on the camera, and moves that chain: each starts from
  where the moves before it left the camera, so a run of them flies from
  phone to phone in one take. Every phone's stage now works the camera out
  from the scene's first phone, so they agree.
- **`push <n>`** on words: the phones move down to make room while they
  show.
- **`carousel`** on a phone: its parts circle round it on a tilted ring,
  passing behind its screen.
- **`wipe in`** on a phone: its screen wiped in behind a lit edge, before
  and after over another phone.
- **`clip <name>`**, an action: a device clip (`clip record` or `clip
  import`) plays over the screen; a render decodes pictures before it
  captures a frame.
- **`logo <name>`**: one of the kit's logos placed as words are, arriving
  by `appear bloom|echo|pieces`.
- **`burst`**, an action: the film's one celebration, spilling past the
  phone; the script warns at a second.
- Layers wider than the stage (a burst, the shadow under a frameless
  screen or a part alone) are drawn small and laid on larger, so none of
  them is cut where it runs past the stage.

### What only 3D can do

- **`fan`**, **`deal in`** and **`explode`** on a phone: its parts fan out
  like a hand of cards and settle back, land in their slots in turn from
  above, or separate into depth as an exploded view.
- **`becomes … as flip`**: a part turns over where it is and another part
  is on its back. **`becomes`** a part of another phone: a hand-off, the
  part travelling between phones (each phone's stage can now find the
  other phones' parts).
- **`copies <n>`** on a part: live copies pop in, scattered in depth, until
  they are a wall.
- **`dolly to <°>`** on the camera: a dolly zoom. **`follow <part>`**: the
  camera's aim stays on a moving part.
- **`drop in`**, a preset: the phone falls into place and settles on its
  shadow.
- **Motion blur spaces its drawings by how far things move**: at least
  `samples` a frame, more where a phone or a part moves fast (64 at most),
  each counted by the time it stands for, so a fast fall smears rather
  than steps; calm frames cost no more than before.

### One continuous take

- **`becomes <part> at <t>`** on a part: it flies onto another part of its
  phone and the two change shape into one (one rounded box going from one
  size to the other, the contents crossfading, nothing stretched); several
  parts becoming one fold into it like rows into a total.
- **`into <part>`** and **`out of <part>`** on the camera, as well as `into
  screen`: the camera faces a part until it fills the frame, for a match
  cut.
- **`iris through <part>`**, a join: the next scene opens out of a part of
  this one, through its own rounded box.
- **`wipe circle|star|diamond [from <part>]`**, a join: a shape grows past
  the frame's edges and the next scene is inside it.
- The script warns when a part becomes one its phone lacks, or an iris or
  a wipe names a part the scene before lacks.

### Blur and depth

- **`focus on <layer>`** on the camera: depth of field. What is nearer or
  further than the layer goes soft by how far it is (the 3D phone with its
  screen, parts, words by their z); a later `focus on` racks the focus,
  `focus off` lets go. The script warns about a layer the scene lacks.
- **`behind`** on words: drawn behind the phone and its parts, over the
  ground (on a title, behind every scene).
- **`orbit`**, a pointing action: a streak of light rings a widget once,
  behind it then in front, and leaves its edge lit; on a part, it rings the
  part itself in 3D.
- **`blur for <t>`**, a join: this scene goes out of focus as the next
  comes sharp.
- **`motion blur [shutter <°>] [samples <n>]`** under `export`: each final
  frame is drawn across its open shutter and averaged, so everything that
  moves smears by as far as it moved. A film is evaluated between frames
  for it.
- **Ghosts are soft by default**: blur 9, 30%, 10% colour (was 1.5, 28%,
  15%), so what a lifted part leaves reads as a space where it was, not
  as the part shown twice. A ghost a file writes out keeps its look.

### Leaving the device behind

- **`frame none`** on a phone: its screen alone, in its own corners, on a
  soft shadow; the editor's phone inspector has a Frame choice.
- **`alone at <t> [for <t>] [until <t>] [place centre]`** on a part:
  everything else of its phone fades (the body first, so the screen fades
  over the ground), the part stays on a wide soft shadow of its own, and
  `until` brings the phone back round it. `place centre` glides it to the
  middle of the screen.
- **`into screen at <t> for <t> [to fit]`** and **`out of screen`** on the
  camera: in until the screen fills the frame (its corners squaring off)
  or fits it whole, the body gone, so the film goes on in the app itself.
- **A part in a sentence**: `text "Share [part-0] one code"` makes room
  for the part between the words and draws it there, flat in the frame;
  it comes in with the reveal and glides on to its own place once the
  words go. The script warns about words holding a part the scene lacks.
- **`turn in`**, a preset: in from the side, edge first, settling flat.
- The 3D phone now fades as one picture, so nothing inside it shows
  through.

### Pointing at the action

- **Nine pointing actions** in a `.reel`, drawn on the phone's screen under
  the camera: `point` (a ring, brackets or a spotlight, the rest dimmed),
  `count` (a figure counting to its value in the widget's own type, on the
  colour behind it, written the app's way or `as "R#,##0.00"`), `badge`,
  `pill`, `tip`, `mark` (a highlighter across words on the screen), `scan`,
  `check` and `pulse`. Each takes the kit's accent, deepened or lifted until
  it reads on what is behind it; a check, a pulse or a pill named by a
  button's words is about the button.
- **`drag`**: a real drag through the app's own gestures (`right`,
  `down`).
- **`touches cursor`**: a pointer that glides from action to action and
  takes its true shape from what it is over: arrow, pointing finger, open
  hand (closed while it drags), text cursor. The arrow is a rounded
  arrowhead with no tail, black with a thin white rim, as design tools
  draw it.
- **`reveal roll`**: a rolling list of words on a drum, the middle line
  sharp and in the accent.

### Moving grounds

- **`ground <pattern> …` in a `.reel`.** A scene's or the film's ground can
  move: the eleven patterns the JSON reels already drew (`drift`,
  `aurora`, `breathe`, `orbit`, `sweep`, `bokeh`, `grid`, `mesh`, `silk`,
  `ribbons`, `rays`, with `mesh` and `silk` on the GPU) and six new ones:
  `studio` (a seamless sweep with a drifting key light), `horizon` (a
  planet's lit edge), `edge` (a dot grid lit from one edge), `corners`,
  `tiles` and `split`. The gradient, up to three moving colours, `speed`,
  `grain`, `beat` and `seed`; drawn from the scene's or the film's clock,
  so every render of a moment is the same.
- **Silk and mesh at full resolution.** Their shaders were worked out at an
  eighth of the frame each way and drawn up, a shortcut for `flutter
  test`'s CPU, in the render too: the folds went soft and the cells showed
  as a faint grid. On the GPU they now run at every pixel, silk catches
  light along its folds, and both dither by half a level so slow gradients
  do not band.

### Words that lead

- **Words move as a line.** A `text` or `title` can `reveal word`,
  `letter`, `type`, `mask`, `spoken`, `drop` or `turn` (`at`, `each`);
  carry an accent on words in `{braces}` (`accent <colour> [to <colour>]`
  for a gradient); mark them with `emphasis box`, `underline`, `glow` or
  `sheen`; and swap a word in place (`{Collect|Organize|Prioritize}`, `swap
  each <t>`), the words round it gliding to their new places.
- **Laid out once, by the font.** The line is set once as plain text sets
  it and every word or letter moves from that layout, so at rest it is
  plain text to the pixel and a unit lands exactly where the line puts it;
  a turned word is drawn flat and then turned, so it repeats. Typing keeps
  a person's uneven cadence (the same every render) with longer pauses at
  spaces and punctuation, and a caret that is solid while typing, then
  blinks, then goes.
- **`blur in` and `blur out`**, two presets: arrive large and out of focus,
  leave by defocusing.

### The skill

- **Every scene shows its feature happening.** `SKILL.md` and `MOTION.md`
  now say a scene makes the app act through its seams (speech heard and
  rows building, an amount keyed in, a record arriving, meters filling, a
  request approved with a visible tap), and that a card lifting under the
  same orbit, scene after scene, is not a scene.
- **Timing comes from the action.** `MOTION.md` has a table of paces
  (speech, typing, a tap, a record arriving, meters filling, words to
  read, the result's hold), and says scene lengths, staggers and holds
  should differ; the camera moves with the action and changes scene to
  scene, and joins vary within the film's two or three kinds.
- **A reference film.** Round 2 of the brief can ask for one: `reference:
  <file or link>` in `app_reels/brief.md`; the agent looks at its frames,
  notes how it moves, and matches that over the defaults. `brief` prints
  what it means.
- **The stills review looks at each action's moment** (`--at` the scene's
  start plus the action's time) and, at full size for close-ups and
  lifts, for UI that disappears, letters that clip, parts that double and
  words over the phone.

### Seams

- **`ReelSeams`**, a kit for a host's seams so the app acts on screen:
  `follow(listenable, make)` (a stream that gives the value now and on
  every change, to override a stream provider with; no Riverpod needed),
  `press<T>(call, where:)` (calls the widget's own callback and draws a
  touch mark), `touch<T>(where:)`, `typeInto(typed)`, `find<T>(where:)`
  and `speech` (`ReelSpeech`: `hear` is the seam, `heard` streams the
  words with the last two still being decided).
- `reference.md` → Seams says why seams must be idempotent, that a
  nested `ProviderScope` reaches only the providers a screen reads
  directly, and that a seam must expect copies of a screen's widgets.

### Touch marks

- **A `.reel` shows its taps.** Every `tap` now draws a touch mark on the
  phone's screen where it presses, under the camera, on the frame clock:
  by default Khumio's press (a soft disc that presses in over the first
  fifth, then a ring that spreads as the finger lets go, 0.52 s, in ink).
- **`touches press|fingertip|ripple|none [colour <colour>]`** under a
  `phone` picks the mark: `fingertip` is iOS's grey "show touches" dot
  held for the press, `ripple` a thin ring alone, `none` no mark. The
  editor's inspector has a Touches section (the four styles, ink or
  white); any colour goes in the script.
- **`touch ["<widget>"] at <t> for <t>`**, a new action, draws the mark
  without pressing: a press the film shows but the app is not asked to
  act on.
- **`ReelTouches.touch(elements)`** draws a mark where a seam presses a
  widget itself; only the match on a phone's own screen draws, not the
  copies BlaqReel keeps.

### Stills

- **`stills` warns when words cover the phone.** Each still drawn checks
  every line of words over the frame (a scene's `text` against its own
  phones, a film's `title` against any) against the phone's screen as
  the camera draws it, and warns under the still when one runs more than
  two points onto it; `stills.json` lists them as `wordsOverScreen`.
  Kept stills keep their warnings. Khumio's scan title was caught running
  into the top of the phone.

### Fixed

- **A lifted row's backing covers all it draws.** The backing was the
  size of the row's own box, so an avatar the row paints left of that box
  (Khumio's activity rows) stuck out of it. It now spans every box the
  row's subtree lays out, at most 48 points past the row's own on a side.
- **A lifted field or button no longer shows twice.** Buttons, words and
  fields leave their original by default, so one lifted off its slot
  showed on the screen twice (Ask's two input bars). A part whose path
  moves it (any `move` key with x, y or z not 0) now leaves a ghost by
  default (a photo a gap), the inspector says so, and `lsp --check` warns
  when `leave original` is written on a part that moves.
- **A part the app builds later can lift.** Parts were found only when a
  scene mounted, so a widget the app makes later (Say it's rows as the
  words are heard, Ask's chart once it answers) failed the scene with
  "never found its parts in 20 s". A part now has to be on its screen
  only from its `lift at`: it is looked for every frame until then, the
  render waits for it on the frame it is due, and fails naming the part
  and its lift only when it is still missing then.
- **`tap` reaches the app.** A tap was sent to the window at the point the
  camera drew its widget, and in a render the panel laid over the stage
  took every press (a stage larger than the window lost the rest), so no
  key or button ever reacted. A press is now hit-tested in the screen's
  own points against the app's screen alone (`ScreenPresses`), so words
  over the frame, lifted copies, the editor's handles and the window's
  size no longer stand in the way; a hidden phone's screen takes presses
  too. A tap's words match exactly before they match as a part (a
  keypad's `"1"` is its key, not `R100`). Khumio's keypad keys R412.30
  from six `tap` lines.
- **A screen brought close draws whole.** Under a close camera a live
  screen lost its right-hand values, its lower rows and its tab bar: the
  flat picture `FlatTransform` lays on the camera was drawn up to three
  times its size, and the engine culls what is drawn under the picture's
  filter to the clip above it as if the filter were not there. The
  picture is now never drawn larger than that clip keeps, so a whole
  screen is drawn once over and only a part small enough to fit is
  drawn larger.
- **A lifted row keeps its first and last letters.** A part with no
  background of its own lifts on the colour it sat on, in its card's
  corners; that backing clipped the row too, and a row runs to the edges
  of its slot, so its corners' letters were cut ("ating out", "R1,50").
  The backing is now painted behind the row, not clipped around it
  (`LiftBacking`), and `test/lift_backing_test.dart` checks a lifted
  row's corner pixels are drawn.

### The brief

- **The skill asks before it builds.** Before the dependency, `init`,
  `voice setup` or any build, the agent asks round 1: how much the person
  wants to decide ("Decide everything for me" skips every later question),
  where the video goes, how long, and voice-over and music. After `init`,
  round 2 offers the app's features by name (one multi-select question an
  area, never a rendered preview), the pace and the look, and under "Ask
  me everything" the scene changes, captions, titles, end card and
  extras. Round 3 is the words. Every question has a "You decide" option
  that says what the agent would pick. Claude Code asks with its
  AskUserQuestion picker; other agents ask the same in chat.
- **`app_reels/brief.md`** keeps each answer and whether the person or the
  agent chose it. A later session reads it and asks again only what the
  person wants to change. Its format, the keys and what each sets in the
  film, the three paces in seconds and the grounds by name are in
  `reference.md` → The brief. `init` never touches it.
- **`dart run blaq_reel brief`** prints and checks the brief (exit 1 when
  it is missing or wrong) and says what it means: the frame size, the other
  shapes, whether `voice setup` is needed, the music, the pace's numbers and
  about how many scenes. `--json` for agents.
- **`dart run blaq_reel brief --features`** lists the app's candidate
  features by area from its source alone (every `…Screen` and `…Page`, a
  kit id and a plain name, the first sentence of its doc comment or the
  inventory's line, its route from `GoRoute`, a `routes` map, `home:` or
  its own `routeLocation`, and the inventory's sheets and dialogs), with
  signing in, the splash and settings last. Nothing is built.
- **`doctor` follows the brief**: with no voice-over its narration lines
  are one ✓, not needed; with one, Python and the Kokoro voice are required.
  The heading is now "Narration (optional, unless the brief wants a
  voice-over)".

### Fast stills

- **Builds are profile builds by default** (`--mode debug` for the old
  one) for `render`, `stills`, `export`, `repeat` and `edit`. Their Dart
  is compiled ahead of time, so a frame draws in about 3 ms where debug
  took 9, with the same pixels: a 600-frame test film was byte for byte the
  same in both. `doctor` reports which modes are built.
- **Frames are hashed natively**: SHA-256 through macOS's CommonCrypto
  (`frameSha256`), the same digest as package:crypto's in a few
  milliseconds a frame where Dart's took about 145. A render spent more
  time hashing its frames than drawing them; the stills' capture is 5×
  quicker.
- **`stills --changed`**: each still in `stills.json` now carries a key,
  the SHA-256 of what its pixels are made from (the film level as drawn,
  the frame, each scene showing with its first frame and the joins beside
  it, the build, swapped grounds, captions). With `--changed`, stills whose
  key is unchanged since the last sheet are read back, checked against
  their hash and kept; only the rest are drawn. Notes, music, cues,
  remarks and the export block change no key.
- **A warm render app for `stills`**: the render app stays up out of sight
  for `--warm` minutes (10) after a call and takes the next call's stills
  as a job over a local socket, reading the film afresh. It holds the
  render lock only while it draws, is watched like a launch (a job that
  stops printing gets it sampled and killed, its lock let go), and quits
  when idle, when its build changes, when a job fails or when its state
  file (`app_reels/out/warm/`) goes. `--warm off` launches cold and tells a
  warm one to quit.
- **The stills' PNGs are written while the next frames draw**, and kept
  stills are read back in parallel.
- **Every `render` and `stills` says where its time went**: a last line
  such as `time: check 0.0 s · launch 0.2 s · warm-up 11.4 s · draw 2.1 s
  · capture 0.4 s · sheet 0.2 s`, and a `timings` block (each stage's
  milliseconds) in the report and `stills.json`.

### Setting up, from a fresh-install rehearsal

- **`init` writes a Mac-path host**: a `prepare`, the screen on
  `Material(type: MaterialType.transparency)`, the app's theme when it finds
  one (a public `static ThemeData` such as `AppTheme.light`, in the app or a
  package it takes by path, or main.dart's `ThemeData(…)` made of Flutter's
  own names), and no font loader or `ready`. An app that draws with
  `package:material_ui` gets material_ui's imports, `MaterialApp` and
  `Material` inside its `MaterialUiCompatibilityBridge`. `ProviderScope`
  comes from `hooks_riverpod` when the app has it.
- **`init`'s kit** sets `type` from the app's fonts (its path packages'
  too, as `packages/<package>/<Family>`) and `palette` from the theme
  (`fromTheme`, or `fromTokens` of its colours for a material_ui theme,
  which `fromTheme` cannot take). It no longer points to the studio.
- **`init`'s colours** come from the colours the source names by role
  (`accent:`, `primary:`, `seedColor: Colors.teal`, `ink:`, `bg:`, …) in
  the app and its path packages, before the commonest-colour guess; each
  guessed one is marked `(guessed)`.
- **`init`'s next steps and `REELS.md` are the `.reel` flow**: the host,
  the kit, `doctor`, `stills`, `render`, `export`, `edit`. The browser
  studio is named only among the older JSON reels.
- **`init --ai`/`--no-ai`** is hidden: it never did anything, and now says
  so when given.
- **`init` keeps the editor package's `blaq_reel` as the app's pubspec
  names it**, and its `pubspec_overrides.yaml` in line with the app's (an
  override of the editor's own is kept). `doctor` flags the two when they
  differ.
- **`blaq_reel edit <film.reel>`** opens the Mac editor on any film,
  building the Mac app first when it is stale; `--wait` stays attached. The
  editor reads the film from `BLAQ_REEL_SHOT` (a define or the
  environment), else `shot:`, else the newest `.reel` in `app_reels/shots/`.
  `blaqReelStudio`'s `shot` is optional, the launcher `init` writes names no
  film, and an untouched launcher an earlier `init` pinned to `first.reel`
  is brought up to date.
- **`export` and `repeat` find the app and its build from the film's
  path**, as `render` and `stills` do, and rebuild a stale build first
  (`--no-build`, `--app` as before).
- **`render <film.reel>` says which JSON-reel options it does not take**
  (`--format`, `--4k`, `--quick`, `--draft`, `--fps`, `--loudness`,
  `--jobs`, …), one line each with why; `--no-audio` and `--reveal` now
  work for a `.reel`. `stills` does the same for `--format`, `--fps`,
  `--lang` and `--hooks`, and its `--at` no longer shows the JSON reels'
  default of 0.5 for a `.reel`.
- **The Mac app takes reel.yaml's `ffmpeg`** (after `BLAQ_REEL_FFMPEG`,
  before Homebrew's), for renders, the editor's sound and an export's
  probe; the commands pass it to every launch.
- **The editor's Render button runs under the watchdog and the machine's
  render lock**, as `render` does, and keeps the launch's output in
  `launch.txt`.
- **A part that matches nothing is named alone**: `a scene never found its
  parts in 20 s: say-it: part SayItRow #3 matches no widget on the screen
  “say-it” (it draws 2 SayItRow, so #3 is past the last)`, or the types on
  the screen with a name like it.
- **`lsp --check` catches a `phone` whose screen `kit.dart` does not
  stage**, as `doctor` does.
- **`doctor` marks an optional thing not there with ○, not ✗** (the Mac
  build, a narration tool), and says what ○ means.
- **`--help` groups the commands**: setting up, films (`.reel`), sound and
  voice, the older JSON reels, tidying up.
- **`dart run blaq_reel` ends the "Running build hooks..." line** Dart
  prints to stderr with no newline, so the command's first line no longer
  joins it.

### Voice-over and captions

- **Kokoro times its own words**, so a film's voice lines get captions and
  ducking with no whisper.cpp, no Homebrew and nothing system-wide.
  `synth.py` asks the Kokoro model for one more of its tensors, the frames
  each phoneme lasts (25 ms each), by appending a protobuf `graph.output`
  to the model as it is loaded; `kokoroWordTimes` lines the line's
  phonemes up with each word spelled alone (Kokoro says "for a" as one
  word), so every written word gets its stretch. The sound is the same,
  sample for sample. `KokoroProvider.timesWords` is now true; the JSON
  reels and hooks skip listening for Kokoro too. An older `synth.py` is
  rewritten by the provider itself.
- **A voiced line is never dropped for want of whisper.cpp.** A recording
  (`take`) or an openai, azure or say line with no whisper.cpp plays with
  its word times estimated from the sound (`estimateWordTimes`: the speech
  shared by syllables, pauses at punctuation), a `!` warning, and a note in
  the render report's `sound.notes`. `<key>.words.json` records `timedBy`
  (`voice`, `listened` or `estimate`); an estimate is made again on the
  next voicing, in case it can be timed by then.
- **`voice setup` fetches only what is needed and says what it costs.** It
  prints each part still to fetch with its size and a time (about 170 MB,
  2 to 12 minutes, for Kokoro), installs Kokoro, and fetches whisper.cpp's
  English model only when whisper.cpp is installed or `--whisper` is given
  (`--no-whisper` skips it), the multilingual one only with
  `--multilingual`. A missing whisper.cpp is a warning: it exits 0.
- **`doctor`** marks whisper.cpp and its models optional, says Kokoro lines
  need neither, and names the Homebrew formula `whisper.cpp` (it was
  renamed from `whisper-cpp`). INSTALL.md gives a user-space build of
  `whisper-cli` into `~/.blaqreel/bin`.
- **`sfx --pad` writes the pad to `app_reels/music/`** (`--out` for
  elsewhere), which git keeps. It wrote to `app_reels/sound/`, which `init`
  ignores, so a film that named the pad rendered without music on a clone.

### Fixed (the look, from a fresh-install rehearsal: `docs/fresh/look-fix.md`)

- **A row lifted out of a list draws as a piece of the app.** A part that
  draws no background of its own (a row of a list) used to lift as words
  floating over a square patch of the page's colour, read outside the
  card it sat in, with its ghost showing through. It now lifts on a
  background of the colour it sat on (read inside its edges), in the
  corners of the card that holds it (else `ReelKit.liftRadius`), and its
  patch keeps that card's corners.
- **What a lifted part leaves keeps the part's shape.** The ghost, gap,
  well and skeleton are clipped to the part's real outline (the
  continuous or circular corners, pill or circle `PartShape` reads), and
  its shadow is cast in that outline, not a fixed squircle.
- **`focus dim` and `focus blur` cover what parts leave.** The patch was
  drawn above the dim, so a ghost showed as a bright, square box on a
  dimmed screen.
- **A zoom-through no longer blacks out the phone**, and no longer fails
  (`a scene never found its parts`) when the next scene has parts. The
  zoom is drawn by each scene's camera, not by scaling its picture, and a
  scene at opacity 0 is still painted (`fadeScene`).
- **`stills` takes one still a join**, at its middle: a scene's own stills
  fall where it shows alone, not three near-identical frames of a join.

### Changed

- **A crossfade reads as one phone.** Both scenes are drawn through one
  camera through the join, eased from the first scene's framing to the
  next's (`SceneShow.camera`, `lerpCamera`), so the phones lie on each
  other and only the screens, parts and grounds dissolve.
- **A status bar on the phone by default.** With no `ReelKit.statusBar`, a
  `.reel` draws `ReelStatusBar` (9:41, the island, signal, Wi-Fi, battery;
  `color`, `time`, `island`, `fontFamily`) over each screen's top inset.
  `const SizedBox()` turns it off.
- **The starter scene and a scene added in the editor leave room for
  captions**: `distance 23.5`, `aim y -0.45`, the phone's foot near 76% of
  the frame's height (a new scene used the bare default, distance 16).
- **Docs**: the caption safe area and the camera's axes in plain words
  (`reference.md` → Framing), the status bar, a row for "a lifted part
  draws wrong", and the skill and `MOTION.md` now steer to `push` or a
  morph when nobody asks for a crossfade, and away from `focus dim`
  (MOTION.md's two contradicting crossfade rules are one).

### Changed

- **The Colour row is now Tint**: one swatch showing the colour at its
  strength over a checkerboard, its hex, and the strength; the swatch
  opens a palette and None.
- **Action clips' times and scroll distances are kept to a millionth** in a
  scene file, like every other number.

- **A shot is now a scene document.** `ShotScript` gave way to `SceneDoc`
  (the same JSON, read as before), `ShotStage` draws from `evaluate`, and
  `ShotActor` plays a scene's action clips into the app for both the
  render and the editor. `ShotPath` moved to `src/doc/path.dart` and gained
  a per-key ease (keys without one keep their even timing).

### Added

- **A scene script renders from the terminal**: `blaq_reel render
  <film.reel>` finds the app's Mac build (or builds it when it is missing
  or older than its sources), launches it in render mode with its window
  out of sight, and writes the MP4 with the film's sound to
  `app_reels/out/render/<film>/`, printing the path and a summary.
  `blaq_reel stills <film.reel>` (`--at`, `--every`, or a handful a scene)
  draws only the frames it needs and writes the stills with a labelled
  contact sheet. Both take the machine's render lock themselves.
- **A watchdog on every render launch** (`render`, `stills`, `repeat`,
  `export` and the editor's Export dialog): a launch that draws no first
  frame in 120 s is killed and launched once more; one that prints no
  progress for 180 s is killed; either way the render lock is let go and
  the reason printed, with the hung app's stacks beside its log.
  `--start-timeout` and `--stall-timeout` set them.
- **Renders keep their window out of sight**: the app never becomes active
  or takes the focus, and stays out of App Nap. `--visible` shows it.
  `init`'s editor window does the same, and an editor window from an
  earlier `init`, left untouched, is brought up to date. `render` and
  `stills` build in `app_reels/editor/` when `init` made it.
- **`blaq_reel init` sets up the Mac editor and 3D renderer** (on a Mac;
  `--no-mac` leaves it out): `app_reels/editor/`, a package of its own that
  depends on the app and on blaq_reel, with a macOS target, Flutter GPU on,
  no app sandbox and BlaqReel's window, the app's assets and fonts listed
  again through links; the launcher `app_reels/editor_main.dart`; and a
  starter scene, `app_reels/shots/first.reel`. A new kit stages the app's
  home when `lib/main.dart` names one. Running it again adds only what is
  missing (a dev dependency the host now imports, a new asset folder).
- **`blaq_reel doctor` checks the Mac path**: macOS, a Metal GPU, Xcode and
  its command line tools, Flutter 3.47 or newer, FFmpeg with libx264, and
  the editor package (its dependency on blaq_reel, macOS target, Flutter
  GPU, entitlements, window, launcher, scenes against the kit, packages,
  build). Each line is ok or missing with its fix; it fails when something
  required is missing; `--json` for agents. Off a Mac it says 3D rendering
  needs one, and what still works.
- **The editor opens on a scene that is not there yet** by writing the
  starter (the kit's first screen); a phone whose screen the kit does not
  stage shows how to stage it instead of failing.
- **Exports** (`blaq_reel export <film.reel>`, and the editor's Export
  dialog): a film's `export` block makes the film in every shape (9:16,
  16:9, 1:1, 4:5, each with per-scene framing nudges), a clip per scene
  with handles, see-through films (ProRes 4444, VP9 alpha) and layers apart
  (ground, phone, app, text), each in its own launch, one at a time,
  checked with ffprobe. `repeat --job <id>` checks one of them.
- **`blaq_reel repeat <scene>`** renders a scene in several fresh launches
  of the built Mac app and fails if any frame differs between them.

### Fixed

- **Renders of a 3D shot differed from launch to launch.** Text under the
  camera's perspective came out 1 to 3 levels in 255 different on its
  edges: Impeller uploads each glyph with padding it never clears, and
  perspective text samples between texels, so leftover memory reached the
  frame. Layers the camera tilts now go through `FlatTransform`, which
  draws them flat (pixel-aligned, oversampled to their size on screen) and
  lays the picture on the homography. The Say it shot is byte-identical
  across launches again, in debug and profile (`docs/step3/determinism.md`).

- **Blurs and shadows on the 3D stage's live layers came out many times too
  wide.** The engine sizes a blur from the paint matrix before dividing by
  w, and the layer's homography had w at about the camera's distance, so
  every `BoxShadow`, `ImageFiltered` and `MaskFilter` blur in a live layer
  (the app's own card shadows among them) spread about 17 times further
  than drawn flat. `StageCamera.layerTransform` now scales the homography
  to w = 1 at the layer's centre, which moves no point.

- **Nothing a line lifts, focuses or moves hangs over the next screen.** A
  lifted part held to the screen change and came down during it, drawn over
  the screen pushing in; a focus let go as the next screen arrived. Now a
  lift is down 0.5 s before the next screen starts to arrive (`liftLand`,
  rising quicker if it must), a focus lets go 0.45 s before (`focusLand`),
  and a camera, lens or part move is home by then, coming back quicker when
  there is little room. A part that `stay`s is gone as its screen leaves.

### Added

- **The scene script: a scene is a plain-words `.reel` file, and the file is
  the project** (step 3; decision Q9). One thing per line, indented under
  what it belongs to: `scene "say-it-lift" 5s`, `camera`, `at 1.2s turn
  -22° tilt 8° ease cinematic`, `phone say-it-live`, `part
  SayItTranscript`, `leave ghost`, `at 2.8s move -40 -110 170 bend 70 -60
  40`, `lift off at 4.4s for 0.8s`, `type "…" at 1.8s for 1.8s`. It holds
  everything the scene document does (camera keys, layers, parts, every
  property, eases, bend handles, presets and their own keys, what a part
  leaves, the screen's focus, action clips, words over the frame, the
  frame, the clock and the ground), with defaults left out and `//` notes
  kept. Every word comes from one list (`ReelSchema`), built from the
  registry that drives the inspector, the presets and the eases, which are
  now pure Dart (`Prop`, `DocEase`, `LeaveBehind`, `PartKind`,
  `ScreenFocus`, `ActionKind`, `DocKey`, `Presets`). From it come a parser
  with placed problems and quick fixes ("Unknown ease “smoth”. Did you mean
  smooth?"), a writer that always writes a scene the same way, autocomplete
  and hover help. `SceneDoc.load` and `save` read and write `.reel`;
  `importSceneJson` turns a JSON scene into one, and the editor does it
  when it opens a `.reel` that only exists as `.json`. Writing a scene and
  reading it back gives the same scene, and canonical text writes back
  unchanged, across 400 random scenes. The format: `docs/scene-script.md`.
  `package:blaq_reel/reel_script.dart` is the pure library.
- **`blaq_reel lsp`**: the script's language server over stdio
  (diagnostics, completion, hover, code actions), and `--check` for files.
  `editors/vscode/` is a minimal VS Code extension: a TextMate grammar
  written from the schema (`tool/vscode_grammar.dart`) and the server.
- **The Mac editor's Script pane**, beside the canvas (Canvas | Split |
  Script). It colours the script, underlines problems with their message
  and a quick fix, offers autocomplete, and reads typing into the scene
  after a short pause. A drag on the canvas rewrites the lines it touches
  and lights them; clicking a line selects its layer, key, preset or clip,
  and the selection finds its lines. One undo history covers both. Saving
  writes the script (with its notes); a change to the file on disk is read
  again. Render refuses a script with an error.
- **The viewport zooms and pans**: Fit (the default), the wheel or a pinch
  about the pointer, − and + buttons, and a pan with two fingers, the
  middle button, or a drag outside the frame while zoomed. ⌥-wheel moves
  the view camera nearer, as the wheel did.
- **The timeline zooms and scrolls**: ⌘-scroll or a pinch, − + Fit, a
  sideways scroll and a scroll bar; the ruler's ticks follow the zoom,
  down to frames. Drags snap to other keys, preset and clip edges, the
  playhead, the scene's ends and whole frames, with a guide and a note of
  what it snapped to; ⌘ drags freely. Shift-click diamonds or drag a box
  over empty lanes to pick several keys; dragging one moves them all
  (`EditorController.moveKeysBy`), Delete takes them all away.

- **Direct manipulation in the Mac editor's viewport** (step 2, part 2).
  The selected part or phone carries a 3-axis handle drawn in true
  perspective from the camera: red, green and blue arrows move it along x,
  y (up the screen) and z (toward the viewer), rings turn it, a corner
  square sizes it, each keyed at the playhead. The selected part's path
  runs from a dashed ghost of its slot through a diamond at each key, with
  a dot every tenth of a second; each key has bend handles (hollow until
  used) that bend the curve, smooth through a middle key unless Alt parts
  them. Diamonds drag a key in 3D in the plane facing the camera, and the
  part itself drags the key at the playhead. Onion skin shows faint copies
  along the path. "Detach a widget" offers the app's own widgets under a
  click and makes the chosen one a part (lifting at the playhead, leaving
  its kind's look). Dragging empty space orbits a view camera of the
  editor's own (Front, Side and Top views, back to the shot camera, or key
  the shot camera to the view); the wheel moves it nearer. Every edit is
  undoable (Undo and Redo, ⌘Z and ⇧⌘Z), one step per drag.
- **`ViewSpace` and `LayerSpace`** (`package:blaq_reel/stage3d.dart`):
  screen points to 3D and back under the stage's camera (projection, the
  ray through a point, meeting a plane or a line), and a layer's position
  values to world units and the axes it turns about.
- **`SceneDoc.assign`**, to put a scene back in place (undo).
- **`BLAQ_REEL_REBUILD=<folder>`**: the editor rebuilds its shot by hand
  from an empty scene with real pointer events, saves it and, with
  `BLAQ_REEL_TOUR_RENDER=1`, renders it.

- **A scene as a document, and the scene at any moment** (step 2 of the
  native editor; `package:blaq_reel/doc.dart`, no flutter_scene). A
  `SceneDoc` holds the frame, the clock and its layers: the camera, the
  phone with the app's screen live on it, the parts detached from that
  screen, and words over the frame. Each layer has keyframes by property
  (position, rotation, scale, opacity, colour, blur and corners; the
  camera's orbit), each arriving by one of four eases (Smooth, Cinematic,
  Spring, Linear); presets dropped on it (Rise in, Fade out, Pop, Slide,
  Fly in, Lift off), each with its own editable copy of the keys; and app
  actions (type, tap, scroll) as clips on its row. A part also has its path
  and what it leaves behind (Original stays, Ghost, Gap, Soft well,
  Skeleton; the default by kind of widget), and the phone a "Focus" for the
  rest of the screen. `evaluate(scene, t)` is pure and gives everything the
  stage draws. It is saved as JSON, the step-1 shot file extended (`"format":
  2`); step-1 files still read, their typing becoming a clip on the part's
  row. 42 tests.
- **The editor** (`package:blaq_reel/editor.dart`, `blaqReelStudio`): a Mac
  window with Layers, the live Viewport (the 9:16 frame, the selection, the
  selected part's path), the Inspector (values with keyframe diamonds, eases,
  presets, what a part leaves, the screen's focus, action clips) and the
  Timeline (a ruler and playhead, diamonds to drag in time, preset blocks
  and striped action clips to move and trim). When the playhead is let go
  the app is replayed on the frame clock from the start to that frame, so
  the preview is the frame that renders (within 2/255 per pixel). Save, Read
  again, and Render, which renders the saved scene in a launch of the same
  app. `BLAQ_REEL_TOUR` walks it with real pointer events and writes a
  picture per step.

- **A frame clock for rendering inside a running app** (step 1 of the
  native editor; `package:blaq_reel/clock.dart`, no `flutter_test`).
  `FrameClock` is a binding that holds the app's frames and steps them at
  exact times: every ticker, animation and app timer follows it, and the
  window's focus, input and text-input system are kept out of the frames.
  `captureFrame` reads the stage's pixels, and `FrameEncoder` writes H.264,
  ProRes 4444 or VP9 with alpha. In the macOS spike (`spikes/clock/`,
  `docs/step1/clock.md`) three launches gave byte-identical frames, with a
  blur, a shadow, a picture and a flutter_scene cube in them.
- **A shot: a live screen on the real 3D phone, rendered on the frame clock**
  (step 1 of the native editor; `package:blaq_reel/shot.dart`). A shot is a
  JSON script (`ShotScript`): camera keyframes, the parts of the screen that
  lift, each along a `ShotPath` (keyframes joined by cubic beziers whose
  handles bend the path, walked at a continuous speed), the ghost a part
  leaves in its slot, and words fed through one of the host's cues.
  `ShotStage` draws it on the 3D stage: the app's screen live on the glass,
  each part a live copy of the screen's own widget in front of it.
  `blaqReelShot` opens it in the app's Mac build, live, or renders it to
  H.264 or see-through ProRes 4444 and quits (`docs/step1/shot.md`).

- **Several lifts, moves, pills or counts on one word.** `"move": [{…},
  {…}]` fires every item on the word, each with its own part, motion and
  `delay`, so several parts of one screen move together; the plan numbers
  them with `n`. In the studio a word offers another lift or move however
  many it has, each is a pill of its own in the line's inspector and a row
  of its own in the timeline, and adding one from the preview no longer
  says every anchor is taken.
- **The preview is a stage of parts.** With **Parts** on, click a part to
  pick it and Shift-click for more; drag picked parts to where they move
  to, drag a corner to size them, nudge with the arrow keys, each one undo
  step. Every picked part is a `move` on one word, drawn dashed where it
  lands. The inspector arranges them (Lift, Spread, Fan, Pop, Zoom, Stack)
  with a stagger, sets how long they take, hold and ease together, orders
  them front to back, and opens each part's place, height, size, angles,
  delay and length; their rows light up on the timeline, where their
  timing points drag. The stage offers smaller parts too (chips, small
  buttons, icons, lines of text), not only cards (`mapScreen(small:)`).
- **A new studio editor, in React.** The studio serves a React + Vite app
  (`blaq_reel/editor/`, built into `lib/editor/`) at `/`, with everything
  the hand-written editor did: the live and rendered preview with marks to
  drag and parts to pick, the script, the inspector for every piece (slider
  rows for every motion value, a real colour picker, gradient backgrounds),
  a new timeline of grouped tracks (look, scenes, words, media, actions,
  motion rows with points to drag, the take's waveform, beats, effects)
  with right-click menus, the library (screens and inventory, looks with
  real frames, motion, text styles, voices, audio, media with drag and
  drop), voicing, drafting and translating with Claude Code, renders,
  stills, languages and hooks. Edits show live, save themselves and undo
  with ⌘Z; a drag is one undo step. The hand-written editor stays at
  `/old`, and at `/` with `studio --old-editor`.
- **Sliders in place of number boxes.** Every range in the studio's panels
  is a slider row: its name on the left, its value on the right, filled to
  the value (from zero, for values either side of it). Drag anywhere on the
  row (Shift for fine steps), use the arrow keys, or double-click to type.
  A camera, lens or part move's values and timing are sliders too: an unset
  one says what it does (`0 · at rest`, `to its line's end`), and typing a
  list sets its keyframes.
- **Drag a scene's edge to hold its screen longer.** Each scene on the
  Scenes track has a handle on its right edge (the transition chip now sits
  on the track's top edge, out of its way). Dragging it sets what ends the
  scene: the pause after its last line when the next line brings the next
  screen; when a word sends it, that `go`'s new `delay` and the line's pause
  together; for the end card, its new `end.hold` (seconds, never shorter
  than the card needs).
- **Motion on a word: `camera`, `lens` and `move`.** Three actions that
  move things as keyframes, the way a motion designer would: the camera
  zooms, turns, tilts, rolls and travels on top of the look's own; the
  lens changes which depth is sharp, how soft the rest goes, or blurs
  everything for a focus pull; any part of a screen moves in 3D (across,
  toward the camera, turning, growing, fading), its place left open. A
  value is where it goes; a list is every keyframe it passes through. Each
  takes `for`, `ease` (`cinematic` by default: no jolt as it sets off or
  stops), `delay`, `hold`, `back` and `stay`, and a later move takes over
  from an earlier one under way. A move written wrongly stops the plan
  with what to write instead. In the studio they are the **Motion** track:
  a row for the camera, the lens and each part moved, every move a bar
  with a diamond at each keyframe, its start and end dragged for its delay
  and hold, and an inspector for its values, ease and timing; a part's
  menu offers **Move it in 3D**.
- **A live preview in the studio.** The editor's preview is the real reel,
  drawn in the page as you play and edit: the app's own screens, the look,
  the lifts and the words, at the browser's frame rate (60 fps on the
  promo reel, against 5–8 for the renderer's frames). The studio builds the
  app's `app_reels/live.dart` for the web (written for it when missing) into
  `out/studio/live/` and serves it at `/live/`; an edit goes into the
  preview as it is made, before it is saved, and a change to the app's code
  builds it again while the last build stays on screen. Every file the reel
  reads comes through the studio's read-only `/api/fs`. Live is the
  preview's first mode, beside Sketch and Render, which shows the
  renderer's own frames as a check. `package:blaq_reel/live.dart` holds
  it; a `ReelHost` gains `prepare`, what `ready` loads without a tester.
- **A timeline in three groups.** Video (the scenes, the look as a strip
  over them, and a chip at every screen change), Layers (captions, and
  actions as bars from start to letting go, packed in rows) and Audio
  (voice, music, sound). A chip opens a picker of push, morph, zoom
  through, cut and fly, each with a moving thumbnail, and the change plays
  in the live preview at once; dragging an action bar's end sets its
  `hold`, a lift's start its `delay`. With no voice, the captions keep the
  pace and the Reading lane is gone.
- **A media bin.** The Media panel offers the app's logos (the
  catalogue's drawing of each, in dark and light, which draws itself on)
  and the pictures in `app_reels/media/`, with **Add a picture**. Drag one
  onto the preview, or drop a picture from the computer, and it becomes an
  entry in the spec's `media` where it was dropped, at the playhead, for
  three seconds; it shows on a Media track, where it moves and trims, and
  on the frame, where it drags and resizes like the logo (each spec
  picture is marked `media.<index>`). Its inspector sets when it comes and
  goes, its entrance, in front or behind, its fit and opacity.
- **The reel's own colours.** A spec's `colors` sets the background (one
  colour or a top and a bottom), the glow, the type, the accent, the
  highlight band, the box behind the spoken line and the step label's box,
  over every look the reel wears; a background that turns a light look dark
  turns its type to read on it. The spoken line's `words` gains `accent`,
  `marker` and `plate` (`false` for no box). The spoken words' panel
  (click them on the frame) sets their colour, highlight and box, or none,
  each a colour well and the app's own swatches. The Reel panel and a
  look's panel set the background: a gradient editor (click the bar to add
  a colour, drag one along or off, a direction, presets in the app's
  colours), the preview following every drag. A `Backdrop` draws a
  gradient of any number of `colors` at `stops` and an `angle`.
- **Text styles change the words.** Picking one borrows the look's type
  (face, case, size, place) with its reveal and captions, where it used to
  leave the type as it was.
- **A line's own `via`.** How its screen arrives when the line cuts to it
  (no `go` brings it), beside a go's `via`.
- **Parts on the live preview.** The stage's `partsAt` reports the named
  parts of the screens showing and where it draws them; the editor
  outlines them over the live preview, and a click lifts, focuses or taps
  one.

- **`check <reel>`, stills before a render.** One still at every action's
  word time (a narrated reel's own; a reel without a script, its taps and
  named focuses) plus the first and last frames, drawn in one test process
  into `out/check/<reel>-<format>/NN-<action>-<t>s.png` with an `index.html`
  of each still's line, word and action. It reports what the engine can see
  itself and exits 1: a tap or press whose part is not on screen (or is
  off it), a real press that changed nothing, a focus on a part that is not
  there or is scrolled off, the app on its splash after the first scene.
  A press that finds nothing is now also reported by `render`, as it
  happens, where it used to be skipped silently.
- **`render --draft`.** Half size, 15 fps, no motion blur, the Mac's
  hardware encoder when FFmpeg has it (else libx264 `ultrafast`), into
  `out/drafts/`. Finals are unchanged.
- **Formats render at once.** `render -f vertical,wide` (or `all`) runs one
  process per format, up to `--jobs N` (from the core count, at most 3),
  each with its own log (`last-<format>.log`) and its lines tagged, each
  started once the one before is drawing (two builds of one app clash). The
  built-in sounds are written whole before they are put in place, so two
  processes never read a half-made one.
- **A lens keeps the focused part sharp.** While a part is in focus, only
  what is behind it goes through the lens: the part is drawn live (a copy
  of the real widget, clipped to it) and every layer above it, the hand
  and the pointer included, is drawn over the blur, never in it. The
  lens's strength and its focus pull are as they were.
- **Lifted parts open the layout.** A lift with no `hole` of its own leaves
  an empty, softly sunk slot in the colour the screen has around the part,
  and the content near its copy fades back, both as the part rises
  (`Lift.slot: false` keeps the original in place). `Lift.box` does the
  same for a cut of the screen.
- **`hear`.** A narrated action that feeds the anchor's words into one of
  the app's own seams as they are said (`ReelHost.cues`, `speech` by
  default), so the app's own code makes what the line describes: a record
  appears when its words do. Screens start as the app does, not in a
  staged end state.
- **Parts by their accessibility label.** `{"label": "Say it"}`, alone or
  with a `type`, names a part by its `Semantics` label: an icon button has
  no text but has this. `Pick.label` in Dart.
- **The whole app as a screen.** A kit screen can be the app with its own
  router; pressed taps navigate as the app does, and parts are found among
  what is on screen, never on a page the app has covered.
- **Hero cards that rise out of the phone.** A card's `from` starts it
  exactly on its part's place on that phone's screen, at the part's size;
  a phone's `holes` leaves the slot it came from.
- **`hear` in the studio.** It can be added on any anchor, its text and cue
  edited in the inspector (the cue offers the host's own, read from
  `app_reels/host.dart` into the plan's `studio.cues`), and it sits on the
  Actions track like `type`. Sketch marks what the app has heard in a
  dashed strip on the phone.
- **Parts over boxes.** A box drawn on a part the catalogue names becomes
  that part (⌘Z keeps the box), and a point or box on one offers **Use**
  the part in the inspector.
- **Three new checks** for drafts and `POST /api/n/check`: `part` (a box on
  a `tap`, `focus` or `lift` sits on a listed part: the tightest one that
  covers 80% of it, at most three times its size; it names the part to
  use), `cue` (a `hear` on a cue `host.dart` does not offer; skipped when
  the file cannot tell) and `unseen` (a line names a part of its screen but
  nothing on it looks at anything). `hear` is a drafted action, and its
  text, like typed text, writes figures as the app does.
- **Rings, brackets and cutouts take the part's real shape.** A spotlight
  on a part reads the outline its widgets draw (a `ShapeDecoration` or
  `BoxDecoration`, a `Material` or `PhysicalShape`, `ClipRRect`,
  `ClipRSuperellipse`, `ClipPath` with a `ShapeBorderClipper`; the
  outermost one that fits the part to within 2 px) and draws the dim's
  hole, the ring and the brackets with it: a circle round a round button,
  a pill round a pill, a squircle round a squircle card. A part that draws
  no outline keeps the spotlight's `radius`; `Spotlight.fitShape: false`
  keeps it for every part. `map.json` lists each part's `shape` (`kind`
  and `radius`) and, when it has one, the accessibility `label` that is its
  own size.
- **A warning for hand-measured boxes.** `blaq_reel doctor` and `POST
  /api/n/check` (as `warnings`) flag a box on a narrated action (`tap`,
  `focus`, `lift`, `type`'s `into`, `orbit`'s `around`, `count`'s `box`,
  `pill` and `tip`'s `at`), and a `box: Rect.fromLTWH(…)` written out in a
  Dart reel, that overlaps a catalogue part by an intersection over union of
  0.8 or more (`hand-box`). It names what to use instead, by the part's
  unique `{"label"}` or by `{"type", "text", "nth"}`. A warning never fails
  a draft.
- **`skill/blaq-reel/MOTION.md`:** how a reel moves, for agents: the laws,
  BlaqReel's eases with what each is for, the overshoot budget, durations
  by distance, choreography, the camera, transitions, rhythm, speed limits,
  bans and self-checks.
- **Theme-aware grounds.** `ReelPalette` works out every ground's colours
  from the app's own theme: `base`/`baseDeep` (the page's neutral a few
  tones off the page), `surface`, `tint`, `glow`, two `companions` about
  20° either side of the accent (HCT, harmonised to it), `accent`,
  `onAccent`, `ink`, `inkSoft`. From the app's tokens
  (`ReelPalette.fromTokens`), a `ThemeData` (`fromTheme`) or the accent
  alone (`fromSeed`); `ReelKit.palette` passes it, else reel.yaml's brand
  colours make one (with optional `page`, `card`, `inkSoft`, `onAccent`).
  Moods: `match`, `lifted`, `deep`, `bold`. The maths is pure Dart
  (`package:blaq_reel/palette.dart`), so the studio uses the same.
- **`silk` and `mesh` as shaders.** Two moving grounds drawn by fragment
  shaders: `silk` (slow domain-warped folds) and a four-point `mesh`
  gradient, colours mixed in OKLab, each a pure function of time and seed,
  with a CPU fallback. A spec's ground can name a preset and a mood with
  no hexes: `{"preset": "silk", "mood": "match"}`.
- **Grain in the frame.** A still dither against banding and the ground's
  film grain are drawn from a hash of each pixel and the moment, so a still
  matches its frame in the video (the encoder adds noise only when the
  shader cannot load).
- **3D worlds in the app's palette.** Hero scenes can name the palette's
  roles (`base`, `base-deep`, `tint`, `glow`, `companion`…), and a world's
  floor is the palette's deep base, not the page pushed toward the accent.
- `test/grounds_test.dart`: every look's ground, for a butter, a teal and
  a red app, must keep its coloured pixels within 35° of the accent or its
  companions, and sit at least 3 tones off the screens' page.

### Removed

- **The classic studio.** `/classic`, its Library and its builder for
  beats promos (`studio_page.dart`, `builder_page.dart`,
  `animator_page.dart`) are gone, with the endpoints only they used
  (`/api/spec/preview`, `/api/ai`, `/api/styles`, `/api/looks`,
  `/api/meta`, `/api/select`, `/api/render`, `/api/beat`) and the beats
  drafter behind `/api/ai`. A reel written as `beats` renders from the
  terminal; the studio edits reels written as `lines`, promos included.

### Changed

- **The app, in the editor's Screens panel.** What the kit stages, drawn,
  Screens then Components; below it every other screen, sheet, dialog and
  component in `app_reels/inventory.json`, with a search and a kind
  filter, ticked to **Stage with Claude**; **Ask Claude to find it**,
  **Read the app again** and **Draw the screens again** beside them. A
  project with no inventory is read the first time the panel opens. It
  replaces the editor's **Add from the app** dialog and the classic
  builder's picker.
- **Real, the default preview.** Paused, the preview is the renderer's
  own frame at the playhead with every saved edit in it, half size, in
  about a second (`POST /api/n/frame`; asks that pile up while scrubbing
  are replaced, not queued). **Render this line** (R) renders the line at
  the playhead moving, half size and silent, in a few seconds
  (`POST /api/n/range`; a reel's `preview` takes `from`, `to` and a
  `path`, and `stills` a `scale` and a `dir`); with the eye on, it renders
  by itself after each edit, and playback switches to it where it is
  fresh. **Render all** is ⇧R. Sketch no longer wears the look's ground:
  it is flat, so it is never mistaken for the video. What the preview
  shows, and its render buttons, sit in a status row of their own above
  the frame, never over it; the first frame after the studio starts says
  it is waiting for the renderer to build the app.
- **Parts.** The screen flat with every part the catalogue names
  outlined, the ones a move uses marked with the move and its line; click
  one to lift it, focus on it, tap it or press it for real on a line, or
  to give it to the selected move.
- **The timeline edits.** Drag a line's right edge for the pause after
  it; double-click a line to change its words in place; drag a move onto
  another word, in any line; right-click a scene, line, look band, move or
  empty space for pickers of looks, cameras, transitions, text styles and
  moves. A reel with no voice shows a **Reading** lane, and its music no
  longer claims to duck under a voice.
- **Classic's direct editing, on the real frame.** Paused in Real, the
  intro's logo and words, the end card's logo, line and address, and the
  spoken words are outlined where the renderer drew them (each frame now
  reports them: `ReelMark`, `marksIn`, `/api/n/frame`'s `marks`). Click
  one to edit it; drag it to move it (`open.logoPlaces`,
  `open.words.places`, `end.logoPlaces`, `end.lineWords.places`,
  `end.urlWords.places`, `words.places`, per format); drag its corner to
  size it (`logoScale`, `size`, `words.scale`).
- **The intro and end card inspectors.** The intro's lines, how they
  arrive, its length, its logo (which, size, place, zoom) and its words'
  style (size, weight, colour, accent, width, plate, place), with an
  **Intro** clip on the Scenes track and the intro band's look its own
  (`chapters.intro.look`). The end card's line, address (or none), look,
  button, fold, logo (or none), line and address styles, fan, blur, and
  turning it off.
- **The spoken line's own place and size.** A narrated reel's `words`
  (`scale`, `weight`, `color`, `places` per format) moves and sizes the
  spoken line from where the look puts it; edited in the Words inspector
  or by dragging it.
- **A reel with no voice reads at its pace** (`voice.pace`, 150 by
  default: the reading speed it always had).
- **A lift's own motion.** A `lift` on a part can carry `z` (how high),
  `scale`, `tilt`, `turn` and `roll`, over the look's, as Classic's part
  inspector set them; the action inspector has a slider for each and
  **Use the look's motion**. A new part or box for a move keeps its own
  settings (a focus's style, a tap's real press, a lift's motion).
- **Fit a reel with no voice to a length.** Its `length` (seconds, intro
  and end card in) sets the reading speed: the plan solves it
  (`fittedReadingCps`) and says so (`fit: {length, cps, pace}`), and the
  render reads at the same. The reel inspector's **Length** sets it.
- **A lift's timing.** `delay` after its word, `rise` (how long it rises)
  and `hold` (how long it stays up), beside its motion; the Actions track
  draws each lift's and focus's span.
- **Looks compared on the real frame.** The look picker's **Real frames**
  draws the playhead's moment in every look (`POST /api/n/lookframe`, the
  reel wearing each look alone: `specWearing`, now in `looks/mix.dart`).
- **The preview is the live reel.** The frames' renderer keeps the reel
  mounted (`job['live']`) and swaps a changed spec in place
  (`ReelRenderer.swap`), the app's screens carried across by their keys
  instead of built again: a frame at the playhead is about 0.12 s, an
  edit shows in about 0.35 s (from about 1 s and 1–2.4 s). Playing draws
  the live reel at about 10 frames a second, or a rendered video where one
  is up to date. Sketch and the Sketch/Real switch are gone (the flat
  phone stays under Parts), and nothing renders a video until **Render**:
  no line renders after edits. The renderer looks for work every 15 ms.
- **Frames on a renderer of their own.** Real frames and look frames run
  on a second renderer (`jobs-frames`, 400 jobs before it hands over), so
  a frame never waits behind a line or a preview render; a renderer that
  hands over (or falls over) is replaced at once, warm for the next job.
  A drop on the real frame saves and asks for its frame at once (about a
  second), the dragged piece carrying its own pixels meanwhile, its old
  place veiled; the last frame stays up (no dimming, no sketch) while the
  next draws. The line's own render waits until editing stops.
- **The intro on the timeline.** Its lines and its logo on the Words track
  (orange), each where it is on screen (the plan's `introParts`); click one
  to show and select it, double-click a line to change its words. The
  intro inspector lists them with **Show**, and `open.logoFor` sets how
  long the logo holds after the lines.
- **Parts says where they come from.** Parts opens its own inspector: the
  current screen's named widgets (read from the app's screen as the kit
  stages it), the moves on each (click one to edit it), and **+ lift**,
  **+ focus**, **+ tap**. Clicking a part with a move opens the move;
  right-click for the menu.
- Dragging on the preview or the timeline no longer selects page text.
- **Moving grounds in the reel inspector** (pattern, mood, speed, grain,
  variation); **Rename this reel…** in the reel menu; the renders list
  plays a video in place and can clean up older finals too.

- **Renders, in the editor.** Every video in `out/` (watch, open, reveal)
  and **Clean up…**, from the header or the reel menu, where the classic
  Library was.
- The script drafter asks for named parts, with a point or box only where
  nothing can be named; for the camera to look at what each line names;
  and for a `hear` (or `type`) wherever the person speaks (or types), so
  the app makes the result itself rather than a screen staged in its end
  state, with spoken input written in the order the app reads it.
- The skill's narrated workflow sends agents to `MOTION.md` and applies the
  same rules; the examples in the README and `reference.md` hear the words
  and focus a named part instead of typing over and boxing a staged screen.
- Choosing a part in the inspector writes the part as a spec names it
  (`{"type", "text", "nth"}`), with its `nth`.
- A lens follows the focus: while a part is in focus, the sharp zone is on
  it, so a look's depth of field never softens the part being talked about.
- The hero phone has a small round camera hole instead of an island: a
  generic phone.
- A localised host keeps the app's cues.
- **One phone, everywhere.** `Device` has a `bezel` (12) and the kit names
  the one device (`ReelKit.device`): the size and insets its screens are
  captured at, its corners and its bezel. The catalogue writes it into
  `map.json`; the 2D phone's body and the 3D phone are both built from it,
  and a hero job refuses a screen picture that does not fit the device's
  screen rather than stretching it. The 3D phone is the render research
  prototype's: a graphite metal slab with a bevelled rim, black glass, and
  the screen's own continuous corners; its screen shows the status bar.
- **Every look takes its colours from the app's palette.** Looks with hues
  of their own now use palette roles, keeping their structure: SaaS Motion
  (the accent's tint and companions, not sky, lilac and peach), Violet Glow,
  renamed **Night Glow** (id still `violet`: the app's palette taken deep),
  Colour Blocks (the accent's companions, not HSL turns of 150° and 105°),
  Macro Dark, Neon Tech (its neon in the accent's glow and a companion, not
  aqua and blue), Data Panels (the app's greys, not navy), UI Tunnel (not
  indigo and violet), Clean Studio and Caption Pills (a companion, not
  lilac or blush), Shape System, Drawn World (the sun, flowers and wood
  from the palette), Type-led, and the coins of Orbit Rings and Brand Tilt.
  Glass Layers' `mesh` and `butter` grounds lose their fixed coral, lilac
  and gold. **Clean Studio's frames change**: its lilac corner was what read
  as foreign, so `test/goldens/clean-*.png` were regenerated on purpose.
- `sweep` and `rays` light the ground in its glow, never white; `grid`
  draws its floor in the ink at 4–6% and keeps a light ground light.
- Colours are mixed in OKLab where a ground blends them (the mesh, silk,
  palette roles), so midpoints stay colours instead of greys.
- The studio's ground editor offers the app's palettes in each mood (from
  the same Dart derivation, served with `/api/brand`, or the kit's own
  theme once the catalogue has run): no fixed lilac, coral, violet or blue,
  and Generate no longer turns hues at random. It sketches `silk` too.

### Fixed

- A still (and a studio frame, and `check`'s stills) jumped straight to
  its moment drew a part lifted there blank: the copy's own entrances had
  not played. The app's clock now runs on a second before the picture is
  taken, as it has in the video by then.
- The end card's **None** logo drew the wordmark (it wrote no key, which
  means the wordmark); it now writes `null`. The address can be turned
  off (`url: false`). The renders list's thumbnails asked for a video,
  not a picture. A line's pause slider stopped at 3 s while its grip went
  to 8. Picking a look on the intro's band changed the whole reel's.
- **A studio's renderer no longer outlives it.** Stopping the studio
  (Ctrl-C or a kill) stops its renderer, and each studio keeps its own
  heartbeat file (`alive-<pid>`), so a renderer left by a studio that was
  killed outright stops by itself instead of living on the next studio's
  heartbeat and taking its jobs with old code.

## 0.6.0 — 2026-10-17

Narrated walkthroughs and explainers: the script is the timeline.

### Added

- **Narrated reels.** A spec with `lines` is narrated: each line names its
  screen and what is said, words in `[brackets]` are anchors, and `do` says
  what happens on each. Every action fires 0.08 s before its word. The
  spoken line is on screen, each word lighting as it is said, with a step
  label from each line's `chapter`; wide frames put the phone beside the
  line, tall frames put the line on a plate under it. A spec without
  `lines` builds as before. The contract, every key and the plan are in
  `docs/narration.md`; the pure-Dart core is `package:blaq_reel/narration.dart`
  (`narrationPlan`, the script and timing model, `voiceScript`, `ttsText`).
- **Actions:** `tap` (on a part or a point; `press` for a real press),
  `type` (into the real field key by key, or drawn into a box as said),
  `focus` (with `ring`, `brackets` or `spot`), `lift` (a part or a cut of
  the screen), `go`, `scroll`, `count` (a figure counting up in its own
  type), `pill` (with a tick that draws itself), `tip` (a tooltip naming a
  control; `"tips": true` for every tap), `orbit` (chips orbiting the
  phone, a part or a point), `hero` and `clip` (below). `"hand": "cursor"`
  turns the fingertip into a desktop pointer that glides, clicks and turns
  into an I-beam over typing.
- **Line reveals:** `reveal` on the reel or a line: `spoken`, `type`
  (typed behind a caret), `mask` (each word rising from behind its line),
  `swap` (ink, the key words turning to the accent as said).
- **Screen transitions:** a `go`'s `via`: `push`, `morph` (the phone
  folds through a shape into the next screen), `zoomThrough`, `cut`, `fly`
  (one camera flying between screens waiting in space).
- **The end card:** `end.morph` folds the phone into the logo's own shape
  and flies it to where the logo lands; `end.cta` adds a button under the
  line that rises in and is pressed, its address under it.
- **24 looks.** A look decides the ground, type, phone, camera, moves,
  props and end card: Clean Studio (the default), Glass Layers, Kinetic
  Launch, Dark Glow, Story Ad, Step Cards, Type-led, Full-bleed UI, SaaS
  Motion, Violet Glow, Colour Blocks, Type Wall, Spotlight Guide, Brand
  Tilt, Caption Pills, Macro Dark, Word Cards, Shape System, Neon Tech, Data
  Panels, UI Tunnel, Drawn World, Orbit Rings and Hero 3D. Mix them by
  chapter (by name, or `hook`, `steps`, `payoff`, `intro`, `end`), by line,
  by format, and slot by slot with `borrow` (`camera`, `ground`, `type`,
  `device`, `hand`, `focus`, `reveal`, `transition`, `captions`). A light
  ground handing to a dark one wipes in from the phone. Unknown ids fail,
  naming where. `looks --narrated` lists them; `looks <reel> --narrated`
  compares a reel in each. `docs/looks.md` shows them;
  `docs/contributing-looks.md` says how to add one.
- **The engine for looks:** a lens (depth of field over the whole frame,
  with bloom), a one-take camera (`fly`) along a look's path, lifts that
  fly out as callouts or fan out as cards, a grid of the reel's phones, a
  phone held back until the payoff, a screen filling the frame, props that
  read the script's moments, end colours, and bundled fonts (Anton, SIL OFL
  1.1, loaded for every render).
- **Voices.** `voice <reel>` voices the script, joins the lines with their
  pauses into one take (`app_reels/voice/<reel>/take.wav`) and finds when
  every word is spoken (`timing.json`): with **Kokoro** (free, local,
  Apache-2.0; the default), **OpenAI** (`gpt-4o-mini-tts` reads `voice.tone`
  as instructions; `tts-1-hd`, `tts-1`), **Azure AI Speech**, **ElevenLabs**
  or the macOS voices (drafts only). Keys come from the environment only
  and are never written to a file, log or error. Lines are cached by their
  words; `--line N` voices one again. `voice.names` helps the listener
  spell names.
- **Script only:** `script <reel>` writes a voice script for a person or
  any voice tool (target times, the screen, anchors in capitals, pauses),
  `tts.txt` for pasting into a voice tool, and an estimated timing;
  `align <reel> --audio take.wav` listens to the recording and times the
  script in it.
- **Silent click-throughs:** `"timing": "read"` paces each line for
  reading.
- `voice setup` installs the free local tools once per machine: a Python
  environment for Kokoro and its models, and whisper.cpp's English and
  multilingual models (checked against their SHA-1), in `~/.blaqreel`.
  whisper.cpp itself comes from Homebrew or a build. `doctor` reports all of
  it, and whether each API key is set, under "Narration (optional)".
- **Draft the script:** `draft <reel> "<brief>"` and the editor's **Draft
  the script** ask your own Claude Code for a narrated script from the
  app's screens and copy (`--arc walkthrough|explainer`, `--length`,
  `--pace`, `--tone`, `--format`, `--from` to revise), check it against the
  app (screens, parts, anchors, words for numbers, length), send it back
  once with its problems, and write it with what is still wrong.
- **The editor:** `studio` opens on a new editor for narrated reels, where
  the script is the timeline: a library (screens, script, the looks as
  moving previews, motion, text styles, voices, audio, media, AI), the
  preview (a live sketch, or the rendered preview in step with the
  timeline), an inspector, and tracks for the look, scenes, voice (with
  the take's waveform), words, actions, music and effects. The Library and
  builder moved to `/classic`. Endpoints under `/api/n/`.
- **Sound:** the music ducks 14 dB under exactly the words (0.2 s ahead,
  0.6 s back); the master lands within a quarter of a LU of its level,
  -16 LUFS or `loudness: social` (-14) in reel.yaml or `render --loudness`.
- **Beats:** `beats <track or reel>` finds a track's tempo, beats and bars
  (cached in `app_reels/out/beats/`). `"beats": true` (narrated) or
  `"beatSync": true` (packs) snaps screen changes, look changes and the end
  card to them without moving a word or a tap; `music` takes a map with
  `offset` (seconds or `"auto"`) and `endOnBeat`. The editor's music track
  shows the beats and bars.
- **Delivery:** every render writes `.srt` and `.vtt` captions (narrated),
  a `.chapters.txt` for YouTube when YouTube would show the chapters (and
  the chapters into the MP4), and a `.jpg` poster image drawn by the engine
  (`thumbnail` picks the moment and a title; narrated posters never show
  the spoken line). `--loop FROM-TO` (or `loop` in the spec) cuts a
  seamless silent loop as WebP, GIF and MP4. `--4k` renders 2160p,
  `--quick` a fast look, `--half` a quicker soft one.
- **Languages:** `translate <reel> --to fr,de,pt` translates a narrated
  reel with Claude Code into `<reel>.<lang>.json` beside it: lines for
  speech, anchors on the words the actions land on, typed text and labels
  as the app shows them (from its ARB files). `voice`, `align`, `script`,
  `stills` and `render` take `--lang`; a render in French draws the app in
  French and writes `.fr` files. Kokoro speaks eight languages; others go to
  Azure. The studio's switcher lists and translates languages.
- **Hooks:** `hooks` in a spec are alternative openings; `render --hooks`
  makes one video per hook, voicing only its own lines; `draft --hooks N`
  drafts some to test.
- **3D hero clips:** `hero new`, `hero render` and `hero list` make a few
  seconds of the app's screens and parts on 3D objects (a phone, cards,
  coins, glass, rings), with real depth of field, soft shadows and motion
  blur, rendered in headless Chrome with vendored three.js. Moods `studio`,
  `orbit`, `desk`, `macro`. Played on a word (`hero`), as the opening
  (`"open": {"hero"}`) or as media in any spec.
- **Device clips:** `clip new`, `clip record`, `clip import` and `clip
  list` record the real app on an iOS simulator or Android emulator, driven
  by a Maestro flow written from the script, trimmed to what moved, with a
  clean status bar; the `clip` action plays it inside the phone's screen on
  its word, fading in and out over two frames.
- **Product diagrams:** a `diagram` action explains what the product does
  with copies of the app's own parts beside the phone, timed to the words:
  `collapse` (many rows gather into fewer), `flow` (steps light as they are
  said), `total` (rows stack and a figure counts up from what they show)
  and `compare` (before and after, side by side or wiped). Pieces name every
  match of a part on a kit screen, one part, a whole screen, or a chip. The
  phone makes room, the diagram keeps clear of the spoken line and of words
  a look's props set (`LookProps.keep`, declared by Step Cards and Brand
  Tilt), and it wears the look's colours and type. The editor's action
  picker has **Product diagram**.
- `voice.gain` is applied: the take is mixed at that many dB.
- `doctor` gains optional sections for narration, loops (animated WebP),
  hero clips (Chrome) and device clips (Maestro, simulators).
- The README shows a narrated walkthrough and the looks, with a full
  narrated video in `docs/media/`; INSTALL.md sets up narration, Chrome and
  Maestro; the skill asks how a narrated reel will be voiced and makes it
  end to end.

### Changed

- The repository is public under the MIT licence; the README, INSTALL.md
  and AGENTS.md no longer ask for access to a private repository.
- The README opens on a demo (the first 12 seconds of Khumio's promo, with
  the full 30 seconds in wide and vertical beside it), shows each style
  pack and the studio's builder. The media lives in `docs/media/`.
- AGENTS.md and the README no longer point at Khumio's own `app_reels/`
  folder, which readers of this repository can't see.
- Studio previews are full size (they were half), at a quicker encode.
- A narrated screen change pushes as a phone's navigation does: the next
  screen slides in whole over the last, under one status bar, instead of
  fading over it.
- The screen catalogue and settled logos are captured at 4×.
- A spec's `music` may be a map; `music.offset` starts the track that far in.
- A pill is drawn in the look's type-box colours, so it reads on dark looks.
- `blaq_reel clean` keeps a final's captions, chapters, poster and loops
  with it, and removes them with it.

### Fixed

- Every pack's first scene drew the phone's shadow as a solid block: shadows
  are soft from the first frame.
- `init`'s first cut did not compile: a `// TODO` note swallowed a comma.
- The first frame is held until the host's fonts are in, so a screen waiting
  out of sight no longer overflows in the test font.
- A real press reaches its own screen in every look.
- A line keeps its own look when the look change it brings snaps to a later
  beat.
- The step label is written in the reel's language, and a language is set
  before the host's own pumps.
- Dark Glow's end line keeps clear of its logo in tall frames.
- A device clip's own status bar is filled in when it is cut, so the reel's
  is the only one.
- `looks <reel> --narrated` failed on any look whose end card is Glass
  Layers': narrated looks now have their own define,
  `BLAQ_REEL_NARRATED_LOOK`, which the end card does not read.
- Words are shrunk until they fit the room their alignment and offset
  leave, so a long line no longer runs off the foot of the frame (Colour
  Blocks in wide).
- A hero preset's focus moves to the phone when the object it was on has no
  picture.

## 0.5.0 — 2026-10-11

### Added

- Moves: `GlassMove` on every Glass Layers (and Story Ad) beat. `lift`,
  `scan`, and six new ones: `spread` (pulled apart round the phone, an
  exploded view), `fan` (gathered and fanned like cards), `zoom` (the first
  part comes forward large), `tap` (a finger picks it first), `pop` (one by
  one with a spring, `Ease.pop`) and `orbit` (the camera circles the
  phone). `Lift.to` and `travel` send a part to a place on its screen,
  wherever it was found. Specs take `"move"`; the builder shows each move
  as a small animation to choose from, and the AI picks moves when it
  drafts.
- Each part its own move: `PartMove` (where it lands, height, size, tilt,
  turn, roll, when it starts, whether a scan line reads it), over the
  beat's `GlassMove`, which is now where every part starts from. Specs set
  them on each part (`"to": [x, y]`, `"z"`, `"scale"`, `"tilt"`, `"turn"`,
  `"roll"`, `"delay"`, `"scan"`). Up to six parts lift.
- Words you can set: `GlassWords` (colour, accent, size, weight, reveal,
  timing, anchor, offset, width, plate, behind) for the whole reel on
  `GlassLayers.words` and per beat on `GlassBeat.words`, the beat's over the
  reel's. Specs carry a reel `"words"` style and each beat's `"words"` with
  its timing and a placement per frame (`"places": {"vertical": {"pos",
  "dx", "dy", "width"}}`), so each format keeps its own. `Words` gained
  `offset`, `plate`, `plateBlur` and `behind`; a set width wraps the words,
  and a word longer than a line shrinks the type instead of breaking.
- Moving grounds: `GroundMotion` on a `Backdrop` draws one of ten
  patterns (`GroundPattern`: drift, aurora, breathe, orbit, sweep, bokeh,
  grid, mesh, ribbons, rays) in a palette of its own, at a pace, with an
  optional pulse on the beat and film grain; a ground says whether it is
  light, and the words follow. Specs carry `"ground"` for the reel and any
  beat. The editor draws the same patterns live, picks them from the Ground
  list, and has a Ground panel: pattern, palette (brand presets or any
  colour), light, speed, grain, beat, and Generate (six grounds from the
  brand's colours, or more like the chosen one).
- The Ground step comes before Parts, and the editor has a Ground picker
  that draws each look as the renderer builds it.
- Renders show how far they are: a card over the Library's player and in
  the Preview step (frames drawn, time left, then the sound), a bar under
  the header, and the figure in the status. Preview renders in place and
  plays when done.
- Typing into lifted parts: a part holding a text field takes
  `PartMove.typing` (`PartTyping`: the keys, when, how fast, a tick per
  key), typed once it lands. Specs set `"typing": {"text", "at", "every",
  "sound"}` on the part. The editor's part panel has a Typing section for
  any part with a field, the timeline a bar for it you can drag, and the
  preview shows the keys as they go in. Screen maps mark parts that hold a
  field (`"field": true`).
- Typing goes in as a keyboard's would: each key through the field's input
  formatters, then its `onChanged`, so a money field reads R186.00 and a
  search filters as it goes. Going back in time types it again.
- Lifted parts are live: a copy is rebuilt from the screen's widget as it
  is now, so what changes after the lift (typed text, a figure) shows on
  the part in the air.
- Render beat: the editor renders the beat it shows on its own, with the
  real screens (about half a minute), and plays it over the frame; the
  playhead follows it, and it says when the beat has changed since.
  `POST /api/beat` takes the spec as it stands, the beat and the frame.
- Length: say how long the reel should run (`"length"` in seconds, in
  Brief & style and Preview) and every beat stays while everything plays
  faster or slower to fit; the renderer works out the pace from the reel
  itself, so housemates at 30 renders at 30.0 s. The builder shows the
  beats and about how long each runs, and As made goes back.
- The skill works for any AI agent (Claude Code, Codex, Cursor…): no
  machine paths or tool names, reels written as specs the studio opens,
  everything BlaqReel does now, and an offer of generated media (a
  background, a hand, stickers, a clip) when the agent can make images or
  video. `reference.md` rewritten as a clean reference of the spec, media,
  commands and Dart API. `AGENTS.md` (with `CLAUDE.md` pointing to it) tells
  agents working on BlaqReel to update the skill, README and changelog with
  every change.
- Media: pictures and clips in a reel. `Backdrop.image` (spec `"ground":
  {"image", "dim", "light"}`) puts a picture behind everything, breathing
  slowly; `Media` (spec `"media"` on a reel, beat, intro or end card) sets
  a picture or a folder of frames in the frame, timed, in front of or behind
  the screens, with a move (float, rise, drift, zoom, spin, pop);
  `TapHand` (spec `"hand"`) does the taps with a hand picture, its fingertip
  on the point. `ReelImage` reads and decodes pictures so they draw inside
  the test's clock. `blaq_reel media frames <video>` turns a clip into
  frames. For pictures an AI generates, or any the person has.
- `INSTALL.md`: how any AI agent installs BlaqReel in a Flutter app, step
  by step with a check at each; the README opens with the prompts to give
  it ("Install BlaqReel in this Flutter app by following …/INSTALL.md").
- `blaq_reel media cutout <photo>`: cuts a hand, person or object out of a
  photo into a transparent PNG (Apple's Vision on macOS, compiled once as a
  small Swift tool; `rembg` elsewhere), keeping only a region, solid inside,
  faded where the photo cuts it off, with a phone's dark frame dropped; it
  finds a hand's fingertip and records the photo's credit.
- A tap hand is drawn in front of everything in its scene, lifted parts
  included, in its screen's place: it taps the card it lifts.
- A tap hand is drawn over the screen's edge rather than clipped by it, so
  it reaches in from past the phone; the round fingertip stays on the glass.
- `blaq_reel clean`: clears out `app_reels/out/` (scratch previews, stills,
  pages, thumbnails, stray files); `--finals` also removes older finished
  videos, keeping the newest (`--keep`); `--dry-run` lists what would go.
  The studio's Library has the same as **Clean up…**.
- Where a render went: `render` prints each video's path and a link, and
  `--reveal` shows it in Finder; the studio has **Reveal in Finder** and
  **Open** on a rendered video, and the Preview step lists the reel's
  finals with both.
- Sound: `"sound": "all" | "effects" | "silent"` in a spec, chosen in
  Brief & style and in Preview's Export panel (Music & effects, Effects
  only, Silent). Silent renders with no audio track at all; "No music" had
  left the effects (taps, ticks, whooshes) in. `Reel.withSoundtrack`.
- Fixed: a beat rendered on its own took the reel's length as its own,
  so with a reel set to 60 s one 5.6 s beat played over a minute, in slow
  motion. It now plays at the speed the reel's beats play at; the editor's
  playhead stays within the beat, and its pace reads to two places.
- The intro and the end card keep the seconds they are given: a reel's
  length (or pace) speeds the beats between them up or down to fit what is
  left (`Reel.steady`, `Reel.paceFor`). Housemates at 30 s with its 1.6 s
  intro and 4.7 s end card renders at 30.0 s with both whole. The Length
  control shows the intro, the beats (about how long each) and the outro.
- Logo frames are captured on a canvas twice the logo's box, so an
  animation that reaches past it (the mark's cards before they join) is
  shown whole in the editor rather than cut at the box.
- Logos play their own animation: the kit's logo is built from a clock
  that now starts when it appears (after the intro's lines, half a second
  into the end card), so the mark's cards join on screen rather than before
  it shows. It comes in with a short fade; the studio's zoom, roll and blur
  are an option (`"entrance": "zoom"`). The catalogue captures each logo's
  animation as frames, and the editor plays them. An intro's lines each
  leave before the next comes, and the logo keeps 2 s for itself.
- An intro that says something: `GlassLayers.openLines` (spec `"open":
  {"lines": [...], "reveal"}`) shows up to a few hook lines, one after
  another, large, before the logo (or instead of it). In the editor the
  AI writes them: describe the intro you want, and Claude Code answers with
  lines, a logo, a length and a reveal from the brief, the beats and the
  app's own copy (`POST /api/ai/intro`).
- The intro's and outro's pieces are styled and placed as the beats'
  words are: click the intro's words, the end card's line or address, or
  either logo, and set colour, accent, size, weight, anchor, offset, width
  and plate, or drag them on the preview, per frame. Logos take a size and
  a place; the end card's screens a background blur (0 to 4). Specs:
  `"open": {"words", "logoScale", "logoPlaces"}`, `"end": {"lineWords",
  "urlWords", "logoScale", "logoPlaces", "blur"}`; `"logo": null` is none.
- The intro and the outro are in the editor, either side of the beats:
  on or off, the logo, the length, and for the outro its line, its address
  (the app's, its own, or none) and the screens fanned behind it. Sketched
  from the logos as the catalogue draws them (it now captures every logo,
  in ink and paper, and the app's address); Render renders just that one.
- Specs: `"open": {"logo", "length", "off"}` (or the logo's name, or
  `false`); `"end"` takes `"fan"`, `"off"` and `"url": false`; a beat's
  `"skip": true` leaves it out of the video (the editor's Skip). `GlassLayers.openLength`. `ReelRenderer.preview(scene:)`
  renders one scene of a reel, silent.
- Pace: `Reel.pace` (spec `"pace"`) plays the whole reel faster or
  slower. Every timing scales with it, beat lengths, moves, typing, words,
  transitions and the moving ground, so the beats keep their shape and the
  video gets shorter: housemates at 1.25× runs 54.1 s instead of 67.6 s.
  Cues and voice lines move with their moments; music and voice keep their
  speed. Stills and the studio's timeline read the video's clock. The
  builder sets it in Brief & style and in Preview (0.8× to 1.5×, or any
  value from 0.5× to 2×), and the editor plays at it. Superseded in the
  builder by Length, below.
- Faster renders in the studio: a render worker (`render_test.dart` run
  once with the task `serve`) keeps the app compiled and renders job after
  job from `<out>/studio/jobs/`, restarting when the app's code changes;
  a render it cannot take runs on its own as before. Renders skip
  `pub get` while the packages are up to date. A beat renders in about
  5 s (was 25 s); the 72 s housemates preview in 50 s (was 90–107 s).
- Fixed: live lifted copies wrapped themselves in the host again every
  frame (the app's scopes, its MaterialApp), which slowed long renders to
  a crawl; the wrap is built once and only the copy inside follows the
  screen.
- Layers: `Lift.layer` and `PartMove.layer` (spec `"layer"` on a part)
  stack a beat's lifted parts in an order of their own, whatever their
  heights, so a lower part can sit in front. They swap only among the
  places their heights gave them, so the phone and other screens keep
  theirs. The part panel has a Layer row: where it is in the stack, ↓ and
  ↑ to move it one place, and Auto to stack by height again.
- `GlassLayers.flip` (spec `"flip": true`) swings the beats the other way,
  first one to the left. Fixed with it: a beat rendered on its own from
  the editor swung the way the reel's first beat does, so every
  even-numbered beat came out facing the other way from the editor.
- The editor warns about a part that will spoil the beat (one its screen
  no longer has, or one inside another lifted part, which then shows
  twice) and removes it in one click; and about typing that starts while
  its part is still rising, out of focus.
- The editor's frame picker and safe-zone tick sit beside the frame (or
  above it when the frame fills the width), so the toolbar keeps to one
  row.
- Fixed: anything hidden with `hidden` but given a display of its own
  stayed on screen; the Render overlay darkened the editor's frame.
- The safe zone is off by default, a small tick in the editor's toolbar,
  and shows by itself while the words are dragged.
- The editor's toolbar labels the Ground and Move pickers, and says which
  beats a ground is for with Every beat | This beat (was a "Beat" tick).
- The Preview step is a theatre: the reel centred at its own shape, a
  scrub bar marked at each beat, a chip per beat (click to jump,
  double-click to edit it), and an Export panel that renders finals in any
  set of formats, full or quick. `/api/final` takes `reel`, `formats` and
  `quality`.
- Number fields scrub like a design tool's; `[` and `]` step through
  beats and Space plays or pauses in the builder (the Library's keys no
  longer act while building); chips at the top of the inspector switch
  between the words and each part.

### Fixed (builder)

- Renaming a reel left its old file behind, so it showed twice. A rename
  now moves the file, and refuses a name another reel already has.
- The inspector shrank instead of scrolling, hiding its lower settings.

- Durations on the timeline: the beat's own bar, whose end sets its
  length; each part's bar, whose end sets how long it takes to rise
  (`PartMove.rise`, a part's `"rise"` in ms); and the words' bar, whose ends
  set when they come in and go. The part inspector has a Rise slider.
- The Parts step's timeline editor (Pick parts, then Animate): the real
  frame with its safe zone, a track per part and for the words, an
  inspector for each, dragging and snapping on the stage, and a warning
  with Move clear when the words cover a part. The studio serves the
  brand (`/api/brand`) so the editor sets words in the brand's own face.
- The builder's animator: the beat plays live in the Parts step with the
  renderer's own camera, tracks and eases ported to the page, so what is
  set is what renders. Drag a part to where it lands; set the rest per
  part with sliders, and see it as you go.
- The map lists each part's full size beside what shows of it.
- The builder's Parts step lists every beat along the top.
- "The AI, all of it" keeps the screens the person chose, in order, and
  fills in only the parts, moves and words they left; it chooses screens
  only when none are chosen. It used to replace them.
- The builder reopens the reel worked on last.

### Fixed

- A lifted part that ran on under something (a list under the tab bar)
  lifted whole from the start, hidden rows and all, over the tab bar. It
  now starts as what the screen shows of it (cut by every clip above it,
  the cut edge faded) and opens out to all of it as it rises or travels.
  The map outlines only what shows.
- Lifting part of a text field (or anything holding a GlobalKey) failed
  the render with a duplicate key. A lift now copies the nearest widget
  around it whose keys its copy makes afresh.

- Components: one piece of the app shown on its own, large on the ground
  with no phone around it. `Layer.component` and `Device.bare` draw it
  through the host like a screen, so a `Tap` with `press` really presses it
  (a button goes into its loading state) and anything that animates by
  itself plays on the reel's clock. `GlassBeat(piece: size)` makes a Glass
  Layers or Story Ad beat about one, with its own silhouette as a soft
  shadow; `ReelScreen.component(widget, label:, size:, taps:)` offers one to
  the builder and to specs.
- The builder lists components under the screens, shows them whole (no
  parts to pick), and says which styles show them. The AI's inventory lists
  components too, from the app's shared UI and its showcase, and staging
  registers them with `ReelScreen.component`.
- `ReelRenderer.close`: every task takes the stage down and lets the app's
  pending timers run out, so a pressed button's work never fails a render.
- Slim scroll bars on every page; the Claude Code panel as one chat thread
  behind a floating button that glows while Claude works.

## 0.4.0 — 2026-10-11

The whole plan: engine, tools, packs and skill. Not yet tried on a second
app.

### Added

- Scenes on their own clocks, joined by transitions: cut, fade, swing,
  zoom-through, wipe, rise; `carry` keeps a layer on course through one.
- `Camera.tracks` for a track per property; `Camera.still`; `Track.from`,
  `to`, `hold` and `shift`; `Ease`; `TimeWarp` for slow motion and speed
  ramps; motion blur by frame blending.
- `Motion` on every layer and lift (position, depth, tilt, turn, roll,
  scale, opacity, blur); `Glass` slab edges; `Layer.timed`.
- `Pick`: by type, type name, text, key, nth, innermost containing.
- `Tap` (fingertip, ripple, real presses), `Scroll`, `TypeText`.
- `Words`: letters, words, typewriter and fade reveals, `{accent}` markup,
  marker sweep, wrapping, exits.
- `Soundtrack`: music, voice-over with ducking, cues from taps, typing,
  words and transitions, built-in sounds and a placeholder pad synthesized
  by FFmpeg, loudness normalized to −16 LUFS.
- Formats: portrait 4:5; every pack lays out for all four.
- Style packs: `GlassLayers`, `KineticLaunch`, `DarkGlow`, `StoryAd`.
- `blaqReelMain`, the app's test entry; `describeReel` for timelines.
- The CLI: `init` (surveys the app: fonts, colours, screens, state
  management), `doctor`, `list`, `stills`, `render`, `studio` (browser
  scrubber with live re-render and stills), `sfx`, `voice`.
- The `blaq-reel` Claude skill.
- The studio's library: every reel in every format and every rendered
  video, side by side; watch any finished video with its timeline, switch
  which reel is previewed live, render finals from the page.

- A guided flow: `map` (every screen with each featurable part numbered,
  named as the app names it, with its `Pick`), `looks` (one moment on every
  ground), `storyboard` (a frame per scene with notes); each page ends in a
  note to copy back. The skill walks through the five steps.
- Grounds per beat: `GlassBeat(look:, ground:)`, crossfading between beats;
  `GlassLayers(ground:)` for colours of your own; six looks (ink, mesh,
  butter, studio, grid, echo); `Backdrop(floor:)`; `Layer(ignoreFocus:)`.
- Claude Code runs stream: every AI task the studio starts shows live in a
  panel, with its steps, the files it changed, and its resumable session.
- The studio's builder: Brief, Screens, Parts, Story, Ground, Preview,
  saving each change to `app_reels/specs/<name>.json`; `ReelSpec` builds
  any pack from that data, finding parts by the names the map gives them;
  `ReelKit` and `ReelScreen` are how an app offers its screens and logos;
  the `catalogue` task draws every kit screen with its parts; AI drafts of
  the words, or of the whole reel, through Claude Code.
- `Sweep`: a scan line over a lifted widget (`GlassBeat(sweep:)`), which
  rises larger so the reading shows; `Words(fit:)` keeps a beat's word on
  one line.
- A depth band on the camera (`depth`): every lifted card stays sharp.

### Fixed

- A test pump draws only scheduled frames, so lifts could go unfound when
  nothing else on screen was animating; the stage now asks for frames.

## 0.1.0 — 2026-10-11

### Added

- The proof engine: `ReelClock`, `Track` and `Keyframe`; `Format`;
  `Camera` and `Shot` with perspective; `Layer` and `Layer.screen` on a
  `Device`; `Lift`; `Words`; `Backdrop` and `Glow`; `ReelStage`;
  `ReelRenderer` (stills, H.264 through FFmpeg); `ReelHost`, `ReelConfig`.
- First use: Khumio's five-second proof.
