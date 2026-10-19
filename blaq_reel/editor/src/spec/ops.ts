// Edits to a narrated spec. Each takes the spec as an immer draft and
// changes it in place; `useEditor.edit` makes each one an undo step. Pure:
// no store, no plan beyond what is passed in, so each is tested alone.
import type { Plan, PlanAction, Spec, SpecLine } from '@/api/types';
import { LIFT_FIELDS, OWN_KEYS } from './kinds';

type Obj = Record<string, unknown>;

/**
 * Which action of a line: on which anchor, of which kind, and which of
 * several of that kind ([n], for a lift, move, pill or count written as a
 * list). Stable across plans.
 */
export type ActionKey = { line: number; anchor: string; kind: string; n?: number };

export const keyOf = (a: PlanAction): ActionKey => ({ line: a.line, anchor: a.anchor, kind: a.kind, ...(typeof a.n === 'number' ? { n: a.n } : {}) });
export const sameKey = (a: ActionKey, b: ActionKey) => a.line === b.line && a.anchor === b.anchor && a.kind === b.kind && (a.n ?? 0) === (b.n ?? 0);

/** The kinds one word may carry several of, as a list (as model.dart's severalKinds). */
export const SEVERAL = new Set(['lift', 'move', 'pill', 'count']);

/** Whether [v], written for [kind], is several of it (as model.dart's isSeveral). */
export function isSeveral(kind: string, v: unknown): v is unknown[] {
  return (
    SEVERAL.has(kind) &&
    Array.isArray(v) &&
    v.length > 0 &&
    v.every((x) => (!!x && typeof x === 'object' && !Array.isArray(x)) || (kind === 'pill' && typeof x === 'string') || (Array.isArray(x) && x.length === 4 && x.every((e) => typeof e === 'number')))
  );
}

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
    // A move on a part stays on it when its kind changes.
    case 'tap':
      return part && !old ? { ...part } : centre;
    case 'focus':
    case 'lift':
      return part && !old ? { ...part } : box;
    case 'type':
      return { text: a ? a.anchor : '', into: part && !old ? { ...part } : old && old.length === 4 ? old : [0.05, 0.1, 0.9, 0.1] };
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
export function actionValue(s: Spec, k: ActionKey): unknown {
  const v = s.lines?.[k.line]?.do?.[k.anchor]?.[k.kind];
  return isSeveral(k.kind, v) ? v[k.n ?? 0] : v;
}

/** How many of [kind] the anchor holds. */
function countOf(d: Obj, kind: string) {
  const v = d[kind];
  return v === undefined ? 0 : isSeveral(kind, v) ? v.length : 1;
}

/** Writes [value] into the slot [k] names (one of a list, or the only one). */
function putSlot(d: Obj, k: ActionKey, value: unknown) {
  const v = d[k.kind];
  if (isSeveral(k.kind, v)) v[k.n ?? 0] = value;
  else d[k.kind] = value;
}

/** Takes the slot [k] names out; a list of one goes back to the one. */
function takeSlot(d: Obj, k: ActionKey): unknown {
  const v = d[k.kind];
  if (!isSeveral(k.kind, v)) {
    delete d[k.kind];
    return v;
  }
  const [out] = v.splice(k.n ?? 0, 1);
  if (v.length === 1) d[k.kind] = v[0];
  else if (!v.length) delete d[k.kind];
  return out;
}

/**
 * Adds [value] as a [kind] on [anchor] of [d]; a kind one word may carry
 * several of joins the list. Its key, or null when the anchor has one of a
 * kind it may hold only one of.
 */
function addSlot(d: Obj, line: number, anchor: string, kind: string, value: unknown): ActionKey | null {
  const has = countOf(d, kind);
  if (has && !SEVERAL.has(kind)) return null;
  if (!has) {
    d[kind] = value;
    return { line, anchor, kind };
  }
  d[kind] = has === 1 ? [d[kind], value] : [...(d[kind] as unknown[]), value];
  return { line, anchor, kind, n: has };
}

/** Adds a [kind] on [anchor] of line [line]: its key, or null when the anchor holds the one it may. */
export function addAction(s: Spec, line: number, anchor: string, kind: string, value: unknown): ActionKey | null {
  return addSlot(doOf(s, line, anchor), line, anchor, kind, value);
}

/** Changes an action's kind, starting from [value]: its new key, or null when the anchor holds the one it may of that kind. */
export function setActionKind(s: Spec, k: ActionKey, kind: string, value: unknown): ActionKey | null {
  if (kind === k.kind) return k;
  const d = doOf(s, k.line, k.anchor);
  if (countOf(d, kind) && !SEVERAL.has(kind)) return null;
  takeSlot(d, k);
  return addSlot(d, k.line, k.anchor, kind, value);
}

/** Moves an action to [anchor] of line [line]: its new key, or null when that anchor holds the one it may of its kind. */
export function moveAction(s: Spec, k: ActionKey, line: number, anchor: string): ActionKey | null {
  if (line === k.line && anchor === k.anchor) return k;
  const there = doOf(s, line, anchor);
  if (countOf(there, k.kind) && !SEVERAL.has(k.kind)) {
    tidyDo(linesOf(s)[line]);
    return null;
  }
  const v = takeSlot(doOf(s, k.line, k.anchor), k);
  tidyDo(linesOf(s)[k.line]);
  return addSlot(doOf(s, line, anchor), line, anchor, k.kind, v);
}

/** Moves an action to another anchor of its line. */
export const setActionAnchor = (s: Spec, k: ActionKey, anchor: string) => moveAction(s, k, k.line, anchor);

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
  putSlot(d, k, keepOwn(k.kind, actionValue(s, k), value));
}

export function deleteAction(s: Spec, k: ActionKey) {
  const l = s.lines?.[k.line];
  if (!l?.do?.[k.anchor]) return;
  takeSlot(l.do[k.anchor], k);
  tidyDo(l);
}

/** An action's value as an object of settings: a box becomes `{box}`, text `{text}`. */
export function actOpts(s: Spec, k: ActionKey): Obj {
  const d = doOf(s, k.line, k.anchor);
  let v = actionValue(s, k);
  if (v === true || v == null) v = {};
  else if (typeof v === 'string') v = { text: v };
  else if (Array.isArray(v)) v = { box: v };
  putSlot(d, k, v);
  return v as Obj;
}

/** Sets a camera, lens or part move's [key]: a number, a list of keyframes, or null for at rest. */
export function setMotion(s: Spec, k: ActionKey, key: string, v: unknown) {
  put(actOpts(s, k), key, v);
}

/** Sets a lift's own motion [key] (`*` clears them all); a lift with only a box goes back to the box. */
export function setLiftMotion(s: Spec, k: ActionKey, key: string, v?: number | null) {
  const d = doOf(s, k.line, k.anchor);
  const old = actionValue(s, k);
  const o: Obj = Array.isArray(old) ? { box: old } : isObj(old) ? { ...old } : {};
  if (key === '*') for (const [f] of LIFT_FIELDS) delete o[f];
  else put(o, key, v);
  putSlot(d, k, !LIFT_FIELDS.some(([f]) => o[f] != null) && o.box && Object.keys(o).length === 1 ? o.box : o);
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

/**
 * What ends scene [i], so dragging its edge knows what to set: the pause
 * after its last line when the next line brings the next screen (`hold`),
 * the go's own `delay` when a word sends it (and the line's pause with it),
 * or the end card's `hold`. Null when the scene ends with the reel.
 */
export type SceneEnd =
  | { kind: 'hold'; line: number; now: number }
  | { kind: 'delay'; go: ActionKey; value: unknown; now: number; hold: number }
  | { kind: 'end'; now: number };

const holdOf = (s: Spec, i: number) => +(s.lines?.[i]?.hold ?? 0) || 0;

export function sceneEnder(s: Spec, plan: Plan, i: number): SceneEnd | null {
  const sc = plan.scenes[i];
  const next = plan.scenes[i + 1];
  if (!sc) return null;
  // The end card's hold counts from its start: the drag starts from how long it runs now.
  if (!next) return sc.screen === 'end' ? { kind: 'end', now: Math.round(Math.max(+((s.end as Obj | undefined)?.hold ?? 0) || 0, sc.e - sc.s) * 10) / 10 } : null;
  const gos = plan.actions.filter((a) => a.kind === 'go');
  const go = gos.find((a) => a.screen === next.screen && Math.abs(a.t - next.s) < 0.05) ?? gos.filter((a) => a.t <= next.s + 0.05).pop();
  if (!go) return null;
  if (go.implicit || go.anchor == null) return go.line > 0 ? { kind: 'hold', line: go.line - 1, now: holdOf(s, go.line - 1) } : null;
  const v = s.lines?.[go.line]?.do?.[go.anchor]?.go;
  return { kind: 'delay', go: keyOf(go), value: v, now: isObj(v) ? +(v.delay ?? 0) || 0 : 0, hold: holdOf(s, go.line) };
}

/** Sets what ends a scene ([how], from [sceneEnder]) to [v] seconds. */
export function setSceneEnd(s: Spec, how: SceneEnd, v: number) {
  const r1 = (x: number) => Math.round(x * 10) / 10;
  if (how.kind === 'hold') put(linesOf(s)[how.line], 'hold', r1(v) || null);
  else if (how.kind === 'end') {
    const e = (isObj(s.end) ? s.end : (s.end = {})) as Obj;
    put(e, 'hold', r1(v) || null);
  } else {
    // A word sends it: the go waits, and the line's pause grows by as much,
    // so the next line still starts on the next screen.
    const old = how.value;
    const base: Obj = isObj(old) ? { ...old } : { screen: old };
    put(base, 'delay', r1(v) || null);
    const d = doOf(s, how.go.line, how.go.anchor);
    d.go = Object.keys(base).length === 1 ? base.screen : base;
    put(linesOf(s)[how.go.line], 'hold', Math.max(0, r1(how.hold + v - how.now)) || null);
  }
}

/** The screen change that brings scene [i]: a go in the script, or a line naming its screen. */
export const cutOf = (plan: Plan, i: number) => {
  const sc = plan.scenes[i];
  return plan.actions.find((a) => a.kind === 'go' && a.screen === sc.screen && Math.abs(a.t - sc.s) < 0.06) ?? null;
};

/** Whether the reel sets scene [i]'s transition itself, rather than its look. */
export function viaOwn(s: Spec, plan: Plan, i: number): boolean {
  const sc = plan.scenes[i];
  if (!sc) return false;
  if (sc.screen === 'end') return isObj(s.end) && typeof s.end.morph === 'boolean';
  const a = cutOf(plan, i);
  if (!a) return false;
  const ln = s.lines?.[a.line] ?? {};
  if (a.implicit) return !!ln.via;
  const d = ln.do?.[a.anchor] ?? {};
  return d.via != null || (isObj(d.go) && d.go.via != null);
}

/** How scene [i] arrives: [via] (`push`, `morph`, `zoomThrough`, `cut`, `fly`; `morph` or `cut` for the end card), or '' for the look's own. False when the screen change is not in the script. */
export function setVia(s: Spec, plan: Plan, i: number, via: string): boolean {
  const sc = plan.scenes[i];
  if (sc.screen === 'end') {
    const e = (isObj(s.end) ? s.end : (s.end = {})) as Obj;
    if (via === '') delete e.morph;
    else e.morph = via === 'morph';
    return true;
  }
  const a = cutOf(plan, i);
  if (!a) return false;
  if (a.implicit) {
    put(linesOf(s)[a.line], 'via', via);
    return true;
  }
  const d = doOf(s, a.line, a.anchor);
  let g = d.go as unknown;
  if (d.via != null) {
    g = { screen: typeof g === 'string' ? g : (g as Obj).screen, via: d.via };
    delete d.via;
  }
  const o: Obj = typeof g === 'string' ? { screen: g } : { ...(g as Obj) };
  put(o, 'via', via);
  d.go = Object.keys(o).length === 1 ? o.screen : o;
  return true;
}
