# Product diagrams (for the integration step)

What users can now write in a narrated spec, what each diagram draws and
where, to merge into `reference.md`, `README.md`, `SKILL.md` and the
changelog. A product diagram explains what the product does with the app's
own widgets, outside the phone: many payments settling into a few transfers,
"Add it → Split it → Settle it", a month adding up, a card before and after.
Narrated reels only (a spec with `lines`); old specs build as before.

## In a spec

A new action, `diagram`, on an anchor like any other. It names one form:

```json
"do": {
  "squares it all up": {
    "diagram": {
      "collapse": {
        "from": "home/PaymentRow",
        "to": "settle/TransferRow",
        "label": "8 payments → 3 transfers",
        "merge": "three"
      }
    }
  }
}
```

### Pieces

Every form is made of pieces. A piece is one of:

| Written | What it is |
| --- | --- |
| `"home/PaymentRow"` | every `PaymentRow` on the kit's `home` screen, in the order the screen builds them (at most 12) |
| `{"part": "home/PaymentRow", "nth": 2}` | one of them; `{"screen": "home", "type": "PaymentRow", "text": "Rent"}` names it as parts are named elsewhere (`text`: the one holding those words) |
| `{"screen": "check"}` | the whole screen, as a thumbnail |
| `"Check it"`, `{"text": "Rent", "amount": 4200}`, `300` | a chip drawn in the look's colours (a number alone is a chip with that amount) |
| `{}` | a blank chip: the shape of a row (a disc and two bars) |

Any piece may add `"label"` (a caption under it, and the words it lights
on) and `"amount"` (what a total adds). A piece's screen need not be one the
reel shows: it is laid out unseen, so the settle-up screen's rows can be
copied while the voice is still on the home screen. Only widgets the screen
has built can be copied: rows a list has not scrolled to yet are not there.

### The forms

Every form takes `"hold"`, seconds it stays from its start; without it, it
stays until its line ends + 0.6 s (`diagramHold`). It is never shorter than
its moves need, and it always leaves before the next diagram comes and
before the end card.

| Form | Keys | |
| --- | --- | --- |
| `collapse` | `from`, `to`, `label`, `merge` | `from` and `to` are pieces, or a count of blank chips (`"to": 3`, at most 8). `label` lands under the merged rows (default `"8 → 3"`, the counts). `merge`: a word of the line; the stack gathers as it is said (else 1.5 s after the anchor) |
| `flow` | `nodes`, `direction` | `nodes`, 2 to 6 pieces (`"flow": [...]` alone is the nodes). A node named for every match is its first. `direction`: `auto` (a row where the room is wider than tall, else a column), `row`, `column` |
| `total` | `rows`, `label`, `to`, `prefix`, `suffix`, `decimals`, `group`, `point` | `rows`, up to 8 pieces (`"total": [...]` alone is the rows). `label` beside the figure (`Total`). `to`: the figure; else the chips' amounts and the figures the copied rows show, added up. The rest as a `count` writes its figure; with none given, the prefix and places come from the rows (`R420.00` → `R`, 2) |
| `compare` | `before`, `after`, `labels`, `style` | one piece each (usually the same part on two screens of the kit). `labels`: two words (`["Before", "After"]`). `style`: `side` (default) or `wipe` |

Moments come from the voice, so the diagram moves with what is said:

- a **flow**'s first node lights on the anchor, each later node as its
  label (or chip text) is said, in order; nodes no word brings are spread
  between their neighbours (0.45 s apart at the end);
- a **total**'s rows arrive the same way (0.22 s apart when no word brings
  them); the figure counts once the last has landed;
- a **compare**'s after comes as its label is said (`labels[1]`, `"after"`
  by default), else 1 s after the anchor;
- a **collapse** merges on its `merge` word.

Wrong diagrams fail when the spec is read, saying what is wrong
(`diagram: unknown form "pie"; the forms are collapse, flow, total,
compare`, `diagram: collapse needs "from"`, `diagram: flow's nodes needs at
least 2 pieces`, `diagram: collapse's from[0] names the part "PaymentRow"
but not its screen`, …). A part that matches nothing on its screen fails the
render as a lift does, naming it: `voice/diagram 0/part 1`.

## What each form draws

All of it in the look in force when it starts: its ink, accent, card
colour (the plate made solid), shadow strength and glow, faces, weight and
capitals. A pale accent is darkened (or lightened on a dark ground) until it
stands 3:1 off the ground before it draws a line or a word.

| Form | On screen |
| --- | --- |
| collapse | Copies of the real rows rise out of the phone from exactly where they sit (when their screen is showing), 45 ms apart, along a bowed path over 0.7 s, a little larger mid-way, and fan into a stack beside the phone, each turned a degree or so, breathing faintly while they wait. A badge in the accent shows how many. On the merge they gather from the outside in to the stack's middle, shrinking and fading; a ring of the accent goes out; the fewer rows (copies of the target screen's, or chips) come out of the same point with a pop into their own stack, the badge counting down to how many; the label lands on a pill under them, its numbers and arrow in the accent |
| flow | Each node a tile: a copy of its part (or the whole screen as a thumbnail, or a chip), its caption under it. The whole path arrives faint (nodes dimmed, arrows ghosted); as each node is said, the arrow into it draws itself in the accent, then the node lights: a ring of the accent, a small pop, full colour, its caption bold |
| total | The rows stack one by one (copies rising out of the phone; chips dropping in), a plus badge popping beside each after the first. A rule draws itself under them, left to right; the total row arrives under it, its label on the left and the figure on the right counting up from 0 over 0.9 s with an ease-out, in tabular figures while it runs, a ring of the accent glowing as it lands. In a band wider than tall (under the phone in a tall frame) the rows take two columns and the total spans both |
| compare, `side` | The before rises out of the phone under its label; on the swap an arrow draws itself and the after pops in beside it (below it, where the room is taller than wide), its label on an accent pill. Both at one scale, so a change in size reads as one |
| compare, `wipe` | One frame: the before arrives; on the swap a divider with a handle (a disc in the accent with two chevrons) sweeps across it over 0.9 s, the after revealed behind; the label turns from the first word to the second |

Each copy sits on a tile in the colour its screen paints behind it (read
from the screen), rounded, with a soft shadow that spreads as it rises, so
a row from a light app reads on a dark look. Copies carry the themes over
the part where it sits (its text style under a `Material`, its icon theme),
so they look as the screen does. Arrows in labels and chips (`→` or `->`)
are drawn as lines, whatever the face has.

Every form leaves the same way: fading over 0.4 s from its end. A `pop`
sounds as it comes, and a collapse's merge sounds a `whoosh`.

## Where it goes

The phone makes room while a diagram shows: the camera eases it over half
a second from just before the diagram, and back once the diagram has mostly
gone. The diagram takes the largest place left beside, above or below the
phone that keeps clear of every spoken line and step label on screen
while it shows (measured in their loaded type), inside the frame's safe
area.

| Frame | The phone | The diagram |
| --- | --- | --- |
| wide (16:9) | shrinks to 0.9 and moves left, at most 7.5% of the frame and never nearer the line than a gap | the column on its right |
| vertical (9:16) | shrinks to 0.6 under its own top edge | the band under it, above the line's plate |
| portrait (4:5) | shrinks to 0.7 under its top edge | the band under it, or beside it when that is larger |
| square | shrinks to 0.78 into its top right corner | the largest place clear of the line |
| a screen that fills the frame (`bleed`) | stays | the largest place clear of the words, on a panel |

The camera does not close in on the phone while a diagram shows: a focus or
a lift in that time keeps its dim and ring but not its zoom.

A look that paints props of its own round the phone (tilt's steps, blocks'
blobs, drawn's hills, shapes, hero's orbit) puts the diagram on a **panel**:
the ground behind its room blurred and tinted with the look's card colour,
so the props do not compete with it. Decided from the look's data (`props`
not empty, or a screen that fills the frame), never its id.

### With looks that place the phone themselves

- **`LookDevice.at`** (steps, data, …): the room starts from where the look
  puts the phone. In wide frames it moves left as far as the words allow;
  a phone a look sets further right than the layout's (its centre past 70%
  of the frame) may instead go out to the frame's edge, whichever leaves
  the larger place.
- **`fill`/`bare`** (bleed): the screen stays; the diagram goes on a panel
  clear of the words.
- **Journeys** (tunnel, macro): the room scales and shifts the camera, so
  the current spot (at the phone's place) makes room and the spots waiting
  along the path move with it; copies rise from wherever their screen sits
  in space.
- **Lifts during a diagram** rise in place rather than fly to a look's
  callout spot (data) or fan out beside the phone (orbit): the diagram is
  what stands beside the phone then.
- **A look's own words in its props** (steps' step card, tilt's column of
  steps or stepper) are declared with `LookProps.keep`, a function of the
  frame and the phone giving the places the props set words; a diagram keeps
  clear of them as of the spoken line. A look that adds such props should
  set it.
- **Lensed cameras** (macro's depth): diagrams are drawn after the lens, so
  they stay crisp.

## The plan (`narrationPlan`)

A `diagram` action carries `t`, `e` (when it starts to leave; it has gone
0.4 s later), `form`, `labels`, its pieces as `{kind: part|screen|chip,
screen, part, every, text, label, amount}`, `hold` when given, and by form:

- collapse: `from`, `to`, `merge`;
- flow: `nodes` (each with `t`, when it lights), `direction`;
- total: `rows` (each with `t`), `count` `{s, e}`, `to` when given or the
  chips add up to it, and the figure keys given;
- compare: `before`, `after`, `style`, `swap`.

`sfx` gets a `pop` at `t`, and a `whoosh` at a collapse's `merge`.

New constants: `diagramHold` (0.6 s), `diagramLeave` (0.4 s),
`collapseMerge` (1.5 s), `collapseMergeLength` (1 s), `totalStagger`
(0.22 s), `totalCount` (0.9 s), `compareAfter` (1 s).
New in `package:blaq_reel/narration.dart` (no Flutter): `DiagramForm`,
`DiagramItem`, `DiagramSpec` (`fromJson`, `toJson`, `toOptions`),
`diagramPlan`.

## The studio

The editor's action picker has **Product diagram**: a form chooser
(Collapse, Flow, Total, Before / after; choosing one starts it from a
working default) and the form's settings as JSON, with the piece syntax
beside it. A new diagram starts as a flow of three chips, which renders
without naming any part.

## Engine additions (Dart API)

- `Scene.diagrams`: `FrameDiagram`s drawn flat in the frame over the
  layers and the art, under the words.
- `FrameDiagram` (`parts`, `at`, `until`, `build(t, stage, copies)`),
  `DiagramPart` (a layer, a `Pick` or none for the whole screen, `every`),
  `DiagramCopy` (the live copy, its size, where it sits in the frame now,
  how much its screen shows, the colour behind it, its words). The stage
  finds and copies the parts once, as it does lifts, and counts them in
  `ready`.
- The forms: `CollapseDiagram`, `FlowDiagram`, `TotalDiagram`,
  `CompareDiagram`, `PanelDiagram`; `diagramFromPlan` builds one from a
  plan action.
- Layout: `DiagramRoom`, `diagramRoom`, `LiveRoom` (worked out when read,
  again after fonts load), `roomAt`, `inDiagram`.
- `LookProps.keep`: where a look's props set words of their own (set by
  `steps` and `tilt`).
- `clips/flow.dart` writes `# The reel draws a diagram here.` for one.
- Drawing: `DiagramStyle.of(look, brand)`, `DiagramTile`, `paintCard`,
  `paintChip`, `paintLabel`, `paintBadge`, `paintArrow`, `ArrowWords`,
  `layoutText`, `gridIn`, `fitIn`, `arriving`, `piecesOf`, `figureIn`,
  `readableOf`, `standOff`.

## Limits

- At most 12 pieces from one name, 8 targets in a collapse, 6 nodes in a
  flow, 8 rows in a total.
- Copies are of what the screen has built: rows below a list's fold, not
  yet built, cannot be named.
- A diagram leaves before the next one comes. A collapse whose next diagram
  follows closely is cut short: give its line a `hold` (or the collapse a
  later `merge`) so the merged rows and label have time to land.
- Square and portrait frames draw and are kept clear of the words, but were
  tuned less than wide and vertical.
- Diagram labels are not translated by `translate` yet.
- `words` draws a full-frame word card at each chapter's start as a prop;
  a diagram on a chapter's first word is drawn over it (its card does not
  say where it is with `keep`).
- An `orbit` action at the same time as a diagram can cross it.

## Decisions made

- **One action, `diagram`, with the form as its only key**
  (`{"diagram": {"collapse": {…}}}`), like the spec's own keyed maps, so a
  diagram is one thing on an anchor and the studio can switch its form.
- **Pieces are strings or maps.** `"screen/Type"` names every match (the
  rows of a list), a map with `nth` or `text` names one, `{"screen": …}`
  a whole screen; any other words are a chip. A collapse's `from: "home/
  PaymentList"` lifts that list as one piece: name the row type to fan rows.
- **Direction follows the room.** The brief asked for a row in wide frames
  and a column in tall ones; with the phone beside the line in wide and
  above the plate in tall, the free room is a column in wide and a band in
  tall, so `auto` runs along whichever is longer (and `direction` can say).
- **The phone makes room** (shrinks and moves) rather than the diagram
  squeezing into what is left, and the camera stops closing in while a
  diagram shows: a zoom would push the phone into it.
- **Copies are live**: they show what the screen shows as they are drawn,
  as a lift's copy does. A before and after is two screens of the kit.
- **A diagram's words never cover the line**: rooms are measured against
  every line and step label on screen while it shows, worked out when drawn
  (once the app's fonts have loaded), not when the reel is built.
- **Collapse targets come out of the merge**, not out of the phone, even
  when their screen is the one showing: they are the result.
- **Totals read the rows' own figures** when no `to` is given, so a total of
  real rows needs no numbers in the spec.
- A **panel** is used only where something would compete (a look's props, a
  screen filling the frame); Clean Studio, Glass, Dark Glow, Kinetic and
  Story draw the diagram straight on the ground.

## Open

- **Translation**: `translate` does not yet carry `label`, `labels` and chip
  words into a reel's other languages.
- **Room in square frames** could be smarter (the phone could move further
  aside when the line is short).
- **Lifts and pointers in the diagram**: a cursor does not visit a diagram;
  a tap on a diagram's piece is not possible.
- **Studio**: the settings are JSON; a piece picker from the screens' parts
  (as the target picker has) would be friendlier.
