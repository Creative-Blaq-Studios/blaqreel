// Pictures and logos over the reel: the spec's `media`, each with its box
// (percent of the frame), from `at` until `until`, and how it comes in.
import type { Format, Spec } from '@/api/types';

export type MediaEntry = Record<string, unknown> & { image?: string; frames?: string; box?: number[]; at?: number; until?: number; move?: string };

const clamp = (x: number, a: number, b: number) => Math.max(a, Math.min(b, x));
const r1 = (v: number) => Math.round(v * 10) / 10;
const r2 = (v: number) => Math.round(v * 100) / 100;
const BOX: Record<Format, [number, number]> = { wide: [16, 9], vertical: [9, 16], square: [1, 1], portrait: [4, 5] };

/** The spec's pictures and logos (not hero clips), with their places in `media`. */
export const specMedia = (s: Spec) =>
  (Array.isArray(s.media) ? (s.media as MediaEntry[]) : []).map((m, i) => ({ m, i })).filter(({ m }) => m && (m.image || m.frames));

/** A picture by its file; a logo by its name and tone. */
export function mediaName(m: MediaEntry) {
  const last = String(m.image ?? m.frames ?? '').split('/').pop() || 'picture';
  return m.frames && /^logo-/.test(last) ? last.replace(/^logo-/, '').replace(/-ink$/, ' · dark').replace(/-paper$/, ' · light') : last;
}

/** Where the studio serves its picture, for a thumbnail. */
export function mediaThumb(m: MediaEntry) {
  const p = String(m.image ?? m.frames ?? '');
  let r = /(?:^|\/)app_reels\/media\/brand\/(logo-[a-z0-9_-]+)$/.exec(p);
  if (r) return `/catalogue/${r[1]}.png`;
  r = /(?:^|\/)app_reels\/media\/([^/]+\.(?:png|jpe?g|webp))$/i.exec(p);
  return r ? `/media/${r[1]}` : '';
}

/**
 * [entry] centred on ([fx], [fy]) (fractions of the frame), sized to its
 * picture's shape in [format], from [at] for three seconds (or to the end).
 */
export function placed(entry: MediaEntry, logo: boolean, w: number, h: number, format: Format, fx: number, fy: number, at: number, length: number): MediaEntry {
  const [fw, fh] = BOX[format];
  const bw = logo ? 34 : 42;
  const bh = w && h ? bw * (h / w) * (fw / fh) : bw;
  const from = r2(clamp(at, 0, Math.max(0, length - 0.3)));
  return { ...entry, box: [r1(clamp(fx * 100 - bw / 2, -20, 100)), r1(clamp(fy * 100 - bh / 2, -20, 100)), r1(bw), r1(bh)], at: from, until: r2(Math.min(length, from + 3)) };
}

/** Adds [entry] to the spec's media; its index. */
export function addMedia(s: Spec, entry: MediaEntry): number {
  const list = (s.media = Array.isArray(s.media) ? s.media : s.media ? [s.media] : []) as MediaEntry[];
  list.push(entry);
  return list.length - 1;
}

export function deleteMedia(s: Spec, i: number) {
  const list = s.media as MediaEntry[];
  list.splice(i, 1);
  if (!list.length) delete s.media;
}

/** Sets a picture's [key]; null removes it. */
export function setMedia(s: Spec, i: number, key: string, v: unknown) {
  const m = (s.media as MediaEntry[] | undefined)?.[i];
  if (!m) return;
  if (v == null || v === '') delete m[key];
  else m[key] = v;
}

/** Its time on the reel: from [a] to [u] seconds. */
export function setMediaSpan(s: Spec, i: number, a: number, u: number) {
  const m = (s.media as MediaEntry[] | undefined)?.[i];
  if (!m) return;
  m.at = r2(a);
  m.until = r2(u);
}
