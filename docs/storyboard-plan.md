# The storyboard: the plan · 24 Oct 2026

Test films made by agents from plain prompts came out flat: the app sat
still on screen while the voice described things nobody saw, the grounds
ignored the app's colours, and a 16:9 film made in 9:16 shrank to a band.
The cause was the workflow, not the prompts. The skill let the agent skip
the hard part (making the app act), and the person saw nothing of the
film until it had rendered.

The fix starts with a storyboard: the plan of the film, shown to the
person and approved before anything renders.

Sources: the diagnosis page "Flat Films Diagnosis"
(`docs/artifacts/flat-films/`) and the storyboard mock-up
(`docs/artifacts/showcase-storyboard/`).

## Decisions (the person, 24 Oct 2026)

- The storyboard is the quickest step there is: **one static HTML page
  written from the `.reel` alone**. Nothing is built, launched or rendered;
  no screenshots, no animation. Its point is the planning, not the
  pictures.
- A classic board: a numbered panel a shot, each with a sketch of the
  framing and the camera's move drawn on it as arrows, what happens, the
  camera, the words on screen, the voice, the sounds, how the scene ends,
  and a note. One button copies every note for the agent.
- A switch shows every shape the film is made in.
- The loop is: a note, the agent edits the `.reel`, the board is written
  again in a moment, the person looks again. Rendering starts only once
  the board is right.
- The Mac editor already is an editable storyboard, so it gets no
  storyboard view.

## Step 1: the board (built 24 Oct 2026)

`dart run blaq_reel storyboard <film>.reel` writes
`app_reels/out/board/<film>.html` in about two seconds (most of it `dart
run` starting). Pure Dart over the script's tree (`lib/src/board/`):

- Shots: each scene cut at its camera's keys and moves, a stretch under
  1.2 s joined to the next.
- Words: the camera across each shot (push, pull, turn, tilt, pan, into
  the screen, dolly, follow), the app's actions, lifts, part moves and
  carries, the words and titles on screen, the voice lines and cues that
  start in it, the join at the scene's end.
- The sketch: the ground's colours, each visible phone sized from the
  camera's distance, placed from its aim and turned by its turn and tilt,
  the words at their places in their colours. Screens are placeholders
  with their names.
- A shot where nothing acts in the app is marked in red and counted.
- Shapes: the film's own, then each `export` format made as BlaqReel makes
  it today (the frame kept whole, the ground grown round it, the scene's
  nudge applied).

The skill shows the board at the end of step 6, before stills, and loops
on the person's notes until they approve it.

Checked on Khumio's showcase film (16:9 and 9:16; three of five shots
marked still, the opening title cut off in 9:16 by its nudge) and the
step 6 promo (four shapes, seven shots).

## Since step 1 (24 and 25 Oct 2026)

- **It plays.** The page carries the script and plays it: a player for
  the whole film and every panel, with the camera, the phones, the words,
  the app's actions on its screens, the joins, the voice as captions and
  the film's music.
- **Screens are sketched**, not built: `app_reels/screens.json`, written
  by the agent from each screen's code.
- **It comes first**: straight after the questions, under every `asks`;
  only the person can skip it.
- **It checks itself**: actions on widgets a screen does not have, typing
  with no field, scrolls past the top, words over the phone or off the
  frame, the phone out of the frame, in every shape. The check is the
  agent's: printed on the command line, never on the page.
- **Music**: `music: find` has the agent find a free track for commercial
  use and keep its licence in `app_reels/music/CREDITS.md`.
- **The build's watchdog**: a build that does nothing for 5 minutes is
  stopped and made once more.

## Later, if wanted

Each of these is separate from the board and can wait:

- **The film check**: warnings in `lsp --check` for a voice line whose
  verb has no action in its scene, the same layout three scenes running,
  a ground that fights the app's brightness.
- **Shapes**: 4:3 and 3:4 as export shapes; a scene placing its phones and
  words for one shape, not only nudging the whole picture.
- **The skill**: read the app's flows (start, action, result) before
  writing; grounds from the app's own colours by default; a film made in
  two shapes made in the narrower one.
