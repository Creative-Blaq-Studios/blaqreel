// The timeline's arithmetic, apart from React so it is tested alone.
import type { Plan, PlanAction } from '@/api/types';
import { isMotion } from '@/spec/kinds';

/** The kinds whose bar ends at their own `hold`, so their right edge can be dragged. */
export const TRIM = new Set(['lift', 'pill', 'tip', 'orbit']);

/** Where the ruler puts a labelled tick, and its minor ticks, at [px] pixels a second. */
export function tickStep(px: number): { major: number; minor: number } {
  for (const major of [0.5, 1, 2, 5, 10, 15, 30, 60]) if (major * px >= 56) return { major, minor: major >= 5 ? major / 5 : major / 2 };
  return { major: 120, minor: 30 };
}

/** `0s`, `12s`, `1:05`. */
export const tickLabel = (t: number) => (t >= 60 ? `${Math.floor(t / 60)}:${String(Math.round(t % 60)).padStart(2, '0')}` : `${+t.toFixed(1)}s`);

/** An action's span on the clock: where it starts, and where its bar ends (a chip has none). */
export function spanOf(a: PlanAction): { s: number; e: number | null } {
  if (isMotion(a.kind)) {
    const go = +(a.for ?? 1) || 1;
    const e = typeof a.e === 'number' ? a.e : a.t + go;
    const back = a.stay ? 0 : +(a.back ?? go) || go;
    return { s: a.t, e: e + back };
  }
  return { s: a.t, e: typeof a.e === 'number' && a.e > a.t + 0.05 ? a.e : null };
}

/**
 * Places items in rows so none overlaps the one before it in its row:
 * each item's [x, x + w], and the index of the row it goes in.
 */
export function packRows(items: { x: number; w: number }[], gap = 4): number[] {
  const ends: number[] = [];
  return items.map(({ x, w }) => {
    let r = ends.findIndex((end) => end + gap <= x);
    if (r < 0) {
      r = ends.length;
      ends.push(0);
    }
    ends[r] = x + w;
    return r;
  });
}

/** A row of the Motion track: the camera, the lens, or one part that moves. */
export type MotionRow = { key: string; name: string; actions: number[] };

export function motionRows(plan: Plan): MotionRow[] {
  const rows = new Map<string, MotionRow>();
  plan.actions.forEach((a, i) => {
    if (!isMotion(a.kind)) return;
    const part = a.part as { type?: string; text?: string; label?: string } | undefined;
    const key = a.kind === 'move' ? `move:${JSON.stringify(part ?? a.box ?? '')}` : a.kind;
    const name = a.kind === 'camera' ? 'Camera' : a.kind === 'lens' ? 'Lens' : String(part?.text ?? part?.label ?? part?.type ?? 'A box');
    if (!rows.has(key)) rows.set(key, { key, name, actions: [] });
    rows.get(key)!.actions.push(i);
  });
  const order = (r: MotionRow) => (r.key === 'camera' ? 0 : r.key === 'lens' ? 1 : 2);
  return [...rows.values()].sort((a, b) => order(a) - order(b));
}

/** Every anchor in the reel, where an action dragged along the timeline can land. */
export function anchorTargets(plan: Plan) {
  return plan.lines.flatMap((ln, line) => ln.anchors.map((an) => ({ line, anchor: an.label, t: an.s })));
}

/** The anchor nearest [t]. */
export function nearestAnchor(plan: Plan, t: number) {
  let best: ReturnType<typeof anchorTargets>[number] | null = null;
  for (const c of anchorTargets(plan)) if (!best || Math.abs(c.t - t) < Math.abs(best.t - t)) best = c;
  return best;
}

/** The transitions a scene can come in by, and the end card's two. */
export const TRANSITIONS: [string, string, string][] = [
  ['push', 'Push', 'The next screen slides in from the right, as a phone does'],
  ['morph', 'Morph', 'The phone folds into a shape that opens as the next screen'],
  ['zoomThrough', 'Zoom through', 'The screen grows past the camera as the next comes up'],
  ['cut', 'Cut', 'Straight from one to the next'],
  ['fly', 'Fly', 'One take: the camera flies to the next screen'],
];
export const END_TRANSITIONS: [string, string, string][] = [
  ['morph', 'Morph', 'The phone folds into the end card'],
  ['cut', 'Card', 'The end card comes in on its own'],
];

/** What a scene's way in is called on its chip. */
export function viaName(screen: string, via?: string) {
  if (screen === 'end') return via === 'morph' ? 'Morph' : 'Card';
  return ({ push: 'Push', morph: 'Morph', zoomThrough: 'Zoom', cut: 'Cut', fly: 'Fly' } as Record<string, string>)[via ?? 'push'] ?? via ?? 'Push';
}
