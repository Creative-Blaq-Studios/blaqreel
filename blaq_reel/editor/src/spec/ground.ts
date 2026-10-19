// The reel's background (`colors.ground`): one colour, or a gradient of as
// many as you like with where each sits and an angle.
import type { Spec } from '@/api/types';

type Obj = Record<string, unknown>;
const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);
const clamp = (x: number, a: number, b: number) => Math.max(a, Math.min(b, x));

export type Gradient = { colors: string[]; stops: number[]; angle: number };

const even = (n: number) => Array.from({ length: n }, (_, i) => (n < 2 ? 0 : i / (n - 1)));

/** The background as the editor edits it; null for the look's. */
export function groundGet(s: Spec): Gradient | null {
  const g = isObj(s.colors) ? (s.colors as Obj).ground : undefined;
  if (!g) return null;
  if (typeof g === 'string') return { colors: [g], stops: [0], angle: 180 };
  if (Array.isArray(g)) return g.length ? { colors: g.map(String), stops: even(g.length), angle: 180 } : null;
  if (!isObj(g)) return null;
  const cs = Array.isArray(g.colors) ? g.colors.map(String) : [];
  if (!cs.length) return null;
  const st = Array.isArray(g.stops) && g.stops.length === cs.length ? g.stops.map(Number) : even(cs.length);
  return { colors: cs, stops: st, angle: typeof g.angle === 'number' ? g.angle : 180 };
}

/** The colours in order along the bar, each with where it sits. */
export const sorted = (g: Gradient) => g.colors.map((c, i): [number, string] => [g.stops[i], c]).sort((x, y) => x[0] - y[0]);

/** Writes [g] (null for the look's): one colour as a string, more as a map. */
export function groundPut(s: Spec, g: Gradient | null) {
  const c = (isObj(s.colors) ? s.colors : {}) as Obj;
  if (!g || !g.colors.length) delete c.ground;
  else if (g.colors.length === 1) c.ground = g.colors[0];
  else {
    const o = sorted(g);
    c.ground = { colors: o.map((x) => x[1]), stops: o.map((x) => Math.round(clamp(x[0], 0, 1) * 1000) / 1000), angle: ((Math.round(g.angle) % 360) + 360) % 360 };
  }
  if (Object.keys(c).length) s.colors = c;
  else delete s.colors;
}

export function gradientCss(g: Gradient, angle = g.angle) {
  if (g.colors.length === 1) return g.colors[0];
  return `linear-gradient(${angle}deg, ${sorted(g).map(([p, c]) => `${c} ${Math.round(p * 1000) / 10}%`).join(', ')})`;
}

function hexMix(a: string, b: string, t: number) {
  const n = (h: string) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
  const [x, y] = [n(a), n(b)];
  return `#${x.map((v, i) => Math.round(v + (y[i] - v) * t).toString(16).padStart(2, '0')).join('').toUpperCase()}`;
}

/** The colour the gradient has at [p] (0 to 1), for a new stop there. */
export function colourAt(g: Gradient, p: number) {
  const o = sorted(g);
  if (p <= o[0][0]) return o[0][1];
  for (let i = 1; i < o.length; i++) if (p <= o[i][0]) return hexMix(o[i - 1][1], o[i][1], (p - o[i - 1][0]) / Math.max(1e-6, o[i][0] - o[i - 1][0]));
  return o[o.length - 1][1];
}

type Palette = { source?: Record<string, string>; light?: Record<string, Record<string, string>>; dark?: Record<string, Record<string, string>> };

/** Gradients to start from, in the app's own colours. */
export function groundPresets(palette?: Palette): Gradient[] {
  const out: Gradient[] = [];
  for (const [side, mood] of [
    ['light', 'match'],
    ['light', 'lifted'],
    ['light', 'bold'],
    ['dark', 'match'],
    ['dark', 'deep'],
    ['dark', 'bold'],
  ] as const) {
    const m = palette?.[side]?.[mood];
    if (m?.base && m.baseDeep) out.push({ colors: [m.glow || m.base, m.base, m.baseDeep].map((c) => c.toUpperCase()), stops: [0, 0.45, 1], angle: 180 });
  }
  const src = palette?.source;
  if (src?.accent && src.ink) out.push({ colors: [src.accent.toUpperCase(), src.ink.toUpperCase()], stops: [0, 1], angle: 160 });
  return out.length
    ? out
    : [
        { colors: ['#F1F1F3', '#DDDDDF'], stops: [0, 1], angle: 180 },
        { colors: ['#1E3A8A', '#0B1220'], stops: [0, 1], angle: 180 },
      ];
}

/** The app's own colours, to pick from first. */
export function brandSwatches(palette?: Palette) {
  const src = palette?.source ?? {};
  return [...new Set([src.ink, src.page, src.card, src.accent, '#000000', '#FFFFFF'].filter(Boolean).map((c) => String(c).toUpperCase()))];
}

/** The moving ground's patterns, in the app's own colours. */
export const GROUND_PRESETS = ['drift', 'aurora', 'breathe', 'orbit', 'sweep', 'bokeh', 'grid', 'mesh', 'silk', 'ribbons', 'rays'];

/** Changes the reel's moving ground through [fn]; with no pattern it goes. */
export function setGround(s: Spec, fn: (g: Obj) => void) {
  const g: Obj = isObj(s.ground) ? { ...(s.ground as Obj) } : {};
  fn(g);
  if (g.preset || g.pattern) s.ground = g;
  else delete s.ground;
}
