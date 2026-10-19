// The parts of a staged screen (the catalogue's named widgets), and how a
// spec names one: `{type, text, nth}`.
import type { Catalogue, CataloguePart, CatalogueScreen, Plan } from '@/api/types';

export type PartRef = { type: string; text?: string; nth?: number; [k: string]: unknown };

/** A catalogue part as a spec names it: `{type, text, nth}`, nth from its pick's `.nth(N)`. */
export function partKey(p: CataloguePart): PartRef {
  if (p.pick && typeof p.pick === 'object') return { ...(p.pick as PartRef) };
  const m = /\.nth\((\d+)\)/.exec(String(p.pick ?? ''));
  return { type: p.name, ...(p.text != null ? { text: p.text } : {}), ...(m ? { nth: +m[1] } : {}) };
}

export const partLabel = (p: CataloguePart) => `${p.name}${p.text ? ` “${String(p.text).slice(0, 28)}”` : ''}`;

/** Whether catalogue part [p] is the one [part] names. */
export function partIs(p: CataloguePart, part: PartRef) {
  const k = partKey(p);
  return (k.type === part.type || p.name === part.type) && (part.text == null || k.text === part.text || p.text === part.text);
}

/** A part's place, in fractions of its screen. */
export function partRect(s: CatalogueScreen, p: CataloguePart): [number, number, number, number] {
  const W = s.width || 393;
  const H = s.height || 852;
  const r = p.rect;
  return [r[0] / W, r[1] / H, r[2] / W, r[3] / H];
}

export const screenOf = (cat: Catalogue | null | undefined, id: string | null | undefined) => cat?.screens.find((s) => s.id === id) ?? null;

/** The index of the part [part] names among [s]'s parts; -1 when none. */
export function partIndex(s: CatalogueScreen | null, part: PartRef | null | undefined) {
  if (!s || !part) return -1;
  const ps = s.parts ?? [];
  const hits = ps.map((p, k) => [p, k] as const).filter(([p]) => partIs(p, part));
  const hit = hits.find(([p]) => (partKey(p).nth ?? 0) === (part.nth ?? 0)) ?? hits[0];
  return hit ? hit[1] : -1;
}

/**
 * The part a box or point was drawn on, as the check's partUnder finds it:
 * for a box, the tightest part covering 80% of it at no more than three
 * times its size; for a point, the smallest part holding it near its middle,
 * if that is no more than a sixth of the screen.
 */
export function partUnder(s: CatalogueScreen | null, box: number[] | null | undefined): CataloguePart | null {
  if (!s || !box) return null;
  let best: CataloguePart | null = null;
  let bestA = Infinity;
  for (const p of s.parts ?? []) {
    const b = partRect(s, p);
    const a = b[2] * b[3];
    if (box.length === 2) {
      if (Math.abs(box[0] - (b[0] + b[2] / 2)) > b[2] / 4 || Math.abs(box[1] - (b[1] + b[3] / 2)) > b[3] / 4 || a > 1 / 6) continue;
    } else {
      const w = Math.min(box[0] + box[2], b[0] + b[2]) - Math.max(box[0], b[0]);
      const h = Math.min(box[1] + box[3], b[1] + b[3]) - Math.max(box[1], b[1]);
      const ba = box[2] * box[3];
      if (w <= 0 || h <= 0 || w * h < ba * 0.8 - 1e-9 || a > ba * 3) continue;
    }
    if (a < bestA) {
      best = p;
      bestA = a;
    }
  }
  return best;
}

/** The scene showing at [t]. */
export function sceneAt(plan: Plan, t: number) {
  let at = plan.scenes[0];
  for (const s of plan.scenes) if (t >= s.s - 1e-3) at = s;
  return at;
}

/** Every screen a line can be on: the staged ones, then any the plan names. */
export function screenOptions(cat: Catalogue | null | undefined, plan: Plan | null, withEnd: boolean): [string, string][] {
  const ids = new Map<string, string>();
  for (const s of cat?.screens ?? []) ids.set(s.id, s.label || s.id);
  for (const s of plan?.scenes ?? []) if (s.screen !== 'end' && !ids.has(s.screen)) ids.set(s.screen, s.label || s.screen);
  const out = [...ids.entries()];
  return withEnd ? [...out, ['end', 'End card']] : out;
}
