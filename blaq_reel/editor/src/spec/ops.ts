// Edits to a narrated spec. Each takes the spec as an immer draft and
// changes it in place; `useEditor.edit` makes each one an undo step. Pure:
// no store, no plan beyond what is passed in, so each is tested alone.
import type { Plan, PlanAction, Spec, SpecLine } from '@/api/types';
import { LIFT_FIELDS, OWN_KEYS } from './kinds';

type Obj = Record<string, unknown>;

/** Which action of a line: on which anchor, of which kind. Stable across plans. */
export type ActionKey = { line: number; anchor: string; kind: string };

export const keyOf = (a: PlanAction): ActionKey => ({ line: a.line, anchor: a.anchor, kind: a.kind });
export const sameKey = (a: ActionKey, b: ActionKey) => a.line === b.line && a.anchor === b.anchor && a.kind === b.kind;

/** The words in [brackets]: where a line's actions land. */
export const anchorsOf = (say: string | undefined) => [...String(say ?? '').matchAll(/\[([^\]]+)\]/g)].map((m) => m[1]);

const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);
const empty = (v: unknown) => v === '' || v == null || (Array.isArray(v) && v.length === 0) || (typeof v === 'number' && Number.isNaN(v));

/** Sets [key] on [o], or removes it when [v] is empty. */
function put(o: Obj, key: string, v: unknown) {
  if (empty(v)) delete o[key];
  else o[key] = v;
}

const linesOf = (s: Spec): SpecLine[] => (s.lines ??= []);

/** The actions on [anchor] of line [line], made when missing. */
export function doOf(s: Spec, line: number, anchor: string): Obj {
  const l = linesOf(s)[line];
  l.do ??= {};
  return (l.do[anchor] ??= {});
}

/** Drops empty anchors and an empty `do`. */
export function tidyDo(l: SpecLine) {
  if (!l.do) return;
  for (const k of Object.keys(l.do)) if (!Object.keys(l.do[k]).length) delete l.do[k];
  if (!Object.keys(l.do).length) delete l.do;
}

/** What line [i] says; actions on anchors it no longer has go. Returns how many went. */
export function setSay(s: Spec, i: number, say: string): number {
  const l = linesOf(s)[i];
  const keep = anchorsOf(say);
  let dropped = 0;
  l.say = say;
  if (l.do)
    for (const k of Object.keys(l.do))
      if (!keep.includes(k)) {
        dropped += Object.keys(l.do[k]).length;
        delete l.do[k];
      }
  tidyDo(l);
  return dropped;
}

/** Sets a line's [key]; empty removes it. */
export function setLine(s: Spec, i: number, key: string, value: unknown) {
  put(linesOf(s)[i], key, value);
}

/** A new line after [after], on the same screen (never the end card). Returns its index. */
export function addLine(s: Spec, after: number): number {
  const ls = linesOf(s);
  const base = ls[after] ?? ls[ls.length - 1] ?? { screen: 'home' };
  const screen = base.screen === 'end' ? (ls[0]?.screen ?? 'home') : base.screen;
  ls.splice(after + 1, 0, { screen, say: 'A new line, with an [anchor].', hold: 0.3 });
  return after + 1;
}

/** Moves line [from] to [to]. */
export function moveLine(s: Spec, from: number, to: number) {
  const ls = linesOf(s);
  if (from === to || to < 0 || to >= ls.length) return;
  const [l] = ls.splice(from, 1);
  ls.splice(to, 0, l);
}

export function deleteLine(s: Spec, i: number) {
  linesOf(s).splice(i, 1);
}

/** Where a new action of [kind] starts: on the place the old one aimed at, if any. */
export type DefaultContext = {
  /** The action being changed, when it is a change of kind. */
  from?: PlanAction | null;
  anchor?: string;
  /** The screen showing at the action. */
  here?: string | null;
  /** Every screen the reel can go to. */
  screens?: string[];
  heroes?: string[];
  clips?: string[];
};

const r3 = (v: number) => Math.round(v * 1000) / 1000;

export function defaultFor(kind: string, c: DefaultContext = {}): unknown {
  const a = c.from;
  const old = (a ? (a.kind === 'type' ? a.into : a.box) : null) as number[] | null;
  const centre = old ? (old.length === 4 ? [r3(old[0] + old[2] / 2), r3(old[1] + old[3] / 2)] : old) : [0.5, 0.5];
  const box = old && old.length === 4 ? old : [0.05, 0.4, 0.9, 0.08];
  const go = (c.screens ?? []).find((x) => x && x !== c.here && x !== 'end') ?? 'end';
  const part = a && isObj(a.part) ? a.part : null;
  switch (kind) {
    case 'tap':
      return centre;
    case 'focus':
    case 'lift':
      return box;
    case 'type':
      return { text: a ? a.anchor : '', into: old && old.length === 4 ? old : [0.05, 0.1, 0.9, 0.1] };
    case 'go':
      return go;
    case 'scroll':
      return 240;
    case 'hero':
      return c.heroes?.[0] ?? 'orbit';
    case 'clip':
      return c.clips?.[0] ?? 'share';
    case 'diagram':
      return { flow: ['Add it', 'Check it', 'Save it'] };
    case 'hear':
      return a ? (a.kind === 'type' && a.text ? a.text : a.anchor) : (c.anchor ?? '');
    case 'camera':
      return { zoom: 1.2, for: 1 };
    case 'lens':
      return { blur: 3, for: 0.6 };
    case 'move':
      return part ? { ...part, z: 80, for: 0.8 } : { box, z: 80, for: 0.8 };
    default:
      return true;
  }
}

/** The action [k] as the spec holds it; undefined when there is none. */
export const actionValue = (s: Spec, k: ActionKey) => s.lines?.[k.line]?.do?.[k.anchor]?.[k.kind];

/** Adds a [kind] on [anchor] of line [line]; false when the anchor has one already. */
export function addAction(s: Spec, line: number, anchor: string, kind: string, value: unknown): boolean {
  const d = doOf(s, line, anchor);
  if (d[kind] !== undefined) return false;
  d[kind] = value;
  return true;
}

/** Changes an action's kind, starting from [value]; false when its anchor has that kind already. */
export function setActionKind(s: Spec, k: ActionKey, kind: string, value: unknown): boolean {
  if (kind === k.kind) return true;
  const d = doOf(s, k.line, k.anchor);
  if (d[kind] !== undefined) return false;
  delete d[k.kind];
  d[kind] = value;
  return true;
}

/** Moves an action to another anchor of its line; false when that anchor has one of its kind. */
export function setActionAnchor(s: Spec, k: ActionKey, anchor: string): boolean {
  if (anchor === k.anchor) return true;
  const there = s.lines?.[k.line]?.do?.[anchor];
  if (there && there[k.kind] !== undefined) return false;
  const from = doOf(s, k.line, k.anchor);
  const v = from[k.kind];
  delete from[k.kind];
  doOf(s, k.line, anchor)[k.kind] = v;
  tidyDo(linesOf(s)[k.line]);
  return true;
}

/** A new value with the old one's own settings kept (a lift's motion, a tap's press…). */
export function keepOwn(kind: string, old: unknown, nw: unknown): unknown {
  const keys = OWN_KEYS[kind];
  if (!keys || !isObj(old)) return nw;
  const extra: Obj = {};
  for (const k of keys) if (old[k] != null && !(isObj(nw) && k in nw)) extra[k] = old[k];
  if (!Object.keys(extra).length) return nw;
  if (Array.isArray(nw)) return kind === 'lift' || kind === 'move' ? { box: nw, ...extra } : nw;
  return isObj(nw) ? { ...nw, ...extra } : nw;
}

/** Sets what an action does or aims at, keeping its own settings. */
export function setActionValue(s: Spec, k: ActionKey, value: unknown) {
  const d = doOf(s, k.line, k.anchor);
  d[k.kind] = keepOwn(k.kind, d[k.kind], value);
}

export function deleteAction(s: Spec, k: ActionKey) {
  const l = s.lines?.[k.line];
  if (!l?.do?.[k.anchor]) return;
  delete l.do[k.anchor][k.kind];
  tidyDo(l);
}

/** An action's value as an object of settings: a box becomes `{box}`, text `{text}`. */
export function actOpts(s: Spec, k: ActionKey): Obj {
  const d = doOf(s, k.line, k.anchor);
  let v = d[k.kind];
  if (v === true || v == null) v = {};
  else if (typeof v === 'string') v = { text: v };
  else if (Array.isArray(v)) v = { box: v };
  d[k.kind] = v;
  return v as Obj;
}

/** Sets a camera, lens or part move's [key]: a number, a list of keyframes, or null for at rest. */
export function setMotion(s: Spec, k: ActionKey, key: string, v: unknown) {
  put(actOpts(s, k), key, v);
}

/** Sets a lift's own motion [key] (`*` clears them all); a lift with only a box goes back to the box. */
export function setLiftMotion(s: Spec, k: ActionKey, key: string, v?: number | null) {
  const d = doOf(s, k.line, k.anchor);
  const old = d.lift;
  const o: Obj = Array.isArray(old) ? { box: old } : isObj(old) ? { ...old } : {};
  if (key === '*') for (const [f] of LIFT_FIELDS) delete o[f];
  else put(o, key, v);
  d.lift = !LIFT_FIELDS.some(([f]) => o[f] != null) && o.box && Object.keys(o).length === 1 ? o.box : o;
}

/** Sets the reel's [key]; empty removes it. */
export function setReel(s: Spec, key: string, v: unknown) {
  put(s, key, v);
}

/** Sets the voice's [key]; empty removes it, and an empty voice goes. */
export function setVoice(s: Spec, key: string, v: unknown) {
  const voice = (isObj(s.voice) ? s.voice : (s.voice = {})) as Obj;
  put(voice, key, v);
  if (!Object.keys(voice).length) delete s.voice;
}

/** The look in [format] alone; empty goes back to the reel's. */
export function setFormatLook(s: Spec, format: string, v: string) {
  const fs = (isObj(s.formats) ? s.formats : (s.formats = {})) as Record<string, Obj>;
  if (v) fs[format] = { ...(fs[format] ?? {}), look: v };
  else if (fs[format]) {
    delete fs[format].look;
    if (!Object.keys(fs[format]).length) delete fs[format];
  }
  if (!Object.keys(fs).length) delete s.formats;
}

/** What line [k] borrows: its own, or what it carries from the lines before in its chapter. */
export function lineBorrowAt(s: Spec, k: number): Record<string, string> {
  for (let j = k; j >= 0; j--) {
    const l = s.lines?.[j] ?? {};
    if (isObj(l.borrow)) return { ...(l.borrow as Record<string, string>) };
    if (j === 0 || l.chapter) return {};
  }
  return {};
}

const sameBorrow = (a: Obj, b: Obj) =>
  JSON.stringify(Object.keys(a).sort().map((k) => [k, a[k]])) === JSON.stringify(Object.keys(b).sort().map((k) => [k, b[k]]));

/**
 * Borrows [key] from look [v] on lines [first]..[last] only: each gets its
 * own borrow, the line after keeps what it had, and borrows that repeat
 * what is carried are left out.
 */
export function setLinesBorrow(s: Spec, first: number, last: number, key: string, v: string) {
  const ls = linesOf(s);
  const n = ls.length;
  const after = last + 1;
  const keep = after < n && !ls[after].borrow && !ls[after].chapter ? lineBorrowAt(s, after) : null;
  const was: Record<string, string>[] = [];
  for (let k = first; k <= last; k++) was.push(lineBorrowAt(s, k));
  was.forEach((b, x) => {
    if (v) b[key] = v;
    else delete b[key];
    ls[first + x].borrow = b;
  });
  if (keep) ls[after].borrow = keep;
  for (let k = n - 1; k >= 0; k--) {
    const l = ls[k];
    if (!isObj(l.borrow)) continue;
    if (sameBorrow(l.borrow, k === 0 || l.chapter ? {} : lineBorrowAt(s, k - 1))) delete l.borrow;
  }
}

/** Borrows [key] from look [v] for the whole reel. */
export function setBorrow(s: Spec, key: string, v: string) {
  const b = (isObj(s.borrow) ? s.borrow : (s.borrow = {})) as Obj;
  put(b, key, v);
  if (!Object.keys(b).length) delete s.borrow;
}

/**
 * The look from line [first] to [last] only: the line after goes back to
 * [back], the look it showed before.
 */
export function setLinesLook(s: Spec, first: number, last: number, v: string, back?: string | null) {
  const ls = linesOf(s);
  put(ls[first], 'look', v);
  for (let k = first + 1; k <= last; k++) delete ls[k].look;
  const a = ls[last + 1];
  if (a && !a.look && !a.chapter && back) a.look = back;
}

/** The lines a scene of the plan shows. */
export const linesOfScene = (plan: Plan, i: number) => {
  const sc = plan.scenes[i];
  return plan.lines.filter((ln) => ln.s >= sc.s - 0.05 && ln.s < sc.e - 0.05).map((ln) => ln.i);
};

/** The line whose screen is up when scene [i] cuts in: the one that carries its transition. */
export function lineAtCut(plan: Plan, i: number) {
  const sc = plan.scenes[i];
  let at = 0;
  plan.lines.forEach((ln, k) => {
    if ((ln.show?.s ?? ln.s) <= sc.s + 0.01) at = k;
  });
  return at;
}

/** Puts scene [i] on screen [id]: its lines, and the go that brings it in. */
export function setSceneScreen(s: Spec, plan: Plan, i: number, id: string) {
  const sc = plan.scenes[i];
  const old = sc.screen;
  plan.lines.forEach((ln, k) => {
    if (ln.s >= sc.s - 0.05 && ln.s < sc.e - 0.05 && s.lines?.[k]?.screen === old) s.lines![k].screen = id;
  });
  for (const a of plan.actions)
    if (a.kind === 'go' && a.screen === old && Math.abs(a.t - sc.s) < 0.5) doOf(s, a.line, a.anchor).go = id;
}
