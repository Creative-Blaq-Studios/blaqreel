# The studio's editor

A React + Vite + TypeScript app: the page `blaq_reel studio` serves at `/`.
It talks to the studio's Dart server (`lib/cli/studio.dart`) through its
API and drives the live preview (`lib/src/live/`, at `/live/`) by
`postMessage`.

| Folder | |
| --- | --- |
| `src/api/` | the endpoints and their shapes; TanStack Query hooks |
| `src/store/` | zustand stores: the spec with undo and redo (zundo), the clock |
| `src/live/` | the bridge to the live preview's iframe |
| `src/components/` | the panels; `ui/` holds the Radix-based primitives |

## Working on it

Run a studio in an app, then the dev server against it:

```bash
cd <app> && dart run blaq_reel studio --port 4455 --no-open
cd blaq_reel/editor && npm install && BLAQ_REEL_STUDIO=http://localhost:4455 npm run dev
```

Vite serves the editor at http://localhost:5173 and passes `/api`, `/live`,
`/media`, `/catalogue`, `/out`, `/stills`, `/thumbs`, `/files` and `/old`
to the studio.

## Building it

```bash
npm run build     # type-checks, then builds into ../lib/editor/
npm test          # Vitest
npm run shot -- http://localhost:4455/ shots   # screenshots in the system Chrome
```

The build in `lib/editor/` is committed, so an app that depends on
BlaqReel needs no Node. Rebuild and commit it with every change here. The
studio finds it through the package config (`BLAQ_REEL_EDITOR_DIR`
overrides); without it, or with `studio --old-editor`, the studio serves
the hand-written page, which is always at `/old`.
