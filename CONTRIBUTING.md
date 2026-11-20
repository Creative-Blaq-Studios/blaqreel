# Contributing

Thank you for helping. BlaqReel is made by Creative Blaq Studios and is
early (0.x): the formats still change.

## Reporting a bug

Open an issue with what you ran, what you expected, what happened, and
the output of `dart run blaq_reel doctor`. A still or a short clip helps.
Leave out keys, private paths and screens of apps you can't share. A
security problem goes through [SECURITY.md](SECURITY.md) instead.

## Sending a change

1. Read [AGENTS.md](AGENTS.md): it describes the code and the rules, and
   it applies to people as much as to agents.
2. From `blaq_reel/`, before you open a pull request:

   ```bash
   flutter pub get
   dart format lib test bin
   dart analyze            # no issues
   flutter test            # all pass
   ```

3. Ship the documentation with the code, in the same commit. AGENTS.md
   has the table of which files go with which change, and every change a
   user would notice goes in `blaq_reel/CHANGELOG.md`.
4. Commits: a plain, imperative subject and a body that says why.

Examples show Khumio, the studio's own app, or an app of your own that
you are free to show. Never another company's app.

By sending a change you agree it is licensed under the repository's
[MIT licence](LICENSE).
