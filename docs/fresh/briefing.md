# The brief: questions before a film

Date: 2026-10-22. Worktree `blaqreel-briefing`, branch `briefing` (off
`origin/main`). Nothing pushed.

**What changed.** Before it makes a video, the agent now asks the person a
few rounds of questions, keeps the answers in `app_reels/brief.md` with who
chose each one, and builds only what the brief needs. A film with no
voice-over never runs `voice setup`, and the kit stages only the features
the brief names. "Decide everything for me" skips every later question.

## The rounds

Every question has a last option, **You decide**, whose description says
what the agent would pick, so a question has three real choices at most.
Claude Code asks with its AskUserQuestion picker (up to 4 questions a call,
2 to 4 options each, a header of 12 characters or fewer, multi-select where
several answers fit, and "Other" always there). Codex, Cursor and other
agents ask the same questions in one chat message, numbered and lettered.
Nothing is built or rendered to ask a question, and nothing the request
already says is asked again.

| Round | When | Questions |
| --- | --- | --- |
| 1 | After the clone and the skill, before the dependency, `init`, `voice setup` or any build (`SKILL.md` step 2, `INSTALL.md` step 4) | **Decide**: Decide everything for me / Ask me the key choices / Ask me everything / You decide. **Shape**: Vertical 9:16 / Wide 16:9 / Every shape / You decide. **Length**: about 30 s / 15 s / 60 s / You decide. **Sound**: Music only / Voice and music (with its cost: about 170 MB in `~/.blaqreel`, 2 to 12 minutes) / Neither / You decide. |
| 2 | Right after `init` (`SKILL.md` step 4), unless `asks: none` | **Features**: one multi-select question an area, the area's three best features by plain name and one line, and You decide; up to four areas a call; areas of one or two features together. Then **Pace** (steady / calm / punchy) and **Look** (the app's colours / Paper / Night; the other grounds by name in Other). Under "Ask me everything" also **Changes** (push / crossfade / morph), **Captions** (only with a voice), then **Titles**, **End card** and **Extras** (clips / see-through / layers). |
| 3 | Right after round 2, before the first build | **Words**: the title and a line a scene, drafted from the store listing and `app_reels/copy.md`, shown in chat; one question under "key choices" (use them / shorter / plainer / You decide), a question each under "everything". |

Two things the request asked for did not fit the four-option cap, and how
they were kept:

- **Square** as a fourth shape: "Every shape" makes 9:16, 16:9, 1:1 and
  4:5, and a square film alone is a typed answer ("Other: square"; the
  brief reads `square` as `1:1`).
- **Question 1's order** is the request's (the way out first), so its
  recommended option, "Ask me the key choices", is second; every other
  question puts its recommendation first.

## The brief file

`app_reels/brief.md` is Markdown; an answer is a bullet `- <key>: <value>
(person)` or `(agent)`, anything else (headings, remarks, notes) is free.
Round 1's `asks`, `shape`, `length` and `sound` are needed; `film`,
`features`, `pace`, `look`, `joins`, `captions`, `titles`, `end card`,
`extras`, `music`, `voice`, `title` and `line <scene>` are written as they
are answered. The keys, their values, what each sets in the `.reel`, the
paces in seconds and the grounds are in `skill/blaq-reel/reference.md` →
The brief. `init` writes nothing over it, so it is made before `init`.

| Pace | A scene | Hold the result | A lift | A join |
| --- | --- | --- | --- | --- |
| Calm | 8 to 12 s | 2 to 3 s | 0.9 to 1.1 s | 0.8 to 1.0 s |
| Steady | 6 to 8 s | 1.2 to 1.8 s | 0.6 to 0.7 s | 0.6 s |
| Punchy | 3 to 5 s | 0.6 to 0.9 s | 0.4 to 0.5 s | 0.35 to 0.45 s |

## The command line

| Piece | Where | What |
| --- | --- | --- |
| `brief` | `lib/cli/brief.dart` | Prints each answer with who chose it, then what it means (the film's path, the size and other shapes, whether `voice setup` is needed and what it costs, the music, the pace's numbers with about how many scenes, which questions are left), and the problems on their lines. Exit 1 when the file is missing or has an error; `--json`. |
| `brief --features` | `lib/cli/features.dart` | The app's candidate features by area from `lib/` alone: every public `…Screen` and `…Page`, a kit id and a plain name from its class, the first sentence of its doc comment (or `inventory.json`'s line), its route (`GoRoute`, a `routes` map, `home:`, or its own `routeLocation`), plus the inventory's sheets and dialogs; signing in, the splash, the shell and settings last. Nothing is built. |
| `doctor` | `narrationChecks` in `lib/cli/doctor.dart` | With a brief whose sound has no voice-over, the narration group is one ✓ line, "not needed". With a voice, Python and the Kokoro voice are required (✗ until `voice setup`). With no brief, everything as before. |

On Khumio (read only, nothing written there), `brief --features` listed 76
places: 61 in 14 areas a promo could show (Activity, Bills, Budgets,
Capture, Goals, Home, Insights, People, Records, Wallets and others), 52 of
them with a route, then 15 under "Usually left out" (account, sign-in,
splash, shell, system), each with the inventory's line where it had one.

## The rehearsal

A new `flutter create` app in a throwaway folder, `sandbox_brief`, with
four screens of its own beside the counter (`lib/features/tasks/…/tasks_screen.dart`,
`stats/…/week_screen.dart`, `focus/…/focus_screen.dart`,
`auth/…/sign_in_screen.dart`, each with a doc comment, three of them in a
`routes` map), BlaqReel as a git dev dependency with a
`pubspec_overrides.yaml` pointing at this worktree. Every command that
renders took the lock `/Volumes/BlaqSSD/work/code/.blaqreel-render-lock`
by name. I played the agent following the new `SKILL.md`.

### Pass A: "You decide" on every question

| Step | Result |
| --- | --- |
| Round 1, before `pub get` | All four "You decide": `asks: key`, `shape: 9:16`, `length: 30s`, `sound: music only`, each `(agent)`, written to `app_reels/brief.md` in a folder made for it. |
| `flutter pub get`, then `brief` | Exit 0. What it means: `app_reels/shots/promo.reel`, `size 1080×1920`, no voice-over (skip `voice setup`), the placeholder pad `sfx --pad 31`, "asks key: round 2 features, pace and look; round 3 the words in one question". |
| `doctor` | The narration group is one line: `✓ not needed: app_reels/brief.md says sound: music only, so no voice setup`. (Exit 1 only for `app_reels/` and the editor package, as before `init`.) |
| `init` | Wrote `app_reels/` and the editor package; `brief.md` kept as it was. |
| Round 2: `brief --features` | `my-home` (App, `/`), `focus` (Focus, `/focus`), `week` (Stats, `/week`), `tasks` (Tasks, `/tasks`), each with its doc comment's first sentence; `sign-in` under "Usually left out". Four areas of one feature each, so one question, header "Features": Tasks, Week, Focus, You decide. "You decide": `features: tasks, week, focus`. Pace and Look "You decide": `steady`, `app colours`. The rest chosen under `asks: key`: `push left`, `words each scene`, `name and address`, `extras: none`. |
| Round 3 | Title and three lines drafted; "You decide": all `(agent)`. |
| `brief` | Exit 0; "pace steady: scenes 6–8 s, …; about 4 scenes in 30 s" (three features and the end card). |
| A later session | `brief` reads the file and exits 0, so the skill says what it holds in one line and asks nothing. |

### Pass C: "Decide everything for me"

`asks: none (person)`, every later answer `(agent)`, rounds 2 and 3 not
asked. `brief`: "asks none: no more questions; decide the rest, and show
the stills and the film at the end". Every "ask" in `SKILL.md` and
`INSTALL.md` was traced for this path. The ones left are the rule's yes
before a system-wide install, the global git change (`gh auth setup-git`),
the person's own GitHub sign-in, removing a lock a killed run left, and,
before the brief exists, which app in a monorepo.

Found and fixed: playing the agent here, I wrote `captions: on` with no
voice-over, and `brief` warned ("captions are only drawn under a
voice-over"). `SKILL.md` now says to leave `captions` out without a voice.

### The voice path, for the doctor only

A brief with `sound: voice and music` (`voice setup` was not run, so
`~/.blaqreel` stayed absent): `✗ Kokoro voice (missing …): needed,
app_reels/brief.md wants a voice-over`, its fix `dart run blaq_reel voice
setup`, `✓ Python 3.13.7`, everything else ○, and `doctor` exits 1 until it
is set up.

### Pass B: specific choices, no voice

| Step | Result |
| --- | --- |
| Round 1 | Ask me everything, Wide 16:9, About 15 s, Neither: `asks: all`, `shape: 16:9`, `length: 15s`, `sound: none`, all `(person)`. |
| Round 2 | Features: Tasks and Week (multi-select). Pace punchy, Look Night, Changes crossfade (no Captions question: no voice). Titles "Words each scene", End card none, Extras clips. |
| Round 3 | Title drafted "Small days, done."; the person chose "Shorter": "Done today."; the three lines kept as drafted. |
| `brief` | `size 1920×1080`, no voice-over, "no music: the cues alone", "pace punchy: scenes 3–5 s, hold the result 0.6–0.9 s, lifts 0.4–0.5 s, joins 0.35–0.45 s; about 4 scenes in 15 s". |
| `doctor` | Exit 0: "Everything required is there"; narration one ✓ line, "sound: none". |
| The kit | Stages only `tasks` and `week`; the starter moved to `tasks`. |
| The film, `today.reel` | `size 1920×1080`, `ground #1B1C22 #0E0F13` (Night), three scenes (tasks 5 s, tasks-done 4.6 s, week 5.8 s) joined by `crossfade for 0.4s`, lifts of 0.45 s with one spring each, the title over the opening then a line a scene, cues only, `export` with `format 16:9`, `output film`, `output clips handles 1s`. `lsp --check`: no problems. |
| `stills`, once | Built the Mac app (131 s), 14 stills (428 of 438 frames) in 2 min 24 s: `briefing-contact-today.png`. Wide frame, Night ground, the phone on the right with the words beside it, three scenes in 14.6 s with the crossfades between. |
| `export --list` | The film in 16:9 and a clip per scene: the brief's shape and extras. |

![Pass B's contact sheet](briefing-contact-today.png)

`~/.blaqreel` and `~/.claude/skills/blaq-reel` were not there before the
rehearsal and were not there after it. The sandbox was deleted at the end.

## Tests

- `test/brief_test.dart` (13): a full brief read answer by answer with
  its chooser and line, remarks and notes left out; what it means (size,
  shapes, no voice setup, the pad, the pace, the scenes); aliases
  (`vertical`, `square`, `~60s`, `Neither`, `all`); each mistake on its
  line with what to write, and a missing round 1 named; a picture's path
  keeping its case, captions with no voice as a warning; the doctor's
  narration lines with no voice, with a voice and with no brief; the
  features of a test app (names, ids, areas, doc lines, routes from
  `GoRoute`, `routeLocation` and `home:`, the inventory's sheet, sign-in
  last); the `--features` report; plain names (`AI accounts`, `Year 2025
  review`); the command's exits with no brief, a broken one and a good one.
- `dart analyze` in `blaq_reel/`: no issues. `dart format`: nothing to
  change.
- Full `flutter test` in `blaq_reel/`: 1,427 passed, 6 skipped.

## Not done

- The questions were played, not asked: the rehearsal was one agent
  answering its own AskUserQuestion calls on paper. A real person in Claude
  Code and in Codex or Cursor's chat form has not been through them.
- No render and no voice: pass B stopped at the stills, by plan, and the
  voice path was checked through `doctor` only, so `voice setup` from the
  brief and a voiced film from it are untested.
- `brief --features` reads the source with patterns: a router built in
  another way (`auto_route`, generated routes) gives screens without
  routes, and an area is a folder name. The agent is told to read the
  router itself where the list is thin.
- The doctor does not compare the brief's `features` with what `kit.dart`
  stages, or its `sound` with the `.reel`'s `voice` lines.
