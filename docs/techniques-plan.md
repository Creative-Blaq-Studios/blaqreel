# Techniques: the plan · 23 Oct 2026

What BlaqReel's films can do grows from one move (a part lifting) into a
repertoire of named techniques the skill knows and chooses from. A film is
never made to a template: a style sets proportions and pace, and each beat
takes the technique that fits the action it shows.

Sources: the research pages "Beyond the Lift" (28 effects;
`docs/artifacts/beyond-lift/`) and the breakdown of a reference launch ad
(`https://claude.ai/artifact/W1nqSvr5B2uvYHrA7H9DT2`; its local copy holds a
third party's frames and stays out of git).

## The parts

1. **A technique library in the skill.** Each technique: what it is, the
   story moment it suits, its `.reel` lines, two or three variations, what
   spoils it, and a rendered clip on a real app.
2. **Styles are mixes.** Round 2 of the brief offers a style (device-led
   showcase, words-led launch, component story, walkthrough, or "you
   decide"). It sets proportions and pace only. Variety rules hold in every
   style: no technique twice in a row, joins and camera vary, every
   technique explains something the app did.
3. **The engine, in eight steps**, each through grammar, schema, inspector,
   docs and tests, checked on Khumio's film:
   1. Words and grounds: word and letter builds, an accent inside a line,
      blur in and out, mask reveal, spoken words, scenes of words alone; and
      grounds in the `.reel`: the eleven moving grounds the older engine
      already draws (drift, aurora, breathe, orbit, sweep, bokeh, grid,
      mesh, silk, ribbons, rays) with grain and a beat pulse, then the new
      ones the references show (bloom, corners, pour, sky, frost, studio,
      horizon, edge glow, tiles, split, plain). All from the frame clock.
   2. Point at the action: focus ring, brackets, spotlight, count, pill,
      tip, highlighter, scan line, a check that draws itself, a pointer.
   3. Components alone and frameless screens; a component inside a
      sentence.
   4. Blur and depth: a blur join, motion blur, depth of field, rack focus.
   5. One continuous take: beats inside a scene, morph between unlike parts
      within a scene, collapse to a total, match cut, iris, a leading shape.
   6. What only 3D can do: exploded view, hand-off between phones, fan,
      spread, deal in, flip, scattered copies, camera follow, turn to
      reveal, drop in, dolly zoom.
   7. Rhythm and the end: whip pan, fly, words that push, orbit, before and
      after, device clips, a logo layer, a brisk pace, one celebration
      burst.
   8. The skill: the library, styles, variety rules, a worked example.
4. **Learning from references.** `study <video>` finds cuts, makes contact
   sheets and a beat timeline; the agent maps beats to techniques and
   proposes any it cannot match as new ones, for the person to approve.

## Decisions (the person, 23 Oct 2026)

- Grounds are first-class: animated, generated on the fly from the film's
  clock, or plain or studio-lit when a film calls for it; every technique
  is designed and checked with its ground.

- Techniques are a repertoire, not a template; some films are mostly
  device, some mostly words.
- A scene can hold several beats that hand over without a join.
- A celebration burst: allowed once a film, on a true completion only, off
  by default in calm styles (MOTION.md's ban otherwise stands).
- Review: a technique gallery artifact, a card per technique with a clip,
  updated each step; a short demo film at the big steps (5 and 6).
- Pace: one step at a time; the person's notes on the gallery before the
  next step.
- Branch `techniques` off `fix-close-cull`, local commits, ask before any
  push.

## Notes on techniques (the person)

- **Rolling list** (step 2): a drum, not steps. Each line holds (0.9 s),
  then glides to the next (0.6 s, no jolt at either end); the centre line
  sharp, full and about 8% larger; the others curve away on the drum,
  shrinking, blurring and fading with distance; the accent colour fades
  across as focus moves.
- **Cursor** (step 2): the system's own shapes, chosen by what the pointer
  is over: arrow on the page, a pointing finger on what can be pressed, an
  open hand on what can be dragged closing to a grab while dragging (a
  `drag` action moves the part), a text I-beam in fields. Interface
  glyphs, not human figures.
- **A light rings it** (was "A light orbits it", step 4): a streak of
  light circles a card once like a ring round a planet, behind it then in
  front, and leaves its edge lit for a moment.
- **Silk and mesh**: full resolution on the GPU, dithered (done,
  `fc891ba`).
- **Ghosts** (23 Oct): so blurred they read as an empty space where the
  part was, not as the part shown twice: blur 9, 30%, 10% colour by
  default.
- **Pointer** (step 2): a rounded arrowhead with no tail, black on a thin
  white rim, as design tools draw it (done, `a8d8f99`).

## The library

The technique library (the gallery) lives at
`https://claude.ai/artifact/RuyFN5d6QFjdYYFw77uPxD`, kept as
`docs/artifacts/technique-library/index.html`: 135 techniques in v3 (24 of them grounds), each
with a demo sketch, its sources and its build step. Built techniques get a
rendered clip. Only what BlaqReel can already do goes into the skill.

Sources (studied for ideas; people, faces, hands and characters always
left out):

| Source | Link |
| --- | --- |
| Beyond the Lift (our research) | `docs/artifacts/beyond-lift/` |
| LangEase (Zelios) | https://youtu.be/SgmuplXU2iY |
| Guardrail, iDox.ai | https://youtu.be/375-6GVFKJI |
| Supahub (Zelios) | https://youtu.be/aAvDI1qae-U |
| Timeliner (Flash Motion) | https://youtu.be/5bP-hRzKoK4 |
| Benefyr (Srinika) | https://youtu.be/Njm0wFLExNc |
| Revo.ai (1600.agency) | https://youtu.be/AppJUtYHEow |
| Powform (Kris Zeljukina) | https://youtu.be/bV0qSFZq7hU |
| ClickUp trailer (Zahid) | https://youtu.be/wWRVgAvjMfQ |
| BlueAlpha (Beliv8 Motion) | https://youtu.be/jkDDxDHbItk |

## Progress

| Step | State | Commits | Gallery |
| --- | --- | --- | --- |
| 1 Words and grounds | built; the person is happy | `f97396c` words, `2d809fc` grounds | v4: 33 techniques as clips rendered on Khumio (`khumio/app_reels/shots/proof/words.reel`, `grounds.reel`) |
| 2 Point at the action | built; the person is happy | `9f70bb9`, `35cb562`, `a8d8f99` (rounded pointer) | v7: point, count, badge, pill, tip, mark, scan, check, pulse, cursor, drum as clips (`khumio/app_reels/shots/proof/points.reel`) |
| 3 Components alone, frameless | built; the person said go on | `33bd096` | frameless, alone, context, turn in, into, fit, sentence, giant word as clips (`khumio/app_reels/shots/proof/alone.reel`) |
| 4 Blur and depth | built; the person said go | `67c567d` | rack focus, blur join, fragments in depth, words behind, orbit (part and screen), pan across a tilted screen, motion blur (`khumio/app_reels/shots/proof/depth.reel`, `motion.reel`) |
| 5 One continuous take | built; the person said go | `f13bc81` | beats in one scene, match cut, becomes (a card into a row), collapse into a total, iris, star wipe (`khumio/app_reels/shots/proof/take.reel`); the gallery's rings, ribbon, pour, loader words, wireframe, paper and dock move to step 7 |
| 6 What only 3D can do | built; the person said go | `13dac2a` | drop in, fan, deal in, explode, flip, hand-off, copies, follow, dolly zoom, turn to reveal (`khumio/app_reels/shots/proof/three.reel`) |
| 7 Rhythm and the end | built; the person said go | `f790224` | whip, fly between phones, words that push, carousel, before and after, device clip, logo (bloom, pieces, echo), one burst (`khumio/app_reels/shots/proof/rhythm.reel`, `burst.reel`); a brisk pace is a style (step 8) |
| 8 The skill | built; waiting on the person's notes | `92a171d` | `skill/blaq-reel/TECHNIQUES.md` (library, styles, variety, worked example rendered as `khumio/app_reels/shots/proof/worked.reel`), `style` in the brief, variety warnings |
| Batch 1 The ten recipes (25 Oct) | built; the person is happy | `f9088e6` | `TECHNIQUES.md` → Recipes; ten clips `r-*.mp4` cut from `khumio/app_reels/shots/proof/recipes.reel`; no new lines. The other 43 are in `docs/techniques-backlog.md` |
| Batch 2 The step 1 and 2 holdovers (25 Oct) | built; the person is happy | `78b264e` | 22 techniques: words (impact, stretch, frame, lead and count), grounds (bloom, sky, frost), pointing (select, redact, wave, timer, hover, glow, a labelled pointer, step in, labels, callout, a big icon at work, a clock), pieces (the app writes it, an icon row, a curve); clips `h-*.mp4` from `khumio/app_reels/shots/proof/holdovers.reel`; the flood left out (no notifications on Khumio) |
| Batch 3 The step 9 ideas (25 Oct) | built; waiting on the person's notes | this commit | 19 techniques: reveals (cloud, loader, light), joins (pour, rings, a wipe from a glyph), grounds (set, stage), parts (converge, through the mark, a drag), a wireframe, a ribbon into a bar, the mark docking into the app and growing out of a check, and four recipes (horizon, burst, fan up, paper); clips `s9-*.mp4` from `khumio/app_reels/shots/proof/step9.reel`; the logo wall left out (Khumio connects to no other apps). The library is done: 143 of 145 built |
