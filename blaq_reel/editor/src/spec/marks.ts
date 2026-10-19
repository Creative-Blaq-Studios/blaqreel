// The marked pieces the live preview outlines (the intro's words and logo,
// the end card's line, address and logo, the spoken words, pictures over
// the reel): where each is set in the spec, and moving and sizing them.
import type { Format, Spec } from '@/api/types';
import { addAction, anchorsOf, defaultFor, SEVERAL, type ActionKey } from './ops';

type Obj = Record<string, unknown>;
const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);
const clamp = (x: number, a: number, b: number) => Math.max(a, Math.min(b, x));
const r1 = (v: number) => Math.round(v * 10) / 10;
const r2 = (v: number) => Math.round(v * 100) / 100;

export const MARK_NAMES: Record<string, string> = {
  'open.logo': 'Intro logo',
  'open.lines': 'Intro words',
  'end.logo': 'End logo',
  'end.line': 'End line',
  'end.url': 'Address',
  words: 'Spoken words',
};

export const isLogoMark = (id: string) => id === 'open.logo' || id === 'end.logo';
export const mediaIndex = (id: string) => (/^media\.\d+$/.test(id) ? +id.split('.')[1] : null);

/** The size Glass Layers draws each text at in [format], in a spec's units. */
const FRAME_SIZES: Record<Format, [number, number]> = { vertical: [80, 34], portrait: [64, 30], square: [54, 26], wide: [66, 28] };
export function textDefault(id: string, format: Format) {
  const [w, l] = FRAME_SIZES[format] ?? FRAME_SIZES.vertical;
  const tall = format === 'vertical' || format === 'portrait';
  return Math.round(id === 'open.lines' ? 80 * (tall ? 0.6 : 0.72) : id === 'end.url' ? (80 * l * 0.42) / w : (80 * l) / w);
}

/** The object that holds a mark's settings, made if missing. */
export function markObj(s: Spec, id: string): Obj {
  const sec = (k: string) => (s[k] = isObj(s[k]) ? s[k] : {}) as Obj;
  const sub = (o: Obj, k: string) => (o[k] = isObj(o[k]) ? o[k] : {}) as Obj;
  if (id === 'open.logo') return sec('open');
  if (id === 'end.logo') return sec('end');
  if (id === 'open.lines') return sub(sec('open'), 'words');
  if (id === 'end.line') return sub(sec('end'), 'lineWords');
  if (id === 'end.url') return sub(sec('end'), 'urlWords');
  return sec('words');
}

/** A mark's settings as the spec has them now, without making anything. */
export function markGet(s: Spec, id: string): Obj {
  const o = (k: string) => (isObj(s[k]) ? (s[k] as Obj) : {});
  if (id === 'open.logo') return o('open');
  if (id === 'end.logo') return o('end');
  if (id === 'open.lines') return (o('open').words as Obj) ?? {};
  if (id === 'end.line') return (o('end').lineWords as Obj) ?? {};
  if (id === 'end.url') return (o('end').urlWords as Obj) ?? {};
  return o('words');
}

/** Where a mark sits in [format]: `{dx, dy, width}` in percent of the frame. */
export function placeGet(s: Spec, id: string, format: Format): Obj {
  const places = markGet(s, id)[isLogoMark(id) ? 'logoPlaces' : 'places'];
  return (isObj(places) && isObj(places[format]) ? places[format] : {}) as Obj;
}

function placeOf(o: Obj, id: string, format: Format): Obj {
  const k = isLogoMark(id) ? 'logoPlaces' : 'places';
  const ps = (o[k] = isObj(o[k]) ? o[k] : {}) as Obj;
  return (ps[format] = isObj(ps[format]) ? ps[format] : {}) as Obj;
}

/** Moves a mark by [dx], [dy] percent of the frame, in [format] alone; a picture moves its box. */
export function moveMark(s: Spec, id: string, format: Format, dx: number, dy: number) {
  const mi = mediaIndex(id);
  if (mi != null) {
    const m = (s.media as Obj[])[mi];
    const b = (m.box as number[]) ?? [0, 0, 100, 100];
    m.box = [r1(b[0] + dx), r1(b[1] + dy), b[2], b[3]];
    return;
  }
  const p = placeOf(markObj(s, id), id, format);
  p.dx = r1((+(p.dx ?? 0) || 0) + dx);
  p.dy = r1((+(p.dy ?? 0) || 0) + dy);
}

/** Sizes a mark by [k]: a logo's scale, the spoken words' scale, a text's size, a picture's box. */
export function scaleMark(s: Spec, id: string, format: Format, k: number) {
  const mi = mediaIndex(id);
  if (mi != null) {
    const m = (s.media as Obj[])[mi];
    const b = (m.box as number[]) ?? [0, 0, 100, 100];
    m.box = [b[0], b[1], r1(clamp(b[2] * k, 2, 200)), r1(clamp(b[3] * k, 2, 200))];
    return;
  }
  const o = markObj(s, id);
  if (isLogoMark(id)) o.logoScale = r2(clamp((+(o.logoScale ?? 1) || 1) * k, 0.3, 2.5));
  else if (id === 'words') o.scale = r2(clamp((+(o.scale ?? 1) || 1) * k, 0.3, 4));
  else o.size = Math.round(clamp((+(o.size ?? 0) || textDefault(id, format)) * k, 10, 200));
}

/** Sets a mark's [key]; empty removes it. */
export function setMark(s: Spec, id: string, key: string, v: unknown) {
  const o = markObj(s, id);
  if (v === '' || v == null) delete o[key];
  else o[key] = v;
}

/** Sets a mark's place [key] in [format]; empty removes it. */
export function setMarkPlace(s: Spec, id: string, format: Format, key: string, v: number | null) {
  const p = placeOf(markObj(s, id), id, format);
  if (v == null || Number.isNaN(v)) delete p[key];
  else p[key] = v;
}

/** Puts a mark back where the look puts it, in [format]. */
export function resetMarkPlace(s: Spec, id: string, format: Format) {
  const o = markObj(s, id);
  const k = isLogoMark(id) ? 'logoPlaces' : 'places';
  if (isObj(o[k])) {
    delete (o[k] as Obj)[format];
    if (!Object.keys(o[k] as Obj).length) delete o[k];
  }
}

/** Sets the spoken words' [key] (`color`, `marker`, `plate`); empty is the look's. */
export function setWords(s: Spec, key: string, v: unknown) {
  const w = (isObj(s.words) ? s.words : {}) as Obj;
  if (v === '' || v == null) delete w[key];
  else w[key] = v;
  if (Object.keys(w).length) s.words = w;
  else delete s.words;
}

/**
 * Adds a [kind] on line [li] aimed at [value]: on the anchor at the
 * playhead if it is free, else the first free one; a line with no anchor
 * becomes one. Returns the anchor, or why not.
 */
export function addMoveOnLine(s: Spec, li: number, kind: string, value: unknown, here?: string | null): { anchor: string; key: ActionKey } | { error: string } {
  const ln = s.lines?.[li];
  if (!ln) return { error: 'No such line' };
  const an = anchorsOf(ln.say);
  const d = ln.do ?? {};
  const free = an.filter((x) => !(d[x] && d[x][kind] !== undefined));
  if (!an.length) {
    const say = String(ln.say ?? '').trim();
    if (!say) return { error: 'Write the line first' };
    ln.say = `[${say}]`;
    an.push(say);
    free.push(say);
  }
  // A lift, move, pill or count joins the word at the playhead even when it has one.
  const several = SEVERAL.has(kind);
  const anchor = here && (several ? an.includes(here) : free.includes(here)) ? here : (free[0] ?? (several ? an[0] : undefined));
  if (!anchor) return { error: `Every [anchor] of line ${li + 1} already has a ${kind}: bracket more of its words` };
  const key = addAction(s, li, anchor, kind, value ?? defaultFor(kind, { anchor }));
  return key ? { anchor, key } : { error: `“${anchor}” already has a ${kind}` };
}
