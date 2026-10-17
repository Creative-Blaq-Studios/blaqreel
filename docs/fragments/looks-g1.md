# Looks G1: Step Cards, Type-led, Spotlight Guide, Caption Pills, Word Cards (for the integration step)

Five new narrated looks and a new move, `tip`, to merge into `reference.md`,
`README.md`, `SKILL.md` and the changelog. Each look is one file in
`blaq_reel/lib/src/looks/` and one entry in the catalogue; all five suit
`wide` and `vertical`. Use them as any look: `"look": "steps"`, per chapter,
per line, per format, or borrowed slot by slot.

## The looks

**`steps` (Step Cards).** A how-to where the step is the picture. A white
card beside the phone (a strip across the top in tall frames) holds a big
number in an ink square, the chapter's name, and under it, in bold with an
accent bar, the control being named: the anchor's words, changing as each
anchor is said. A bar a step shows progress. The phone stands on a field of
the accent; the spoken line sits at the foot. A new chapter rolls the number
and name up; a new control rolls the bold name. A reel with no chapters
counts the lines that name a control. `{"look": "steps"}`.

**`type` (Type-led).** The words are the picture: the spoken line set huge
and heavy (weight 900, 1.6x the usual size), the key words marked in the
accent, centred beside a small phone (at the head of tall frames, on no
plate). Hairline rules across the head and foot carry a folio (chapter and
`2 / 3`) and, in wide frames, a trail of dots, one for each control the reel
names, the one being said filled. A focus goes in far (x1.9) and a lift
rises high (x1.7, the screen softening behind it), so a lifted card comes in
as proof. Keep lines short. `{"look": "type"}`.

**`spot` (Spotlight Guide).** A calm how-to. Near-black ground with a pool
of light in the accent behind the phone, the phone in a slate body, and a
dark scrim: a focus lights only its part (`spot`), and a tooltip names every
tap (below) while lighting the control it points at and dimming the rest of
the screen. `{"look": "spot"}`, or `{"borrow": {"hand": "spot"}}` to give
any look its tooltips (its tips, not its dimming: that follows the
look's `focus`).

**`pills` (Caption Pills).** A near-white ground with the accent glowing at
one corner and a blush at the other; the phone smaller and centred; each
line of the voice on a rounded pill in the accent under it, its words
lighting as said, a new pill for each line (the `pill` captions move, now
placed under the phone in wide frames too). Focus and lift close in gently
(x1.12, x1.06) so the phone does not grow into the pill. The step label is
off. `{"look": "pills"}`.

**`words` (Word Cards).** White, the phone leaning a little, bold words
beside it. At the start of every chapter a full-frame word card names the
chapter in huge type over a huge figure of its number (in a tint of the
accent), the spoken line still drawn on it; then it cuts back to the phone.
A card is up 1.4 s at most, stops 0.5 s before the first tap of its chapter's
first line (so the fingertip is seen coming), and a chapter with no room for
0.65 s has none. Chapters make the cards: a reel without `chapter` has none.
`{"look": "words"}`.

Mixing: `"chapters": {"hook": {"look": "words"}, "steps": {"look": "steps"}}`
gives a title card to the hook chapter only. A borrow of `captions` from
`pills` puts any look's line on a pill under its phone. Take `ground` and
`type` together from a look that draws on the page (`steps`, `type`,
`words`): its props are laid out for its own line and phone.

## The `tip` move

A tooltip with a small arrow, pointing at a control and naming it.

```json
"do": {"Save": {"tap": {"type": "SaveButton"}, "tip": true}}
```

| Spec | Meaning |
| --- | --- |
| `"tip": true` | the anchor's words (first letter capitalised, a trailing comma dropped), over the anchor's tap, else its focus, lift or typing |
| `"tip": "Save"` | the words given, over the same target |
| `"tip": {"text": "Save", "at": part, [x, y] or box, "place": "above" or "below" or "auto", "hold": 2}` | all of it; `at` names another target, `hold` is seconds |
| `"tip": false` | no tip here, where the look or the spec would add one |

- **Every tap, automatically.** A look with `tips` in its moves (`spot`) adds
  an implicit tip to every tap whose anchor writes none. A spec's own
  `"tips": true` or `false` wins over the look: `{"look": "clean", "tips":
  true}` names the taps in Clean Studio. Borrowing a look's `hand` brings its
  tips with it (there is no new slot).
- **When.** A tip arrives with the fingertip (`tipLead`, 0.45 s before the
  anchor's word, so as the finger first shows), never before the screen its
  anchor is on, and stays until the next tip in its line arrives, else until
  the line ends + 0.5 s (`tipHold`), or `hold` seconds; the screen changing
  ends it. A tip never shows before its line is on screen.
- **Where.** Above the control (so a fingertip coming from below does not
  cover it), below when there is no room above; kept inside the screen with
  the arrow still on the part; text over two rows wraps.
- **Lit.** Under a look whose focus is `spot`, a tip on a part or a box
  also lights that control and dims the rest of the screen (no camera
  move), as the tip comes and goes.
- **Colours.** The bubble is what the look draws over a screen: `typeBox`,
  its words in `typeInk`, a hairline and a soft shadow. Size 21 screen units.
- **The plan.** A `tip` action carries `t`, `e`, `text`, `at` or `part`,
  `place`, `hold` when given, and `implicit: true` when the look added it.
  Constants `tipLead`, `tipHold` are exported from `narration.dart`.
- **Dart.** `TipPop` and `TipPlace` (`lib/src/moves/tip.dart`), a
  `ScreenMove` like `PillPop`; `ActionKind.tip`; `LookMoves.tips`.

## What looks can now do (engine additions)

All additive; every look reads them and none branches on an id.

- **Place the line.** `LookType.place`, a `LookPlace`: `align` (null keeps
  the caption move's own), `offset` (fractions of the frame; from `align`
  when given, else added to where the caption move puts the line), `width`
  (of the safe area), `plate` (true or false; null keeps the layout's) and
  `textAlign`. Used by `steps`, `type` and `pills`.
- **Place the phone.** `LookDevice.at`: where the phone's centre sits, in
  fractions of the frame (0.5, 0.5 is the middle); null keeps the layout's
  (right of centre in wide frames, high in tall ones). It moves the camera's
  pan, blends with the look it hands over to, and moves `LookFrame.phone`.
  Absolute, so a look need not know the layout's own place for the phone.
- **Read the script in the props.** `LookFrame.lines`, a `List<ScriptLine>`
  (`i`, `s`, `e` when the line is on screen, `said`, `text`, `step`,
  `chapter`, `opens`, `controls` as `ScriptControl(label, s, e)` for anchors
  that make something happen on screen, and `tap`, when the first tap or
  typing begins), plus `LookFrame.current` (the one on screen) and
  `LookFrame.steps`. `steps`, `type` and `words` draw from it. It sits beside
  the moments `LookFrame.beats` gives (`LookBeats`: cuts, words, anchors,
  `LookLine`), which a look can use as well; the script lines add what the
  beats do not carry: the chapter a line belongs to, the controls it names
  and when its first tap begins.
- **A scrim.** `LookCamera.scrim`: the colour the rest of the screen goes
  under a focus, a lift, or (under a look whose focus is `spot`) a tip;
  null is the look's ink, as before (a pale wash in a dark look). Spotlight
  Guide's is dark.
- **Pills under the phone.** `CaptionMove.pill` is now centred under the
  phone, in wide frames too, wherever the look puts the phone.
- `inkOn(bg, brand)`: the brand's ink or paper, whichever reads on `bg`, for
  words on an accent (a cheaper cousin of `readableField(brand)`, which also
  nudges a mid-tone accent until one of them holds 4.5:1).
- `LookMoves.tips` (and `"tips"` in the studio's moves, `on`/`off`).

## Decisions made

- **`tip` text is the anchor's words, not "Tap" plus them.** The verb would
  not translate; write `"tip": "Tap Save"` where the verb helps.
- **A tip leads its tap** rather than landing with it: with the screen
  changing 0.34 s after a tap that goes on, a tip on the tap would barely
  show.
- **Step Cards numbers chapters.** The big number is the chapter's; the bold
  control name follows each anchor within it. A line with no control closes
  the control row (the card shrinks), and with no chapters at all the lines
  that name a control are the steps.
- **Word cards come from chapters and never hide a tap.** The spoken line
  stays drawn over a card, so the voice is never without its words; a
  focus or lift that begins under a card is already in force when it cuts
  back.
- **Type-led's phone stays whole.** Partly off the frame it would hide the
  taps on a screen's edges (a button at the foot); it is small instead, and a
  lift brings the proof forward.
- **Diagrams that morph wait for the morph move.** `type` uses `lift`; a
  `pill` or a `count` on the spec's own figures also suits it. The trail of
  controls is its only drawing of its own.
- **Colour and ground come from the brand** (accent, ink, paper), with a
  fixed blush in Caption Pills for the far corner of its ground, which sits
  with any accent.

## Known and open

- Props still do not follow a focus zoom: Step Cards' field and Spotlight
  Guide's pool of light are soft and wide so that it does not show.
- Word Cards' figure and title use the brand's display face at weight 900;
  a face with a heavier cut would carry more.
- `test/looks_test.dart`'s `blaq_reel looks --narrated --json` test starts
  `dart run`; under a loaded machine it has timed out once. It passes alone.
