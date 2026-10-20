// The screen as a stage of parts: each part a word moves gets a `move` on
// that word (one of a list, so several move at once), and dragging,
// scaling, ordering or a preset writes that move's x, y, z, scale and
// timing. Positions are the screen's points, as `move` takes them.
import type { Spec } from '@/api/types';
import { actionValue, addAction, deleteAction, isSeveral, type ActionKey } from './ops';
import type { PartRef } from './parts';

type Obj = Record<string, unknown>;
type Rect = [number, number, number, number];

/** The word whose moves the stage edits: an anchor of a line. */
export type StageWord = { line: number; anchor: string };

const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);

/** Whether the move [v] is on the part [p] (by type, then text and nth when [p] has them). */
export function onPart(v: unknown, p: PartRef): boolean {
  if (!isObj(v) || typeof v.type !== 'string') return false;
  return v.type === p.type && (p.text == null || v.text === p.text) && ((v.nth as number | undefined) ?? 0) === (p.nth ?? 0);
}

/** Every move on [w], with its key. */
export function movesOn(s: Spec, w: StageWord): { key: ActionKey; value: Obj }[] {
  const v = s.lines?.[w.line]?.do?.[w.anchor]?.move;
  if (v === undefined) return [];
  const items = isSeveral('move', v) ? v : [v];
  return items.map((value, n) => ({ key: { ...w, kind: 'move', ...(items.length > 1 ? { n } : {}) }, value: isObj(value) ? value : {} }));
}

/** The move [w] gives part [p], or null. */
export const moveOf = (s: Spec, w: StageWord, p: PartRef) => movesOn(s, w).find((m) => onPart(m.value, p)) ?? null;

/** The motion and timing keys a preset sets over, leaving `hold`, `back` and `stay`. */
export const PLACE_KEYS = ['x', 'y', 'z', 'turn', 'tilt', 'roll', 'scale', 'opacity', 'delay', 'for', 'ease'] as const;

/**
 * Sets part [p]'s move on [w]: [patch]'s keys over what it has (null takes
 * one out), making the move when the part has none. Its key.
 */
export function setPartMove(s: Spec, w: StageWord, p: PartRef, patch: Obj): ActionKey | null {
  const had = moveOf(s, w, p);
  const part: Obj = { type: p.type, ...(p.text != null ? { text: p.text } : {}), ...(p.nth ? { nth: p.nth } : {}) };
  const next: Obj = { ...part, for: 0.8, ...(had?.value ?? {}) };
  for (const [k, v] of Object.entries(patch)) {
    if (v == null) delete next[k];
    else next[k] = v;
  }
  if (!had) return addAction(s, w.line, w.anchor, 'move', next);
  const cur = actionValue(s, had.key) as Obj;
  for (const k of Object.keys(cur)) delete cur[k];
  Object.assign(cur, next);
  return had.key;
}

/** Takes the moves [w] gives [parts] away. */
export function clearPartMoves(s: Spec, w: StageWord, parts: PartRef[]) {
  // From the last, so the list's places hold while deleting.
  const keys = movesOn(s, w)
    .filter((m) => parts.some((p) => onPart(m.value, p)))
    .map((m) => m.key)
    .reverse();
  for (const k of keys) deleteAction(s, k);
}

/** A keyframed value's last: where it lands. */
const last = (v: unknown, rest: number) => {
  const x = Array.isArray(v) ? v[v.length - 1] : v;
  return typeof x === 'number' ? x : rest;
};

/** Where move [m] lands part [r] (the screen's points) as drawn at [stage] (fractions): flat, without depth. */
export function landed(stage: Rect, r: Rect, m: Obj | null | undefined): Rect {
  if (!m) return stage;
  const kx = stage[2] / (r[2] || 1);
  const ky = stage[3] / (r[3] || 1);
  const sc = last(m.scale, 1);
  const w = stage[2] * sc;
  const h = stage[3] * sc;
  return [stage[0] + last(m.x, 0) * kx - (w - stage[2]) / 2, stage[1] + last(m.y, 0) * ky - (h - stage[3]) / 2, w, h];
}

export type Preset = 'lift' | 'spread' | 'fan' | 'pop' | 'zoom' | 'stack';

export const PRESETS: [Preset, string, string][] = [
  ['lift', 'Lift', 'Straight up off the screen, the first highest'],
  ['spread', 'Spread', 'Pulled apart round the phone, past its sides'],
  ['fan', 'Fan', 'Gathered in the middle, fanned like cards'],
  ['pop', 'Pop', 'One by one, each with a spring'],
  ['zoom', 'Zoom', 'The first comes forward, large; the rest rise a little'],
  ['stack', 'Stack', 'Gathered in the middle, one over the other'],
];

/** The stagger each preset starts from, in seconds between parts. */
export const STAGGER: Record<Preset, number> = { lift: 0.25, spread: 0.25, fan: 0.15, pop: 0.32, zoom: 0.25, stack: 0.2 };

const HEIGHTS: Record<string, number[]> = { spread: [190, 170, 150, 160, 180, 140], _: [220, 180, 145, 125, 110, 100] };
const SPREAD_AT = [
  [-130, -250],
  [140, 20],
  [-115, 285],
  [130, -230],
  [-137, 45],
  [120, 275],
];
const r1 = (v: number) => Math.round(v * 10) / 10;

/**
 * What preset [p] makes each of [rects] (the parts' places, the screen's
 * points, in the order chosen) do on a [screen]-sized screen, [stagger]
 * seconds apart: x, y, z, scale, angles and timing, every key of
 * [PLACE_KEYS] it does not use set to null.
 */
export function presetMoves(p: Preset, rects: Rect[], screen: [number, number], stagger = STAGGER[p]): Obj[] {
  const [W, H] = screen;
  const n = rects.length;
  return rects.map((r, k) => {
    const hx = r[0] + r[2] / 2;
    const hy = r[1] + r[3] / 2;
    const to = (cx: number, cy: number) => ({ x: r1(cx - hx), y: r1(cy - hy) });
    const side = k - (n - 1) / 2;
    const o: Obj = Object.fromEntries(PLACE_KEYS.map((x) => [x, null]));
    o.delay = k ? r1(stagger * k * 100) / 100 : null;
    o.for = 0.9;
    switch (p) {
      case 'lift':
        Object.assign(o, { z: HEIGHTS._[k % 6], scale: k === 0 ? 1.06 : 1.03 });
        break;
      case 'spread': {
        const [ax, ay] = SPREAD_AT[k % 6];
        Object.assign(o, to(W / 2 + ax, H / 2 + ay), { z: HEIGHTS.spread[k % 6], scale: 1.02, turn: k % 2 === 0 ? 14 : -14, for: 1 });
        break;
      }
      case 'fan':
        Object.assign(o, to(W / 2 + 70 * side, H / 2 + 30 * Math.abs(side)), { z: 140 + 20 * k, scale: 1.04, roll: r1(8 * side) });
        break;
      case 'pop':
        Object.assign(o, { z: 120, scale: k === 0 ? 1.08 : 1.04, ease: 'pop', for: 0.65 });
        break;
      case 'zoom':
        Object.assign(o, k === 0 ? { ...to(W / 2, H / 2 - 30), z: 240, scale: 1.38 } : { z: 60 });
        break;
      case 'stack':
        Object.assign(o, to(W / 2 + 6 * side, H / 2 + 14 * side), { z: 120 + 25 * k, scale: 1.03 });
        break;
    }
    if (o.x === 0) o.x = null;
    if (o.y === 0) o.y = null;
    return o;
  });
}

/**
 * Puts part [i] of [zs] (each a part's height) one place nearer the camera
 * ([dir] 1) or further ([dir] -1): it trades heights with its neighbour in
 * depth. The new heights, or null when it is already at that end.
 */
export function reorder(zs: number[], i: number, dir: 1 | -1): number[] | null {
  const order = zs.map((z, k) => [z, k] as const).sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  const at = order.findIndex(([, k]) => k === i);
  const other = order[at + dir];
  if (!other) return null;
  const out = [...zs];
  const [za, zb] = [zs[i], other[0]];
  // Equal heights trade nothing: step past the other instead.
  out[i] = za === zb ? zb + dir * 10 : zb;
  out[other[1]] = za === zb ? zb : za;
  return out;
}
