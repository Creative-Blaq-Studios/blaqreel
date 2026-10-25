# blaq_reel

Promo videos and narrated walkthroughs made from a Flutter app's real
screens: layers in 3D, a keyframed camera, moving type, a voice whose every
word lands a tap, a focus or the next screen, rendered frame by frame in
`flutter test` and encoded by FFmpeg.

This is the package: the engine (`package:blaq_reel/blaq_reel.dart`), the
narration core in plain Dart (`package:blaq_reel/narration.dart`), the
style packs (`package:blaq_reel/packs.dart`), 24 looks for narrated reels,
and the command line (`dart run blaq_reel …`) with the studio.

- **Promos:** a style pack, the screens and parts to feature, a length.
- **Narrated reels:** a script whose `[bracketed]` words carry actions,
  voiced by a free local voice (Kokoro), a hosted one (OpenAI, Azure,
  ElevenLabs) or your own recording, or silent and paced for reading; with
  captions, chapters, a poster image, loops, other languages and hooks.

**The guides are in the repository's [`docs/guide/`](../docs/guide)**, and
its [README](../README.md) is the way in: making a film, setting it up in
an app, narrated walkthroughs, the looks, the studio, the spec formats,
the command line, the building blocks, and troubleshooting. The docs site
(`docs-site/`) renders them all, with every technique and its clip. Narrated reels in full: [docs/narration.md](../docs/narration.md).
What changed, release by release, is in [CHANGELOG.md](CHANGELOG.md).

```bash
flutter pub get && dart analyze && flutter test
```
