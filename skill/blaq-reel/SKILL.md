---
name: blaq-reel
description: Use when someone wants a promo video, reel, Short, launch film, ad, narrated walkthrough, tutorial or explainer made from a Flutter app's real screens (social, YouTube, website — not App Store previews). Sets BlaqReel up in the app if needed, then guides the person step by step. For a promo — the brief, the screens and parts, the ground, the intro and end card, length and sound. For a narrated reel — how it will be voiced (a generated voice, their own recording, or silent), the script with actions on its words, the look, voicing and aligning, captions, chapters, a poster and a loop. Writes the reel as a spec the BlaqReel studio can open, checks it with stills, and renders MP4s in every format. Also for editing an existing reel, translating one, cleaning up renders, or answering how BlaqReel works.
---

# BlaqReel: videos from a Flutter app's real screens

BlaqReel draws an app's real widgets inside `flutter test`, one frame at a
time on a fixed clock, and encodes them with FFmpeg. A reel lives in the
app's `app_reels/` folder; nothing ships in the app and the app's own code
(`lib/`) is never changed.

This file is for any AI agent (Claude Code, Codex, Cursor, or another) that
can read files, write files and run shell commands in the app's folder.
`reference.md`, beside this file, has the spec formats, every command, the
looks and the Dart API. Read it before writing a reel. `MOTION.md`, beside
it too, says how a reel should move: eases, durations, the camera,
transitions, what is banned. Read it before writing any move.

## How you work

- **The person decides; you do the work.** Ask about what only they can
  know (what the video is for, what it should say, how it should sound and
  feel). Infer the rest from the app and say what you assumed.
- **One decision at a time.** End each step with a clear question and stop.
  Don't stack decisions, and don't choose for them unless they say "you
  pick". Say which step you are on ("Step N3 of 7: the look").
- **Look before you show.** Render stills and look at them yourself before
  asking the person to look. Fix what reads badly first.
- **Iterate fast: check, draft, final once.** `dart run blaq_reel check
  <reel> -f wide` first (stills at every action, and the faults the engine
  finds itself, in seconds), then `render <reel> --draft` to see it move,
  and the final render only once both are clean. Never re-render a whole
  video to find out whether a tap landed.
- **Write the reel as a spec,** `app_reels/specs/<name>.json`, the file the
  studio opens, so the person can fine-tune it later by hand
  (`dart run blaq_reel studio`). Write Dart (`app_reels/cuts/`) only for
  what specs can't do yet, and say so.
- **Never touch `lib/`.** Everything goes in `app_reels/`.
- **Only true claims.** Words on screen and in the voice come from what the
  app really does: `app_reels/copy.md`, its store listing, its screens. No
  invented numbers, testimonials or awards.

Commands run from the app's folder as `dart run blaq_reel <command>`.

## Rules that are never bent

- **Pure product.** Reels show the app: its screens, type, shapes and
  light. No people, presenters, faces, hands or characters, in generated
  media or anywhere else.
- **API keys come from the environment only.** Never write a key into a
  spec, reel.yaml, a script, a `.env` or a commit, and never print one. If a
  hosted voice needs a key, ask the person to export it in their shell.
- **Apple `say` voices are for drafts only.** Apple's licence for its
  system voices is personal and non-commercial. Never deliver a final
  voiced with `say`; say so whenever you use it.
- **OpenAI voices must be disclosed.** OpenAI's usage policies require
  telling viewers the voice is AI-generated. If the final uses OpenAI, tell
  the person to say so in the video's description or on its end card
  (`end.line` or the description they post).
- **ElevenLabs' free plan is not for commercial use.** Say so if they pick
  it.

## Step 0: is BlaqReel set up?

Check, in order, and fix what's missing (see `reference.md` → Setting up):

1. `pubspec.yaml` has `blaq_reel` under `dev_dependencies` (from git or a
   local path), and `flutter pub get` has run.
2. `app_reels/` exists (`dart run blaq_reel init`), and
   `dart run blaq_reel doctor` passes (FFmpeg with libx264, Flutter).
3. `app_reels/host.dart` wraps a screen the way the app draws it: theme,
   **fonts** (or every letter draws as a box), providers, demo data, no
   network. Model it on the app's widget tests or store-screenshot set-up.
4. `app_reels/kit.dart` lists the screens a reel can use (`ReelKit`), with
   the app's logos and web address, and `render_test.dart` passes it to
   `blaqReelMain(kit: kit, ...)`. `init` does not write this file: write it.
   Give it `palette:` from the app's real theme tokens
   (`ReelPalette.fromTokens(page:, card:, ink:, inkSoft:, accent:,
   onAccent:)`, or `ReelPalette.fromTheme(theme)`): every ground's colours
   come from it, so the reel looks like the app.
5. `app_reels/copy.md` says what the app does, in its own words.

Prove it works with one still of one screen before going on. For a voiced
narrated reel, `doctor`'s "Narration (optional)" section must also show
whisper.cpp, its models and (for Kokoro) the Kokoro voice: if not, run
`dart run blaq_reel voice setup` and ask before `brew install whisper-cpp`.

## Step 1: what kind of video

Ask what the video is for, then recommend one kind:

| Choose | When |
| --- | --- |
| **A promo** (a style pack) | a short ad, a launch, a feed post: the feeling of the app, a word or a line per beat, music. 10–60 s |
| **A narrated reel** | showing how something is done (a walkthrough, a tutorial), or explaining one idea (an explainer): a spoken script, each tap and screen landing on its word, captions. Length set by the script |

Then follow **Making a promo** or **Making a narrated reel** below.

## Making a promo

### Step P1: the brief

Ask, in one short message, only what you can't find out yourself:

- **Where it will be posted.** This decides the frame and a sensible length:
  Shorts, Reels, TikTok → `vertical`, 15–30 s; YouTube or a website →
  `wide`, 20–60 s; a feed → `portrait` or `square`.
- **What it should say:** the features to show, in their words.
- **How long:** a length in seconds. Every beat stays and the reel plays
  faster or slower to fit; the intro and end card keep their own seconds.
- **The style:** Glass Layers (the default: screens whose cards lift off as
  glass layers, one word per beat), Kinetic Launch, Dark Glow or Story Ad;
  or "you pick".
- **Sound:** music and effects, effects only, or silent (no audio at all).
- **Generated media,** only if you can generate images or video (see
  below). Ask whether they'd like any; otherwise ask whether they have
  pictures or clips of their own to use.

### Step P2: the screens and what each beat features

Draft the spec: one beat per feature, each on a screen from the kit (its id
in `kit.dart`). Then run `dart run blaq_reel map <reel>`: it draws every
screen in the reel flat with each card, row, field and photo numbered and
named, and opens a page. Ask the person which parts each beat should lift,
in order ("Home: 2 and 5"). Write them into the beat's `parts` using the
type and text the map shows.

For each beat choose a move: `lift`, `scan` (reading a receipt or document),
`spread` (several things at once), `fan` (a set of similar things), `zoom`
(one figure or answer), `tap` (something pressed), `pop` (quick wins),
`orbit` (a big moment). Vary them. Push back on picks that won't read: a
beat should show the thing it is about, and a tall part lifted low on the
screen runs into the words.

A part holding a text field can type into it like a keyboard (`typing`):
the app formats it, so "5000" in a money field shows R5,000.00. A beat can
also be one piece of the app on its own (a button and its loading state) if
the kit offers it as a component.

### Step P3: the ground and the media

Run `dart run blaq_reel looks <reel> --at <a telling second>`: the same
moment on every ground, side by side. Recommend one with a reason; let them
pick. A ground can be a look (`ink`, `mesh`, `butter`, `echo`, `studio`,
`grid`), a moving pattern in the app's own colours (`{"preset": "silk",
"mood": "match"}`: no hexes), or a picture (generated or theirs). Any beat
can have its own. Do not invent colours for a ground: the app's palette
already has them; give hexes only when the person asks for specific ones.

If they want generated media, make it now (below), put it in
`app_reels/media/`, wire it into the spec, and show stills with it in.

### Step P4: the words, the intro and the end card

Write each beat's words (Glass Layers: one or two words ending in a full
stop, a verb the person does: "Share.", "Add it."). Offer an intro: up to
three short hook lines before the logo, a question or a feeling the viewer
recognises ("Who paid for {groceries}?"; braces take the accent colour), or
just the logo. Write the end card's closing line. The app's logos play their
own animation. If they have a music track, offer `"beatSync": true` so the
scene changes land on its beats.

### Step P5: check it

Run `dart run blaq_reel storyboard <reel>`: a frame per scene with its
timing, words and sounds, and a notes box under each. Before showing it,
look at stills yourself (`dart run blaq_reel stills <reel> --at 2,5.5,9`)
and fix: words over busy screens, lifted cards out of place or covered,
something cut off, a part showing twice, text that doesn't fit. Then ask
the person for changes and repeat until they say it reads right.

### Step P6: render and hand over

Go to **Rendering and handing over** below.

## Making a narrated reel

Before you write a line, read `MOTION.md`. Three rules run through every
step below:

- **The camera looks at what the voice talks about.** A line that names a
  part of the screen carries a focus, lift or tap on those words.
- **Targets are named parts.** Copy them from the map (`{"type", "text",
  "nth"}`); a point or box only where nothing can be named. A box drawn
  over a listed part misses or overlaps its neighbours.
- **The app does what the line says.** Screens start as the app does. When
  a line says the person speaks, `hear` the words (when the app's host
  offers a cue: `ReelHost(cues: …)` in `app_reels/host.dart`); when they
  type, `type`; when they press, `tap` (with `"press": true` where the
  button really works). Never stage a screen already showing what the line
  is about to make.

### Step N1: how it will be voiced (ask this first)

Ask which of three ways they want, in one message:

1. **A generated voice.** BlaqReel voices the script and times every word.
   Recommend **Kokoro**: free, runs on their machine, fine to publish
   (Apache-2.0). Hosted options: **OpenAI** (needs `OPENAI_API_KEY`; must
   be disclosed to viewers as AI), **Azure AI Speech** (`AZURE_SPEECH_KEY`
   and `AZURE_SPEECH_REGION`), **ElevenLabs** (`ELEVENLABS_API_KEY`; the
   free plan is not for commercial use). Apple's `say` voices only for a
   quick draft.
2. **Script only.** They record it themselves, or use their own voice tool.
   You write the voice script with target times; BlaqReel listens to their
   recording later and aligns the script to it.
3. **A silent click-through,** paced for reading, captions on screen.

Also ask where it will be posted (the format: `wide` for YouTube and
websites, `vertical` for Shorts and Reels), how long (30–60 s is typical),
and, for a walkthrough, the one task it shows; for an explainer, the one
idea. Write their choice into the spec: `voice.provider` (`kokoro`,
`openai`, `azure`, `elevenlabs`), `voice.audio` for a recording, or
`"timing": "read"` for silent.

### Step N2: the script

Draft it with BlaqReel's drafter, which uses the person's own Claude Code
and checks the draft against the app:

```bash
dart run blaq_reel draft add-expense "How to add an expense in ten seconds, for new users" \
  --length 40 --arc walkthrough --format wide
```

It prints the voice script and any problems left (`Line 3: …`). If the
drafter is not available (no Claude Code), write the lines by hand
(`reference.md` → Narrated reels). Either way, read it and fix it:

- **One idea a line**, at most about 22 words; a hook first, a short end
  line on the screen `end` whose last words carry `"go": "end"`.
- **Write `say` for the ear:** no digits or symbols ("eight forty-two");
  typed text is as the app shows it (`"R842"`).
- **Brackets mark anchors**; every `do` key is a bracketed phrase of that
  line, letter for letter. A `chapter` on each line that starts a step.
- **Say only what the screens show**, in the order it happens; "saved" only
  after the line where it is saved.
- **Make the app do it.** Where the person speaks to the app, a `hear` on
  their words: the text as the phone writes it (`"842 at Fynbos Market"`)
  while the voice says it naturally ("eight forty-two at Fynbos Market").
  Write spoken input in the order the app reads it, so what it hears turns
  into what the line promises; if the app would read the words as
  something else, change the words. Where they type, a `type`.
- **Look at what is named.** A line that mentions a button, a row or a
  total by name points at it on those words.

Show the person the script as it will be heard (`dart run blaq_reel script
<reel>` writes `app_reels/voice/<reel>/voice-script.txt`) and ask for
changes.

### Step N3: check every anchor's target

For each action, the target must exist on the screen showing at that word:

- Run `dart run blaq_reel map <reel>` (or open the studio) to see each
  screen's parts with their type and text. A part target copies them
  (`{"type": "SaveButton"}`, `{"type": "AppBtn", "text": "Save"}`). Use a
  part wherever one is listed: it fits the ring to the part and follows the
  app's layout.
- Only where there is nothing to name, use a point `[x, y]` or a box `[l,
  t, w, h]` in fractions of the screen, on what it points at. The drafter's
  check flags a box that sits on a listed part (`part`) and names the part
  to use; the studio turns a box drawn on a part into the part.
- Every `hear` uses a cue the host offers (the check says when it does not,
  `cue`). Lines that name a part and look at nothing are flagged
  (`unseen`).
- Every `screen` and `go` is a kit screen id or `end`. A line starts on the
  screen the one before left on.
- Render a still at each action's moment and look: is the fingertip on the
  button, the focus round the part and only that part, the typed text in
  its box, and has the app made what the line says by the time it is said?

### Step N4: the look

Recommend a look for the brief and the frame, with a reason, and show it:

```bash
dart run blaq_reel looks --narrated                    # the 24, one line each
dart run blaq_reel stills <reel> -f wide --at 4,9      # with "look" set in the spec
```

Good first picks: `clean` (calm, the default), `spot` (a how-to: tooltips
name each tap), `steps` (numbered steps), `saas` (a desktop-feeling
product), `glass` or `violet` (polished), `type` or `wall` (an explainer
carried by its words), `drawn` (friendly). Offer **mixing** when it helps:
a look per chapter (`"chapters": {"payoff": {"look": "glass"}}`), a look per
format, or one slot borrowed (`"borrow": {"camera": "macro"}`). The full
list and rules are in `reference.md` → Looks.

### Step N5: voice it and align it, then look

- **A generated voice:** `dart run blaq_reel voice <reel>` (with
  `--provider` and `--voice` if not the spec's). Read the log's "N of M
  words matched"; if low, add misheard names to `voice.names` and voice
  again. `--line N` voices one line again.
- **Script only:** give the person `app_reels/voice/<reel>/voice-script.txt`
  (or `tts.txt` for a voice tool). When they bring the recording:
  `dart run blaq_reel align <reel> --audio <their file>`.
- **Silent:** nothing to voice; the reel paces itself.

Then render stills and **look at them yourself** before showing anyone:

```bash
dart run blaq_reel stills <reel> -f wide --at 2,6,11,17
```

Better, for a narrated reel, start with `check`, which draws a still at
every action's word and tells you what is wrong without anyone looking:

```bash
dart run blaq_reel check <reel> -f wide     # out/check/<reel>-wide/index.html
```

It exits non-zero and says which line and word when a tap's part is not on
its screen, a real press changes nothing, a focus is off screen, or the app
is still on its splash. Fix those, then look at the page: each tap, focus
and screen change lands on its word (the times are in
`app_reels/voice/<reel>/timing.json`), the spoken line reads, nothing covers
what is being named, and the end card is whole. Fix and repeat. For motion,
render a draft (`dart run blaq_reel render <reel> --draft`: half size, 15 fps,
hardware encoder, in `out/drafts/`) and only then the final, all formats at
once (`render <reel> -f all`; `--jobs N` caps how many run together).

### Step N6: extras, only if wanted

Offer, one at a time and only where they fit: an end card button
(`"end": {"cta": "Get the app"}`) and the fold into the logo
(`"morph": true`); a figure counting up (`count`), a pill (`pill`), a
tooltip (`tip`), chips orbiting (`orbit`), a product diagram (`diagram`);
music synced to its beats (`"beats": true`); other languages (`dart run
blaq_reel translate <reel> --to fr,pt`) and alternative openings (`hooks`);
a 3D hero clip (needs Chrome) or a device clip of the real app (needs
Maestro and a simulator). `reference.md` has each.

### Step N7: render and hand over

Go to **Rendering and handing over**. For a narrated reel, also offer:

- a **poster image** moment and title (`"thumbnail": {"line": 3, "title":
  "…"}`);
- a **loop** for a website or a README (`--loop 4.2-10.6`);
- **chapters** for YouTube (each line with a `chapter`; YouTube needs three,
  each at least 10 s, and the render says when it won't show them).

## Rendering and handing over

```bash
dart run blaq_reel render <reel> --format all          # or the formats they need
dart run blaq_reel render <reel> -f wide --loop 4.2-10.6 --loudness social
```

`render` prints each video and what it wrote beside it: captions (`.srt`,
`.vtt`), chapters, the poster image (`.jpg`) and any loop. Add `--4k` for
2160p, `--reveal` to show it in Finder. Check each file (`ffprobe`: size,
duration, an audio stream unless silent) and look at one frame a second as
a grid (`ffmpeg -i <video> -vf fps=1,scale=240:-1,tile=10x3 grid.png`).

Tell the person exactly where the videos are, what is a placeholder (the
synthesized music pad, a `say` draft voice), any licence duty (OpenAI:
disclose the AI voice), and that they can open the reel in the studio
(`dart run blaq_reel studio`) to adjust anything by hand.

When renders pile up: `dart run blaq_reel clean` (add `--finals` to remove
older videos too; `--dry-run` first to see what would go).

## Generated media

Do this only if your environment can generate images or video (an image
tool, a video tool, an API you have been given). Ask first; never generate
without a yes. If you can't generate, offer to use pictures or clips the
person provides instead.

| Media | Make it | Use it |
| --- | --- | --- |
| A background | The frame's shape (1080×1920 vertical, 1920×1080 wide), calm, no text, soft detail, the brand's colours, a quiet middle where the phone sits | `"ground": {"image": "app_reels/media/bg.png", "dim": 0.2}` |
| Stickers, shapes, textures | Transparent PNGs, simple, in the brand's colours | `"media"`, with a box, timing and a move |
| A short clip (waves, light, particles) | A few seconds, loopable, no text | `dart run blaq_reel media frames clip.mp4 --name waves`, then `"media": [{"frames": "app_reels/media/waves", "fps": 30, "behind": true}]` |

Pictures in `"media"` take a `box` (left, top, width, height in percent of
the frame), `at` and `until` (seconds), `behind`, and a `move`: `float`,
`rise`, `drift`, `zoom`, `spin` or `pop`. One moving thing at a time reads
better.

**Free media instead.** Search Openverse
(`https://api.openverse.org/v1/images/?q=...&license=cc0,pdm`, no key) for
CC0 or public-domain pictures. Open each one and look for watermarks or
signatures before using it. Note each source in
`app_reels/media/CREDITS.md`.

**Rules:** use a real image or video model, never pictures drawn with code
passed off as generated; no text inside generated pictures; no people,
faces, hands or characters, and no other companies' logos; keep the app's
screens the hero. Save everything in `app_reels/media/`. Look at stills
with the media in before showing the person.

## What goes wrong

- **A part matched nothing.** Use the type and text the map shows; check the
  screen's demo data draws it.
- **"No Material widget found"** from a lifted row: the host's wrap must put
  screens on `Material(type: MaterialType.transparency)`.
- **Every letter is a box.** The host isn't loading the app's fonts.
- **A part shows twice.** It sits inside another lifted part; lift one.
- **Words over a busy screen.** Move the words, give them a plate, or (in a
  narrated reel) choose a look whose line sits on a plate.
- **A render hangs with no error.** Something in a scene waits on real I/O
  inside the test's clock: wrap it in `tester.runAsync`.
- **A screen throws or draws blank.** It needs a provider, theme or demo
  data the host's wrap doesn't give it. The full error is in
  `app_reels/out/last.log`.
- **Taps that navigate.** A real press (`"press": true`) runs the app's
  code; a router the host doesn't have will throw. Show navigation with
  `go` instead.
- **The focus ring overlaps a neighbour, or misses.** Its target is a
  hand-measured box: name the part instead.
- **The screen shows the result before the line says it.** It is staged in
  its end state. Start it as the app does and `hear` or `type` the words
  that make the result.
- **A `hear` changes nothing.** The host has no seam with that cue, or the
  app reads the words in another order: check `ReelHost(cues: …)` in
  `app_reels/host.dart`, and write the text the way the app parses it.
- **A tap lands early or late.** The take was misheard: compare `heard`
  with the script in `timing.json`, add names to `voice.names`, voice again.
  If the words changed since voicing, the reel runs on an estimate until
  voiced again.
- **"Kokoro is not set up" / "Listening needs whisper.cpp".** `voice setup`;
  `brew install whisper-cpp`.
- **"… is not set".** A hosted voice's key is missing from the environment:
  ask the person to export it; never write it anywhere.
- **"The hero clip … cannot play" / "The device clip … cannot play".** Run
  the command the message names.
