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

1. **Start from the beat, not the technique.** Write the plan first
   (`SKILL.md` → step 5, item 4): the idea, the acts, and the beats in
   each, what happens in the app, in a line each ("a spoken expense is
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
   does. A brisk film is short beats (1.5 s to 2.5 s) handing over fast,
   not faster moves.
3. **Keep the variety rules** (below).
4. **Look before keeping.** Render stills at each beat and look at them
   (`SKILL.md` → step 7): a technique that does not read in a still will
   not read in the film.

## Variety

- **Vary the subject, not the trim.** What fills the frame changes about
  every 2 s at punchy (3 s steady, 5 s calm): words alone, a part alone,
  a phone, phones as scenery, a flat screen, the mark. Over a film, words
  and parts alone fill about a third or more, and a phone as the subject
  about a third or less (a device showcase leans to the phone). A run of
  one subject must develop: each beat a new object or a new move, never
  the same shot again. Changing the join or the reveal under the same
  caption over the same phone is not variety.
- **A technique counts when it changes the subject** for a second or
  more. A one-second flourish under the same caption is a trim.
- **One reveal language.** Pick one way words arrive (by default `reveal
  word`: each word sharp out of a blur) and keep it. Change it once, for
  the one word that must land (`reveal impact` or `drop`).
- **Carry, don't join.** Most changes of subject grow out of what is on
  screen (SKILL.md → step 5's hand-ons: a part that becomes the next,
  words that hold a part, the camera into a part, an iris or a wipe from
  a part, a blur hand-over, the same phone staying). Use at least three
  kinds of hand-on, none for more than a third. Whole-frame joins (`push`,
  `whip`, `zoom-through`, `cut`) go only between acts.
- **No move more than twice a film.** A move is how a subject enters,
  what it does and how it hands on: a part lifting, going alone to the
  centre and growing is one move. A third time it is a formula. Give
  each act its own shape (`SKILL.md` → step 5, item 4) and let beat
  lengths differ: one held 3 to 5 s an act, one quick run under 1.2 s.
- **Nothing parks.** A phone or a part on screen keeps moving: no two of
  its keys alike more than 1.5 s apart unless the camera moves. Several
  phones never share an angle: turn one 25° or more.
- **Vary the camera**: in, out, across, round. One dolly zoom a film at
  most (the script warns at a second).
- **One recipe as written, at most.** A recipe below is a set-piece:
  one a film, named in the plan (a scene the person names is the
  exception). Build the rest from the techniques.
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
does many ways. When each word arrives with its own beat (a phone rising,
an icon lighting), add `then stay`: the swap goes through them once and the
line ends on the last word, not back on the first.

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

**An impact word** — `reveal impact`: one word lands from large on a
spring, and a thin ring of the accent spreads from it once. Suits: the
moment the film turns (a result, after the problem). Spoils it: more than
one a film; a long line.

```
text "Done."
  size 120
  accent #B07D00
  reveal impact at 0.4s
```

**A word that stretches** — `stretch "<letter>" to <n>`: one letter
repeats and its word grows longer. Suits: a complaint, an excess, said
lightly ("So many slips"). Spoils it: a serious line.

```
text "So many slips."
  reveal mask at 0.1s
  stretch "o" to 6 at 0.9s for 1s
```

**A phrase in a drawn frame** — `emphasis frame` with a `count` on the
words: an outline draws round the figure as it counts. Suits: a promise
with a number the app shows. Spoils it: a number the app does not show.

```
text "{R14,000} to go."
  accent #B07D00
  emphasis frame at 0.3s
  count to 14000 from 50000 as "R#,##0" at 0.3s for 1.4s
```

**A number leads** — `reveal lead` with a `count`: the figure arrives
first, huge and soft, counting, then shrinks into its sentence as the rest
builds. Suits: a fact that frames the problem, or a result. Spoils it: a
figure the app does not give.

```
text "{72%} of the emergency fund is saved."
  reveal lead at 0.1s
  count to 72 as "#%" at 0.1s for 1s
```

**A line from words to the app** — `callout part-0`: a dashed line draws
from the words to the part they name. Suits: linking a claim to where the
app shows it. Spoils it: a line crossing the screen's words.

```
text "Save for it {together}."
  callout part-0 at 1.1s for 0.6s
```

**A word cloud flown through** — `reveal cloud`: the line's lines hang in
depth and the cloud flies by, each sharp as it passes, the last one held.
Suits: everything the app covers, as one sweep. Spoils it: more than six,
or anything but the app's own names for its parts.

```
text "Bills\nBudgets\nGoals\nSay it\nCheck-in"
  size 56
  reveal cloud at 0.2s each 0.45s
```

**Letters from a loader** — `reveal loader`: squares bounce like the app
thinking, then each becomes a letter. Suits: what the app works out (the
line it shows while it reads). Spoils it: a line longer than one line.

```
text "Read Jun – Sep 2026 · totals"
  size 36
  reveal loader at 0.2s
```

**Words opening from a light** — `reveal light` on dark: a point of light
falls and the words open outward from it. Suits: the film's first line.
Once a film (the script warns at a second).

```
ground #0B0B0F #15151C
text "Shared money,\nno awkward chats."
  colour #FFFFFF
  reveal light at 0.3s
```

## Grounds

`ground <pattern> <top> [<bottom>] [<moving colours>]` (`docs/scene-script.md`
→ Moving grounds): `studio` when the phone is the hero, a calm `drift`,
`mesh` or `corners` under a light act, `silk`, `edge` or `horizon` for a
dark, cinematic one, plain colour when a busy screen or the words carry the
beat. `bloom … at <t>` is a change of act in the ground itself: an orb on
dark blooms until its light fills the frame (from the problem into the
product); `sky` is bold, for the act the product takes over; `frost` is a
quiet, pale product world. `set` stands the phone in a small built set
(an arch, a sphere, a plinth) in the brand's colours, the moving colours
the set's body, shade and light; `stage` stands it on a bright edge of
light on dark. Both are a product shot: one per film, with a slow camera.

```
ground bloom #0B0B0F #15151C #FFF6DC #FFD97A #F6F1E4 at 1s for 0.9s
ground sky #E0A100 #F5C842 #FFF1C2 #FFE08A #FFFFFF
ground frost #F5F7FF #EEF1FA #BFDBFE #FBCFE8 #DDD6FE
ground set #F6EEDD #EADBB9 #FFD97A #C99A1E #FFF6DC
ground stage #0B1020 #1E1B4B #6D7CFF #3B3F9E #C7D2FE
``` Change the ground with the act of the film (the problem in one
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

More of them, each for one kind of moment:

- **Text selected by a drag** — `select "<words>"` (with `touches
  cursor`, the text cursor drags across): what is about to be copied or
  shared.
- **Values change in place** — `redact "<words>"` with the seam's action
  in the same clip: bars sweep over the figures while the app changes
  them, then off. Anything the app works out or cleans.
- **A panel steps in** — `step in from top` on a part of a `hidden`
  phone laid where another stands: one of the app's own cards arrives over
  another screen, as a reminder does. Use the app's own cards; a
  notification the app does not send is a claim.
- **A message, heard** — `wave "<field>"` with a `type` into it: a voice
  message plays beside the field while the app writes its words.
- **A timer ticking** — `timer "<widget>"`: the action's own seconds,
  counting on its corner. Never a duration the film does not show.
- **A pointer called You** — `touches cursor label "You"`: every press is
  the viewer's own.
- **A pointer tours a row** — a `hover` on each tab in turn, 0.4 s apart:
  many features in one beat.
- **A press that glows** — `glow "<button>"` with a `tap` (or a `touch`)
  at the same time: the one press that matters, answered.
- **Labels on the pieces** — `label "<words>" at <t>` on parts floating in
  depth: each named by what it asks of you, in the app's own words.

```
phone join-request
  touches cursor label "You"
  select "MAKA · 4821" at 1s for 0.7s
phone say-it
  wave "Listening" place below at 0.8s for 2.4s
  type "Coffee forty rand and Uber ninety five" at 0.8s for 2.4s
```

**A big icon at work** — `icon <name>` (the app's own, from the kit) with
`working at <t> for <t>`: a ring turns round it while a line lands under
it. Suits: the app thinking, before the answer or the logo.

**A clock that runs** — `clock` with `run at <t> for <t>`: time passing
before the beat that looks back on it ("A month goes by.", before a
check-in). Spoils it: a claim about hours saved.

## Pieces of the app, drawn

**The app writes it** — a `type` into the field, the app's own send, the
answer's seam, then `mark` on its key figure: what the app produces for
you, written a stage at a time. No new line.

```
phone ask-khumio
  type "Where did it go?" into ask at 0.3s for 1.2s
  type "x" into send at 1.8s for 0.1s
  touch "Send" at 1.7s for 0.3s
  type "xxxxxxxxxxxxxxxxxxxx" into answer at 2.2s for 2s
  mark "R4,311" at 4.3s for 0.6s
```

**Icons light up in a row** — `icon` with several names and `light at <t>
each <t>`, under a swap that names each as it lights: a list of what the
app does, without a list.

```
icon mic camera users spark
  size 64
  at 0s y 110
  light at 0.6s each 0.9s
text "{Say it|Snap it|Share it|Ask it}."
  at 0s y -60
  swap each 0.9s at 1.5s then stay
```

**A curve that draws** — `curve "<a>|<b>|<c>"` with `draw`: a journey in
three words, the app's own. Spoils it: a growth chart of numbers the app
does not have.

```
curve "Spend|Say it|Done"
  size 40
  draw at 0.3s for 1.6s
```

**A ribbon into a bar** — `ribbon` with `into <part>`: a ribbon of the
accent weaves through the frame, then straightens onto the app's own
progress bar, which takes over. Suits: a goal, saving, anything with a
bar. Spoils it: a part that is not a line.

```
ribbon
  size 40
  into part-0 at 1.3s for 0.9s
phone wallet-detail
  part AppProgressBar
    kind row
```

**The blueprint** — `wireframe at <t> [until <t>]` on a phone: its screen
dissolves into glowing outlines of its own shapes on dark blue, and comes
back. Suits: how the app is built, or "designed with care". Once a film.

```
phone wallet-detail
  wireframe at 0.8s for 0.7s until 2.2s
```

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
grows into the next scene. Variation: a `✦` in the words and `wipe star
from text-0`: the glyph between two words grows into the next scene.

```
text "Who paid ✦ who owes"
  reveal word at 0.2s

wipe star from text-0 for 0.9s
```

## What only 3D can do

**Drop in** — `drop in at 0.2s for 1s` (a preset on the phone): it falls
into place on its shadow. An opening.

**Exploded view** — `explode at <t> [depth 120]` with the camera turning:
the screen's parts stand off it in layers, then snap back. Suits: how much
is on one screen. Once a film.

**Fan, deal in** — `fan at <t> [spread 30°]` (a hand of cards), `deal in at
<t> [each 0.2s]` (landing in turn, a feed filling).

**Flip** — `becomes part-1 … as flip`: a card turns over to its other side
(a code, and who used it). The other part stays where the first was, at
its width, and keeps no keys of its own from then: move it on with the
camera, or let it go alone and become the next. A flip onto a part of a
phone you are about to use covers that phone's screen there; when that
phone matters next, use a morph instead.

**Hand-off** — `becomes` a part of another phone: a record travels from one
phone into the other's list. Two people, one wallet.

**Hand-off, dragged** — `becomes <part> … as drag`: the pointer's hand
grabs the part and carries it into the other phone's. Suits: one person's
action reaching the other's screen (a code, then the request it made).

```
phone invite-partner
  part AppCard
    becomes part-1 at 1s for 1.2s as drag
phone join-request
  part AppCard
```

**Everything in one place** — `converge on <part>` on parts of `hidden`
phones: each flies in from off the frame to its own place in a ring round
a hub (the hub `alone … place centre`). Suits: the app bringing scattered
things together (bills, budgets, goals round the balance). Spoils it:
more than four.

```
phone wallet-detail
  part _BalanceCard
    alone at 0s for 0s place centre
phone budgets
  hidden
  part AppCard
    converge on part-0 at 0.65s for 0.9s
```

**Through the app** — `flows into text-0` and `flows out of text-0` on
parts of `hidden` phones, with `logo mark` as `text-0`: what goes in (a
slip, its total) shrinks into the mark along a dashed line, and what comes
out (the wallet's latest) grows out of it. Suits: what the app does with
what you give it, in one picture.

```
logo mark
  size 110
phone receipt-review
  hidden
  at 0s x -40 y -340
  part ScanPhoto
    flows into text-0 at 0.5s for 0.9s
phone wallet-detail
  hidden
  part _WalletActivity
    flows out of text-0 at 1.9s for 0.9s
```

**A wall of copies** — `copies 16 at <t>` on a part: many of one thing.

**Follow** — `follow part-0` on the camera: a moving part stays in frame.

**Dolly zoom** — `dolly to 80° at <t> for 2s`: the perspective stretches.
Once a film, at most.

**Turn to reveal** — two phones keyed back to back (`turn y 0°` to `180°`
on one, `-180°` to `0°` on the other): the phone turns over to the next
screen. Swap them at edge on: the first fades to `opacity 0%` as it passes
90° and the second up from it, or the dark back of one shows over the
other.

**Two devices, an open book, variants, a ring, a cascade, a tunnel** — several
phones placed with `x`, `y`, `z` and `turn` keys. Each is a recipe below.

## Rhythm and the end

**Whip** — `whip left for 0.4s`: energy between two calm scenes.

**Pour** — `pour right [<colours>] for 0.9s`: a glossy band of the brand's
colours flows across the frame and leaves the next scene. Suits: from a
dark problem into the product's own colour. Once or twice a film.

```
pour right #FFD97A #F5C842 #B07D00 for 0.9s
```

**Rings** — `rings left for 0.8s`: thin rings slide across, and the next
line rides in on one, tilted, straightening. Suits: a line that finishes
the one before ("Spend, say it," then "done.").

**Fly · one take** — phones along a path and `into phone`, `into phone-1`,
… on the camera: it flies from one to the next.

**Carousel** — `carousel at <t>` on a phone: its parts circle round it (the
things it brings together).

**Before and after** — a phone showing the screen before, and over it a
phone (`frame none`) with `wipe in at <t>`.

**A device clip** — `clip <name> at <t> for <t>`: a recording of the real
app in the screen, for what no seam can drive (a camera, a map, a system
sheet). Record or import it first (`reference.md` → device clips).

**The mark from a check** — an `icon` that `shows … to` the moment the
logo comes on, and `logo mark` with `appear from <the icon> at <t>`: the
check grows into the mark, and the name writes itself under it.

```
icon check
  size 120
  shows from 0s to 1s
  pop at 0.1s for 0.4s
logo mark
  size 120
  appear from text-0 at 0.85s
text "Khumio"
  at 0s y 140
  shows from 1.5s
  reveal letter
```

**The mark docks into the app** — `logo mark` with `dock into <part>` on a
phone whose screen shows the app's own mark (its splash, its header): the
mark flies and shrinks into its place there. Start the camera close on it
and pull out as the app builds round it. The mark is drawn to its box's
edges, so give that part `ghost … patch <its screen's colour>`.

```
camera
  at 0s turn 0° tilt 0° distance 9 fov 35° aim x 0 aim y 0 ease cinematic
  at 1.6s turn 0° tilt 0° distance 9 fov 35° aim x 0 aim y 0 ease cinematic
  at 3.2s turn -4° tilt 3° distance 20 fov 35° aim x 0 aim y 0 ease cinematic
logo mark
  size 220
  dock into part-0 at 0.7s for 0.9s
phone splash
  at 0.8s opacity 0%
  at 1.5s opacity 100%
  part KhumioMark
    ghost 30% patch #FFD97A
```

**The end** — `logo mark` with `appear bloom|pieces|echo`, the name under
it (`reveal mask`); the call to action in the words of the app's own
store listing. **One celebration** — `burst "<widget>"` on the film's one
true completion.

## Recipes

Techniques made only of the lines above, worked through. Each is a starting
point: the screens, words and numbers are Khumio's; use your app's.

**Short lines as beats** — copy in short lines, each its own beat, each
replacing the last. The rhythm is in the writing: a line a second, the last
one held longer and in the accent. Suits: framing a problem before the
product. Spoils it: a line too long to read in its second; more than three.

```
phone wallet-detail
  hidden
text "Who paid for the fibre?"
  shows from 0.2s to 1.3s
text "Who owes who?"
  shows from 1.3s to 2.3s
text "{Just look.}"
  size 72
  shows from 2.3s
  reveal word
```

**Cards like an open book** — two screens with no phone, stood facing
each other like open pages: each keyed from edge on (`turn y 88°`) to
turned in (`26°`), on a slow camera drift. Suits: two related screens at
once (a bill and the wallet it is paid from). Spoils it: screens that are
not about the same thing.

```
phone bill-detail
  frame none
  at 0s x -150 turn y -88°
  at 1.1s x -190 turn y -26° ease cinematic
phone wallet-detail
  frame none
  at 0s x 150 turn y 88°
  at 1.1s x 190 turn y 26° ease cinematic
```

**Variants side by side** — the same screen in several of the app's own
looks (themes, accents, languages, plans) in a row, rising one after
another under a turned camera. The kit stages each variant as a screen of
its own (Khumio's `wallet-dark` is `WalletDetailScreen` under
`AppTheme.dark`). Suits: a setting the app really has. Spoils it: looks the
app does not offer.

```
camera
  at 0s turn -26° tilt 8° distance 40 fov 35° aim x 0 aim y 0.2 ease cinematic
phone wallet-detail
  at 0.2s x -440 y 1400
  at 1s x -440 y 0 ease cinematic
phone wallet-dark
  at 0.35s y 1400
  at 1.15s y 0 ease cinematic
phone wallet-lilac
  at 0.5s x 440 y 1400
  at 1.3s x 440 y 0 ease cinematic
text "Make it {yours}."
  at 0s y 400
  shows from 1.4s
  reveal mask
```

**Phones ring the frame** — four phones at steep angles crowd the frame's
corners, half out of it, and the words in the middle are the subject. The
phones arrive together in one move, then hold while the words build.
Suits: a summary line with the app as scenery. Spoils it: a phone over the
words; an empty screen among them (fill it through its seam, as the
budgets are here).

```
phone wallet-detail
  at 0s x -640 y -900 turn y 34° turn z -16°
  at 1s x -360 y -600 turn y 34° turn z -16° ease cinematic
phone budgets
  at 0s x 640 y -880 turn y -34° turn z 14°
  at 1s x 360 y -580 turn y -34° turn z 14° ease cinematic
  type "xxxxxxxxxx" into budgets at 0s for 0.1s
phone bill-detail
  at 0s x -640 y 900 turn y 30° turn z 14°
  at 1s x -360 y 600 turn y 30° turn z 14° ease cinematic
phone goals
  at 0s x 640 y 920 turn y -30° turn z -16°
  at 1s x 360 y 620 turn y -30° turn z -16° ease cinematic
text "Bills, budgets, goals.\n{Together.}"
  size 40
  shows from 0.8s
  reveal word at 0.8s
```

**Two devices, side by side** — two phones next to each other, smaller,
rising from below the frame a beat apart, and a line under them that adds
them up. Bring phones in with keys from off the frame: a fade (`rise in`)
on a phone fades its screen, not its body. Suits: two
actions that make one result (an invite and the request it brings).

```
phone invite-partner
  at 0.1s x -230 y 1400 turn y 10°
  at 0.9s x -230 y 0 turn y 10° ease cinematic
phone join-request
  at 0.25s x 230 y 1400 turn y -10°
  at 1.05s x 230 y 0 turn y -10° ease cinematic
text "Two people. {One wallet.}"
  size 36
  at 0s y 360
  shows from 1.1s
  reveal word at 1.1s
```

**A phone turns in from its edge** — the phone arrives edge on, a thin
sliver, holds a moment, and turns to face the camera showing the result;
the words come once it faces you. Suits: a result, after a story told
another way. Variation: `turn in` on a part does the same for a card.

```
phone goals
  at 0s turn y 88°
  at 0.2s turn y 88°
  at 1.1s turn y 0° ease cinematic
text "Save for it {together}."
  at 0s y -390
  shows from 1.3s
  reveal mask
```

**Screens cascade in** — screens fly in from off the frame one behind
another and land in a tilted stack, each 0.15 s after the last (back one
first). Suits: many screens of one kind (the plans: budgets, goals, the
check-in). Spoils it: more than four; a stack seen straight on.

```
camera
  at 0s turn -30° tilt 12° distance 36 fov 35° aim x 0 aim y 0.2 ease cinematic
phone monthly-checkin
  at 0s x 1500 y -700 z -160
  at 0.3s x 1500 y -700 z -160
  at 1.1s x -150 y 0 z -160 ease cinematic
phone goals
  at 0s x 1500 y -700 z 0
  at 0.45s x 1500 y -700 z 0
  at 1.25s x 0 y 0 z 0 ease cinematic
phone budgets
  at 0s x 1500 y -700 z 160
  at 0.6s x 1500 y -700 z 160
  at 1.4s x 150 y 0 z 160 ease cinematic
  type "xxxxxxxxxx" into budgets at 0s for 0.1s
```

**Phones line a tunnel** — four phones are the walls of a tunnel running
away from the camera, each pointing at the frame's centre, and the words
sit in the hole at its far end. The phones hold still; the camera moves:
it starts in the tunnel's mouth, pulls back so the walls slide in from
the frame's edges, drifts while the words build, then flies down the
tunnel into the next scene (a `blur` join out of it). Suits: the moment
the film names what the app does, all at once. Spoils it: a phone that
does not point at the centre; walls that overlap or cross into the hole;
words wider than the hole; the film opening on the tunnel already built
at its first frame (words first, then the walls slide in: a person asked
for exactly that). The camera keys below are this tunnel's: work out your
own from your walls and your moment, never copy them.

```
camera
  at 0s turn 0° tilt 0° distance 6 fov 59.3° aim x 0 aim y 0 ease cinematic
  at 1.2s turn 0° tilt 0° distance 15.2 fov 59.3° aim x 0 aim y 0 ease cinematic
  at 3.3s turn 0° tilt 0° distance 14 fov 59.3° aim x 0 aim y 0
  at 4s turn 0° tilt 0° distance 4.5 fov 59.3° aim x 0 aim y 0
phone wallet-detail
  at 0s x -260 y -40 z 615 turn x 87° turn z 100° scale 121%
phone budgets
  at 0s x 95 y -585 z -205 turn x 90° turn z 190° scale 210%
  type "xxxxxxxxxx" into budgets at 0s for 0.1s
phone monthly-checkin
  at 0s x -85 y 560 z -80 turn x 90° turn z 10° scale 197%
phone say-it
  at 0s x 455 y 85 z -330 turn x 90° turn z 277° scale 223%
text "Bills.\nBudgets.\n{Goals.}"
  size 36
  shows from 1.0s
  reveal word at 1.0s each 0.35s
```

How it is built, so another tunnel (or a wide one) comes out right:

- **One-point perspective.** A camera looking straight down its axis
  (`turn 0°`, `tilt 0°`, `aim x 0 aim y 0`) makes the frame's centre the
  vanishing point: every line running along the view meets there, and
  what is nearer the camera is larger. Every phone's middle line passes
  through that point, like the spokes of a wheel.
- **Each phone from upright.** Start from the phone standing, facing you.
  `turn x` tips its top edge (the notch, 9:41) away from the camera:
  85–90° lays it along the tunnel, so its notch end is the far end, on
  the rim round the words, and its bottom end is near the camera, off the
  frame. `turn z` then rolls it clockwise into place: a floor 0°, a left
  wall 90°, a ceiling 180°, a right wall −90° (270°). The turns are applied
  x, then y, then z.
- **Roll the tunnel as one.** The camera cannot roll, so to tilt the whole
  tunnel add the same angle to every phone's `turn z` and turn its `x`
  and `y` about the centre by it (the recipe's set is rolled 10°). Keyed
  over the scene, a few degrees, it turns slowly as it flies.
- **Depth and size.** The walls sit back (`z` −80 to −330) at about twice
  their size (`scale` 200–220%), so each runs from the rim out past the
  frame; the near side sits forward (`z` 600) at about its own size.
  Leave a gap at each corner: walls that overlap read as a pile, not a
  tunnel.
- **Wide to tall.** These numbers are for 9:16. A tunnel planned on a wide
  frame (a 16:9 reference) turns into the tall one by turning the set a
  quarter: (`x`, `y`) → (−`y`, `x`) and `turn z` + 90°, with a wider lens,
  so the tall frame sees down its height what the wide one saw across:
  fov(9:16) = 2 · atan(tan(fov(16:9) ÷ 2) × 16/9), so 35.5° becomes 59.3°.
  The words stay upright.

**Matching a reference's tunnel.** Fit the set in the reference's own
shape (`size 1920×1080` for a 16:9 film), then turn it.

1. Take its frame (`ffmpeg -ss 8.6 -i ref.mp4 -frames:v 1 ref.png`) and
   draw a vanishing-point grid over it (rays from the centre, rectangles
   nested on it). Note each phone's notch edge (how far from the centre,
   how tilted) and which way its 9:41 reads: that is its roll.
2. Draw the set with flat colour boxes for screens (a kit screen
   `ReelScreen(ColoredBox(color: …))`), threshold both pictures' dark
   bezels (luma under 70) and compare: where the two outlines part is
   where a phone must move. Fit one phone at a time, the floor first.
3. Or draw each phone's outline over the frame with the stage's own
   projection, on a page with a slider for each value, and let the person
   line them up by eye: a point at (`x`, `y`, `z`) lands at the frame's
   centre plus (`x`, `y`) · f ÷ (D − `z`), in frame points, with D the
   camera's `distance` × 100 and f half the frame's height ÷ tan(fov ÷ 2).
   The values carry straight into the script.

**The palette turns between acts** — the problem plays in one palette (a
warm plain ground), the answer in another (a cool moving one); the ground
changes with the act, not with every scene. Suits: problem, then solution.

```
scene "problem" 2s
  ground #F6DCD3 #EFC6B8
  phone bill-detail
    hidden
  text "Did the fibre\n{go off}?"
    colour #3B1A10
    accent #C25F34
    reveal word at 0.2s

push left for 0.6s

scene "answer" 2.6s
  ground drift #E7EFFC #CBDAF3 #A9C6EE #E7EFFC
  phone bill-detail
```

**The opening returns** — something from the first beat comes back in the
last, changed, and the film closes its own loop: the code held in the
opening line returns under the mark and turns over to who used it. Suits:
any film with a strong opening image. Spoils it: bringing it back
unchanged.

```
// the first scene
phone invite-partner
  hidden
  part AppCard
    kind card
text "Share [part-0] one code."
  reveal mask at 0.2s

// the last scene
logo mark
  at 0s y -260
phone invite-partner
  hidden
  part AppCard
    kind card
    alone at 0s for 0s place centre
    at 0s move 0 120 60
    becomes part-1 at 0.7s for 1s as flip
phone join-request
  hidden
  part AppCard
    kind card
```

**The call to action writes out** — under the mark and the name, the
offer arrives a word at a time, its key words in the accent. Use the
app's own address or store line; claim no price or offer it does not
make.

```
logo mark
  at 0s y -200
text "Khumio"
  size 64
  at 0s y -40
text "Find it at {khumio.creativeblaq.com}"
  size 28
  accent #FFD97A
  at 0s y 60
  shows from 0.6s
  reveal word at 0.6s each 0.22s
```

**Rising over the horizon** — `ground horizon` and a screen with no phone
laid far back (`turn x 62°`) below the frame, rising and tilting up onto
the horizon's lit edge. Suits: an opening, the product arriving. Spoils
it: a busy screen, which cannot be read laid back.

```
ground horizon #0B1020 #1E1B4B #C084FC
phone wallet-detail
  frame none
  at 0s y 900 turn x 62°
  at 0.5s y 900 turn x 62°
  at 1.6s y 60 turn x 28° ease cinematic
```

**A burst out of a moment** — one screen held, and the screens it fills
flying out of one point on it (`scale 3%` there, then their places), a
beat apart, as it settles below them. They land in a row above it with
clear gaps between them and it: never overlapping. Suits: what one action
does across the app (Say it's Done filling the wallet, the budgets and the
goal). Spoils it: screens the action does not change; more than three.

```
phone say-it
  at 0s scale 90%
  at 0.5s scale 90%
  at 1.3s y 335 scale 75% ease cinematic
phone wallet-detail
  at 0s x 0 y 330 scale 3%
  at 0.6s x 0 y 330 scale 3%
  at 1.4s x -365 y -470 scale 60% turn y 10° ease cinematic
phone budgets
  at 0s x 0 y 330 scale 3%
  at 0.72s x 0 y 330 scale 3%
  at 1.52s x 0 y -500 scale 60% ease cinematic
phone goals
  at 0s x 0 y 330 scale 3%
  at 0.84s x 0 y 330 scale 3%
  at 1.64s x 365 y -470 scale 60% turn y -10° ease cinematic
```

**Cards fanning up** — cards of `hidden` phones rising from below the
frame, a beat apart, onto an arc, each turned a little more (`turn z`), and
over them the app's icons for where the cards' data comes from, popping
on. Suits: what the app keeps, and how it gets it. Spoils it: icons for
inputs the app does not have.

```
icon mic camera keypad
  size 56
  at 0s y -330
  pop at 1.5s for 0.4s
phone wallet-detail
  hidden
  part _NeedsYou
    at 0.3s move 0 1300 0
    at 1.1s move -150 120 30 ease cinematic
    at 1.1s turn z -14°
phone goals
  hidden
  part _LeadGoalCard
    at 0.5s move 0 1300 0
    at 1.3s move 60 20 50 ease cinematic
    at 1.3s turn z 5°
```

**Paper into the app** — the paper itself (the slip, a part of a screen
gone `alone`, so nothing but the paper shows) turns edge on, and the app's
screen reading it turns in from edge on: from the thing to the app that
read it. Keep the phone unseen until it turns (`opacity 0%`): a phone edge
on is a dark slab, which would cut through the paper. Suits: a scan, an
import. Spoils it: paper the app cannot read.

```
phone receipt-paper
  part ReelReceipt
    alone at 0s for 0s
    at 0s scale 150%
    at 0.6s turn y 0°
    at 1.1s turn y 90°
phone receipt-review
  at 0s turn y -90° opacity 0%
  at 1.08s turn y -90° opacity 0%
  at 1.12s turn y -90° opacity 100%
  at 1.6s turn y 0° ease cinematic
```

## Two worked examples

Two films of Khumio, the studio's own app, made two different ways. Read
both. Then plan your own film from its brief, not from either of these:
two agents given only the first copied its opening, its act order and its
one lift move almost beat for beat. Take the hand-ons, mix the shapes
(SKILL.md → step 5, item 4: a words-led chain, a device-led act, a held
moment), and use no move more than twice.

### A words-led chain (16 s)

A 16-second launch, led by words. It has two acts, one take each, and one
join between them: an iris out of a card. Khumio's kit stages
`join-request`, `wallet-detail` and `goals`. The brief is
`style: words-led launch`, `pace: punchy`, `length: 16s`,
`titles: words lead` and `joins: carry`.

**The method, not a shape to copy.** Pick one thing the film can pass
along (here a shape: their initial, then a card), and let each beat hand
it to the next: a sentence holds it, it goes alone, it grows into a card,
it opens the next act, it turns over, it becomes the mark. Keep the phone
for the one beat that needs a whole screen, and let the words carry the
idea between.

The plan, as remarks at the top of the script:

```
// Idea: money you share: someone asks to join, you let them in, and you save for it together.
// Hook: "Money, together." arriving word by word on a dark moving ground, moving by 0.1 s.
// Thread: one shape that keeps changing: their initial, the request, the wallet's balance, the goal, the mark.
// Act 1 "the request" 0–7.6s: join-request · ground silk
//   0.1  words  "Money, together."                 → it blurs out as the next line rises in its place
//   1.8  words  "[who] wants to join."             → the initial held in the line goes on alone
//   3.4  part   the initial, alone, growing        → becomes the request card
//   4.2  part   the code they used; "You let them in." → the iris opens out of the card
// Act 2 "the wallet" 6.8–16s: wallet-detail, goals · ground drift
//   6.8  phone  the shared wallet, turning         → the lens racks onto its balance; it lifts and goes alone
//   8.4  part   the balance card, alone            → turns over to the goal, as flip
//  10.0  part   the goal card; "Save for it together." → the mark grows out of the card
//  12.8  mark   the mark and the name              → (the end)
```

Every change of subject carries (7 of 7), each a different way: a blur
hand-over, a part held in the words, a morph, an iris, a rack of focus, a
flip, the mark growing out of a card. Words arrive one way (`reveal word`).
A phone is the subject for 1.6 s of 16; words and parts alone hold 11 s.
The grounds are a dark `silk` (its moving colours up to 84 L\* from its
first) and a light `drift` (25 L\*). Under the plan, the script:

```
film "example-words"
  size 1080×1920
  fps 30

  scene "the request" 7.6s
    ground silk #0E0F11 #1B1D22 #FFD97A #B07D00 #3B3F4A speed 0.7 grain 20%
    camera
      at 0s turn -8° tilt 4° distance 24 fov 35° aim x 0 aim y 0 ease cinematic
      at 7.6s turn 10° tilt 8° distance 21 fov 35° aim x 0 aim y 0 ease cinematic
    phone join-request
      hidden
      part AppCard
        id request
        kind card
        alone at 4.2s for 0s place centre
        at 4.2s scale 200%
        at 5.2s move 0 0 0
        at 7.6s move 0 -20 160 ease cinematic
      part AppAvatar
        id who
        kind photo
        lift at 1.8s
        alone at 3.4s for 0s place centre
        at 3.4s scale 150%
        at 4.2s scale 400% ease cinematic
        becomes request at 4.2s for 0.9s
    text "Money, {together}."
      size 64
      colour #FFFFFF
      accent #FFD97A
      shows from 0.1s to 1.8s
      reveal word at 0.1s each 0.22s
      blur out at 1.4s for 0.4s
    text "[who] wants to join."
      size 46
      colour #FFFFFF
      shows from 1.8s to 3.4s
      reveal word at 1.8s each 0.2s
    text "You {let them in}."
      size 36
      colour #FFFFFF
      accent #FFD97A
      at 0s y 220
      shows from 5.3s to 6.8s
      reveal word at 5.3s

  iris through request for 0.8s

  scene "the wallet" 9.2s
    ground drift #F6F1E4 #EADFC4 #E0A100 #F5C842 #FFFFFF speed 0.8
    camera
      at 0s turn -26° tilt 8° distance 22 fov 35° aim x 0 aim y 0 ease cinematic
      at 6.2s turn 4° tilt 5° distance 19 fov 35° aim x 0 aim y -0.6 ease cinematic
      at 9.2s turn 12° tilt 4° distance 19.5 fov 35° aim x 0 aim y -0.6 ease cinematic
      focus on wallet at 0s for 0s blur 10
      focus on balance at 0.9s for 0.6s blur 10
      focus off at 2.4s for 0.4s
    phone goals
      hidden
      part _LeadGoalCard
        id goal
        kind card
        at 5.6s opacity 100%
        at 6.2s opacity 0%
        orbit at 4.3s for 1.2s
    phone wallet-detail
      id wallet
      at 4.3s opacity 100%
      at 4.5s opacity 0%
      part _BalanceCard
        id balance
        kind card
        lift at 1.2s
        alone at 1.6s for 0.6s place centre
        at 1.6s scale 100%
        at 2.6s scale 170% ease cinematic
        becomes goal at 3.2s for 1s as flip
    text "Save for it {together}."
      size 44
      colour #17181A
      accent #B07D00
      at 0s y 300
      shows from 4.4s to 5.9s
      reveal word at 4.4s
    logo mark
      size 130
      colour #17181A
      at 0s y -60
      appear from goal at 6s
    text "Khumio"
      size 60
      colour #17181A
      at 0s y 110
      shows from 6.8s
      reveal word at 6.8s
```

### A device-led film (20 s)

A 20-second showcase of what a shared wallet plans. It has two acts. The
phones are scenery, then a stage, then the subject. The one whole-frame
join is between the acts. Khumio's kit stages `wallet-detail`, `budgets`
and `goals`. The brief is `style: device showcase`, `pace: punchy`,
`length: 20s`, `titles: words lead` and `joins: carry`.

**The method, not a shape to copy.** Move the phones as a set: they arrive
turned apart, frame the words, and leave, and the one that stays is the
subject. Change what the viewer sees with the camera (a push into a part,
a pull back to its screen), the app's own press, and blur, so the one
whole-frame join marks the change of act.

The plan:

```
// Idea: one wallet's plans, on the phone of everyone in it.
// Hook: three phones, turned apart, sliding in from the frame's edges, moving by 0.2 s.
// Thread: the wallet's phone: one of the ring, it stays, opens its budgets; the ring comes back round the mark.
// Act 1 "every phone" 0–9.4s: wallet-detail, goals, budgets · ground aurora
//   0.0  phones  three phones fly in, turned apart          → the words build in the space between them
//   0.7  words   "Plans you both can see."                  → they blur out as two phones slide off soft; the wallet phone stays
//   2.8  phone   the wallet phone swings to the middle      → the camera pushes into its balance card
//   3.6  part    the balance fills the frame, counting      → the camera pulls back out of it
//   5.0  phone   the same phone: Budgets is pressed         → the goals phone slides back in beside it
//   6.2  phones  two phones turned apart; a light rings the goal → zoom-through (the one join)
// Act 2 "the plan" 8.9–20s: goals, budgets · ground mesh
//   8.9  part    close on the shared goal                   → the camera pulls back to its screen
//  10.7  screen  the goals screen, no phone, laid back; "Who put in what." → the camera glides down it
//  12.9  phone   the budgets phone comes sharp as the screen goes soft; its bars fill → the three spread to the corners
//  15.1  mark    the mark comes up between them             → (the end)
```

Eight of nine changes carry; the ninth is the zoom-through between the
acts, the film's one whole-frame join. Words arrive one way (`reveal
mask`), and none sits over a screen. Phones are the subject for 7.6 s of
20, and nothing parks: in every beat the phones, the screen or the camera
move. The grounds are an `aurora` (22 L\*) and a `mesh` (26 L\*). Under the
plan, the script:

```
film "example-device"
  size 1080×1920
  fps 30

  scene "every phone" 9.4s
    ground aurora #EEF0F4 #D9DDE5 #9FB4D9 #FFD97A #FFFFFF speed 0.8
    camera
      at 0s turn -6° tilt 4° distance 30 fov 35° aim x 0 aim y 0 ease cinematic
      at 2.8s turn 2° tilt 5° distance 28 fov 35° aim x 0 aim y 0 ease cinematic
      into balance at 3.6s for 1s to fit
      out of balance at 5s for 0.9s
      at 6.2s turn 4° tilt 6° distance 27 fov 35° aim x 0 aim y 0 ease cinematic
      at 9.4s turn -8° tilt 5° distance 26 fov 35° aim x 0 aim y 0 ease cinematic
    phone budgets
      id budgets
      at 0s x -60 y 1350 turn x 24° turn y 18° turn z 8° scale 120%
      at 1s x -40 y 760 turn x 24° turn y 18° turn z 8° scale 120% ease cinematic
      at 2.8s x -30 y 730 turn x 20° turn y 14° turn z 6° scale 120% blur 0 opacity 100%
      at 3.5s x -300 y 1450 turn x 20° turn y 14° turn z 6° scale 120% blur 18 opacity 0%
    phone goals
      id goals
      at 0s x 600 y -1100 turn y -32° turn z 12° scale 115%
      at 0.9s x 350 y -680 turn y -32° turn z 12° scale 115% ease cinematic
      at 2.8s x 340 y -660 turn y -28° turn z 10° scale 115% blur 0 opacity 100%
      at 3.5s x 900 y -1150 turn y -28° turn z 10° scale 115% blur 18 opacity 0%
      at 6.2s x 800 y 80 turn y -34° turn z 0° scale 92% blur 18 opacity 0%
      at 7.2s x 215 y 50 turn y -24° turn z 0° scale 92% blur 0 opacity 100% ease cinematic
      at 9.4s x 235 y 30 turn x -4° turn y -16° turn z 0° scale 92%
      part _LeadGoalCard
        id goal
        kind card
        orbit at 7.5s for 1.2s
    phone wallet-detail
      id wallet
      at 0s x -560 y -1100 turn y 30° turn z -12° scale 120%
      at 0.8s x -330 y -700 turn y 30° turn z -12° scale 120% ease cinematic
      at 2.8s x -310 y -680 turn y 26° turn z -10° scale 120%
      at 3.6s x 0 y 0 turn y 10° turn z 0° scale 100% ease cinematic
      at 6.2s x 0 y 0 turn y 4° turn z 0° scale 100%
      at 7.2s x -215 y -30 turn x 4° turn y 28° turn z 0° scale 92% ease cinematic
      at 9.4s x -235 y -10 turn x 2° turn y 20° turn z 0° scale 92%
      part _BalanceCard
        id balance
        kind card
        lift at 9.3s
      count "R12,480.00" to 12480 from 0 as "R#,##0.00" at 3.9s for 1.1s
      tap "Budgets" at 5.9s for 0.15s
    text "Plans you\n{both} can see."
      size 56
      colour #17181A
      accent #B07D00
      shows from 0.7s to 2.8s
      reveal mask at 0.7s
      blur out at 2.4s for 0.4s

  zoom-through for 0.5s

  scene "the plan" 11.1s
    ground mesh #FFF6DC #FFE3A3 #E0A100 #F5C842 #FFFFFF speed 0.7
    camera
      at 0s turn 0° tilt 4° distance 11 fov 35° aim x 0 aim y 1.15 ease cinematic
      at 1.8s turn -10° tilt 12° distance 22 fov 35° aim x 0 aim y 0.4 ease cinematic
      at 3.4s turn -14° tilt 16° distance 21 fov 35° aim x 0 aim y -1.6 ease cinematic
      at 6s turn -6° tilt 8° distance 24 fov 35° aim x 0 aim y 0 ease cinematic
      at 11.1s turn 6° tilt 4° distance 27 fov 35° aim x 0 aim y 0 ease cinematic
    phone wallet-detail
      id wallet
      at 0s x -700 y -1300 turn y 30° turn z -12° scale 120% opacity 0%
      at 6.2s x -700 y -1300 turn y 30° turn z -12° scale 120% opacity 0%
      at 6.3s x -700 y -1300 turn y 30° turn z -12° scale 120% opacity 100%
      at 7.3s x -330 y -700 turn y 30° turn z -12° scale 120% ease cinematic
      at 11.1s x -340 y -720 turn y 24° turn z -10° scale 120%
    phone budgets
      id budgets
      at 0s x 700 y 440 turn y -30° scale 135% blur 16 opacity 0%
      at 4s x 700 y 440 turn y -30° scale 135% blur 16 opacity 0%
      at 4.9s x 170 y 440 turn y -22° scale 135% blur 0 opacity 100% ease cinematic
      at 6.4s x 180 y 420 turn y -16° scale 135% ease cinematic
      at 7.4s x -40 y 800 turn x 24° turn y 18° turn z 8° scale 120% ease cinematic
      at 11.1s x -30 y 780 turn x 20° turn y 14° turn z 6° scale 120%
      type "xxxxxxxxxx" into budgets at 4.6s for 1.6s
    phone goals
      id plan
      frame none
      at 0s x 0 y 0 turn x 28° turn y -8° blur 0 opacity 100%
      at 4s x 0 y 0 turn x 24° turn y -2° blur 0 opacity 100%
      at 4.9s x -300 y 40 turn x 20° turn y 10° blur 14 opacity 60% ease cinematic
      at 6.2s x -320 y 40 turn x 18° turn y 14° blur 14 opacity 60%
      at 7.4s x 350 y -680 turn y -30° turn z 12° scale 115% blur 0 opacity 100% ease cinematic
      at 11.1s x 340 y -660 turn y -26° turn z 10° scale 115%
      mark "R3,000" at 2.1s for 0.7s
    text "Who put in {what}."
      size 40
      colour #17181A
      accent #B07D00
      at 0s y 400
      shows from 2s to 3.4s
      reveal mask at 2s
    logo mark
      size 120
      colour #17181A
      shows from 7.2s
      at 0s y -80
      appear echo at 7.2s
    text "Khumio"
      size 56
      colour #17181A
      at 0s y 60
      shows from 7.9s
      reveal mask at 7.9s
```

Draw stills at every beat before the film (`stills <film>.reel --also
actions`), and look at each one.
