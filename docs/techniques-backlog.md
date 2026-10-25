# Techniques not built yet

The technique library (the 23 Oct 2026 plan, `docs/techniques-plan.md`) named 145 techniques. 124 are built: 121 are on the docs site's gallery (`docs-site/src/data/techniques.json`) and 3 are demo films. One is left out (below). These 20 are not built; each is an idea that needs new grammar or engine work.

The 10 recipes (combinations of techniques that already existed) were built on 25 Oct 2026 as worked recipes in `skill/blaq-reel/TECHNIQUES.md` → Recipes, each with a clip in the gallery. The 22 step 1 and 2 holdovers (words, grounds, pointing, pieces of the app) were built the same day.

Every "proposed" line below is a sketch from the library, **not** the grammar: none of them parses. Design the real line in `docs/scene-script.md` first.

## Words

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `w-cloud` | Through a cloud of words | idea | 9 | The feature names hang at depths around the centre; the camera flies through them and one comes sharp at a time. | Many features in one beat. | `words "Bills" "Budgets" "Goals" … /   cloud, fly through for 2s` |

## Grounds and light

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `g-pour` | A liquid gradient pours across | idea | 9 | A thick, glossy gradient flows in from one side and covers the frame: the change between two acts. | Between the dark act and the light act. | `join pour #EC4899 #F59E0B for 0.7s` |

## Pieces of the app

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `c-converge` | Many into one | idea | 9 | Chips from many places fly in and settle round one hub: everything in one place. | Integrations, sources, people. | `parts "SourceChip" #1..#6 /   converge on part AppIcon at 1s` |
| `c-horizon` | Rising over a horizon | idea | 9 | A glowing arc lies across the frame like a planet's edge and the app rises over it, tilted back like a floor. | A product reveal after a dark problem act. | `ground arc glow / phone frame none rises at 1s` |
| `c-burst` | Screens burst out of one | idea | 9 | Many screens fly out of a single component (a drop zone, a button) and settle into the finished app. | A result made of many parts. | `part DropZone /   burst screens home, budgets, goals at 1s` |
| `c-through` | Through the product | idea | 9 | Inputs flow in along lines to the product's mark in the middle, and finished cards come out the other side. | What the product does, as a diagram made of real UI. | `flow parts "MessageChip" → logo → part ActionCard at 1s` |
| `c-fanup` | Cards rise in an arc | idea | 9 | A spread of the app's cards rises from the bottom edge in a fanned arc, and the icons of where the data comes from pop above it. | "You have more signals than ever." | `parts AppCard, BudgetRow, GoalCard /   fan up at 0.6s; sources pop at 1.2s` |
| `c-logowall` | A row of logos | idea | 9 | The logos of the apps it works with (or the teams that use it) arrive one by one in a row, each on its own tile. | Integrations, or proof. | `logos "app_reels/logos/*.png" row at 0.4s each 0.2s` |

## The phone and the set

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `d-set` | A styled 3D set | idea | 9 | The device sits in a small built set (a desk, an arch, a sphere) in the brand's colours, lit softly. The product in a place. | A calm, premium opening. | `ground set "desk" colours #F4D3C6 #E2643A` |
| `d-stage` | On a lit stage | idea | 9 | The device stands on a bright edge of light that glows up its face, a horizon of colour behind. | A dark-mode screen given air. | `ground stage glow #6D7CFF` |
| `d-split` | Two apps, one drag | idea | 9 | Two windows side by side; something is dragged from one into the other, and the product reacts. | Where the data goes. | `phones files, ask /   drag part FileChip to phone-1 at 1s` |

## Joins

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `w-glyph` | A glyph that becomes the shape | idea | 9 | A small sparkle sits between two words like punctuation, then grows into a shape that wipes the frame, and the next scene is inside it. | From the problem into the product. | `text "feature ✦ requests" /   glyph ✦ grows to wipe at 1.4s` |
| `t-rings` | Rings sweep across | idea | 9 | Large thin circles slide across the frame and the next line arrives riding one of them, tilted, then straightens. | A light, airy change between words. | `join rings for 0.6s` |
| `c-ribbon` | A ribbon that carries | idea | 9 | A thick ribbon sweeps through the frame, weaving behind the words, then straightens into the next thing: a progress bar. | A flow, a cycle, a pipeline. | `ribbon at 0.4s for 1s into part ProgressBar` |
| `d-paper` | Before turns into after | idea | 9 | The old thing (a paper form, a spreadsheet) turns in place and is the app on its other side. | Replacing a manual way of working. | `part PaperForm /   turn into phone home at 1s` |
| `d-wire` | The screen becomes its wireframe | idea | 9 | The screen dissolves into glowing outlines of its own shapes, a blueprint, before becoming something else. | How it works, or a change of state. | `phone home /   wireframe at 1s for 0.8s` |
| `t-light` | A light leads in | idea | 9 | On a dark ground a single point of light falls, trailing, and where it lands the first words appear. | A cinematic opening. | `ground dark /   light falls at 0s for 0.8s` |
| `c-dock` | The mark docks into the app | idea | 9 | The logo mark, alone and large, shrinks and slides into its place in the app's own sidebar or header, and the app builds out around it. | From the brand into the product. | `logo mark dock into part AppLogo at 0.8s` |
| `c-loaderwords` | The loader becomes the words | idea | 9 | Little squares bounce above a progress bar like a loader, then turn into the letters of what the app is doing: "Analysing…". | A moment of the app thinking. | `loader at 0.2s, becomes text "Analysing…" at 1s` |

## The end

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `e-logo` | A shape becomes the logo | idea | 9 | The last moving shape (a star, an icon, a check) turns into the app's mark, and the name writes itself beside it. | Every ending. | `logo mark from part DoneCheck at 0.2s /   name reveal letter` |

## Left out

Not built, by the person's decision (25 Oct 2026): Khumio, the app every clip is rendered on, has no notification source, so a flood of notifications on it would show something it does not do, and the other apps flying round it would put other apps' names on screen. It would also break MOTION.md's "no more than a third of the frame moves at once". "A panel steps in" was built instead as one of the app's own cards stepping in (`step in` on a part).

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `p-flood` | A flood of notifications | idea | 2 | Notifications stack on the phone faster than they can be read while the apps they come from fly round it. | The problem before the product: too much. | `notify ×6 at 0.3s every 0.25s` |
