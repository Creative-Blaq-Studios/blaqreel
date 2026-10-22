# Handoff · BlaqReel Mac editor · 21 Oct 2026

Where the Flutter-native editor stands, for a fresh session.

## The plan and the decisions
- Planning workbook (all 14 decisions, the 7-step plan, progress, screenshots, the step-1 video): https://claude.ai/artifact/P3q1jkusV9mDskWXNtE1bJ, saved copy `Khumio/docs/artifacts/blaqreel-editor-plan/index.html`. Its source is session-scratchpad only; rebuild from the saved copy if needed.
- Memory: `blaqreel-flutter-bridge.md`, `feedback-plan-one-question-at-a-time.md` (decide via the AskUserQuestion picker, batch independent questions; visuals go in the workbook).

## Worktrees (branch `flutter-bridge`, local commits only, never pushed)
- BlaqReel `/Volumes/BlaqSSD/work/code/blaqreel-bridge` (public repo: NDA check before any push; ask before pushing)
- Khumio `/Volumes/BlaqSSD/work/code/khumio-bridge` (root `pubspec_overrides.yaml` points blaq_reel at the worktree: local only, never commit; `blaq_reel` is temporarily in Khumio `dependencies` so flutter_scene's shaders build, which must move back before shipping)
- Never touch the user's main Khumio checkout `/Volumes/BlaqSSD/work/code/Khumio` (uncommitted work on `render-3d`), except: the parser fix was cherry-picked there as `8236dd4` at the user's request.
- The main BlaqReel checkout `/Volumes/BlaqSSD/work/code/BlaqReel` is where BlaqReel work happens now (23 Oct): its uncommitted `render-3d` work was saved on `render-3d-wip` (`cad1e96`) and it was moved to `main`. See `docs/fresh/khumio-promo-findings.md`.

## Done
| Step | Commits | Report |
|---|---|---|
| 1 · one real shot (8 proofs) | BlaqReel 04b4343 · Khumio 0bd0197 | docs/step1/*.md |
| Say it parser fix | Khumio abf287f (bridge), 8236dd4 (render-3d) | — |
| 2 · editor (model, shell, handles, paths) | BlaqReel ee64518, 3794324 · Khumio 71defb4 | docs/step2/part1.md, part2.md |
| 3 · `.reel` script, LSP, Script pane, editor fixes | BlaqReel bc8bf88, 0aa83dc · Khumio 86c1560 | docs/step3/step3.md |
| Determinism fix (FlatTransform, `blaq_reel repeat`) | BlaqReel df88fe2, 678b5fc | docs/step3/determinism.md |

## In progress
- **Step 4 done** (scenes, joins, film level, morphs; 30 s promo `khumio/app_reels/shots/promo.reel`, `docs/step4/khumio-promo.mp4`; repeat 4/4 on 900 frames): BlaqReel c387439, c253211 · Khumio 8c57471. Renders now open on the first display (pixels depended on the display).
- **Shared pass done** (BlaqReel 3686614, ba187c2 · Khumio 642e499): fonts come from the host kit (`font headline|body|"family"`), the promo title sits above the phone, model + `.reel` slots for sound, export and notes, contracts in `docs/step5-7-contracts.md`. 1,242 tests pass. The three builders were told on 22 Oct to merge `flutter-bridge` into their branches.
- **Step 7 merged** (Claude and notes; merge f9093cc, parser fix 37bb35c for `lift at 1` / `shows` without a unit; 1,260 tests pass). Report `docs/step7/step7.md`. Gaps: titles can't be pinned from the canvas; a note's Undo only works while its change is the latest edit; failed-request errors aren't saved.
- Step 7 merge repeat: 3/3 identical on 900 frames.
- **Step 5 merged** (sound and voice; BlaqReel 5a63952, Khumio merge of `step5-sound` 71fd464; studio_app.dart conflict resolved keeping both tours). Tests: BlaqReel 1,274 (+1 skipped), Khumio 1,394. Report `docs/step5/step5.md`. `repeat` now also compares the decoded sound. Khumio now tracks `app_reels/sound/` (the promo's five sounds) and the voice line cache. Gaps: whisper word timing is loose on short words; key clicks are thinned to one per 45 ms; Play's sound (ffplay) isn't locked to the picture.
- **Step 6 merged** (export; BlaqReel and Khumio `Merge step 6: export`, trees identical to `step6-export`'s tested tips, so its full tests (1,303) and `repeat --runs 2` (900 frames + sound, also matching the exported 9:16 film) stand for the final state). Report `docs/step6/step6.md`; the 13 files in `khumio-s6-export/khumio/app_reels/out/export/khumio-promo/`. Gaps: zoom-through may black out the phone in renders (same fault as the first nudge; untested); scene clips have no sound; clips/alpha/layers only in the first shape; nudged preview draws handles un-nudged; VP9 alpha ~19 min.
- **All seven steps are done and merged on `flutter-bridge`** (22 Oct). Plan workbook updated (version 25). The step worktrees (`*-s5-sound`, `*-s6-export`, `*-s7-notes`) can be removed once the user is happy.
- **Open: a render launch can hang at start.**
- **Open: a render launch can hang at start.** 22 Oct 02:30, the first launch of the post-step-5 repeat sat for 56 min with its main thread idle and no frames written, holding the render lock (load average ~60 from other projects). Killed. `repeat` needs a start-up timeout (no frame within N s → kill and fail). The step 5 merge's repeat is still to run, after step 6's exports.
- **Open: frame-0 repeat flake.** One launch once differed from frame 0 (first display, ran at half the time); a rerun passed. Rule until it's found: a difference at frame 0 → rerun once; a real fault differs at frame 25+.
- **Steps 5, 6, 7 running in parallel since 22 Oct 00:2x**, each in its own worktree pair: `blaqreel-s5-sound`/`khumio-s5-sound` (branch `step5-sound`), `blaqreel-s6-export`/`khumio-s6-export` (`step6-export`), `blaqreel-s7-notes`/`khumio-s7-notes` (`step7-notes`). Each Khumio worktree has a local `pubspec_overrides.yaml` → its BlaqReel worktree. They build in their own folders until the shared pass commits, then `git merge flutter-bridge`. Render lock: `mkdir /Volumes/BlaqSSD/work/code/.blaqreel-render-lock` (rmdir after). Reports: `docs/step5/step5.md`, `docs/step6/step6.md`, `docs/step7/step7.md` in each worktree. I merge them into flutter-bridge one at a time (full tests + repeat after each).
- Load: 21 Oct, six stale Dart processes from 17–18 Oct were killed at the user's OK; another project's node build and VS Code's Dart tools still add load.

## Next (user-approved)
1. A shared pass: model + `.reel` grammar slots for sound (music, cues, voice), export settings and note pins; the title font fix.
2. Steps 5 (sound and voice: music ducking, suggested cues, Kokoro voice-over + captions), 6 (export: film, scene clips with 1 s handles, ProRes/WebM alpha, separate layers, all four formats) and 7 (Claude in the editor: notes pinned to a layer, region or moment; live edits with Undo) **in parallel** on separate branches/worktrees off `flutter-bridge`. Renders take turns (never parallel). Merge back one at a time with full tests + `repeat` after each.

## Rules that bit before
- Anything under a perspective transform must go through `FlatTransform` (an Impeller glyph-atlas bug); `repeat` catches it.
- flutter_scene needs MSAA (not TAA) and `maxGpuFramesInFlight = 0` for the camera lock.
- The frame clock freezes its isolate: renders run in their own launch.
- Keep raw frame dumps on /Volumes/BlaqSSD; the system disk has ~11 GB free.
- Commits: plain messages, no Claude/Co-Authored-By trailers.

## Run the editor
`cd /Volumes/BlaqSSD/work/code/khumio-bridge/khumio && flutter run -d macos -t app_reels/editor_main.dart`
