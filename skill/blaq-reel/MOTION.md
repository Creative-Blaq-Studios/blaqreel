# Motion in a BlaqReel reel

Read this before you write a spec's moves, a narrated script's actions or a
Dart reel's `Track`s. It says how a BlaqReel reel moves, with defaults you
can use as they are. `reference.md` has the keys; this file has the taste.

Times are seconds on the video's clock. Distances are the app's logical
pixels (a phone screen is about 393 wide). Eases are BlaqReel's own:
`Ease.out`, `arrive`, `inOut`, `leave`, `linear`, `drift`, `pop`.

**In a `.reel` scene script** the taste is the same, but the words are
the script's. It has four eases: `smooth` (slow in, slow out, the default:
parts travelling, fades, look changes), `cinematic` (no jolt at either end:
every camera move and a phone landing), `spring` (past the mark and back:
the one or two true landings a film gets) and `linear` (grounds and
drifts). Other names are read as `smooth` (`pop` as `spring`). Positions
are the frame's points, half its pixels (540 across a 1080 frame), and a
part's `move` is from its slot, z above the glass. Joins are `cut`,
`crossfade`, `push` and `zoom-through`; the narrated `hear` is a `type`
into a host seam. Which join, when nobody has asked for one, is section 8's
rule: carry. A crossfade the person asks for is fine: it keeps one phone
(both scenes share the camera through it) and dissolves what is on it. While a part is lifted, the rest of the
screen stays as it is unless you add `focus blur` (section 6).

## 1. The thesis

The app's real interface is the hero. Every move exists to show what the
app does: a part rises because it matters, the camera closes in because the
voice is talking about that part, a screen arrives because a press led to
it. If a move explains nothing, cut it. Pure product: only the app's
screens, its device, type, shapes and light move. No people, hands,
presenters or characters; a touch mark (a `.reel`'s `touches`) or a cursor
is the most a tap gets.

**Every scene shows its feature happening on the real screen.** Speech is
heard and the rows build, an amount is keyed in, a record arrives, meters
fill, a request is read and approved with a visible tap. The film makes
the app act through its seams (`reference.md` → Seams); the app's own code
draws the change. A card lifting under the same camera orbit, scene after
scene, was rejected outright as "lifting random stuff": lift a part only
to point at what just changed, or to carry it into the next scene.

## 2. Three laws

1. **One hero motion at a time, at most two supporting.** While a part
   lifts, the camera may ease and the ground may drift; nothing else
   starts. A second hero waits until the first has landed.
2. **The camera looks at what the voice talks about.** When a line names a
   part, an action on those words focuses, lifts or taps that part. The
   check flags a line that names a part and looks at nothing (`unseen`).
3. **The app does what the line says.** A screen starts as the app does.
   Spoken input is a `hear`, typed input a `type`, a press a `tap` with
   `"press": true` where the button really works. In a `.reel`: `type
   "<words>" into <seam>` for what the app hears or is given, `tap` for a
   press (its touch mark is drawn), `touch` for a press the app must not
   act on. Never stage a screen in the state a line is about to describe:
   the viewer must see it happen.

## 3. Eases

A reel uses about three eases: one for arrivals, one for the camera, one
for exits. Pick them once and keep them.

| Ease | Curve | Use for | Not for |
| --- | --- | --- | --- |
| `out` | fast away, long settle (0.16, 1, 0.3, 1) | parts and cards arriving, a lift rising, a chip appearing | anything leaving; camera moves (it lurches) |
| `arrive` | under way at once, slow to land | the camera settling on a part, a phone landing in frame, the opening tilt | quick UI changes; exits |
| `inOut` | slow in, slow out (cubic) | camera moves between two rests, a part travelling across the screen, fades | arrivals from off frame; drift |
| `leave` | gathers speed and goes (0.7, 0, 0.84, 0) | exits into a cut, a part clearing the frame | anything that stays on screen; fading out to a hold |
| `linear` | constant | grounds, slow drifts, clocks, scrolling type walls | anything that starts or stops in view |
| `drift` | gentle, slows to a stop | a hold's slow push, a ground settling | moves that must land on a word |
| `pop` | past the mark and back | a true landing: a badge, a tick, a pill | text, opacity, colour, the camera, anything large |

An exit takes about 70% of its entrance: a part that rose in 0.5 s leaves
in 0.35 s. Fades sit on `inOut`, 0.15 to 0.25 s; never fade out on `out`.

## 4. Overshoot

- **Motion may overshoot; opacity and colour never do.** Position, scale
  and rotation can pass the mark on `pop`; a fade or a colour change lands
  exactly.
- **Two visible landings a reel, at most,** each under about 7% past the
  mark. Save them for the moment the brief wants remembered.
- Nothing bounces. A part settles once and stays.
- Never overshoot into a neighbour: a part popping into a list stops short
  of the row beside it.

## 5. Durations by distance

Longer travel takes longer, but less than in proportion.

- **UI moves:** start at 0.35 s and add about 0.13 s for every 100 px
  travelled. A chip appearing in place: 0.25 to 0.35 s. A card rising 200
  px: about 0.6 s. A part crossing the screen: about 0.8 s.
- **Camera moves:** 0.6 to 2.4 s. A focus into a row: 0.6 to 0.8 s. A
  slow push over a whole line: up to the line's length.
- The longest move in a reel is at least three times the shortest, so the
  rhythm has contrast.
- **Chain, don't stall.** The next move starts about 0.3 s before the last
  one rests. Easing to a stop and starting again reads as a hiccup.

**Timing comes from the action**, not from a grid. Each scene lasts as
long as its action and the hold after it, so scene lengths, staggers and
holds differ through the film:

| Action | Its pace |
| --- | --- |
| Speech heard | a speaking pace: about 2.5 words a second (a 15-word sentence over 5 to 6 s) |
| Typing or keying | keys 60 to 120 ms apart, uneven, a pause at a space; six keys of an amount in about 1 s |
| A tap | held 0.1 to 0.15 s; what it causes starts as it lets go |
| A record arriving | in at once, then 0.8 to 1.2 s held so it is read |
| Meters, rings, bars filling | 1 to 1.5 s, the biggest last |
| An answer in stages | a stage every 0.5 to 0.8 s |
| Words to read on screen | 0.3 s a word, plus 0.5 s |
| The result | held 1 to 1.8 s before the scene changes |

## 6. Choreography

- **Lead with the hero.** It moves first; supporting parts follow.
- **Stagger by importance,** not by layout: 0.07 to 0.1 s between items,
  a whole group in under 0.5 s. A grid goes by column, then row.
- **Ripple from the cause.** After a tap, what changes starts nearest the
  finger and spreads outward.
- **One origin.** Parts in a beat rise from one place and in one
  direction.
- **No more than a third of the frame moves at once.** The rest holds
  still, so the eye knows where to look.
- **Figures count during the action,** not after it (`count` on the words
  that say the number).
- **Typing keeps a human cadence:** keys 60 to 120 ms apart, a little
  uneven, a pause at a space.
- **The rest of the screen stays as it is** while a part is lifted: the
  lift, its shadow and the ghost it leaves already say where to look. Add
  `focus blur` for a true focus pull on a busy screen. `focus dim` lays a
  38% dark wash over the whole screen, which turns a light app grey and
  dull; keep it for a dark app, or a brief beat, never a whole film.

## 7. The camera

- **Frame by anchor and zoom:** "this part, here in the frame, this big".
  In a narrated reel that is a `focus` or `lift` on a **named part**, never
  a hand-measured box: the part's own rectangle centres the camera and fits
  the ring, and it follows the app's layout. A box is only for a place the
  map cannot name.
- **One named move a shot:** a push in, a pull back, a pan along a list, a
  tilt or turn of the phone (under 15°), a rack of focus. Not two at once.
- **The move follows the action, and changes scene to scene.** Push in to
  where the change will happen before it happens; pull back to show the
  result; drift while words are read. The same orbit in every scene reads
  as a template, however good each one is.
- **Holds stay alive.** On a long hold, a slow push of 2 to 3% a second on
  `drift`; never a wobble.
- Zoom changes read evenly when they are spread in scale, not in steps:
  ×1 to ×1.55 feels like the same speed as ×1.55 to ×2.4.
- The camera never passes through the phone or a lifted part.
- With a lens (Macro and others) the sharp zone stays on the part being
  talked about.

## 8. Transitions between screens

- **Carry first.** The next beat grows out of this one: a part becomes
  the next, words hold a part, the camera goes into a part, an iris opens
  out of one, the same phone stays while its screen changes. A blur hands
  over where nothing else can. The house reference (LangEase, 33 s) has
  no hard cut at all.
- **Whole-frame joins mark acts.** `push`, `whip`, `zoom-through`, `cut`:
  only between acts, three a film at most, two kinds at most; a new kind
  on every screen reads as a demo of transitions.
- **One direction for the reel.** If acts push left, they keep pushing
  left; a change of direction means something (going back, a result).
- **With no reference, move like the house one:** a beat about every 2 s
  at punchy, no hard cuts, words alone about a sixth of the time, a part
  alone about a quarter, a phone as the subject about a fifth, phones
  tilted as scenery, the ground alive throughout.
- **A reference film wins.** When the brief names a `reference`, its
  camera, joins and holds set the film's movement over these defaults
  (match how it moves, not what it shows).
- **Match across the cut:** the screen leaving and the one arriving share
  the axis, the direction and the speed.
- A tap that leads to a screen lands first; the screen follows 0.34 s
  later (`go` on the tap's anchor does this).
- **When nobody asked for a kind:** carry (the brief's `joins: carry`),
  with a `push` one way between acts. A crossfade only when it is asked
  for, or under a morph, and short (0.5 to 0.8 s).
  In a `.reel` it reads as one phone whose screen dissolves into the next,
  because the camera is carried from one framing to the other through it;
  two scenes framed far apart make that a fast camera move, so frame them
  alike.

## 9. Rhythm

- **Actions land on their words.** An action fires 0.08 s before its
  anchor's first word; a `hear` feeds each word about 0.45 s after it is
  said, the way a phone writes it. Bracket the words the action belongs to,
  not the line around them.
- **A beat before the payoff.** Give the result 0.3 to 0.75 s of stillness
  before it lands (a `hold` on the line before, or a pause in the voice).
- **On music,** let screen changes take the beats (`beatSync`, `"beats":
  true`); the picture lands with the beat, never ahead of it.
- Every line has one moment that moves; a line where nothing changes is a
  line the voice must carry alone, so keep it short.

## 10. Speed limits

- **Grounds move slower than the interface:** a full cycle of a moving
  ground takes 12 to 30 s. A ground that keeps up with the UI competes with
  it.
- Depth by speed: what is near moves fastest, the ground slowest (about a
  fifth of the foreground's speed).
- A part moving more than about 12 px a frame needs motion blur
  (`motionBlur`) or a longer move.
- The end card holds at least 1.5 s; a loop's last frame matches its
  first.

## 11. Bans

- Lens flares, glows used as decoration, particle bursts.
- Camera shake, RGB split, glitch frames.
- Bouncy or elastic UI; idle floating or wobbling while nothing happens.
- Focus rings drawn as hand-measured rectangles over a part the app names:
  name the part.
- A screen staged in its end state while the voice describes it being made.
- Uniform speed for everything; a whole-frame join inside an act, or a
  crossfade picked when nobody asked for one (section 8).
- The same camera orbit and part lift, scene after scene; a lift of a part
  that is not what changed.
- A dark wash (`focus dim`) over a light app's screen for a whole scene.
- People, faces, hands, presenters or characters, anywhere.

## 12. Check it yourself

- **The pause test.** Stop anywhere: either one thing is clearly on its way
  somewhere, or the frame is a deliberate, composed hold. Two things
  fighting, or nothing with no reason, fails.
- **Look at stills, not just the plan.** For a `.reel`: `dart run
  blaq_reel stills <film.reel> --at 2s,4.5s` at every action's moment
  (`--every 0.5s` through a busy one) and read `contact.png`: is the ring
  round the part and only the part, is the typed or heard text where the
  app shows it, has the app made what the line says by the time it says
  it? Is the touch mark on what was pressed? (A JSON reel takes its name
  and seconds: `stills <reel> -f wide --at 1,3.5`.)
- **Nothing disappears, clips or doubles.** In those stills, and at full
  size for close-ups and lifts: every value, row and tab bar of the screen
  is there under a close camera; no letter or avatar is cut at a lifted
  part's edge; nothing shows twice (a lifted part over its own original);
  no words over the phone's screen (`stills` warns). Each of these was
  missed on a contact sheet and caught by eye in an MP4.
- **Bounds.** With the studio's Sketch preview, select each action and look
  at its outline over the phone: a box over a listed part should have
  become the part.
- **Count.** Eases used (about three), landings with overshoot (two at
  most), transition kinds (two or three).
- **Read the check.** A draft (`dart run blaq_reel draft`, or **Draft the
  script** in the studio) lists `part`, `unseen` and `cue` problems on
  their lines; put each right.
