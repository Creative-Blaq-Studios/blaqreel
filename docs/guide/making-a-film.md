# Making a film

A film goes from questions to a finished MP4 in five stages. Each one ends
in something you can see, and nothing heavy runs until you have seen the
one before.

| Stage | You see | Made by |
| --- | --- | --- |
| 1. The brief | a few rounds of questions | `app_reels/brief.md` |
| 2. The draft | a quick render of the film on a page you leave notes on | `render <film>.reel --draft` |
| 3. Stills | the agent's contact sheet from the real app | `stills <film>.reel` |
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
  not show them. They are written after the film is planned: a few lines
  in the film's order, never one per feature. With "the key choices" they
  go straight into the film and you read them in the draft. With
  "everything" they come as a plain message, written out in full, for you
  to reply to.

The answers stay in `app_reels/brief.md`, marked `(person)` or `(agent)`,
so the next film starts from them. `dart run blaq_reel brief` checks it.

### How a film is planned

Your features are the film's material, not its scenes. The agent groups
them into acts (one or two for 30 s, three or four for 60 s), each act one
continuous take, and gives each feature one to three beats of about 2 s
(at a punchy pace) inside it. Words lead some beats on their own, a piece
of the app goes on alone in others, and each beat grows out of the last:
a card becomes the next, words hold a piece of the app, the camera goes
into a part. Slides and cuts come only between acts.

The plan sits at the top of the film's script: what the film says in one
sentence, what the first moment shows, what travels through it, and a row
a beat. `review` checks the script against it: beats that run too long, a
phone with a caption over it most of the film, changes that carry nothing,
phones that park, a background you can't see move. The review page shows
you the plan above the draft.

### Music

| `music` | What happens |
| --- | --- |
| `find` | The agent finds a free track that allows commercial use (Mixkit, Pixabay, FreePD, Incompetech), at a tempo for the pace, and records it with its licence in `app_reels/music/CREDITS.md`. |
| a file | Your own track, copied into `app_reels/music/`. |
| `pad` | A placeholder pad, `sfx --pad <seconds>`, to be replaced. |

## 2. The draft

Straight after the questions the agent sets the app up (`doctor`,
`init`, the host and the kit, the seams that let a film type and tap),
starts the build the film renders in, writes the film as a `.reel` scene script
while it builds, and checks the script:

```bash
dart run blaq_reel review app_reels/shots/launch.reel
```

The check takes a moment (nothing is built or launched): typing with no
field, words over the phone or off the frame, the phone out of the
frame, in every shape. The agent fixes what it finds, then draws a quick
draft of the whole film, its stills first:

```bash
dart run blaq_reel render app_reels/shots/launch.reel --draft --stills
```

A draft is the real film at half size, 15 frames a second, without
motion blur, with its sound: about 30 seconds for a 60-second film. When
it is done the command writes the review page,
`app_reels/out/review/launch.html` (on an iPad or a phone, the agent
serves it with `review launch.reel --serve` and gives you a link: the
Mac's Tailscale name, or its address on your Wi-Fi):

- **The draft on a stage**, as large as the screen allows, with the
  timeline in sight under it. On a wide screen the stage is 16:9, so a
  film of any shape plays on it whole; the switch over it makes the
  stage 9:16, 4:5 or 1:1 (the film always whole, a blur of it round the
  edges where an export would grow its ground). A shape the film was
  exported in plays that export. Full screen (F) keeps the stage's
  controls over the picture.
- **One timeline**: a strip of the film's frames cut into its scenes,
  the sound's waveform under it, the acts as chips, and a pin for each
  note. Scrub it, step a frame (←/→) or a second (Shift+←/→), or play at
  half or a quarter speed; a hover shows the time, the scene and that
  frame. Mute (M) or set the volume beside it (the browser keeps the
  level; on an iPhone or iPad the device's buttons set it).
- **Notes, three ways.** Pause where something should change, write a
  line in the box under the timeline and press Enter: the note is pinned
  to that moment. **Comment on the frame** (the speech bubble, or C):
  click the spot you mean, or drag a box round it, and write the note
  there; its numbered pin shows on the film whenever it reaches that
  moment. **Clip a stretch** (the brackets, or R): drag the green and
  red handles on the strip round the part you mean (it plays on a loop)
  and write one note for all of it. The box under the notes takes notes about the whole
  film: Enter adds each one to the list (Shift+Enter starts a new line).
  The plan the script opens with is in the tab beside the notes.
- **Copy notes**, which copies them all for the agent, numbered, each
  with its time and scene and where on the frame: `2. 0:23.6 (scan, 1.4
  s in), a box on the frame from x 12% y 40% to x 88% y 52%: the pill
  covers the amount`. The agent draws each moment with your mark on it
  (`review --notes`) before it changes anything. Words still typed in
  either box when you press it go in too.

You say yes, or paste your notes and get a new draft. On the new one,
your last round's notes stay listed (and grey on the timeline) so you can
check each was answered. The draft comes first for every film and every
edit, whatever the brief's `asks` says; only you can skip it.

The older storyboard (`storyboard <film>.reel`, a page of panels that
sketches each shot from the script before anything is built) is still
there if you want a plan on paper first; ask for it.

## 3. Stills

Before you see a draft, the agent checks the film on stills from the
real app:

```bash
dart run blaq_reel stills app_reels/shots/launch.reel
```

The first run builds a Mac copy of the app in `app_reels/editor/`, which
takes minutes; after that only changes rebuild it. The stills, four a
scene, each of the app's actions and the middle of each join, go to
`app_reels/out/stills/launch/` with `contact.png`, the agent's check of
the film (about 20 s for 60 s of film). After your notes, `stills
--changed` draws only the scenes that changed.

## 4. The render

```bash
dart run blaq_reel render app_reels/shots/launch.reel
```

The build plays the film on a fixed clock, frame by frame, out of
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
