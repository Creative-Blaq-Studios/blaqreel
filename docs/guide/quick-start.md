# Quick start

BlaqReel makes promo videos and walkthroughs from a Flutter app's real
screens. Most people never run it by hand: an AI agent (Claude Code, Codex,
Cursor or another) reads its skill and makes the film, asking you only
what it needs.

## What you need

- A Mac with a Metal GPU (any Apple silicon Mac) and Apple's command
  line tools (`xcode-select --install`). Xcode is optional: films render
  without it, and only the Mac editor is built with it.
- Or Linux. It draws the same film on the CPU, much more slowly
  (Flutter's runner has its own software GPU), and the editor needs a Mac.
- On a machine with none of this yet, the agent first runs
  `check-machine.sh` (plain shell, no Flutter needed): what is missing,
  its sizes, and how long it takes at your connection's speed, then asks
  before installing anything. About 3.8 GB and half an hour on a bare
  Mac at 50 Mbit/s, most of it Flutter.
- Once Flutter is there, `dart run blaq_reel setup` says what else this
  machine lacks, with sizes, and installs it after one yes.
- Flutter 3.47 or newer.
- FFmpeg with libx264 (`brew install ffmpeg`; `apt install ffmpeg`).

## Ask your agent

In your Flutter app's folder, ask:

> Install BlaqReel in this Flutter app. Its install guide is
> https://github.com/Creative-Blaq-Studios/blaqreel/blob/main/INSTALL.md
> (or `curl -fsSL https://raw.githubusercontent.com/Creative-Blaq-Studios/blaqreel/main/INSTALL.md`).
> Then make a 30-second vertical promo of the app's main feature.

What happens next:

1. **It installs the skill.** The agent clones BlaqReel to
   `~/.blaqreel`. Nothing is added to your app yet.
2. **It asks a few questions,** each with a "You decide" option: how much
   you want to decide, the shape and length, voice and music; then the
   features by name, the pace, the look and where the music comes from.
   "Decide everything for me" skips the rest. The answers are kept in
   `app_reels/brief.md`, so the next film starts from them.
3. **It sets the app up and writes the film.** One dev dependency, then
   `app_reels/`: a host that draws your screens with no backend, and a kit
   of the screens the film shows. The film is a `.reel` scene script.
4. **It checks the stills.** The agent looks at a contact sheet of the
   real app and fixes what reads badly before you see anything.
5. **It shows you a draft.** A quick render of the whole film, with its
   sound, on a review page: play it, pause wherever something should
   change, pin a note to that moment, and copy your notes back to the
   agent in one go. You get a new draft until you say yes.
6. **It renders the film,** then the other shapes you asked for.

[Making a film](making-a-film.md) goes through each step.

## By hand

```bash
dart run blaq_reel doctor                               # what is missing, each with its fix
dart run blaq_reel init                                 # app_reels/, and app_reels/editor/ (a Mac or Linux)
dart run blaq_reel review app_reels/shots/first.reel      # checks the script, in a moment
dart run blaq_reel stills app_reels/shots/first.reel      # builds the film (a minute or so, once), then contact.png
dart run blaq_reel render app_reels/shots/first.reel --draft  # a quick draft on the review page, for your notes
dart run blaq_reel render app_reels/shots/first.reel      # app_reels/out/render/first/first.mp4
dart run blaq_reel export app_reels/shots/first.reel      # the other shapes, clips, see-through layers
```

To change a film by hand, open the editor on it:

```bash
dart run blaq_reel edit app_reels/shots/first.reel
```

## Updating

> Update BlaqReel: pull ~/.blaqreel, run flutter pub upgrade blaq_reel in
> the app and in app_reels/editor, then dart run blaq_reel init.

## Taking it out

```bash
dart run blaq_reel remove --dry-run   # what would go
dart run blaq_reel remove             # lists it all and asks first
```

It removes `app_reels/`, the dependency and BlaqReel's `.gitignore` lines.
`--keep-films` keeps the brief, the scripts and the music.
