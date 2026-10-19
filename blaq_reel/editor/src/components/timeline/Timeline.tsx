import { ChevronDown, ChevronRight, Maximize2, Plus, Trash2, ZoomIn, ZoomOut } from 'lucide-react';
import { useCallback, useContext, useEffect, useLayoutEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { toast } from 'sonner';
import { cn } from '@/lib/cn';
import { addLine, deleteAction, deleteLine } from '@/spec/ops';
import { clock, useClock } from '@/store/clock';
import { useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { Tooltip } from '../ui/tooltip';
import { HEAD_W, TL, type TimelineContext } from './context';
import { motionRows, tickLabel, tickStep } from './model';
import { actionRows, ActionsLane, EffectsLane, LookLane, MediaLane, MotionRowLane, MotionSummaryLane, MusicLane, SceneLane, VoiceLane, WordsLane } from './tracks';
import { MAX_PX, MIN_PX, useTimelineView } from './view';

type Row = { key: string; group?: string; name: ReactNode; colour?: string; h: number; lane?: ReactNode; sub?: boolean; testid?: string };

/**
 * The timeline: the reel's tracks in three groups (Video, On top, Sound)
 * under a ruler, the names stuck to the left and the ruler to the top. Drag
 * the ruler or any empty lane to scrub; ⌘ or Ctrl and the wheel zoom.
 */
export function Timeline() {
  const plan = usePlanNow();
  const spec = useEditor((s) => s.spec);
  const view = useTimelineView();
  const scroller = useRef<HTMLDivElement>(null);
  const lanes = useRef<HTMLDivElement>(null);
  const [tipState, setTip] = useState<{ x: number; y: number; text: string } | null>(null);
  const length = plan?.length ?? 1;

  // Fitted: the whole reel across the width.
  const fitPx = useCallback(() => {
    const w = scroller.current?.clientWidth ?? 800;
    return Math.max(MIN_PX, Math.min(MAX_PX, (w - HEAD_W - 28) / Math.max(1, length)));
  }, [length]);
  const [fitted, setFitted] = useState(60);
  useLayoutEffect(() => {
    const el = scroller.current;
    if (!el) return;
    const on = () => setFitted(fitPx());
    on();
    const ro = new ResizeObserver(on);
    ro.observe(el);
    return () => ro.disconnect();
  }, [fitPx]);
  const px = view.fit ? fitted : view.px;

  // ⌘ or Ctrl and the wheel zoom about the pointer.
  useEffect(() => {
    const el = scroller.current;
    if (!el) return;
    const wheel = (e: WheelEvent) => {
      if (!e.metaKey && !e.ctrlKey) return;
      e.preventDefault();
      const r = el.getBoundingClientRect();
      const x = e.clientX - r.left - HEAD_W + el.scrollLeft;
      const t = x / px;
      const next = Math.max(MIN_PX, Math.min(MAX_PX, px * Math.exp(-e.deltaY * 0.0025)));
      useTimelineView.getState().setPx(next);
      requestAnimationFrame(() => (el.scrollLeft = t * next - (e.clientX - r.left - HEAD_W)));
    };
    el.addEventListener('wheel', wheel, { passive: false });
    return () => el.removeEventListener('wheel', wheel);
  }, [px]);

  const ctx = useMemo<TimelineContext | null>(
    () =>
      plan && spec
        ? {
            plan,
            spec,
            px,
            timeAt: (clientX) => Math.max(0, Math.min(length, (clientX - (lanes.current?.getBoundingClientRect().left ?? 0)) / px)),
            tip: (ev, text) => setTip(ev && text ? { x: ev.clientX, y: ev.clientY, text } : null),
          }
        : null,
    [plan, spec, px, length],
  );

  const rows = useMemo<Row[]>(() => {
    if (!plan) return [];
    const mrows = motionRows(plan);
    const act = actionRows(plan, px);
    const out: Row[] = [];
    const group = (key: string, name: string) => out.push({ key: `g-${key}`, group: key, name, h: 22 });
    const add = (g: string, r: Row) => !view.shut[g] && out.push(r);
    group('video', 'Video');
    add('video', { key: 'look', name: 'Look', colour: 'var(--color-track-look)', h: 26, lane: <LookLane /> });
    add('video', { key: 'scenes', name: 'Scenes', colour: 'var(--color-track-scene)', h: 50, lane: <SceneLane />, testid: 'track-scenes' });
    group('layers', 'On top');
    add('layers', { key: 'words', name: 'Words', colour: 'var(--color-track-words)', h: 40, lane: <WordsLane /> });
    add('layers', { key: 'media', name: 'Media', colour: 'var(--color-track-media)', h: 30, lane: <MediaLane /> });
    add('layers', { key: 'actions', name: 'Actions', colour: 'var(--color-track-act)', h: 8 + act.count * 22, lane: <ActionsLane /> });
    add('layers', {
      key: 'motion',
      name: (
        <button className="flex items-center gap-1 uppercase" onClick={() => view.setMotionOpen(!view.motionOpen)} aria-expanded={view.motionOpen} data-testid="motion-toggle">
          Motion {view.motionOpen ? <ChevronDown className="size-3" /> : <ChevronRight className="size-3" />}
        </button>
      ),
      colour: 'var(--color-track-motion)',
      h: Math.max(26, 10 + mrows.length * 8),
      lane: <MotionSummaryLane rows={mrows} />,
    });
    if (view.motionOpen && !view.shut.layers)
      for (const r of mrows) out.push({ key: `m-${r.key}`, name: r.name, sub: true, h: 30, lane: <MotionRowLane row={r} /> });
    group('sound', 'Sound');
    add('sound', { key: 'voice', name: 'Voice', colour: 'var(--color-track-voice)', h: 44, lane: <VoiceLane /> });
    add('sound', { key: 'music', name: 'Music', colour: 'var(--color-track-music)', h: 32, lane: <MusicLane /> });
    add('sound', { key: 'sfx', name: 'Effects', colour: 'var(--color-track-sfx)', h: 26, lane: <EffectsLane /> });
    return out;
  }, [plan, px, view]);

  const width = Math.ceil((length + 2) * px);
  const scrub = (e: React.PointerEvent) => {
    // Menus are portals: their events reach here through React, not the page.
    if (!e.currentTarget.contains(e.target as Node)) return;
    if ((e.target as HTMLElement).closest('[data-hit], button, [role=separator]')) return;
    if (e.button !== 0 || !ctx) return;
    const el = e.currentTarget as HTMLElement;
    el.setPointerCapture(e.pointerId);
    clock.seek(ctx.timeAt(e.clientX));
    const mv = (ev: PointerEvent) => clock.seek(ctx.timeAt(ev.clientX));
    el.addEventListener('pointermove', mv);
    el.addEventListener('pointerup', () => el.removeEventListener('pointermove', mv), { once: true });
  };

  return (
    <section aria-label="Timeline" className="relative grid min-h-0 grid-rows-[auto_minmax(0,1fr)] overflow-hidden rounded-lg border border-line bg-panel">
      <Toolbar px={px} />
      <div ref={scroller} className="relative min-h-0 overflow-auto overscroll-contain" data-testid="timeline">
        {ctx && (
          <TL.Provider value={ctx}>
            <div className="relative" style={{ width: HEAD_W + width }}>
              <div className="sticky top-0 z-[20] flex h-7 border-b border-line bg-panel">
                <div className="sticky left-0 z-[21] flex w-[140px] flex-none items-center border-r border-line bg-panel px-2.5 font-mono text-[10px] text-ink3">{length.toFixed(1)} s</div>
                <Ruler width={width} onPointerDown={scrub} />
              </div>
              <div ref={lanes} className="absolute top-0 bottom-0" style={{ left: HEAD_W, width }} aria-hidden />
              {rows.map((r) =>
                r.group ? (
                  <div key={r.key} className="flex border-b border-line bg-panel2" style={{ height: r.h }}>
                    <button
                      onClick={() => view.toggle(r.group!)}
                      aria-expanded={!view.shut[r.group]}
                      className="sticky left-0 z-[10] flex w-[140px] flex-none items-center gap-1 border-r border-line bg-panel2 px-2 font-mono text-[10px] font-semibold tracking-[.08em] text-ink3 uppercase hover:text-ink"
                    >
                      {view.shut[r.group] ? <ChevronRight className="size-3" /> : <ChevronDown className="size-3" />}
                      {r.name}
                    </button>
                    <div className="flex-1" onPointerDown={scrub} />
                  </div>
                ) : (
                  <div key={r.key} className="flex border-b border-line" style={{ height: r.h }} data-testid={r.testid}>
                    <div
                      className={cn(
                        'sticky left-0 z-[10] flex w-[140px] flex-none items-center gap-[7px] border-r border-line bg-panel px-3 font-mono text-[10.5px] font-semibold tracking-[.07em] text-ink2 uppercase',
                        r.sub && 'pl-6 font-ui text-[11px] font-medium tracking-normal text-ink3 normal-case',
                      )}
                    >
                      {r.colour && <i className="size-2 flex-none rounded-[2px]" style={{ background: r.colour }} />}
                      <span className="min-w-0 truncate">{r.name}</span>
                    </div>
                    <div className="relative flex-none" style={{ width }} onPointerDown={scrub}>
                      {r.lane}
                    </div>
                  </div>
                ),
              )}
              <Playhead px={px} scroller={scroller} />
            </div>
          </TL.Provider>
        )}
      </div>
      {tipState && (
        <div className="pointer-events-none fixed z-50 rounded-[6px] bg-black px-2 py-1 font-mono text-[11px] whitespace-nowrap text-ink" style={{ left: tipState.x + 14, top: tipState.y - 30 }}>
          {tipState.text}
        </div>
      )}
    </section>
  );
}

function Ruler({ width, onPointerDown }: { width: number; onPointerDown: (e: React.PointerEvent) => void }) {
  const { px, plan } = useTLSafe();
  const { major, minor } = tickStep(px);
  const ticks: number[] = [];
  for (let t = 0; t <= plan.length + 2; t += minor) ticks.push(+t.toFixed(3));
  return (
    <div className="relative flex-none cursor-ew-resize" style={{ width }} onPointerDown={onPointerDown} data-testid="ruler">
      {ticks.map((t) => {
        const big = Math.abs(t / major - Math.round(t / major)) < 1e-6;
        return (
          <span key={t} className={cn('absolute bottom-0 border-l', big ? 'h-2 border-ink3/70' : 'h-1 border-line2')} style={{ left: t * px }}>
            {big && <b className="absolute bottom-2 left-1 font-mono text-[9.5px] font-medium text-ink3">{tickLabel(t)}</b>}
          </span>
        );
      })}
      <span className="absolute inset-y-0 border-l border-dashed border-line2" style={{ left: plan.length * px }} title="The end of the reel" />
    </div>
  );
}

function useTLSafe() {
  return useContext(TL)!;
}

/** The playhead, the one thing redrawn every frame; while playing it keeps itself in view. */
function Playhead({ px, scroller }: { px: number; scroller: React.RefObject<HTMLDivElement | null> }) {
  const t = useClock((s) => s.t);
  const playing = useClock((s) => s.playing);
  const x = HEAD_W + t * px;
  useEffect(() => {
    const el = scroller.current;
    if (!el || !playing) return;
    const right = el.scrollLeft + el.clientWidth - 40;
    if (x > right || x < el.scrollLeft + HEAD_W) el.scrollLeft = x - HEAD_W - 60;
  }, [x, playing, scroller]);
  return (
    <div className="pointer-events-none absolute top-0 bottom-0 z-[15] w-0.5 -translate-x-1/2 bg-accent" style={{ left: x }} data-testid="playhead">
      <span className="absolute top-[18px] left-1/2 size-2.5 -translate-x-1/2 rotate-45 bg-accent" />
    </div>
  );
}

/** Add and delete, and the zoom. */
function Toolbar({ px }: { px: number }) {
  const view = useTimelineView();
  const sel = useEditor((s) => s.selection);
  const plan = usePlanNow();
  const btn = 'grid size-[30px] place-items-center rounded-[8px] text-ink2 hover:bg-panel3 hover:text-ink disabled:opacity-40';

  const addAfterPlayhead = () => {
    const t = clock.now();
    let at = 0;
    plan?.lines.forEach((l, i) => {
      if (t >= (l.show?.s ?? l.s) - 0.3) at = i;
    });
    const ed = useEditor.getState();
    const i = ed.edit((d) => addLine(d, at));
    if (i != null) {
      ed.select({ type: 'line', i });
      toast('Line added: write what it says in the inspector');
    }
  };
  const del = () => {
    const ed = useEditor.getState();
    const s = ed.selection;
    if (s?.type === 'action') {
      ed.edit((d) => deleteAction(d, s.key));
      ed.select({ type: 'line', i: s.key.line });
      toast('Action deleted (⌘Z undoes)');
    } else if (s?.type === 'line' && (ed.spec?.lines?.length ?? 0) > 1) {
      ed.edit((d) => deleteLine(d, s.i));
      ed.select(null);
      toast('Line deleted (⌘Z undoes)');
    }
  };
  return (
    <div className="flex flex-wrap items-center gap-2 border-b border-line px-3 py-[7px]">
      <div className="flex items-center gap-1 border-r border-line pr-2">
        <Tooltip label="Add a line after the playhead's">
          <button className={btn} onClick={addAfterPlayhead} aria-label="Add a line">
            <Plus className="size-[15px]" />
          </button>
        </Tooltip>
        <Tooltip label="Delete the selected line or action (⌫)">
          <button className={btn} onClick={del} disabled={sel?.type !== 'action' && sel?.type !== 'line'} aria-label="Delete">
            <Trash2 className="size-[15px]" />
          </button>
        </Tooltip>
      </div>
      <span className="min-w-0 flex-1 truncate text-xs text-ink3">
        Drag a scene's right edge or a line's hatched end to hold longer · drag an action onto another word · click a chip for the way in · ⌘-scroll zooms
      </span>
      <div className="flex items-center gap-1.5 text-ink3">
        <button className={btn} onClick={() => view.setPx(px / 1.4)} aria-label="Zoom out">
          <ZoomOut className="size-[15px]" />
        </button>
        <input
          type="range"
          aria-label="Timeline zoom"
          min={Math.log(MIN_PX)}
          max={Math.log(MAX_PX)}
          step={0.01}
          value={Math.log(px)}
          onChange={(e) => view.setPx(Math.exp(+e.target.value))}
          className="w-[110px] accent-accent"
        />
        <button className={btn} onClick={() => view.setPx(px * 1.4)} aria-label="Zoom in">
          <ZoomIn className="size-[15px]" />
        </button>
        <Tooltip label="Fit the reel to the width">
          <button className={cn(btn, view.fit && 'text-accent')} onClick={() => view.setFit(true)} aria-label="Fit" aria-pressed={view.fit}>
            <Maximize2 className="size-[14px]" />
          </button>
        </Tooltip>
      </div>
    </div>
  );
}
