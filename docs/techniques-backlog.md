# Techniques not built

The technique library (the 23 Oct 2026 plan, `docs/techniques-plan.md`) named 145 techniques. 143 are built: 140 are on the docs site's gallery (`docs-site/src/data/techniques.json`) and 3 are demo films. Two are left out (below). None is left to build.

The 10 recipes (combinations of techniques that already existed) were built on 25 Oct 2026 as worked recipes in `skill/blaq-reel/TECHNIQUES.md` → Recipes, each with a clip in the gallery. The 22 step 1 and 2 holdovers (words, grounds, pointing, pieces of the app) and the 19 step 9 ideas (reveals, joins, grounds, parts converging and flowing, a drag, a wireframe, a ribbon, a logo docking and growing out of an icon, and four more recipes) were built the same day.

## Left out

Not built, by the person's decision (25 Oct 2026). Every "proposed" line below is a sketch from the library, **not** the grammar: none of them parses.

**A flood of notifications.** Khumio, the app every clip is rendered on, has no notification source, so a flood of notifications on it would show something it does not do, and the other apps flying round it would put other apps' names on screen. It would also break MOTION.md's "no more than a third of the frame moves at once". "A panel steps in" was built instead as one of the app's own cards stepping in (`step in` on a part).

**A row of logos.** Khumio connects to no other apps, and no teams are named as using it, so a row of logos on it would claim integrations or customers it does not have; other apps' logos are not ours to show either. A row of the app's own icons lighting in turn (`icon … light`) does the same job with what the app really does.

| id | Technique | Kind | Step | What it is | On Khumio | Proposed (not grammar) |
| --- | --- | --- | --- | --- | --- | --- |
| `p-flood` | A flood of notifications | idea | 2 | Notifications stack on the phone faster than they can be read while the apps they come from fly round it. | The problem before the product: too much. | `notify ×6 at 0.3s every 0.25s` |
| `c-logowall` | A row of logos | idea | 9 | The logos of the apps it works with (or the teams that use it) arrive one by one in a row, each on its own tile. | Integrations, or proof. | `logos "app_reels/logos/*.png" row at 0.4s each 0.2s` |
