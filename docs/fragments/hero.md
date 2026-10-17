# Hero: 3D hero clips (for the integration step)

What users can now do, to merge into `reference.md`, `README.md`,
`SKILL.md` and the changelog.

## What it is

A **hero clip** is a few seconds of the app's own screens and parts on
simple 3D objects (a phone, thick cards, coins with the app's mark, frosted
glass, thin rings), lit and filmed with real depth of field, soft shadows
and motion blur, and rendered offline. Reels place it like any clip: full
frame as an opening, on a word in a narrated reel, or in a box anywhere.

It renders in headless Chrome with plain three.js WebGL (r169, vendored in
`blaq_reel/lib/hero/vendor/three/` with its MIT licence: no Node, no npm,
no network). Each output frame is the average of `spp` sub-frames (128 by
default), each with its own sub-pixel jitter (anti-aliasing), point on the
lens (true thin-lens depth of field), point on each light (soft shadows)
and moment inside a half-frame shutter (motion blur). Time comes from the
frame number, so a frame renders the same every time on one machine.

Product only: the app's own screens and parts, simple props, the brand's
colours. No people, hands or third-party logos.

## Commands

| Command | What it does |
| --- | --- |
| `dart run blaq_reel hero new <name> [--mood orbit] [--force]` | Starts `app_reels/hero/<name>.json` from a mood, with the catalogue's first screen that has parts on the phone and its largest parts on the cards |
| `dart run blaq_reel hero render <name>` | Renders it: frames, then the MP4 |
| `--draft` | 16 samples a pixel instead of 128, kept apart from the full render |
| `--format wide\|vertical\|square\|portrait` (`-f`) | The frame; the scene's `size` by default. Tall frames (narrower than 0.9) use the preset's tall layout |
| `--spp <n>` | Samples a pixel, over the scene's `quality` |
| `--frames 0,60,119` | Only those frames (counted from 0), no video: a quick look at a few stills |
| `--catalogue <dir>` | A catalogue (its `map.json` and pictures) other than the studio's |
| `--out <dir>` | Where `hero/` goes, over reel.yaml's `out` |
| `--open` | Opens the video |
| `dart run blaq_reel hero list [-f vertical]` | The scenes, their mood and length, and whether each is rendered (or a draft only, or why not) for a format |

`doctor` gains an optional line: whether Chrome (or Chromium) is found. Set
`BLAQ_REEL_CHROME` (or `CHROME`) to its path when it is somewhere unusual;
`BLAQ_REEL_CHROME_FLAGS` adds flags (space separated). `BLAQ_REEL_HERO_DIR`
points at another copy of the renderer.

If the catalogue (`<out>/studio/catalogue/`) has never been drawn,
`hero render` draws it first (`flutter test` with the catalogue task).

## Output

```
app_reels/out/hero/<name>/
  <format>/frame-0001.png …    full render, one PNG a frame (RGBA when transparent)
  <format>/hero.json           what the frames were made from (the cache record)
  <format>-draft/…             the draft, kept apart
  <name>-<format>.mp4          H.264, CRF 16
  <name>-<format>-draft.mp4
  <name>-<format>.mov          ProRes 4444 with alpha, only when transparent
```

Frames are per format, so a vertical reel and a wide one each place their
own. A transparent clip's MP4 is composited on mid grey for viewing; its
frames and `.mov` keep the alpha.

## The scene file: `app_reels/hero/<name>.json`

Only `mood` is required; the preset fills everything else, and anything the
scene gives overrides it. The smallest useful scene names the faces:

```json
{
  "mood": "orbit",
  "objects": [
    { "id": "phone", "face": "home" },
    { "id": "card", "face": "home/BalanceCard" },
    { "id": "card2", "face": "home/BillCard" },
    { "id": "card3", "face": "activity/RecentList#2" }
  ]
}
```

| Key | Value | Default |
| --- | --- | --- |
| `mood` | `studio`, `orbit`, `desk`, `macro` | required |
| `length` | seconds, 0.05 to 60 | the preset's (4) |
| `fps` | 1 to 120 | 30 |
| `size` | a format name, or `[width, height]` in pixels | `wide` |
| `transparent` | clear background: only the objects, their shadows on the ground and the glow | `false` |
| `objects` | a list, merged with the preset's by `id` (below) | the preset's |
| `camera` | `{"keys": [...], "aspect": a}`: `keys` replace the preset's; `aspect` is the width over the height it was framed for | the preset's |
| `focus` | `{"target": id, "aperture": lens radius in units, "distance": units}`; `distance` overrides `target` | the preset's |
| `quality` | `{"spp": 1 to 4096}` (or the number alone) | 128 |
| `world` | tuning of the mood's world (below), merged | the preset's |
| `tall` | `{objects, camera, focus, world}` used instead in tall frames | — |
| `note` | free text | — |

Unknown keys, wrong types, keys out of time order, unknown eases or colours,
a focus on an object that is not there: every problem is listed with its
path (`objects[2].keys[1].ease: one of out, arrive, …`) before anything
starts.

### Objects

| Key | Value |
| --- | --- |
| `id` | a name, unique in the scene; a preset's id restyles that object |
| `kind` | `phone`, `card`, `coin`, `glass`, `ring` (needed only for a new object) |
| `face` | what goes on its front: a screen id (`home`, for a phone), a part (`home/BalanceCard`, the nth of that name `home/BalanceCard#2`, for a card or glass), a component id (a card), `logo/mark` (a coin; the default when the catalogue has a `mark`) |
| `back` | a card's back, as `face` |
| `size` | in units of 10 cm: a phone's height (1.56), a card's or glass panel's width, a coin's diameter, a ring's radius |
| `material` | overrides, by kind (below) |
| `keys` | `[{"at": s, "pos": [x, y, z], "rot": [x, y, z] degrees, "scale": n or [x, y, z], "show": 0..1, "ease": e}]` |
| `float` | a bob and sway: units, or `{"amp", "speed"}` (cycles a second) |
| `off` | `true` removes a preset's object |

A preset's phone, cards and glass panels that the scene gives no `face` are
left out (and `hero render` says which). An object the scene adds must have
one.

Keys hold before the first and after the last; between two, a value moves
along the later key's `ease`: `out`, `arrive`, `inOut` (the default),
`leave`, `linear`, `drift`, `pop`, the engine's eases by the same names.
Camera keys take `pos`, `look`, `fov` (degrees, framed for `aspect`) and
`roll`.

Materials:

| Kind | Keys |
| --- | --- |
| phone | `color` (the frame), `metalness`, `roughness`, `glow` (screen light), `screen` (screen brightness) |
| card | `edge` (two colours the rim shades between), `metalness`, `roughness`, `clearcoat`, `glow`, `depth`, `bevel`, `radius` (corner, a fraction of the width; found from the part's picture by default), `faceRoughness` |
| coin | `color`, `metalness`, `roughness`, `clearcoat`, `relief` (how raised the mark is) |
| glass | `tint`, `attenuation`, `attenuationDistance`, `thickness`, `frost`, `depth`, `glow`, `shape` (`panel` or `cube`) |
| ring | `color`, `glow` (`false` for chrome), `intensity`, `base` (the dim part of the arc), `arc` (radians a second the bright arc travels), `arcStart`, `thickness`, `roughness` |

Colours are `#rrggbb`, the brand's `accent`, `ink`, `paper` (from
reel.yaml), shades `accent-deep`, `accent-soft`, `ink-soft`, `paper-deep`,
`white`, `black`, or `mix(a, b, t)`.

World tuning (`world`): `color`, `glow` (colours), `floor`, `wall`, `curve`
(the sweep's shape), `env` (reflections), `exposure`, `bloom`, `contact`
(contact shadow strength), `contactHeight`, `key` (`[x, y, z]`),
`keyRadius` (softness), `keyIntensity`, `halo`, `haloIntensity`, `wash`
(`[x, y]` of the macro backdrop's accent wash), `washStrength`.

## Faces and parts

A part is cropped from the catalogue's picture of its screen with the rect
in the catalogue's `map.json`, scaled by the picture's own pixels over the
screen's logical size (so 2× and 4× catalogues both work; 4× is sharper).
Its corners are measured from the picture (a circle or a continuous
corner, and its radius), the page that shows round them is filled with the
card's own colour, and the card's mesh takes the same corner, so no page
fringe shows. On glass, the card's ground is cleared so only its content
shows on the frosted panel.

## The moods

Each is a preset (`blaq_reel/lib/hero/presets/<mood>.json`): a world, a
layout with keys for wide frames and a tall one, a camera move and a focus.
Their objects' ids are what a scene names.

| Mood | World | Objects (ids) | Move |
| --- | --- | --- | --- |
| `studio` | a pale paper sweep tinted with the accent (wall into floor), a soft key and a big soft fill | `phone`, `card` (lifts out of the screen to the lens), `card2`, `card3` (fan out from behind the phone), `coin`, `cube`, `cube2` (frosted glass cubes) | the camera eases across and in |
| `orbit` | a dark floor with a pool of light, an accent glow behind, cool and accent rim lights | `phone`, `card`, `card2`, `card3` (a deck that fans open), `ring` (glowing, its bright arc travelling), `chrome` (a chrome ring), `coin`, `coin2` | the camera orbits a little and closes in |
| `desk` | from above, a desk tinted with the accent, a soft window light, contact shadows | `phone` (lying on the desk), `card` (on the desk), `note`, `note2` (frosted glass notifications floating up), `coin` | the camera eases down |
| `macro` | near black with a low wash of the accent | `card` (a large panel tilted back, its thick edge shading through the accent), `card2` and `ring` (far behind, out of focus) | the camera glides close along the panel |

## Placing a clip in a reel

Reels find a scene's frames for the format being rendered in
`<out>/hero/<name>/<format>/`, the full render if it is current, else a
current draft. A clip plays once from its start for its length, then holds
its last frame.

- **Any spec**: a `media` entry (in the spec, `open`, `end` or a beat)
  `{"hero": "orbit", "at": 1.5, "box": [50, 0, 50, 50], "behind": true}`.
  `box` is in percent like other media; `fit` defaults to `cover`.
  `{"frames": "app_reels/out/hero/orbit/wide"}` works too, as any folder of
  frames (looping unless `"loop": false`).
- **A narrated reel's word**: the `hero` action, `"do": {"come together":
  {"hero": {"scene": "studio", "box": "full" | [l, t, w, h], "behind":
  false}}}`, or `{"hero": "studio"}`. It starts on its anchor (0.08 s
  early, as every action) and holds for the clip's length; `box` is in
  fractions of the frame, as action boxes are. In the plan it carries
  `scene`, `box`, `behind`, `e` (start plus the clip's length), `frames`
  and `fps`.
- **A 3D opening**: `"open": {"hero": "orbit"}` plays the clip full frame
  before the voice; the intro is the clip's length (or `open.length`). No
  logo unless `open.logo` names one; `open.lines` still play over it. It
  hands over to the voice with the usual zoom. In Glass Layers specs too.
- With `"transparent": true` the clip sits over the reel's ground: render
  it transparent, then place it in a box or full frame.

A reel that names a scene whose frames are missing, unfinished or stale
(the scene file, the brand colours or a picture it shows changed) stops
and says exactly what to run: ``The hero clip "orbit" (vertical) cannot
play: it has not been rendered. Render it first: `dart run blaq_reel hero
render orbit --format vertical` ``. The engine never starts Chrome from
inside `flutter test`.

Before a clip is rendered, the plan (and the studio) times it by its scene
file's `length` (4 s when absent).

## The Hero 3D look

`"look": "hero"` (Hero 3D) is the world of the clips between them: near
black with a low wash of the accent, the phone in a dark glossy body, a thin
ring of the accent orbiting behind it with a travelling bright arc, deep
depth blur, spot focus. It does not render clips itself; a reel that opens
on `orbit` or `macro` and plays clips on words wears it so the 2D stretch
matches. Catalogue entry `hero`, builder `heroLook`.

## The studio

The editor's **Media** tab lists the hero scenes with their state for the
format on screen, a **Draft** button (renders a draft in the background,
with progress) and **Play** (the clip, full or draft). The Actions menu
gains **3D hero clip**. Endpoints: `GET /api/hero?format=`, `POST
/api/hero/render {name, format, draft}`; videos from `/out/hero/…`. The
studio's plan times hero actions by their rendered clip, or the scene's
`length`.

## Caching

`hero.json` beside the frames records a key: the resolved job (scene merged
with its preset, the brand, sizes, samples), each picture's contents, every
file of the renderer, and the GPU's name. Rendering again:

- does nothing (and starts no browser) when nothing changed on this machine;
- draws only missing frames when the key matches (an interrupted render
  resumes);
- clears and redraws everything when anything changed, including another
  GPU (frames are only bit-identical on one machine).

Reels check the scene file, brand and pictures only (not the renderer or
GPU): a renderer update leaves clips playable until re-rendered.

## Render times (Apple M4, Chrome on Metal, 1920×1080, 4 s at 30 fps)

| Mood | Full (128 spp) | Draft (16 spp) |
| --- | --- | --- |
| `studio` | 0.77 s a frame, 92 s | 0.29 s a frame, 35 s |
| `orbit` | 0.32 s a frame, 38 s | 0.13 s a frame, 16 s |
| `desk` | — | 0.14 s a frame, 17 s |
| `macro` | — | 0.14 s a frame, 17 s |

Time grows with pixels × samples; glass (transmission) and two soft lights
make `studio` the slowest. Fine for 3–6 s clips, not whole reels. If
Chrome falls back to software rendering (SwiftShader, llvmpipe), the render
warns: expect it 20–50× slower.

## Fixed from the experiment

- **Grey band on the dark floor**: the rim lights behind glanced off the
  floor's sheen at the horizon. The floor is matte now, with a pool of
  light that falls off to exactly the background.
- **Faint contact shadows**: a contact-shadow pass (the casters drawn from
  under the ground by height, blurred, laid on the ground) for the sweep,
  floor and desk.
- **Stepped copies on thin out-of-focus rings**: lens samples now walk a
  sunflower spiral in a scrambled order (Halton pairs fell into rows); a
  ring is drawn as wide as the gap between copies at its depth and as much
  fainter (the glow conserved), and chrome shades its whole width as its
  middle once copies of its thin highlights would show apart.

## Decisions

- Frames go in a folder per format (`<name>/<format>/`), not one folder,
  so each frame of a reel places its own; drafts are kept apart.
- Presets are JSON beside the renderer, merged in Dart, so the page draws
  one fully resolved scene and Dart can check everything first.
- Scene objects merge by `id`; `keys` replace, `material` merges.
- Faces are cropped in the page (canvas), not in Dart: the CLI has no image
  library and needs none.
- The page and the CLI talk over plain HTTP (the page POSTs each PNG), not
  the DevTools protocol.
- A transparent clip composites on mid grey in its MP4 and keeps alpha in
  its frames and a ProRes 4444 `.mov`.
- `--frames` with a changed key clears the old frames like any render.

## Limits

- Glass reads as frosted plastic more than glass; no bounce light (no colour
  bleed); coins are smooth, not sandblasted.
- Determinism is per machine: another GPU redraws.
- Linux and Windows Chrome flags are untested (macOS uses
  `--use-angle=metal`); use `BLAQ_REEL_CHROME_FLAGS` to adjust.
- No live preview in the studio: drafts render as clips.
- Reels do not notice a renderer update (only the scene, brand and
  pictures).

## Dart API

- `package:blaq_reel/hero.dart` (no Flutter): `HeroScene.parse`,
  `HeroSceneError`, `HeroCatalogue`, `HeroFace`, `cropRect`, `pngSize`,
  `heroJob`, `isHeroColour`, `heroSizes`, `heroMoods`, `heroKinds`,
  `heroEases`, `heroSpp`, `heroDraftSpp`; `heroFramesDir`, `heroVideo`,
  `heroFrameName`, `heroBrand`, `heroInputs`, `HeroManifest`, `HeroClip`,
  `HeroClipError`, `heroStale`, `findHeroClip`, `usesHeroes`,
  `resolveHeroes`, `heroLengths`; `HeroHash`, `hashString`, `hashFile`.
- `ActionKind.hero`, `NarrationAction.heroKeys`, `heroLength` (plan.dart).
- `Media.loop` (default `true`; `false` holds the last frame).
- `heroLook`, and the `hero` entry in `lookCatalogue`.
- The CLI side (`lib/cli/hero.dart`): `renderHero`, `HeroServer`,
  `HeroStudio`, `findChrome`, `chromeFlags`, `heroDoctor`, `heroScenes`,
  `starterHeroScene`, `heroRendererDir`, `loadHeroPresets`,
  `heroRendererHash`, `heroInputsKey`, `heroKey`.
