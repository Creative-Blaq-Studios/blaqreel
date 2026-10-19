import type { Beats, Catalogue, Format, Looks, Peaks, Plan, Spec, SpecEntry, StudioState } from './types';

/** A request the studio refused, with what it said. */
export class StudioError extends Error {
  constructor(
    readonly status: number,
    message: string,
    readonly body?: unknown,
  ) {
    super(message);
  }
}

async function call<T>(url: string, init?: RequestInit): Promise<T> {
  const r = await fetch(url, init);
  const text = await r.text();
  let body: unknown = null;
  try {
    body = text ? JSON.parse(text) : null;
  } catch {
    body = text;
  }
  if (!r.ok) {
    const said = body && typeof body === 'object' && 'error' in body ? String((body as { error: unknown }).error) : '';
    const msg = said || text || r.statusText;
    throw new StudioError(r.status, msg, body);
  }
  return body as T;
}

const q = encodeURIComponent;

/** The studio's endpoints, as the editor uses them. */
export const api = {
  state: () => call<StudioState>('/api/state'),
  specs: () => call<SpecEntry[]>('/api/specs'),
  spec: (name: string) => call<Spec | null>(`/api/spec?name=${q(name)}`),
  saveSpec: (name: string, spec: Spec) =>
    call<{ ok: boolean }>(`/api/spec?name=${q(name)}`, { method: 'PUT', body: JSON.stringify(spec) }),
  plan: (reel: string, format: Format) => call<Plan>(`/api/n/plan?reel=${q(reel)}&format=${format}`),
  brand: () => call<Record<string, string>>('/api/brand'),
  catalogue: () => call<Catalogue | null>('/api/catalogue'),
  looks: () => call<Looks>('/api/n/looks'),
  peaks: (reel: string, n: number) => call<Peaks>(`/api/n/peaks?reel=${q(reel)}&n=${n}`),
  beats: (reel: string) => call<Beats>(`/api/n/beats?reel=${q(reel)}`),
};

/** Whether a spec is a narrated reel the editor can open: one with lines. */
export const isNarrated = (s: SpecEntry) => Array.isArray(s.spec?.lines) && (s.spec?.lines?.length ?? 0) > 0;
