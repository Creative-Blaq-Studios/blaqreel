# Techniques not built yet

The technique library (the 23 Oct 2026 plan, `docs/techniques-plan.md`) named 145 techniques. 102 are built: 99 are on the docs site's gallery (`docs-site/src/data/techniques.json`) and 3 are demo films. These 43 are not; each is an idea that needs new grammar or engine work.

The 10 recipes (combinations of techniques that already existed) were built on 25 Oct 2026 as worked recipes in `skill/blaq-reel/TECHNIQUES.md` → Recipes, each with a clip in the gallery.

Every "proposed" line below is a sketch from the library, **not** the grammar: none of them parses. Design the real line in `docs/scene-script.md` first.

## Words

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `w-impact` | An impact word | idea | 1 | One huge word lands with a burst of light lines radiating behind it, glowing, then settles. | A hype beat: the moment the film turns. | `text "Settled." /   impact at 0.5s` |
| `w-stretch` | A word that stretches | idea | 1 | One letter repeats and the word grows longer, a joke in the type: "Tooooo many". | A complaint, an excess. | `text "T{ooooo} many tools" /   stretch at 0.4s` |
| `w-frame` | A phrase in a drawn frame | idea | 1 | A thin outline draws itself around a short phrase while a number inside it counts down or up. | A promise with a number. | `text "in {6} seconds" /   frame drawn at 0.3s; count 6 → 5` |
| `w-stat` | A number leads | idea | 2 | A figure counts up huge and soft, then shrinks into the sentence it belongs to. | A fact that frames the problem, or a result. | `count "48%" from 34 at 0s for 1s, then text "{48%} of people"` |
| `w-cloud` | Through a cloud of words | idea | 9 | The feature names hang at depths around the centre; the camera flies through them and one comes sharp at a time. | Many features in one beat. | `words "Bills" "Budgets" "Goals" … /   cloud, fly through for 2s` |

## Grounds and light

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `g-bloom` | An orb blooms into the light act | idea | 1 | A small glowing orb on dark grows until its gradient fills the frame, and the film is in its light act. | From the problem (dark) into the product (light). | `ground bloom from #000000 to #FFFFFF #EC4899 #60A5FA at 3s for 0.8s` |
| `g-sky` | A vivid sky | idea | 1 | A saturated brand colour with soft, slow clouds of lighter tone in it: bold, for the act where the product takes over. | The product at work. | `ground sky #1D4ED8 clouds #93C5FD` |
| `g-frost` | Soft frost | idea | 1 | Pale blue and pink blurs under frosted glass, barely moving: a quiet, light product world. | Most light SaaS films. | `ground frost #F5F7FF #BFDBFE #FBCFE8` |
| `g-pour` | A liquid gradient pours across | idea | 9 | A thick, glossy gradient flows in from one side and covers the frame: the change between two acts. | Between the dark act and the light act. | `join pour #EC4899 #F59E0B for 0.7s` |

## Pointing at it

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `p-select` | Text selected by a drag | idea | 2 | A pointer drags across words on the screen and the selection grows behind them, as a person would copy something. | Showing what is about to be shared. | `select "742 Evergreen" to "4832" at 1s for 0.6s` |
| `p-redact` | Values change in place | idea | 2 | The sensitive values on a screen are marked with bars that sweep across them, then replaced, while the rest stays put. | Anything the app transforms: categorised, converted, cleaned. | `type "x" into redact at 1s (a seam) /   with marks on the changed words` |
| `p-intercept` | A panel steps in | idea | 2 | A panel from the product slides over another screen with a glow: a warning, a suggestion, a notification arriving. | A reminder, an alert, an assistant stepping in. | `notify "Bill due tomorrow" at 2s` |
| `p-loader` | A big icon at work | idea | 2 | One large icon with a ring turning round it holds the frame while a line lands under it. | The product's promise, before the logo. | `icon "shield" working at 0s, text "Don't wait." at 0.6s` |
| `p-flood` | A flood of notifications | idea | 2 | Notifications stack on the phone faster than they can be read while the apps they come from fly round it. | The problem before the product: too much. | `notify ×6 at 0.3s every 0.25s` |
| `p-voice` | A message, heard | idea | 2 | A voice message plays in its bubble (the wave fills as it goes) and its words write themselves underneath. | Say it, or a request someone sends. | `phone chat /   type "So I was thinking…" into voice at 1s for 2s` |
| `p-callout` | A line from words to the app | idea | 2 | A thin dashed leader runs from a line of words to the part of the app it names, and both hold together. | Linking a claim to its proof. | `text "your shared goal" /   callout to part _LeadGoalCard at 1s` |
| `p-label` | Labels on the scattered pieces | idea | 2 | Pieces of the app float about and small labels pop onto them one by one, naming each problem: data entry, phone calls, portals. | A messy before, named. | `fragments … with labels "Data entry" "Phone calls" at 0.4s each 0.3s` |
| `p-clock` | A clock that runs | idea | 2 | A big clock's hands race round while a ring fills: hours lost. Problem tags drift past it. | Time a task takes, before the product. | `clock at 0s for 2s, ring fills` |
| `p-timer` | A timer ticking | idea | 2 | A running time in the corner of a component counts up: how long this takes. | Showing slowness, or speed. | `count "00:01:12" up at 0s` |
| `p-pointer-you` | A pointer called You | idea | 2 | The pointer carries a small label (You), so every click reads as the viewer's own: the product does the rest. | "You" do this; the product does that. | `touches cursor label "You"` |
| `p-tour` | A pointer tours a row | idea | 2 | A row of features sits under a line; the pointer moves along it and each one lifts as it passes. | Many features, one beat. | `touches cursor /   hover "FeatureIcon" #1..#7 each 0.3s` |
| `p-glow` | A press that glows | idea | 2 | A button alone, the pointer presses it and a soft light fills it from where it was pressed. | The one action that matters. | `tap "Export App" /   glow #86EFAC` |

## Pieces of the app

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `c-writes` | The app writes it | idea | 2 | A draft, a description, an answer types itself into the app's own field, the key phrase in the accent. | What the product produces for you. | `type "I've also included…" into reply at 1s for 1.5s` |
| `c-iconrow` | Icons light up in a row | idea | 2 | A row of feature icons sits dim under the words; each lights in the accent as the line naming its benefit appears. | A list of benefits without a list. | `parts "BenefitIcon" #1..#6 /   light each 0.8s with text` |
| `c-curve` | A curve that draws | idea | 2 | A thick line draws across the frame like a chart, small labelled points appearing along it as it passes. | Growth, or a journey in three words. | `curve through "Clarity" "Speed" "Confidence" at 1s for 1.4s` |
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
