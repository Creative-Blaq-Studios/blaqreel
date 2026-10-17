# Looks

A **look** decides how a narrated reel looks: the ground and its colours,
the type, the phone, the camera's habits, its moves and its end card. There
are 24. Any look plays any script; a reel can wear one, or mix them by
chapter, line and format, or borrow one slot (the camera, the way words
arrive) from another. How mixing works: [`narration.md`](narration.md#looks-and-mixing).
How to add one: [`contributing-looks.md`](contributing-looks.md).

**Colour comes from the app, never from the look.** A look supplies
structure and motion: where the light sits, what the props are, how the
camera moves. Its colours are roles of the app's `ReelPalette` (see
[Colour](#colour) below), so every look fits every app.

```json
{ "look": "violet" }
{ "look": "clean", "chapters": { "payoff": { "look": "glass" } }, "end": { "look": "glow" } }
{ "look": "neon", "formats": { "vertical": { "look": "orbit" } } }
{ "look": "glass", "borrow": { "camera": "macro", "transition": "tunnel" } }
```

```bash
dart run blaq_reel looks --narrated            # list them (--json for everything)
dart run blaq_reel looks <reel> --narrated --at 4,9 --looks clean,violet,neon
```

<p align="center">
  <img src="media/narrated-looks.jpg" width="100%" alt="The same moment of Khumio's narrated walkthrough in eight looks: Clean Studio, Violet Glow, Neon Tech, Drawn World, Colour Blocks, Type Wall, Step Cards and SaaS Motion">
</p>

## The 24

Every look is pure product: screens, type, shapes and light, never people,
hands or characters. Each holds the spoken line at 4.5:1 against what it
sits on, in every format it suits.

| Look | Name | Suits | What it looks like |
| --- | --- | --- | --- |
| `clean` | Clean Studio | all four | A pale ground in the app's own greys with a soft field of its accent and a companion, the phone in an ink body, the camera closing in on each part as it is named. The default. |
| `glass` | Glass Layers | all four | The brand ink with the accent glowing, the line on frosted glass, the phone tilted in 3D, lifted parts floating sharp over a softened screen. |
| `kinetic` | Kinetic Launch | wide, square | A light ground of slow colour, bold words with the key one marked in the accent, the phone turned to them. |
| `glow` | Dark Glow | wide, vertical | Near black, the phone glowing at its edges in the accent, the camera gliding past at an angle. |
| `story` | Story Ad | vertical, portrait | Big, centred words a few at a time on cards, over the brand ink: an ad that talks. |
| `steps` | Step Cards | wide, vertical | Big numbered steps beside the phone, the control named in bold: a card that changes as each step and control is said. |
| `type` | Type-led | wide, vertical | Huge, heavy words carry the idea; the phone stands small to one side and comes forward as proof when a part is lifted. |
| `bleed` | Full-bleed UI | vertical, portrait, wide | The screen fills the frame and cuts hard from one to the next; one big phrase over the foot on a dark scrim. |
| `saas` | SaaS Motion | wide, square, vertical | An airy gradient of the accent's tint and companions, frosted panels in slight 3D, a pointer doing the work, words rising into place, one long glide of the camera. |
| `violet` | Night Glow | vertical, wide | The app's palette taken deep, warmed by its accent's tint, with a low glow of the accent, each line typed behind a caret, screens passing through a star, and a switch to white for the end card. (Its id is still `violet`.) |
| `blocks` | Colour Blocks | vertical, portrait, wide | Bold flat colour, the accent and then its two companions, a new one each chapter, melting blobs, phone-shaped blocks and the line in heavy condensed capitals. |
| `wall` | Type Wall | vertical, square, wide | Walls of the line's key words in giant type, screens cutting, the camera pulling back on a grid of the app's phones at each chapter. |
| `spot` | Spotlight Guide | wide, vertical | Everything dims but the phone, and a tooltip names each tap: a calm how-to. |
| `tilt` | Brand Tilt | wide, vertical | The phone leaning in deep perspective on a flat field of the brand colour, its steps numbered beside it, a coin or a card sliding past. |
| `pills` | Caption Pills | wide, vertical | Screens slide over a soft wash of the accent's tint; a pill of the accent under the phone carries each line of the voice. |
| `macro` | Macro Dark | wide, vertical, portrait | A close camera skims tilted panels in the app's greys at night with deep focus blur: one line of type, no cuts. |
| `words` | Word Cards | wide, vertical | White, the phone leaning a little, bold words beside it, and a full-frame card naming each chapter. |
| `shapes` | Shape System | wide, vertical, square | Dots, rings and tiles in the app's colours (its accent, ink and a companion) gather, split and bounce with the voice; the phone arrives only at the payoff. |
| `neon` | Neon Tech | all four | The app's greys at night: rings and icons glowing in the accent's light and a companion of it, dense dashboards lit from within, neon edges on the panels. |
| `data` | Data Panels | all four | Dashboards float and stack on alternating dark and light grounds of the app's own greys; lifted parts fly out as callouts by the words. |
| `tunnel` | UI Tunnel | wide, vertical, portrait | One continuous camera flies down a corridor of screens, lit in the accent and a companion, to the next scene. |
| `drawn` | Drawn World | wide, vertical, square | The real app in an illustrated country drawn in tones of the accent's hue: a sun crossing the sky, hills, swaying plants and a signpost naming each chapter. No characters. |
| `orbit` | Orbit Rings | all four | Cards fanned beside a dark phone, glowing rings orbiting it, a coin or two stamped with the app's mark. |
| `hero` | Hero 3D | wide, vertical | The world between 3D hero clips: near black, a wash of the accent, a dark glossy phone, a thin ring orbiting behind it. |

`glass`, `kinetic`, `glow` and `story` bring the four style packs' looks to
narrated reels; the packs themselves are unchanged.

## Their moves

What each look does unless the spec says otherwise. A spec's `hand`,
`focusStyle`, `reveal`, `tips` and a `go`'s `via` win over these; `borrow`
takes one from another look.

| Look | Taps | Focus | Words arrive | Screens change | Line sits |
| --- | --- | --- | --- | --- | --- |
| `clean` | finger | ring | spoken | push | beside |
| `glass` | finger | ring | spoken | zoomThrough | plate |
| `kinetic` | finger | ring | spoken | push | beside |
| `glow` | finger | spot | spoken | push | beside |
| `story` | finger | ring | spoken | cut | cards |
| `steps` | finger | ring | spoken | push | beside |
| `type` | finger | ring | spoken | push | beside |
| `bleed` | finger | brackets | spoken | cut | over |
| `saas` | cursor | brackets | mask | push | beside |
| `violet` | finger | ring | type | morph | beside |
| `blocks` | finger | ring | spoken | push | beside |
| `wall` | finger | ring | mask | cut | beside |
| `spot` | finger, with tips | spot | spoken | push | beside |
| `tilt` | finger | ring | spoken | push | beside |
| `pills` | finger | ring | spoken | push | pill |
| `macro` | finger | spot | spoken | fly | beside |
| `words` | finger | ring | spoken | push | beside |
| `shapes` | finger | ring | spoken | push | beside |
| `neon` | finger | brackets | spoken | push | beside |
| `data` | finger | ring | spoken | push | plate |
| `tunnel` | finger | brackets | spoken | fly | beside |
| `drawn` | finger | ring | spoken | push | beside |
| `orbit` | finger | ring | spoken | push | beside |
| `hero` | finger | spot | spoken | push | beside |

## Notes on some

- **Step Cards, Word Cards, Type Wall, Colour Blocks and Shape System**
  draw from the script's chapters. Give the lines a `chapter` where each
  step starts; without chapters Word Cards has no cards and Data Panels
  keeps its dark ground.
- **Spotlight Guide** names every tap with a tooltip; `{"borrow": {"hand":
  "spot"}}` gives any look its tips.
- **Caption Pills** puts each line on a pill under the phone; borrowing
  `captions` from `pills` does the same on any look.
- **Full-bleed UI** follows the part a focus or lift names, since a tall
  screen cropped to a wide frame shows only a band of it.
- **Shape System** holds the phone back until the payoff (the last chapter
  when there are two or more); actions on the held-back phone are left out.
- **Night Glow** ends on white; **Data Panels** turns its ground from dark
  to light at each chapter, its line on a block of the accent.
- **Macro Dark** and **UI Tunnel** never cut: the camera flies from screen
  to screen. `"borrow": {"transition": "tunnel"}` flies any look; a `go`
  with `"via": "fly"` flies once.
- **Neon Tech** lights its rings in the palette's glow and a companion of
  the accent, bright; the accent itself marks the dashboards.
- **Colour Blocks** sets the line in Anton, which BlaqReel bundles (SIL OFL
  1.1). The other looks use the brand's own faces.
- **Hero 3D** is for reels that play 3D hero clips, so the stretches between
  them match.
- Looks that draw a lot cost more to render: against Clean Studio, Macro
  Dark and UI Tunnel take about 2.8 times as long a frame, Orbit Rings 2,
  Neon Tech 1.7.

## Colour

Every look paints with a `ReelPalette`: colour **roles** worked out from the
app's theme, never hues of the look's own. Black and white appear only as
shadows and highlights.

| Role | What it is | Khumio, light | Khumio, on a dark ground |
| --- | --- | --- | --- |
| `base`, `baseDeep` | the ground's gradient: the page's own neutral (its hue and low chroma), a few tones under the page | `#EBEBED`, `#DDDDDF` | `#0F1113`, `#040607` |
| `surface` | plates and panels | `#FFFFFF` (the card) | `#202224` |
| `tint` | the accent's hue at low chroma, a wash | `#FFEFD0` | `#3D2E04` |
| `glow` | the accent at a soft tone, drawn at 40–60% (15–25% on dark) | `#FFDF94` | `#E7C266` |
| `companions` | two colours about 20° either side of the accent, harmonised to it | `#FFE4C8`, `#EFEBA2` | dim, at tone 26 |
| `accent`, `onAccent` | the accent, sparingly, and what reads on it | `#FFD97A`, `#17181A` | the same |
| `ink`, `inkSoft` | words on the ground | `#17181A`, the app's quiet text | `#EEEEF0`, `#B0B0B2` |

Where the palette comes from, first found first:

1. **The kit**: `ReelKit(palette: ReelPalette.fromTokens(page:, card:, ink:,
   inkSoft:, accent:, onAccent:))` with the app's real tokens, or
   `ReelPalette.fromTheme(theme)` from a Flutter `ThemeData`.
2. **reel.yaml**: `ink`, `accent` and `paper` (and, if named, the screens'
   `page`, `card`, `inkSoft` and `onAccent`).
3. `ReelPalette.fromSeed(accent)`: Material's tonal-spot scheme, the last
   fallback.

A light look on a light-themed app takes `palette.light` (the screens' own
side); a dark look takes `palette.dark`, the same greys taken to night.
Moods (`match`, `lifted`, `deep`, `bold`) give a spec's own ground; see
[`narration.md`](narration.md#the-reels-ground). Colours mix in OKLab, so a
fade between two colours never passes through grey.

`test/grounds_test.dart` guards this: it draws every look's ground and the
props behind its phone for three apps (butter, teal, red) and fails if any
coloured pixel strays more than 35° from the accent or its companions, or
if a ground sits within 3 tones of the screens' page.
