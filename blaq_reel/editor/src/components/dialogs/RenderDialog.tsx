import { useQuery } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { toast } from 'sonner';
import { api } from '@/api/client';
import { useStudioState } from '@/api/queries';
import { FORMAT_NAME, FORMATS, type Format } from '@/api/types';
import { cn } from '@/lib/cn';
import { sameKey } from '@/spec/ops';
import { useClock } from '@/store/clock';
import { useDialogs } from '@/store/dialogs';
import { useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { Button } from '../ui/button';
import { Dialog } from '../ui/dialog';
import { Note, Options, SectionTitle } from '../ui/fields';
import { OutputList } from './OutputList';

const BOX: Record<Format, [number, number]> = { wide: [32, 18], vertical: [18, 32], square: [26, 26], portrait: [24, 30] };

/**
 * Renders the finished video: one or more formats, quick, 1080p or 4K,
 * mastered for phones or social, with chapters, a poster image and a loop
 * beside it if wanted. Each format is a job of its own.
 */
export function RenderDialog() {
  const open = useDialogs((s) => s.open === 'render');
  const show = useDialogs((s) => s.show);
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const spec = useEditor((s) => s.spec);
  const sel = useEditor((s) => s.selection);
  const plan = usePlanNow();
  const length = useClock((s) => s.length);
  const { data: st } = useStudioState();
  const [chosen, setChosen] = useState<Set<Format>>(new Set([format]));
  const [quality, setQuality] = useState('full');
  const [level, setLevel] = useState('standard');
  const [chapters, setChapters] = useState(true);
  const [poster, setPoster] = useState(true);
  const [loop, setLoop] = useState(false);
  const [span, setSpan] = useState<[number, number]>([0, 5]);
  const [started, setStarted] = useState(false);
  const [said, setSaid] = useState('Each format is a job on the render worker, one after another.');
  const outs = useQuery({ queryKey: ['outputs', reel], queryFn: () => api.outputs(reel!), enabled: open && !!reel });

  const r1 = (x: number) => Math.round(x * 10) / 10;
  const fit = (a: number, b: number): [number, number] => {
    let from = Math.max(0, r1(a));
    let to = Math.min(length, r1(b));
    if (to - from < 1) {
      to = Math.min(length, from + 1);
      from = Math.max(0, to - 1);
    }
    return [from, to];
  };
  const chapterSpan = (): [number, number] => [0, (plan?.chapters.length ?? 0) > 1 ? plan!.chapters[1].t : Math.min(length, 5)];
  const selectionSpan = (): [number, number] | null => {
    if (!plan || !sel) return null;
    if (sel.type === 'line') return [plan.lines[sel.i].s, plan.lines[sel.i].e];
    if (sel.type === 'scene') return [plan.scenes[sel.i].s, plan.scenes[sel.i].e];
    if (sel.type === 'look') return [plan.looks[sel.i].s, plan.looks[sel.i].e];
    if (sel.type !== 'action') return null;
    const k = sel.key;
    const a = plan.actions.find((x) => sameKey(x, k));
    return a ? [a.t, typeof a.e === 'number' ? a.e : a.t + 3] : null;
  };

  // Opening: the format being previewed, and the loop's range from the spec, else the selection, else the first chapter.
  useEffect(() => {
    if (!open) return;
    setChosen(new Set([format]));
    setStarted(false);
    const own = spec?.loop && typeof spec.loop === 'object' ? (spec.loop as { from: number; to: number }) : null;
    setLoop(!!own);
    setSpan(own ? fit(+own.from, +own.to) : fit(...(selectionSpan() ?? chapterSpan())));
    // Only on opening.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open]);

  // While its renders run: the studio's job and progress, then the files.
  // Done once the studio's count of finished renders has passed the one it
  // had when they were asked for, and nothing is running.
  const [from, setFrom] = useState<number | null>(null);
  useEffect(() => {
    if (!started || !st || from == null) return;
    if (st.job) setSaid(st.job);
    if (!st.job && st.library >= from + chosen.size) {
      setSaid(st.status);
      setStarted(false);
      void outs.refetch();
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [st, started]);

  const loopBad = !loop ? '' : !(span[0] >= 0) || !(span[1] > span[0]) ? 'Give a start and an end in seconds' : span[1] - span[0] < 1 ? 'A loop needs at least 1 s' : span[1] > length + 0.001 ? `The video is ${length.toFixed(1)} s long` : '';
  const go = async () => {
    const q = new URLSearchParams({
      reel: reel!,
      formats: [...chosen].join(','),
      quality,
      loudness: level,
      chapters: chapters ? '1' : '0',
      thumbnail: poster ? '1' : '0',
      loop: loop ? `${span[0]}-${span[1]}` : 'off',
    });
    try {
      setFrom(st?.library ?? 0);
      await api.final(q.toString());
      setStarted(true);
      setSaid(`Queued ${chosen.size} render${chosen.size === 1 ? '' : 's'}`);
      toast('Rendering: you can close this');
    } catch (e) {
      setSaid((e as Error).message || 'The studio refused the render');
    }
  };
  const toggle = (f: Format) =>
    setChosen((c) => {
      const n = new Set(c);
      if (n.has(f)) n.delete(f);
      else n.add(f);
      return n;
    });

  return (
    <Dialog open={open} onOpenChange={(o) => show(o ? 'render' : null)} title={`Render ${reel ?? ''}`} wide>
      <div className="flex flex-wrap gap-2">
        {FORMATS.map((f) => (
          <button
            key={f}
            aria-pressed={chosen.has(f)}
            onClick={() => toggle(f)}
            className={cn('flex items-center gap-2.5 rounded-[11px] border border-line bg-panel2 px-3.5 py-2.5 text-[13px] text-ink2', chosen.has(f) && 'border-accent bg-accent/10 text-ink')}
          >
            <i className="rounded-[3px] border-[1.5px] border-current" style={{ width: BOX[f][0], height: BOX[f][1] }} />
            {FORMAT_NAME[f]}
          </button>
        ))}
      </div>
      <div className="flex flex-wrap gap-4">
        <Options label="Quality" value={quality} onChange={setQuality} options={[['quick', 'Quick'], ['full', 'Full 1080p'], ['4k', '4K']]} />
        <Options label="Loudness" value={level} onChange={setLevel} options={[['standard', 'Standard −16'], ['social', 'Social −14']]} />
      </div>
      <SectionTitle>Beside each video</SectionTitle>
      <div className="grid gap-2">
        <Check checked={chapters} onChange={setChapters} title="Chapters" note="a 0:00 list for YouTube, and in the MP4 for players" />
        <Check checked={poster} onChange={setPoster} title="Poster image" note="a sharp JPG from the thumbnail frame, 1280×720 for wide" />
        <Check checked={loop} onChange={setLoop} title="Loop" note="a short silent clip that repeats: WebP, GIF and MP4" />
        {loop && (
          <div className="flex flex-wrap items-center gap-2 pl-7">
            <Seconds label="From" value={span[0]} onChange={(v) => setSpan([v, span[1]])} />
            <Seconds label="to" value={span[1]} onChange={(v) => setSpan([span[0], v])} />
            <Button size="sm" onClick={() => setSpan(fit(...(selectionSpan() ?? chapterSpan())))}>
              Selection
            </Button>
            <Button size="sm" onClick={() => setSpan(fit(...chapterSpan()))}>
              First chapter
            </Button>
            {loopBad && <span className="text-xs text-[#f87171]">{loopBad}</span>}
          </div>
        )}
      </div>
      <div>
        <Note>{said}</Note>
        <div className="mt-2 h-1.5 overflow-hidden rounded-full bg-panel3">
          <i className="block h-full bg-accent transition-[width] duration-300" style={{ width: started && st?.job ? `${(st.progress ?? 0) * 100}%` : started ? '100%' : '0%' }} />
        </div>
      </div>
      <SectionTitle>Files</SectionTitle>
      <OutputList items={outs.data} />
      <div className="flex justify-end gap-2">
        <Button onClick={() => show(null)}>Close</Button>
        <Button variant="primary" disabled={!chosen.size || !!loopBad} onClick={go} data-testid="render-go">
          Render {chosen.size} video{chosen.size === 1 ? '' : 's'}
        </Button>
      </div>
      <Note>
        A narrated reel also writes captions (.srt and .vtt) beside each video, and with the boxes above its chapters, a poster image and a loop. A 4K render
        is named <b>-4k</b>, beside the 1080p one.
      </Note>
    </Dialog>
  );
}

function Check({ checked, onChange, title, note }: { checked: boolean; onChange: (v: boolean) => void; title: string; note: string }) {
  return (
    <label className="flex cursor-pointer items-start gap-2.5 text-[13px]">
      <input type="checkbox" checked={checked} onChange={(e) => onChange(e.target.checked)} className="mt-1 accent-accent" />
      <span>
        <b className="font-semibold">{title}</b> <span className="text-xs text-ink3">{note}</span>
      </span>
    </label>
  );
}

function Seconds({ label, value, onChange }: { label: string; value: number; onChange: (v: number) => void }) {
  return (
    <label className="flex items-center gap-1.5 rounded-[9px] bg-panel2 px-2.5 py-1.5 text-xs text-ink3">
      {label}
      <input type="number" min={0} step={0.1} value={value} onChange={(e) => onChange(+e.target.value)} className="w-16 border-0 bg-transparent font-mono text-ink outline-0" aria-label={`Loop ${label}, in seconds`} />s
    </label>
  );
}
