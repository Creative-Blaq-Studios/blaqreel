import type { Inventory, Problem, Beats, Bin, BinItem, ClipJob, DeviceClip, HeroScene, Brand, Catalogue, CleanPlan, Format, Job, Looks, Output, Peaks, Plan, Spec, SpecEntry, StudioState, Variants, Video } from './types';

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
  /** Saves [spec] as [name], moving it from [from]; refused when [name] is taken. */
  renameSpec: (name: string, from: string, spec: Spec) =>
    call<{ ok: boolean }>(`/api/spec?name=${q(name)}&from=${q(from)}`, { method: 'PUT', body: JSON.stringify(spec) }),
  plan: (reel: string, format: Format) => call<Plan>(`/api/n/plan?reel=${q(reel)}&format=${format}`),
  brand: () => call<Brand>('/api/brand'),
  catalogue: () => call<Catalogue | null>('/api/catalogue'),
  looks: () => call<Looks>('/api/n/looks'),
  peaks: (reel: string, n: number) => call<Peaks>(`/api/n/peaks?reel=${q(reel)}&n=${n}`),
  beats: (reel: string) => call<Beats>(`/api/n/beats?reel=${q(reel)}`),
  media: () => call<Bin>('/api/media'),
  /** Keeps a picture in app_reels/media/. */
  upload: (file: File) => call<BinItem>(`/api/media?name=${q(file.name)}`, { method: 'POST', body: file }),
  /** A logo of the app as frames to place: its file, rate and size. */
  brandLogo: (id: string) => call<{ frames: string; fps: number; w: number; h: number }>(`/api/media/brand?id=${q(id)}`, { method: 'POST' }),
  heroes: (format: Format) => call<{ scenes: HeroScene[]; jobs: Record<string, ClipJob> }>(`/api/hero?format=${format}`),
  draftHero: (name: string, format: Format) => call<{ ok: boolean }>('/api/hero/render', { method: 'POST', body: JSON.stringify({ name, format, draft: true }) }),
  clips: () => call<{ clips: DeviceClip[]; jobs: Record<string, ClipJob> }>('/api/clips'),
  recordClip: (name: string) => call<{ ok: boolean }>('/api/clips/record', { method: 'POST', body: JSON.stringify({ name }) }),
  inventory: () => call<Inventory>('/api/inventory'),
  scanInventory: () => call<Inventory>('/api/inventory/scan', { method: 'POST' }),
  findInApp: (description: string) => call<Inventory>('/api/inventory/find', { method: 'POST', body: JSON.stringify({ description }) }),
  stage: (items: unknown[]) => call<{ ok: boolean; summary?: string; error?: string }>('/api/screens/stage', { method: 'POST', body: JSON.stringify({ items }) }),
  drawScreens: () => call<{ ok: boolean }>('/api/catalogue', { method: 'POST' }),
  writeIntro: (spec: Spec, asks: string) =>
    call<{ ok: boolean; error?: string; intro?: { lines?: string[]; logo?: string | null; length?: number; reveal?: string; note?: string } }>('/api/ai/intro', {
      method: 'POST',
      body: JSON.stringify({ spec, asks }),
    }),
  check: (reel: string, target?: { seconds: number; pace: number } | null) =>
    call<{ ok: boolean; problems: Problem[]; warnings: Problem[] }>('/api/n/check', { method: 'POST', body: JSON.stringify({ reel, ...(target ?? {}) }) }),
  /** The renderer's own frame at [t], with where the marks landed. */
  frame: (reel: string, format: Format, t: number) =>
    call<{ ok: boolean; superseded?: boolean; error?: string; url?: string; marks?: { id: string; rect: [number, number, number, number] }[] }>('/api/n/frame', {
      method: 'POST',
      body: JSON.stringify({ reel, format, t }),
    }),
  /** The frame at [t] in [look] alone, drawn small, to compare looks on the frame being edited. */
  lookFrame: (reel: string, format: Format, t: number, look: string) =>
    call<{ ok: boolean; url?: string }>('/api/n/lookframe', { method: 'POST', body: JSON.stringify({ reel, format, t, look }) }),
  /** A stretch of the reel rendered moving, soft and silent. */
  range: (reel: string, format: Format, from: number, to: number, label: string) =>
    call<{ ok: boolean; from: number; to: number; url?: string; seconds?: number }>('/api/n/range', { method: 'POST', body: JSON.stringify({ reel, format, from, to, label }) }),
  /** Renders the whole preview of [reel] in [format]. */
  renderPreview: (reel: string, format: Format) => call<{ ok: boolean }>('/api/n/preview', { method: 'POST', body: JSON.stringify({ reel, format }) }),
  variants: (reel: string) => call<Variants>(`/api/n/variants?reel=${q(reel)}`),
  /** Starts a job (`voice`, `align`, `translate`, `draft`): its id. */
  startJob: (kind: string, body: Record<string, unknown>) =>
    call<{ ok: boolean; id: string; state: string }>(`/api/n/${kind}`, { method: 'POST', body: JSON.stringify(body) }),
  job: (id: string) => call<Job>(`/api/n/job?id=${q(id)}`),
  script: (reel: string) => call<{ ok: boolean; script: string; tts: string; files: string[] }>('/api/n/script', { method: 'POST', body: JSON.stringify({ reel }) }),
  outputs: (reel: string) => call<Output[]>(`/api/n/outputs?reel=${q(reel)}`),
  library: () => call<{ videos: Video[] }>('/api/library'),
  cleanPlan: (finals: boolean) => call<CleanPlan>(`/api/clean${finals ? '?finals=1' : ''}`),
  clean: (finals: boolean) => call<{ ok: boolean; freed: number }>(`/api/clean${finals ? '?finals=1' : ''}`, { method: 'POST' }),
  reveal: (file: string) => call<{ ok: boolean }>(`/api/reveal?file=${q(file)}`, { method: 'POST' }),
  openFile: (file: string) => call<{ ok: boolean }>(`/api/openfile?file=${q(file)}`, { method: 'POST' }),
  /** Queues the finished video(s): the query is the render dialog's choices. */
  final: (query: string) => call<{ ok: boolean }>(`/api/final?${query}`, { method: 'POST' }),
  still: (reel: string, format: Format, t: number) =>
    call<{ ok: boolean; url: string; path: string }>(`/api/still?t=${t.toFixed(2)}&reel=${q(reel)}&format=${format}`, { method: 'POST' }),
};

/** Whether a spec is a narrated reel the editor can open: one with lines. */
export const isNarrated = (s: SpecEntry) => Array.isArray(s.spec?.lines) && (s.spec?.lines?.length ?? 0) > 0;
