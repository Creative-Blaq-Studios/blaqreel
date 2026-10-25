# Developing BlaqReel

```bash
cd blaq_reel
flutter pub get
dart analyze
flutter test
dart format lib test bin
```

| Path | |
| --- | --- |
| `blaq_reel/lib/src/` | the engine: stage, renderer, scenes, camera, lens, words, grounds, sound, delivery, spec reader, runner |
| `blaq_reel/lib/src/narration/` | narrated reels: the script and timing model, the plan, voice script, delivery maths, languages and hooks (pure Dart), and `narrated.dart`, which draws them |
| `blaq_reel/lib/src/looks/` | the 24 looks, their catalogue and the mixing rules |
| `blaq_reel/lib/src/moves/` | the moves drawn over a screen: push, morph, cursor, brackets, counts, pills, tips, orbits, the CTA |
| `blaq_reel/lib/src/beats/`, `hero/`, `clips/` | beat sync, 3D hero clips, device clips |
| `blaq_reel/lib/src/packs/` | the style packs |
| `blaq_reel/lib/hero/` | the hero renderer's page (three.js, vendored) and its mood presets |
| `blaq_reel/lib/cli/` | the command line, the studio server and its pages, the drafter, translation, voices, hero and clip commands |
| `blaq_reel/test/` | engine, narration, look and command tests |
| `blaq_reel/CHANGELOG.md` | what changed, release by release |
| `skill/blaq-reel/` | the agent skill: `SKILL.md` (the workflow), `reference.md` (the facts), `TECHNIQUES.md` (the techniques, styles and variety rules) and `MOTION.md` (how a reel moves) |
| `AGENTS.md` | the rules for AI agents working on BlaqReel, above all: the skill and the guides change with the code |

## Contributing

Issues and pull requests are welcome. Before opening a pull request, run
`dart analyze`, `flutter test` and `dart format` in `blaq_reel/`, and read
[`AGENTS.md`](../../AGENTS.md): the guides and the skill change in the same
commit as the code they describe. New looks: [`docs/contributing-looks.md`](../contributing-looks.md).
