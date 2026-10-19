import { create } from 'zustand';
import type { Format, Spec } from '@/api/types';

/**
 * The live preview: the app's reels built for the web (`lib/src/live/`),
 * served at `/live/`, in an iframe over the stage. The page posts JSON
 * `{blaq: …}`: `load` (the spec as the editor holds it, unsaved edits and
 * all), `time` (a seek), `marks` and `parts`. The preview answers `ready`,
 * `loaded`, `marks`, `parts`, `perf`, `warn` and `error`.
 */

/** A named widget of the screen showing, where the live stage draws it. */
export type LivePart = Record<string, unknown> & {
  name: string;
  text?: string;
  /** Its box on the stage, in fractions: [x, y, w, h]. */
  stage: [number, number, number, number];
};

/** Where a marked piece (a logo, a line) landed, in fractions of the stage. */
export type LiveMark = Record<string, unknown> & { id: string; rect: [number, number, number, number] };

type LiveState = {
  /** The build shown in the frame, from `/api/state`'s `live.build`. */
  build: number;
  /** The frame answered `ready`: fonts and shaders are in. */
  up: boolean;
  /** A reel is on the stage. */
  loaded: boolean;
  /** A `load` was sent and not answered yet. */
  loading: boolean;
  /** Why the last load failed, until the next one draws. */
  error: string | null;
  /** The last warning the preview gave. */
  warning: string | null;
  fps: number;
  parts: LivePart[];
  marks: LiveMark[];
};

export const useLive = create<LiveState>(() => ({
  build: -1,
  up: false,
  loaded: false,
  loading: false,
  error: null,
  warning: null,
  fps: 0,
  parts: [],
  marks: [],
}));

let frame: HTMLIFrameElement | null = null;
let sentSpec = '';
let sentT = -1;

function post(message: Record<string, unknown>) {
  if (!useLive.getState().up || !frame?.contentWindow) return;
  frame.contentWindow.postMessage(JSON.stringify(message), '*');
}

export const live = {
  /** The iframe the preview runs in; null when it goes. */
  attach(el: HTMLIFrameElement | null) {
    frame = el;
  },
  /** A new build is in the frame: everything is sent again once it is up. */
  booted(build: number) {
    sentSpec = '';
    sentT = -1;
    useLive.setState({ build, up: false, loaded: false, loading: false, error: null });
  },
  /** Builds [spec] on the stage; sent again only when it changed, or [force]d. */
  load(reel: string, format: Format, spec: Spec, t: number, force = false) {
    const key = JSON.stringify([reel, format, spec]);
    if (!useLive.getState().up || (!force && key === sentSpec)) return;
    sentSpec = key;
    sentT = -1;
    useLive.setState({ loading: true, error: null });
    post({ blaq: 'load', reel, format, spec, t });
  },
  /** Draws the moment [t]; paused, asks where the marks landed. */
  time(t: number, playing: boolean, parts: boolean) {
    if (!useLive.getState().loaded) return;
    if (playing && Math.abs(t - sentT) < 1e-4) return;
    sentT = t;
    post({ blaq: 'time', t, marks: !playing });
    if (parts && !playing) post({ blaq: 'parts' });
  },
  /** Asks for the parts of the screen showing. */
  askParts() {
    post({ blaq: 'parts' });
  },
  /** Handles a message from the frame; true when it was one. */
  receive(e: MessageEvent): string | null {
    if (!frame?.contentWindow || e.source !== frame.contentWindow) return null;
    let m: Record<string, unknown>;
    try {
      m = JSON.parse(String(e.data));
    } catch {
      return null;
    }
    switch (m.blaq) {
      case 'ready':
        useLive.setState({ up: true, error: null });
        break;
      case 'loaded':
        sentT = -1;
        useLive.setState({ loaded: true, loading: false, error: null });
        break;
      case 'marks':
        useLive.setState({ marks: (m.marks as LiveMark[]) ?? [] });
        break;
      case 'parts':
        useLive.setState({ parts: (m.parts as LivePart[]) ?? [] });
        break;
      case 'perf':
        useLive.setState({ fps: Number(m.fps) || 0 });
        break;
      case 'warn':
        useLive.setState({ warning: String(m.message ?? '') });
        break;
      case 'error':
        useLive.setState({ error: String(m.message ?? 'The live preview failed'), loading: false });
        break;
      default:
        return null;
    }
    return String(m.blaq);
  },
};
