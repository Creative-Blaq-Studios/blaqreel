// Where a look goes, and the music: edits as immer drafts, like ops.ts.
import type { Plan, Spec } from '@/api/types';

type Obj = Record<string, unknown>;
const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);

/** What a band on the Look track comes from: the intro's look, the end card's, a line's, or the reel's. */
export type LookTarget = { intro: true } | { end: true } | { line: number } | { reel: true };

export function lookTarget(s: Spec, plan: Plan, i: number): LookTarget {
  const b = plan.looks[i];
  if (!b) return { reel: true };
  if (b.part === 'Intro' && b.s < 0.01) return { intro: true };
  if (isObj(s.end) && s.end.look === b.look && i === plan.looks.length - 1 && i > 0) return { end: true };
  const k = plan.lines.findIndex((ln) => Math.abs(ln.s - b.s) < 0.06 || Math.abs((ln.show?.s ?? ln.s) - b.s) < 0.06);
  if (k >= 0 && s.lines?.[k]?.look === b.look) return { line: k };
  if (k > 0) {
    const j = plan.lines.findIndex((_, n) => n <= k && s.lines?.[n]?.look === b.look);
    if (j >= 0) return { line: j };
  }
  return { reel: true };
}

export const targetName = (t: LookTarget) =>
  'intro' in t ? 'the intro' : 'end' in t ? 'the end card' : 'line' in t ? `line ${t.line + 1} onward` : 'the whole reel';

/** Puts look [k] on [t]. */
export function applyLook(s: Spec, t: LookTarget, k: string) {
  if ('end' in t) s.end = { ...((isObj(s.end) ? s.end : {}) as Obj), look: k };
  else if ('intro' in t) {
    const ch = (isObj(s.chapters) ? s.chapters : (s.chapters = {})) as Obj;
    ch.intro = { ...((isObj(ch.intro) ? ch.intro : {}) as Obj), look: k };
  } else if ('line' in t) s.lines![t.line].look = k;
  else s.look = k;
}

/** Line [i] starts a look of its own: the one showing there, to change from. */
export function splitLook(s: Spec, i: number, showing: string) {
  s.lines![i].look = showing || String(s.look ?? 'clean');
}

/** [k] for the whole reel: no line keeps a look of its own (the end card keeps its). */
export function wholeReelLook(s: Spec, k: string) {
  s.look = k;
  for (const l of s.lines ?? []) delete l.look;
}

/** The music's file, whether the spec writes `music` as a path or a map. */
export function musicFile(s: Spec): string {
  const m = s.music;
  return isObj(m) ? String(m.file ?? '') : m && m !== 'none' ? String(m) : '';
}

/** Sets the music's file; empty goes back to the app's music. */
export function setMusicFile(s: Spec, v: string) {
  const m = s.music;
  if (isObj(m)) {
    if (v) m.file = v;
    else delete m.file;
    if (!Object.keys(m).length) delete s.music;
  } else if (v) s.music = v;
  else delete s.music;
}

/** A bar lands on the end card, or not. */
export function setEndOnBeat(s: Spec, on: boolean) {
  const m: Obj = isObj(s.music) ? (s.music as Obj) : s.music && s.music !== 'none' ? { file: s.music } : {};
  if (on) m.endOnBeat = true;
  else delete m.endOnBeat;
  if (Object.keys(m).length) s.music = m;
  else delete s.music;
}
