import { useEffect, useRef, useState } from 'react';
import { create } from 'zustand';
import { toast } from 'sonner';
import { api } from '@/api/client';
import { queries } from '@/api/queryClient';
import type { LiveMark } from '@/live/bridge';
import { clock, useClock } from '@/store/clock';
import { useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';

/** A stretch rendered moving: line [i], from [from] to [to], for the save [saved] it was made after. */
type Range = { i: number; from: number; to: number; url: string; saved: number; format: string };

/** The renderer's frames and lines, kept per save so an edit never shows an old one. */
export const useRendered = create<{
  frames: Map<string, { url: string; marks: LiveMark[] }>;
  ranges: Range[];
  busy: 'frame' | 'line' | null;
  line: number | null;
}>(() => ({ frames: new Map(), ranges: [], busy: null, line: null }));

const keyOf = (saved: number, format: string, t: number) => `${saved}|${format}|${(Math.round(t * 30) / 30).toFixed(3)}`;

/** Renders line [i] moving (a little before it to the next line's start), soft and silent. */
export async function renderLine(i: number) {
  const { reel, format, saved } = useEditor.getState();
  const plan = queries.getQueriesData<{ lines: { s: number }[]; length: number }>({ queryKey: ['plan', reel, format, saved] })[0]?.[1];
  if (!reel || !plan || useRendered.getState().busy === 'line') return;
  const ln = plan.lines[i];
  const nx = plan.lines[i + 1];
  if (!ln) return;
  const from = Math.max(0, ln.s - 0.3);
  const to = Math.min(plan.length, nx ? nx.s + 0.25 : plan.length);
  useRendered.setState({ busy: 'line', line: i });
  toast(`Rendering line ${i + 1} moving`);
  try {
    const r = await api.range(reel, format, from, to, `line ${i + 1}`);
    if (!r.ok || !r.url) throw new Error('see the log');
    useRendered.setState((s) => ({
      ranges: [...s.ranges.filter((x) => !(x.format === format && x.from < r.to && x.to > r.from)), { i, from: r.from, to: r.to, url: r.url!, saved, format }],
    }));
    toast.success(`Line ${i + 1} rendered in ${(r.seconds ?? 0).toFixed(1)} s: press play`);
  } catch (e) {
    toast.error(`Could not render it: ${(e as Error).message}`);
  } finally {
    useRendered.setState({ busy: null, line: null });
  }
}

/** Renders the whole preview video; the plan says when it is fresh. */
export async function renderAll() {
  const { reel, format } = useEditor.getState();
  if (!reel) return;
  try {
    await api.renderPreview(reel, format);
    toast('Rendering the preview');
  } catch (e) {
    toast.error((e as Error).message);
  }
}

/**
 * The preview as the renderer draws it: paused, its frame at the playhead
 * (about a second, with every saved edit); playing, a line rendered moving
 * where one is fresh, else the whole preview when it is.
 */
export function RenderedFrame() {
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const saved = useEditor((s) => s.saved);
  const dirty = useEditor((s) => s.dirty);
  const t = useClock((s) => s.t);
  const playing = useClock((s) => s.playing);
  const plan = usePlanNow();
  const frames = useRendered((s) => s.frames);
  const ranges = useRendered((s) => s.ranges);
  const video = useRef<HTMLVideoElement>(null);
  const [shown, setShown] = useState<string | null>(null);
  const key = keyOf(saved, format, t);
  const range = ranges.find((r) => r.saved === saved && r.format === format && t >= r.from - 1e-3 && t <= r.to - 0.02);
  const pv = plan?.studio?.preview;
  const src = range ? { url: range.url, off: range.from } : pv?.exists && !pv.stale && pv.url ? { url: pv.url, off: 0 } : null;

  // Paused: the frame at the playhead, asked for once it rests; the newest ask wins.
  useEffect(() => {
    if (!reel || playing || dirty) return;
    const have = useRendered.getState().frames.get(key);
    if (have) return setShown(have.url);
    const at = Math.round(t * 30) / 30;
    const timer = setTimeout(async () => {
      useRendered.setState({ busy: 'frame' });
      try {
        const r = await api.frame(reel, format, at);
        if (r.ok && r.url) {
          const m = new Map(useRendered.getState().frames);
          m.set(key, { url: r.url, marks: r.marks ?? [] });
          if (m.size > 160) m.delete(m.keys().next().value!);
          useRendered.setState({ frames: m });
          setShown(r.url);
        } else if (!r.superseded) toast.error(r.error ?? 'The real frame failed: see the log');
      } catch (e) {
        toast.error((e as Error).message);
      } finally {
        useRendered.setState({ busy: null });
      }
    }, 80);
    return () => clearTimeout(timer);
  }, [reel, format, key, playing, dirty, t]);

  // Playing: the video follows the clock.
  useEffect(() => {
    const v = video.current;
    if (!v || !src) return;
    const want = clock.now() - src.off;
    if (Math.abs(v.currentTime - want) > 0.2) v.currentTime = Math.max(0, want);
    if (playing && v.paused) v.play().catch(() => {});
    if (!playing && !v.paused) v.pause();
  });

  const frame = frames.get(key)?.url ?? shown;
  return (
    <div className="absolute inset-0 bg-black">
      {playing && src ? (
        <video ref={video} src={src.url} muted playsInline className="absolute inset-0 size-full object-contain" />
      ) : frame ? (
        <img src={frame} alt="The renderer's frame at the playhead" className="absolute inset-0 size-full object-contain" data-testid="rendered-frame" />
      ) : null}
    </div>
  );
}

/** The marks where the renderer's frame put them, for the marks layer in Rendered mode. */
export function useRenderedMarks(): LiveMark[] {
  const saved = useEditor((s) => s.saved);
  const format = useEditor((s) => s.format);
  const t = useClock((s) => s.t);
  return useRendered((s) => s.frames.get(keyOf(saved, format, t))?.marks) ?? NONE;
}
const NONE: LiveMark[] = [];
