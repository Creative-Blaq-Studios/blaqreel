# Draft: the narration drafter (for the integration step)

What users can now do, to merge into `reference.md`, `README.md`,
`SKILL.md` and the changelog.

## Changelog entry

- **Draft a narrated script from a brief.** `dart run blaq_reel draft <reel>
  "what it shows…"` and the editor's AI menu, **Draft the script**, ask the
  person's own Claude Code (headless, `claude -p`) for the lines of a
  narrated reel: what is said, the screen each line plays on, and the
  actions on its words. The app's own copy and screens (ids, titles, parts,
  where they are, a picture of each) go in; the answer is checked against
  them, sent back once with its problems if it breaks a rule, and returned
  with whatever is still wrong, for the person to fix.

## On the command line

```bash
dart run blaq_reel draft say-it "Show how Say it turns one sentence into \
  several records, checked before saving. For people who share a household." \
  --length 30 --arc walkthrough --format wide
```

| Option | |
| --- | --- |
| `<reel>` | The name to write: `app_reels/specs/<reel>.json`. Lowercase letters, digits, `-` and `_`. |
| the brief | After the name, or `--brief "…"`: what the reel shows, who it is for, the one thing to remember. Required. |
| `--arc walkthrough\|explainer` | One task step by step (default), or one idea: the problem, how the app solves it, what the person gets. |
| `--length <seconds>` | How long it should run (default 30; 10 to 180). With the pace it sets the words, below. |
| `--pace <words a minute>` | Default: the spec's `voice.pace` with `--from`, else 150 (100 to 200). |
| `--tone "…"` | How the voice sounds. Default: the spec's `voice.tone`, else "warm, plain, unhurried, like showing a friend". Written to `voice.tone`. |
| `--format wide\|vertical\|square\|portrait` | The format it is for. Default: the spec's, else `wide`. |
| `--from <reel>` | Revise that reel's script instead of writing a new one: Claude is shown its lines, and its voice, look, music and end card carry over. Without it a new reel gets the defaults (Kokoro `af_heart`, look `clean`, timing `voice`). |
| `--force` | Replace the reel if it is already there. |

- It writes the spec **only when the reel does not exist or `--force` is
  given**. A reel that is there is refused before Claude is asked anything.
- It prints Claude's steps as they happen, then the **voice script**
  (`voiceScript`: target times, the screen, anchors in capitals) and the
  **problems** still left, each as `Line 3: …`, or without a line for the
  whole script. It exits 0 either way: a draft with problems is still a
  draft, and the spec is written.
- It does not voice anything. Next: `dart run blaq_reel studio` to see and
  edit it, then `voice <reel>`.
- Needs a recent Claude Code on the PATH (it is run with `--tools`,
  `--strict-mcp-config` and `--effort`).

## In the studio

Library, **AI**, **Draft the script** (it was disabled, "with the narration
drafter"). A dialog in the editor's own style:

- **The brief** (required), **Arc** (walkthrough or explainer), **Length**
  (10 to 90 s in fives; it says "about 75 words at 150 a minute (68 to 82), in
  3 to 7 lines"), **Tone** (prefilled from the reel's `voice.tone`).
- **Start from the current script and revise it**, offered when the reel has
  more than one line.
- With no reel open it asks for a **reel name** and makes the reel.
- The pace is the reel's `voice.pace` (150 if none) and the format is the
  one being previewed.

Pressing **Draft the script** starts a job (`POST /api/n/draft`) and the
dialog shows its log; the Claude Code panel opens and shows Claude's steps
(which pictures it is reading). **Hide** closes the dialog and leaves the
draft running.

When it is done:

- The draft **replaces the reel's script as one undoable change** (⌘Z brings
  the old script back), is saved, and the Script tab opens on it. The reel's
  voice provider, look, music, media and end card stay as they were.
- Problems are **shown on the lines they concern**: in the Script tab the
  line is outlined in amber with the message under it, the line's inspector
  has a "The drafter's notes" field, and problems about the whole script
  (length, chapters) sit in a banner at the top of the Script tab and in the
  reel inspector.
- They **clear as the script is fixed**: after each save the script is
  checked again (`POST /api/n/check`), with the length asked for, until none
  are left. Undoing the draft drops the length too.

### Fixture

`/?fixture=1`: **Draft the script** answers after a pause with a canned
draft (`editorFixtureDraft`), with one real problem on line 3 (a number typed
in words), drawn on a rough timeline from the estimated pace. No Claude is
needed. A test keeps the canned problems the ones the rules find.

Two small URL options came with it, for trying the dialog and for
screenshots: `?tab=<screens|script|looks|motion|text|voice|audio|media|ai>`
opens a library tab, `?draft=1` opens the dialog, `?draft=run` also fills a
brief and presses Draft.

## Endpoints

| Endpoint | |
| --- | --- |
| `POST /api/n/draft {reel, brief, arc?, seconds?, pace?, tone?, format?, revise?}` | Starts a job and answers `{ok, id, state}`. The reel's saved spec, if there is one, carries its settings into the draft (a reel that is not narrated is 400; one that does not exist starts from the defaults). Nothing is written: the editor saves what it loads. 422 for a request that cannot be drafted (no brief, an arc or format that is not one, a length outside 10 to 180 s, `revise` with no script); 409 while another draft runs. It starts at once: it does not queue behind voicing. |
| `GET /api/n/job?id=` | As for voicing, with `kind: "draft"`. `log` holds what the drafter says ("Drafting from 16 screens", "1 problem in the first draft; sending it back"); when done, `result` is the draft: `{spec, problems: [{line, rule, message}], retried, note, words, seconds, target: {seconds, pace, words, minWords, maxWords}}`. `line` counts from 0 and is null for the whole script. `seconds` is the estimated spoken length. |
| `POST /api/n/check {reel, seconds?, pace?}` | The saved spec checked against the rules: `{ok, problems}`. With `seconds` the words, lines and length are checked against it too. |

`Studio` takes a `scripter` (default `draftNarration`), as it takes a
`voicer` and a `planner`, so tests stand in for Claude.

## The rules the drafter follows

They are in the prompt (`NarrationDrafter.prompt`) and, wherever they can be
told from the script alone, checked by `checkNarration` (rule ids in
brackets):

- **Words.** length × pace ÷ 60, within 10% (`budget`): 30 s at 150 words a
  minute is 75 words, 68 to 82. **Lines**: 3 to 7 up to 40 s, and 1 more for
  each 6 s after (`lines`); at least 3, and about 1 in 12 s. The estimated
  spoken length (`estimateTiming`, which adds the pauses and holds) within 20%
  of the length asked for (`length`): a 30 s ask comes out 30 to 36 s, as
  pauses add about a sixth to the speaking time.
- **Lines.** One idea each, never more than 22 words (`long`). A hook first
  (at most 14 words, `hook`), a short end line (at most 12, `end`) on the
  screen `end` whose closing words carry `go: "end"`.
- **Screens.** Every `screen` and every `go` is an id from the app's screens
  or `end` (`screen`, `go`). A line starts on the screen the one before left
  on (`continuity`); a `go` moves the screen on, and a later anchor in the
  same line acts on the screen it brought.
- **Anchors.** Brackets pair and do not nest (`brackets`); every `do` key is
  letter for letter a bracketed phrase of that line's `say`, and no two
  anchors read alike (`anchor`).
- **Actions.** `tap`, `type`, `focus`, `lift`, `go`. Never `scroll` (the
  drafter cannot see how far a list runs) and never `press` (dropped if
  Claude writes it); an unknown action is refused (`action`).
- **Targets.** A part of the screen showing at that moment, copied as the
  catalogue lists it: `type`, `text`, `nth` (`target`). Or a point or a box
  in fractions of the screen, inside it and **on or beside a listed box**
  (within 0.05). A screen the catalogue has not drawn has no parts, so
  nothing can be targeted on it, but it can be gone to.
- **Typed text** is written as the app writes it ("R842"); the spoken form
  of a figure is never typed (`typed`). **`say`** has no digits or symbols:
  numbers and money are words, for the voice (`speech`).
- **Chapters** on the lines that start a step, two to four words each, and
  at least one (`chapter`). `hold` from 0 to 3 s (`hold`).
- **Claims and story.** Only what the app's copy and screens support;
  product only: no people, characters or testimonials, no numbers about users
  or results, no comparison with other apps. Say who does what, in the order
  it happens, a result only after the step that causes it ("saved" only after
  the line where the person saves). Build the script round what the brief wants
  remembered, with an action on that moment. Go to the screen a line speaks
  of and point at it. Type and say what the screen shows (its names, items
  and figures), never different ones. These are the prompt's alone; nothing
  checks them.

If the first answer breaks a rule (or is not JSON, or does not read), the
problems and the answer go back to Claude **once**; the better of the two
drafts is kept (the second on a tie), with what is still wrong. When Claude
cannot be asked the second time, the first draft comes back with a `retry`
problem. When neither answer reads at all, drafting fails with a message.

## What it is given

- The app's copy: `app_reels/copy.md`, else `app_reels/REELS.md` (the same
  file the classic builder's drafter reads; `Drafter.copy()` is now public).
- The screens, from what the studio keeps: the catalogue it draws
  (`app_reels/out/studio/catalogue/map.json`: ids, titles, parts, boxes, a
  picture of each), what each place is (`app_reels/inventory.json`), and,
  for a screen staged since the catalogue was drawn, `app_reels/kit.dart`
  (an id and a title, no parts). Components, shown on their own with no
  phone, are left out.
- The pictures: Claude may open them with the Read tool (and only that) and
  is told to look at each screen it points at.
- The reel's own settings when there are any, and, to revise, its lines.

Claude is run with `--strict-mcp-config` (without it each call carries the
tool lists of every MCP server the person has: on the machine this was built
on, answering "ok" cost 88 cents with them and 11 cents without, and the
drafter needs none of them), `--effort medium` (at the default effort the
first draft spent over three minutes thinking, about a dollar) and, with no
pictures, no tools at all.

## Limits

- It cannot see where a tap leads beyond the screens' titles, parts and
  pictures, so check every `go` and every claim about what a step does. A
  prompt rule asks it to use focus where it cannot tell.
- It needs the catalogue drawn (`studio` does it on first start). A stale
  catalogue lacks the screens staged since; the drafter then knows only their
  titles from `kit.dart`.
- It is slow and not free: six trial drafts for one 30 s brief took 92 to
  257 seconds (the slowest included a retry) and cost about 30 cents an
  attempt. Drafts differ from run to run: one gets the flow right and drops
  the typed sentence, the next the other way round. Read the draft.
- A rule only the script can break is checked. What the app would show for a
  typed amount, whether a claim is true, whether a flow is the real one: not.
- It writes one reel in English at one length and one pace. It does not
  choose looks, music, borrowed moves or an intro, and does not voice.
- Only `walkthrough` and `explainer` arcs.

## Dart API (`lib/cli/`, not exported by `package:blaq_reel/narration.dart`)

- `narration_inventory.dart`: `NarrationInventory.read(project)` /
  `.from(catalogue:, inventory:, kit:, picture:)`, `InventoryScreen`,
  `InventoryPart`.
- `narration_check.dart`: `checkNarration(spec, inventory, {target})`,
  `DraftProblem {line, rule, message}`, `LengthTarget {seconds, pace, words,
  minWords, maxWords, minLines, maxLines}`.
- `narration_draft.dart`: `NarrationBrief`, `NarrationDraft`,
  `NarrationDrafter(project, {onUpdate, ask})` with `prompt`, `draft`,
  `assemble`; `draftNarration(project, brief)`; `draftReel(project, reel,
  brief, {force})`; `jsonObjectIn(text)`; `AskClaude`, the seam tests use.

## Decisions made

- A new `draft` command, not `script --draft`: `script` writes the voice
  files of a reel that exists; `draft` makes the reel.
- The studio runs the draft as a job and the dialog polls it, as the voice
  jobs do, rather than holding a request open for minutes. It does not wait
  behind voicing.
- `--from` revises; without it the CLI writes a new reel from the defaults,
  even over an old one with `--force`. In the studio the open reel's settings
  always carry over and revising is a choice.
- A line must start on the screen the one before left on: the engine would
  cut to another, but a draft that cuts has usually lost a step.
- Boxes need not be a listed box, only on or beside one: a mic button inside
  a bar is a place nothing names.
- `names` (the proper names the voice says) come back from Claude into
  `voice.names`, merged with the reel's own, so the listening model spells
  them right.
- `end.logo` is `wordmark` if the kit draws one, else `mark`.
