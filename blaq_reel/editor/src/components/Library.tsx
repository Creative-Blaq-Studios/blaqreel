import { usePlan } from '@/api/queries';
import { cn } from '@/lib/cn';
import { clock, useClock } from '@/store/clock';
import { useEditor } from '@/store/editor';
import { TABS, type Tab } from './Rail';

/** The library panel: the section the rail chose. */
export function Library({ tab }: { tab: Tab }) {
  const name = TABS.find((t) => t.k === tab)?.n ?? '';
  return (
    <aside aria-label="Library" className="flex min-w-0 flex-col overflow-hidden rounded-lg border border-line bg-panel">
      <div className="grid gap-2.5 px-3.5 pt-3.5 pb-2.5">
        <h2 className="m-0 text-[15px] leading-tight font-bold">{name}</h2>
      </div>
      <div className="flex-1 overflow-auto px-3.5 pt-1 pb-3.5">
        {tab === 'script' ? <ScriptLines /> : <p className="text-xs text-ink3">Not built in the new editor yet.</p>}
      </div>
    </aside>
  );
}

/** The script's lines; the one at the playhead is marked, a click goes to it. */
function ScriptLines() {
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const saved = useEditor((s) => s.saved);
  const lines = usePlan(reel, format, saved).data?.lines ?? [];
  const t = useClock((s) => s.t);
  let cur = 0;
  lines.forEach((l, i) => {
    if (t >= (l.show?.s ?? l.s) - 0.3) cur = i;
  });
  return (
    <div className="grid gap-2">
      {lines.map((l, i) => (
        <button
          key={i}
          onClick={() => clock.seek(l.show?.s ?? l.s)}
          className={cn(
            'block w-full rounded-[10px] border border-transparent bg-panel2 px-[11px] py-2.5 text-left text-[13px] leading-normal hover:border-line2',
            i === cur && 'border-track-words',
          )}
        >
          <span className="mb-1 flex justify-between gap-2 font-mono text-[10.5px] text-ink3">
            <span>
              {i + 1} · {l.screen}
            </span>
            <span>{l.s.toFixed(1)} s</span>
          </span>
          {l.text}
        </button>
      ))}
    </div>
  );
}
