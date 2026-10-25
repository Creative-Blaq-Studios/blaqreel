# Narrated walkthroughs

## The script is the timeline

A narrated reel is a spec with `lines`. Each line names the screen it plays
on and what is said. Words in `[brackets]` are **anchors**; `do` says what
happens on each.

```json
{
  "format": "wide",
  "look": "clean",
  "voice": { "provider": "kokoro", "voice": "af_heart", "pace": 150 },
  "lines": [
    { "screen": "home", "say": "Paid for the groceries again? Don't type it in.",
      "hold": 0.3, "chapter": "Say it" },
    { "screen": "home", "say": "Tap the [mic],",
      "do": { "mic": { "tap": [0.645, 0.954], "go": "say-it" } } },
    { "screen": "say-it",
      "say": "and just say it: [eight forty-two at Fynbos Market.]",
      "do": { "eight forty-two at Fynbos Market.": { "hear": "842 at Fynbos Market" } } },
    { "screen": "say-it", "say": "It becomes [its own record] as you speak.",
      "chapter": "Check it",
      "do": { "its own record": { "focus": { "type": "SayItRow", "text": "Fynbos Market" } } } },
    { "screen": "end", "say": "Khumio. [Spend, say it, done.]",
      "do": { "Spend, say it, done.": { "go": "end" } } }
  ],
  "end": { "logo": "wordmark", "line": "Spend, say it, done.", "cta": "Get Khumio" }
}
```

Whatever reads the script, BlaqReel **listens to the take** with
whisper.cpp, finds when every word is spoken, and fires each action 0.08 s
before its word. Change a word and voice it again: the taps follow. Targets
are parts named as elsewhere (`{"type": "SaveButton"}`) or, only where
nothing can be named, places in fractions of the screen (a point `[x, y]`,
a box `[l, t, w, h]`): a part fits the ring to itself and follows the app's
layout.

**The app does what the line says.** `hear` feeds the anchor's words into
one of the app's own seams as they are said (the host's `cues`), so the
app's own code makes the record while the voice describes it; the screen
starts as the app does, never staged in its end state. Above, the Say it
screen starts empty and the row the next line focuses is the one the app
just wrote.

The spoken line is on screen, lighting word by word as it is said, with a
step label from each `chapter`. Wide frames put the phone right of centre
and the line beside it; tall frames put the line on a plate under the
phone. The full reference is [`docs/narration.md`](../narration.md).

**Draft it.** `dart run blaq_reel draft add-expense "How to add an expense
in ten seconds, for new users" --length 30` asks your own Claude Code for
the lines, their screens and the actions on their words, from the app's
screens and `copy.md`, checks the draft against the app (every screen, part
and anchor; a box drawn on a part that could be named; a line that names a
part and looks at nothing; a `hear` on a cue the host does not offer),
sends it back once with its problems, and writes the spec with what is
still wrong listed. It asks for named parts, and for a `hear` or `type`
wherever the person speaks or types, so the app makes the result itself. `--arc explainer` writes one idea instead of a
task; `--from <reel>` revises a script; `--hooks 3` drafts openings to test.
Read the draft: it cannot see where a tap leads.

## Three ways to work

Choose one at the start. The script, the moves and the look are the same
in all three.

| | A generated voice | Script only | Silent |
| --- | --- | --- | --- |
| **You** | choose a voice | record it yourself, or use any voice tool | nothing |
| **Run** | `dart run blaq_reel voice <reel>` | `dart run blaq_reel script <reel>`, record, then `dart run blaq_reel align <reel> --audio take.wav` | set `"timing": "read"` |
| **BlaqReel** | voices each line, joins them into one take with the pauses, and times every word | writes a voice script with target times, the screen and the anchors in CAPITALS, and a block for a voice tool; then listens to your recording and times it | paces each line for reading; captions and moves follow it |

The voices:

| Provider | | Key (environment only) |
| --- | --- | --- |
| **Kokoro** (the default) | free, local, Apache-2.0: publish what it makes. 54 voices (`af_heart`, British `bf_emma`) | none |
| **OpenAI** | `gpt-4o-mini-tts` reads the spec's `tone` as instructions; `tts-1-hd`. Its policies require telling viewers the voice is AI | `OPENAI_API_KEY` |
| **Azure AI Speech** | any neural voice in your region (`en-GB-SoniaNeural`) | `AZURE_SPEECH_KEY`, `AZURE_SPEECH_REGION` |
| **ElevenLabs** | your own voice id; the free plan is not for commercial use | `ELEVENLABS_API_KEY` |
| **say** (macOS) | **drafts only**: Apple's licence is personal and non-commercial | none |

```bash
dart run blaq_reel voice say-it                          # Kokoro, af_heart
dart run blaq_reel voice say-it --provider openai --voice marin
dart run blaq_reel voice say-it --line 3                 # voice one line again
```

Lines are cached by their words, so changing an action never voices a line
again. Names the listener might mishear go in `voice.names`
(`["Khumio"]`). Keys are sent only to their provider, never written to a
file, log or error message.

## Looks

A look decides how a narrated reel looks: the ground, the type, the phone,
the camera, the moves and the end card. 24 of them; any look plays any
script. One for the reel (`"look": "violet"`), or mixed: by chapter
(`"chapters": {"payoff": {"look": "glass"}}`), by line, by format, and slot
by slot (`"borrow": {"camera": "macro"}`). A light look handing to a dark
one wipes in from the phone rather than fading through grey.

**Every look takes its colours from the app.** A look supplies structure
and motion; the app's theme supplies colour. BlaqReel works out a
`ReelPalette` from the app's own tokens (or reel.yaml's `ink`, `accent` and
`paper`): neutrals in the hue of the app's page, a ground a few tones off
the page so screens read on it, the accent's tint and glow, and two
companions about 20° either side of the accent. No look holds a hue of its
own, so a butter app gets butter and cool grey, a teal app teal.

<p align="center">
  <img src="../media/narrated-looks.jpg" width="100%" alt="The same moment of Khumio's narrated walkthrough in eight looks: Clean Studio, Violet Glow, Neon Tech, Drawn World, Colour Blocks, Type Wall, Step Cards and SaaS Motion">
</p>

| Look | | Look | |
| --- | --- | --- | --- |
| `clean` **Clean Studio** | the app's pale greys with a field of its accent, the camera closing in on each part (default) | `spot` **Spotlight Guide** | everything dims but the phone; a tooltip names each tap |
| `glass` **Glass Layers** | the line on frosted glass, lifted parts sharp over a soft screen | `tilt` **Brand Tilt** | the phone leaning on a flat brand field, steps numbered beside it |
| `kinetic` **Kinetic Launch** | slow colour, bold words, the key one in the accent | `pills` **Caption Pills** | a coloured pill under the phone carries each line |
| `glow` **Dark Glow** | near black, the phone glowing at its edges | `macro` **Macro Dark** | a close camera skims tilted panels, deep focus blur, no cuts |
| `story` **Story Ad** | big words a few at a time on cards: an ad that talks | `words` **Word Cards** | a full-frame card names each chapter |
| `steps` **Step Cards** | big numbered steps, the control named in bold | `shapes` **Shape System** | shapes move with the voice; the phone arrives at the payoff |
| `type` **Type-led** | huge words; a small phone comes forward as proof | `neon` **Neon Tech** | the app's greys at night, rings glowing in its accent, dashboards lit from within |
| `bleed` **Full-bleed UI** | the screen fills the frame and cuts hard | `data` **Data Panels** | dashboards stacking in 3D; parts fly out as callouts |
| `saas` **SaaS Motion** | an airy gradient of the accent's tint, frosted panels, a pointer doing the work | `tunnel` **UI Tunnel** | one camera flies down a corridor of screens |
| `violet` **Night Glow** | the app's palette taken deep, typed lines, screens through a star, a white end | `drawn` **Drawn World** | the app in a hand-drawn country; no characters |
| `blocks` **Colour Blocks** | the accent, then its companions, a field each chapter; heavy condensed capitals | `orbit` **Orbit Rings** | cards fanned, rings and coins orbiting a dark phone |
| `wall` **Type Wall** | walls of giant key words, a grid of phones at each chapter | `hero` **Hero 3D** | the world between 3D hero clips |

`dart run blaq_reel looks --narrated` lists them; `dart run blaq_reel looks
<reel> --narrated --at 4,9` renders those moments in each, side by side.
More in [`docs/looks.md`](../looks.md).

## Moves and actions

| Action | On its word |
| --- | --- |
| `tap` | a fingertip arrives, presses and ripples (`"press": true` presses the real button). `"hand": "cursor"` on the reel makes it a desktop pointer that glides and clicks |
| `type` | text typed into the real field key by key, through its formatters, or drawn into a box over the screen word by word as it is said |
| `focus` | the camera closes in on a part, the rest dimmed; marked by a `ring`, corner `brackets`, or lit alone (`spot`) |
| `lift` | the part rises toward the camera with its shadow |
| `go` | the next screen arrives: `push` (as a phone's navigation does), `morph` (the phone folds through a shape into the next), `zoomThrough`, `cut`, or `fly` (one camera flying between screens waiting in space) |
| `scroll` | the screen's list scrolls |
| `count` | a figure on the screen counts up to its value, in the figure's own type |
| `pill` | a pill pops beside a part ("Saved"), with a tick that draws itself |
| `tip` | a tooltip names a control |
| `orbit` | chips (Cash, Card, Bank) come out of the phone and orbit it, joined by flowing lines |
| `hero` | a rendered 3D hero clip plays, full frame or in a box |
| `clip` | a recording of the real app plays inside the phone's screen |
| `hear` | the app hears the words as they are said, through its own seam, and makes what follows itself |
| `diagram` | copies of the app's parts lift out beside the phone and explain what it does |

**How the words arrive** (`reveal`, on the reel or a line): `spoken` (faint
words lighting as said), `type` (typed behind a caret), `mask` (each word
rising from behind its line), `swap` (ink, the key words turning to the
accent as they are said).

**The end card.** `end.morph: true` folds the phone into the logo's own
shape and flies it to where the logo lands. `end.cta` adds a button under
the line that rises in and is pressed (`"cta": {"text": "Get Khumio",
"url": "khumio.app"}`).

## Sound

- **The voice** plays as one take; **the music ducks 14 dB under exactly
  the words**, falling 0.2 s before each stretch and back over 0.6 s.
  Cues play on taps, screen changes, pills and the end card.
- **Loudness**: -16 LUFS by default, -14 with `loudness: social` (reel.yaml)
  or `render --loudness social`; true peak about -1 dBTP.
- **Beats**: `dart run blaq_reel beats <track>` finds a track's tempo, beats
  and bars once and keeps them. `"beats": true` moves screen changes, look
  changes and the end card onto the nearest beat (never a word or a tap);
  `"music": {"file": "…", "offset": "auto"}` starts the music so a bar lands
  on the first change, `"endOnBeat": true` so one lands on the end card.
  Packs take `"beatSync"`.

## Delivery

Every render writes, beside each MP4:

| File | |
| --- | --- |
| `<video>.srt`, `<video>.vtt` | captions, on the video's clock |
| `<video>.chapters.txt` | YouTube chapters (`0:00 Say it`), when YouTube would show them (three or more, each at least 10 s); the chapters also go into the MP4 |
| `<video>.jpg` | a poster image drawn by the engine: 1280×720 for wide. `"thumbnail": {"line": 3, "title": "Say it, done"}` picks the moment and sets a title beside the phone |
| `<video>-loop.webp`, `.gif`, `.mp4` | a silent loop, seamless, when asked: `--loop 4.2-10.6` or `"loop": {"from", "to"}` |

`--4k` renders 2160p, the screens painted again at that size. `--quick` is
a fast look at preview quality; `--half` is quicker and soft.
`--no-chapters`, `--no-thumbnail` and `--loop off` turn the extras off.

## Iterate fast

A final takes minutes a format, and most faults (a tap that missed its
button, a focus on a part that is not on the screen) show in one frame. So:
**check, then draft, then the final once.**

```bash
dart run blaq_reel check <reel> -f wide        # stills at every action, in seconds
dart run blaq_reel render <reel> --draft       # the whole video, small and quick
dart run blaq_reel render <reel> -f all        # the final, once, formats at once
```

- **`check <reel>`** draws one still at every action's word time (a
  narrated reel's `tap`, `focus`, `lift`, `hear`, `go`…; a reel without a
  script, its taps and named focuses), and the first and last frames, in
  one test process, moving forward through the reel once. They land in
  `out/check/<reel>-<format>/NN-<action>-<t>s.png` with an `index.html`
  beside them that lists each still with its line, word and action. It
  also reports what the engine can see for itself, and exits non-zero on
  any of it:
  - a tap or press whose part was not found on its screen (or sits off it);
  - a real press (`"press": true`) after which the screen looks the same;
  - a focus on a part that is not on its screen, or is scrolled off it;
  - the app still on its splash after the reel's first scene.

  The app is moved on in strides rather than every frame, so a long
  animation can be caught earlier or later than the render shows it. A
  press that finds nothing is also reported by `render`, as it happens.
- **`render --draft`** is half size, 15 fps and no motion blur, encoded
  with the Mac's hardware encoder when FFmpeg has it (`h264_videotoolbox`;
  else libx264 `ultrafast`), into `out/drafts/`, with the soundtrack. It
  writes no chapters, poster or loops. Finals are unchanged: libx264, the
  same settings and the same bytes as before.
- **`render -f vertical,wide` (or `all`)** runs one process per format at
  once, up to `--jobs N` (default from the core count: 1 under four cores,
  2 up to eleven, then 3; more formats than jobs share a process). Each has
  its own `last-<format>.log` and its lines are tagged `[wide]`. A process
  starts once the one before it is past the app's build and drawing, since
  two builds of one app write over each other's native assets. With
  `--jobs 1` it is one process, as before.


## Languages and hooks

- `dart run blaq_reel translate say-it --to fr,pt` translates a narrated
  reel with your Claude Code: each line for speech, its anchors moved onto
  the words the action lands on, typed text and button labels as the app
  shows them in that language (from its ARB files). It writes
  `app_reels/specs/say-it.fr.json` beside the reel, holding only what
  changes.
- `voice`, `align`, `script`, `stills` and `render` take `--lang fr` (or
  `fr,pt`, or `all`). A render in French draws the app's screens in French
  and writes `say-it-wide.fr.mp4` with French captions, chapters and poster.
  Kokoro speaks English, Spanish, French, Hindi, Italian, Japanese,
  Brazilian Portuguese and Mandarin; other languages go to Azure.
- **Hooks** are alternative openings, in the spec's `"hooks"`. `render
  <reel> --hooks` makes one video each (`-hook1`, `-hook2`), voicing only
  the hook's own lines; `draft --hooks 3` drafts three to test.

## Product diagrams

A `diagram` action explains what the product does with the app's own
widgets, outside the phone: copies of real rows rise out of the screen and
take a form while the phone makes room.

| Form | |
| --- | --- |
| `collapse` | many rows gather into fewer: "8 payments → 3 transfers" |
| `flow` | steps light in turn as they are said: "Add it → Split it → Settle it" |
| `total` | rows stack and a total counts up from the figures they show |
| `compare` | before and after, side by side or wiped across |

```json
"do": { "squares it all up": { "diagram": { "collapse": {
  "from": "home/PaymentRow", "to": "settle/TransferRow",
  "label": "8 payments → 3 transfers", "merge": "three" } } } }
```

## 3D hero clips

A hero clip is a few seconds of the app's own screens and parts on simple
3D objects (a phone, thick cards, coins with the app's mark, frosted glass,
rings), lit and filmed with real depth of field, soft shadows and motion
blur. It renders offline in **headless Chrome** (no Node, no network):

```bash
dart run blaq_reel hero new orbit --mood orbit    # app_reels/hero/orbit.json
dart run blaq_reel hero render orbit --draft      # 16 samples a pixel, quick
dart run blaq_reel hero render orbit -f vertical  # 128 samples: 40–90 s for 4 s
```

Play one on a word (`{"hero": "orbit"}`), as the opening (`"open": {"hero":
"orbit"}`), or in a box in any spec's `media`. Moods: `studio`, `orbit`,
`desk`, `macro`. Needs Chrome or Chromium; `doctor` says whether it is
found.

## Device clips

For what widgets cannot draw in a test (a camera preview, a map, the share
sheet, a permission dialog), a **device clip** records the real app on an
**iOS simulator** or a running **Android emulator**, driven by a
**[Maestro](https://maestro.mobile.dev)** flow written from the script, and
plays it inside the phone's screen on its word.

```bash
dart run blaq_reel clip new share --from say-it --line 2   # app_reels/clips/share.yaml
dart run blaq_reel clip record share --device ios          # records, trims, caches
```

```json
"Share": { "tap": {"type": "ShareButton"}, "clip": {"flow": "share", "speed": "fit", "hold": true} }
```

`clip record --by-hand` records while you drive the app; `clip import
<video>` uses any recording. Needs Maestro and Xcode's simulator or the
Android SDK; `doctor` lists them.
