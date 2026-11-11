# Security

## Reporting a problem

Please don't open a public issue for a security problem. Report it
privately on GitHub instead: the repository's **Security** tab, then
**Report a vulnerability**
(<https://github.com/Creative-Blaq-Studios/blaqreel/security/advisories/new>).
Only the maintainers can read it.

Say what you found, how to reproduce it, and what it could let someone
do. We will answer within a week, keep you told as we fix it, and credit
you in the changelog if you would like.

## What counts

BlaqReel runs on a developer's own machine, so the things that matter
most are:

- an API key (OpenAI, Azure, ElevenLabs) read from the environment ending
  up in a file, a log or a rendered film;
- the studio's local server (`dart run blaq_reel studio`) being reachable
  from, or acting for, anything other than the person running it;
- a `.reel` script, a spec or a downloaded file making BlaqReel run
  commands or write outside the app's `app_reels/` folder.

## Supported versions

Only the latest `main` is supported. BlaqReel is not published to pub.dev;
apps depend on it from this repository.
