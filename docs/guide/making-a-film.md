# Making a film

A film goes from questions to a finished MP4 in five stages. Each one ends
in something you can see, and nothing heavy runs until you have seen the
one before.

| Stage | You see | Made by |
| --- | --- | --- |
| 1. The brief | a few rounds of questions | `app_reels/brief.md` |
| 2. The storyboard | a page that plays the film | `storyboard <film>.reel` |
| 3. Stills | a contact sheet from the real app | `stills <film>.reel` |
| 4. The render | the MP4 | `render <film>.reel` |
| 5. The rest | other shapes, clips, layers | `export <film>.reel` |

## 1. The brief

The agent asks before it builds anything. Every question has a "You
decide" option.

- **Round 1:** how much you want to decide (`asks`: everything, the key
  choices, or nothing), the shape (`9:16`, `16:9`, `1:1`, `4:5`, several,
  or all), the length (5 to 180 seconds) and the sound (voice and music,
  music only, voice only, none). The sound effects (`cues`) start at a
  tick on each tap and nothing else; say if you want more (`some`, `full`)
  or none.
- **Round 2:** the features by name (read from the app's own screens with
  `brief --features`), the pace (`calm`, `steady`, `punchy`), the style
  (`device showcase`, `words-led launch`, `component story`,
  `walkthrough`, `mixed`), the look, and the music: a free track found for
  the film, a file of your own, or a placeholder.
- **The words** are never asked about in a question picker, which could
  not show them. With "the key choices" they go straight into the film and
  you read them on the storyboard. With "everything" they come as a plain
  message, written out in full, for you to reply to.

The answers stay in `app_reels/brief.md`, marked `(person)` or `(agent)`,
so the next film starts from them. `dart run blaq_reel brief` checks it.

### Music

| `music` | What happens |
| --- | --- |
| `find` | The agent finds a free track that allows commercial use (Mixkit, Pixabay, FreePD, Incompetech), at a tempo for the pace, and records it with its licence in `app_reels/music/CREDITS.md`. |
| a file | Your own track, copied into `app_reels/music/`. |
| `pad` | A placeholder pad, `sfx --pad <seconds>`, to be replaced. |

## 2. The storyboard

Straight after the questions, before anything is set up or built, the
agent writes the film as a `.reel` scene script and its storyboard:

```bash
dart run blaq_reel storyboard app_reels/shots/launch.reel
```

It takes a moment: nothing is built or launched. The page,
`app_reels/out/board/launch.html`, has:

- **A player** for the whole film, with its music: the camera's moves,
  the phones, the words arriving, the app's actions (typing, taps, lifts,
  pills, scans), the joins and the voice as captions.
- **A panel a shot** that plays when clicked, saying what the app does,
  the camera, the words, the voice, the sounds and the join.
- **A switch for each shape** the film is exported in.
- **A note box on every panel** and a button that copies them all.

At first the screens are placeholders with their names: the board is
there to show the story and the movement, minutes after your last
answer. While you read it, the agent builds a Mac copy of the app, draws
its real stills and a quick draft of the film (`render --draft`: half
size, 15 frames a second, no motion blur), and writes the board again:
then it shows your app's real frames, its player plays the draft, and a
click on a panel plays that shot. Before you see the page, the command
checks it (typing with no field, words over the phone or off the frame,
in every shape) and the agent fixes what it finds. You only see a board
that works.

You say yes, or leave notes and get a new board. The storyboard comes
first for every film and every edit, whatever the brief's `asks` says;
only you can skip it.

## 3. Stills

The agent sets the app up straight after the questions (`doctor`,
`init`, the host and the kit, the seams that let a film type and tap),
starts the build while it writes the script, and draws stills from the
real app while you read the board:

```bash
dart run blaq_reel stills app_reels/shots/launch.reel
```

The first run builds a Mac copy of the app in `app_reels/editor/`, which
takes minutes; after that only changes rebuild it. The stills, four a
scene and the middle of each join, go to
`app_reels/out/stills/launch/` with `contact.png`, the agent's check of
the film (about 20 s for 60 s of film); the storyboard shows them. You
give notes; the agent changes the script; `stills --changed` draws only
the scenes that changed, and the board shows them again.

## 4. The render

```bash
dart run blaq_reel render app_reels/shots/launch.reel
```

The Mac build plays the film on a fixed clock, frame by frame, out of
sight, and FFmpeg encodes it with the music, voice and sound cues mixed.
The film is `app_reels/out/render/launch/launch.mp4`.

While it runs it says how far it has got:

```
  drawing  211/900 frames  23%  ·  13 frames/s  ·  0:52 left  ·  0:40 so far
```

The same is kept in `progress.json` beside the MP4, and the end says the
frames, the length, the time taken and the speed.

## 5. The rest

The film's `export` block lists what else to make: the other shapes,
each scene as a clip with handles, a see-through version, the layers
apart.

```bash
dart run blaq_reel export app_reels/shots/launch.reel --list   # what it would make
dart run blaq_reel export app_reels/shots/launch.reel          # make them, each checked with ffprobe
```

## How the Mac is looked after

- **A busy Mac is caught first.** Before a render, stills, an export or a
  repeat, BlaqReel looks at what else is using the CPU. When other
  programs hold half its cores, or three cores on a small Mac (an
  editor's Dart tools are the usual cause), a final render, an export or
  a repeat stops, names them in plain words with what frees each, and
  exits 3. `--busy go` renders anyway. Stills and drafts take seconds, so
  they only print a note and go on.
- **One render at a time.** A machine-wide lock queues the next one.
- **Nothing hangs.** A build that does nothing for five minutes is stopped
  and made once more; a launch with no first frame in 120 s, or silent for
  180 s, is killed and tried again.
- **The window stays out of sight** and never takes the focus.

[Commands and formats](../../skill/blaq-reel/reference.md) has every
option, and [The scene script](../scene-script.md) every line.
