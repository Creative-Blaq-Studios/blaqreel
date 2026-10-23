# Techniques

What a BlaqReel film can do, as a repertoire to choose from beat by beat.
It is not a template: some films are mostly the phone, some mostly words,
some mostly pieces of the app on their own. A style sets the proportions
(below); each beat still takes the technique that fits what the app does
in it.

Every line here is a `.reel` line; `docs/scene-script.md` has each one in
full, `reference.md` → The scene script in brief has them all in a table.
Times and numbers are starting points that read well; change them with
the beat.

## How to choose

1. **Start from the beat, not the technique.** Write the beats first:
   what happens in the app, in order, in a line each ("a spoken expense is
   written down", "the budget fills"). Then give each beat the technique
   that shows that action best. A technique that explains nothing is cut.
2. **Let the style set the mix** (the brief's `style`):

   | Style | The phone | Words leading | Pieces alone | Leans on |
   | --- | --- | --- | --- | --- |
   | `device showcase` | about 6 beats in 10 | a title, a line or two | once or twice | lifts, pointing, into the screen, explode or fan once |
   | `words-led launch` | short beats between | about half | some | reveals, an accent, a swap, a part in a sentence, a giant word, the logo |
   | `component story` | to place them, and to end | a few | most of the film | alone, turn in, becomes, depth, copies |
   | `walkthrough` | all of it, in one take | few | rarely | into the screen, real taps and drags, pointing, follow |
   | `mixed` | about a third | about a third | about a third | whatever each beat needs |

   The pace (`calm`, `steady`, `punchy`) sets the timing; the style never
   does. A brisk film is short scenes (1.6 s to 2.4 s) and short joins
   (0.3 s to 0.5 s), not faster moves.
3. **Keep the variety rules** (below).
4. **Look before keeping.** Render stills at each beat and look at them
   (`SKILL.md` → step 7): a technique that does not read in a still will
   not read in the film.

## Variety

- **No technique twice in a row**, and not the same one three times in a
  film unless the film is about it.
- **Vary the joins**: a cut, a push, a blur, a morph, an iris. The script
  warns at a third join of one kind in a row.
- **Vary how words arrive**: the script warns at the same reveal on words
  in three scenes in a row.
- **Vary the camera**: in, out, across, round; still sometimes. One dolly
  zoom a film at most (the script warns at a second).
- **One hero motion at a time** (`MOTION.md`): while a part lifts, the
  camera may ease and the ground may drift; nothing else starts.
- **One celebration a film**, on its one true completion, and none in a
  calm film (the script warns at a second `burst`).
- **Every technique shows something the app did.** A lift points at what
  just changed; a ring points at what the voice names; a morph carries a
  thing into where it goes next.

## Words

**Words that build** — `reveal word` (a word at a time, each rising out of
a blur), `reveal letter` (a figure or one short word), `reveal mask` (each
word rising from behind its line: a calm title), `reveal drop`, `reveal
turn` (one word that must land). Suits: titles, the line a scene is about.
Spoils it: two reveals at once; long lines letter by letter.

```
text "Spend, say it, done."
  size 52
  reveal word at 0.3s
```

**Typing** — `reveal type`: typed behind a caret at a person's pace, a
longer pause after a space or a comma. Suits: something typed or asked.
Variation: `each 0.06s` for a brisk hand. Spoils it: words nobody would
type.

**Spoken** — `reveal spoken`: all faint, each word lighting in turn. Suits:
a line under a voice-over.

**The word that matters** — `{braces}` with `accent` (a colour or `to` a
gradient) and `emphasis box|underline|glow|sheen`. Suits: the one word the
beat is about. Spoils it: more than one accented word a line.

```
text "See {who paid} what"
  accent #0F766E
  emphasis underline at 1.2s
```

**Words that swap** — `{Collect|Organise|Track}` with `swap each 1.2s`: the
word changes in place, the line gliding round it. Suits: one thing the app
does many ways.

**A rolling list** — `reveal roll each 1.2s` over lines `"A\nB\nC"`: a drum,
the middle line sharp and in the accent. Suits: a list of what it does.

**Blur in, blur out** — `blur in at 0.3s for 0.6s`, `blur out at 2.4s for
0.45s` (presets): words arrive large and soft and sharpen. Suits: a calm
open, words leaving.

**A giant word becomes the headline** — words at a huge size shrinking up
into a headline (`at 0.9s scale 100%`, `at 1.6s y -330 scale 34% ease
cinematic`) as a part rises under them. Suits: introducing a feature by its
verb.

**A part in a sentence** — `text "Share [part-0] one code"`: the words make
room for the part and it is drawn there, coming in with the reveal and
carrying on alone when the words go. Suits: naming a feature by showing
it. Spoils it: a part too detailed to read at line height.

**Words that push** — `push 170` on words: the phone moves down to make
room while they show. Suits: a title over a working phone.

**Words behind** — `behind`, a huge size and a negative `z`, with the lens
on a part: a soft watermark the app stands in front of.

## Grounds

`ground <pattern> <top> [<bottom>] [<moving colours>]` (`docs/scene-script.md`
→ Moving grounds): `studio` when the phone is the hero, a calm `drift`,
`mesh` or `corners` under a light act, `silk`, `edge` or `horizon` for a
dark, cinematic one, plain colour when a busy screen or the words carry the
beat. Change the ground with the act of the film (the problem in one
palette, the answer in another), not every scene. Grounds move slower than
the app.

## Pointing at what happened

`point` (a ring, `as brackets`, `as spot`), `count … to <n>` (a figure
counting in the app's own type), `badge`, `pill "Saved"`, `tip "<what it
is>"`, `mark "<words>"` (a highlighter), `scan` (a line of light reading a
photo), `check` (done), `pulse` (live, syncing), `orbit` (a light rings it
once: the moment it is ready). With `touches cursor`, a pointer that takes
its shape from what it is over. Suits: the voice naming a widget; the
result of an action. Spoils it: two marks on one widget at once; a mark on
something the beat is not about. Use one where the lift would only point.

## Leaving the device behind

**A screen with no phone** — `frame none`: the screen alone on a soft
shadow. Suits: a cleaner shot, a web or tablet look. Variation: with a
tilted camera and a slow pan (`aim y` from 2.6 to -2.6, tilt 40°), reading
a long screen like a landscape.

**A component alone** — `alone at <t> [place centre]` on a part: the phone
and the rest of the screen fade, the part stays on a shadow of its own.
Variations: `until <t>` brings the phone back round it (pull back to
context); `turn in` (a preset) brings it in edge first. Suits: the beat is
about one card or one row. Spoils it: a part that means nothing without
its screen.

**Into the screen** — `into screen at <t> for <t>` on the camera: the
screen fills the frame and the body is gone; the film goes on in the app
itself (`to fit` shows it whole). `out of screen` comes back.

## Blur and depth

**Rack focus** — `focus on phone` then `focus on part-0 at <t>` on the
camera: what is nearer or further goes soft; the focus racks to a lifted
part as the screen softens. Suits: the one thing on a busy screen.

**Fragments in depth** — parts of a hidden phone at different `z` round
sharp words (`focus on text-0`), the near and far ones soft. Suits: a
problem line set in the app's world.

**A blur join** — `blur for 0.6s`: out of focus into the next scene.

**Motion blur** — `motion blur` under `export`: whatever moves fast smears
by exactly as far as it moved. Use it when a film has fast moves (a whip, a
drop, a card flying in).

## One continuous take

**Beats inside a scene** — several things happen in one scene with no
join: the screen, a lift, the camera going into the part.

**One object becomes the next** — `becomes part-1 at <t>` on a part: it
flies onto the other and the two change shape into one. Variation: rows
becoming their total (several parts `becomes` one) is a collapse.

**A match cut** — `into part-0` at the end of a scene, a cut, `out of
part-0 at 0s` at the start of the next: the same shape on both sides.

**An iris** — `iris through <part> for 0.8s`: the next scene opens out of a
part of this one.

**A shape that leads** — `wipe star|circle|diamond [from <part>]`: a shape
grows into the next scene.

## What only 3D can do

**Drop in** — `drop in at 0.2s for 1s` (a preset on the phone): it falls
into place on its shadow. An opening.

**Exploded view** — `explode at <t> [depth 120]` with the camera turning:
the screen's parts stand off it in layers, then snap back. Suits: how much
is on one screen. Once a film.

**Fan, deal in** — `fan at <t> [spread 30°]` (a hand of cards), `deal in at
<t> [each 0.2s]` (landing in turn, a feed filling).

**Flip** — `becomes part-1 … as flip`: a card turns over to its other side
(a code, and who used it).

**Hand-off** — `becomes` a part of another phone: a record travels from one
phone into the other's list. Two people, one wallet.

**A wall of copies** — `copies 16 at <t>` on a part: many of one thing.

**Follow** — `follow part-0` on the camera: a moving part stays in frame.

**Dolly zoom** — `dolly to 80° at <t> for 2s`: the perspective stretches.
Once a film, at most.

**Turn to reveal** — two phones keyed back to back (`turn y 0°` to `180°`
on one, `-180°` to `0°` on the other): the phone turns over to the next
screen.

**Two devices, an open book, variants** — several phones placed with
`x`, `z` and `turn y` keys: side by side, angled toward each other, a row
of the same screen in states.

## Rhythm and the end

**Whip** — `whip left for 0.4s`: energy between two calm scenes.

**Fly · one take** — phones along a path and `into phone`, `into phone-1`,
… on the camera: it flies from one to the next.

**Carousel** — `carousel at <t>` on a phone: its parts circle round it (the
things it brings together).

**Before and after** — a phone showing the screen before, and over it a
phone (`frame none`) with `wipe in at <t>`.

**A device clip** — `clip <name> at <t> for <t>`: a recording of the real
app in the screen, for what no seam can drive (a camera, a map, a system
sheet). Record or import it first (`reference.md` → device clips).

**The end** — `logo mark` with `appear bloom|pieces|echo`, the name under
it (`reveal mask`); the call to action in the words of the app's own
store listing. **One celebration** — `burst "<widget>"` on the film's one
true completion.

## A worked example

A 20-second words-led launch of an app that shares a wallet between people
(Khumio, the studio's own app; its kit stages `home`, `invite-partner`,
`join-request` and `goals`).

**The brief.** `style: words-led launch`, `pace: steady`, `length: 20s`,
`sound: music only`, `features: invite-partner, home, goals`.

**The beats, and the technique each takes.**

| Beat | What the app does | Technique | Why this one |
| --- | --- | --- | --- |
| 1 | (the promise) | words alone over a moving ground, a word that matters | words-led: open on words |
| 2 | a code is shared | the code card held in the sentence | names the feature by showing it |
| 3 | someone asks to join with it | flip from the code to who used it | before and after, one object |
| 4 | the wallet is shared | the home screen, lens racking to the shared wallet | the phone, for what is on it |
| 5 | a goal fills | the goal card alone, a light ringing it, a soft word behind | one piece, ready |
| 6 | (the name) | a circle wipe to the mark blooming in | the end |

No technique repeats, the joins are a push, a blur, a cut, a crossfade and
a wipe, and the words arrive three different ways (and once not at all,
behind the card).

```
film "launch"
  size 1080×1920
  fps 30
  ground studio #F4F4F6 #E3E3E8

  scene "promise" 3s
    ground silk #0B1020 #1E1B4B #4338CA #DB2777 #22D3EE speed 0.6 grain 20%
    phone home
      hidden
    text "Money, {together}."
      size 58
      colour #FFFFFF
      accent #FFD97A
      reveal word
      emphasis underline at 1.3s

  push left for 0.5s

  scene "share" 3.4s
    ground drift #F4F4F6 #E3E3E8
    camera
      at 0s turn -4° tilt 4° distance 16 fov 35° aim x 0 aim y 0 ease cinematic
    phone invite-partner
      hidden
      part AppCard
        kind card
        at 0s move 0 0 60
    text "Share [part-0] one code"
      size 40
      shows from 0.2s to 2.6s
      reveal mask

  blur for 0.5s

  scene "joined" 3s
    camera
      at 0s turn -6° tilt 6° distance 13 fov 35° aim x 0 aim y 0 ease cinematic
    phone invite-partner
      part AppCard
        kind card
        alone at 0s for 0s place centre
        at 0s move 0 0 80
        becomes part-1 at 0.8s for 1s as flip
    phone join-request
      hidden
      part AppCard
        kind card

  scene "wallet" 3.6s
    camera
      at 0s turn -18° tilt 10° distance 15 fov 35° aim x 0 aim y -0.6 ease cinematic
      at 3.6s turn -10° tilt 8° distance 13 fov 35° aim x 0 aim y -0.6 ease cinematic
      focus on phone at 0s for 0s blur 10
      focus on part-0 at 1.4s for 0.7s blur 10
    phone home
      part WalletSummaryCard
        kind card
        lift at 1.1s
        at 1.1s move 0 0 0
        at 1.9s move 0 -10 170 ease spring

  crossfade for 0.5s

  scene "goal" 3.6s
    camera
      at 0s turn -8° tilt 8° distance 13 fov 35° aim x 0 aim y 0 ease cinematic
      at 3.6s turn 6° tilt 5° distance 12 fov 35° aim x 0 aim y 0 ease cinematic
      focus on part-0 at 0s for 0s blur 6
    text "Saving"
      behind
      size 150
      colour #A9AEBB
      at 0s y -300 z -300
    phone goals
      part _LeadGoalCard
        kind card
        alone at 0s for 0s place centre
        turn in at 0.1s for 0.8s
        at 0s move 0 0 100
        orbit at 1.3s for 1.4s

  wipe circle for 0.7s

  scene "name" 2.6s
    ground silk #0B1020 #1E1B4B #4338CA #DB2777 #22D3EE speed 0.6 grain 20%
    phone home
      hidden
    logo mark
      size 130
      colour #FFFFFF
      appear bloom at 0.2s
    text "Khumio"
      size 56
      colour #FFFFFF
      shows from 1s
      at 0s y 150
      reveal letter
```

Render stills at each beat first; then the film.
