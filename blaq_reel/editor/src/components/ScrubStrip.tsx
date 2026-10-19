import { useRef } from 'react';
import { cn } from '@/lib/cn';
import { isMotion } from '@/spec/kinds';
import { keyOf, sameKey } from '@/spec/ops';
import { clock, useClock } from '@/store/clock';
import { useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';

/**
 * A stand-in for the timeline until it is designed: the scenes in a strip,
 * the actions as marks under them, a ruler and the playhead. Press or drag
 * anywhere to scrub; click a scene or an action to edit it.
 */
export function ScrubStrip() {
  const plan = usePlanNow();
  const t = useClock((s) => s.t);
  const length = useClock((s) => s.length);
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  const strip = useRef<HTMLDivElement>(null);

  const at = (x: number) => {
    const r = strip.current!.getBoundingClientRect();
    return Math.max(0, Math.min(1, (x - r.left) / r.width)) * length;
  };
  const down = (e: React.PointerEvent) => {
    const el = e.target as HTMLElement;
    if (el.closest('button')) return;
    // A scene is chosen on the press: the capture below takes its click.
    const scene = el.closest<HTMLElement>('[data-scene]');
    if (scene) select({ type: 'scene', i: +scene.dataset.scene! });
    e.currentTarget.setPointerCapture(e.pointerId);
    clock.seek(at(e.clientX));
  };
  const move = (e: React.PointerEvent) => {
    if (e.currentTarget.hasPointerCapture(e.pointerId)) clock.seek(at(e.clientX));
  };
  const ticks = Array.from({ length: Math.floor(length) + 1 }, (_, i) => i);
  const pc = (x: number) => `${(x / length) * 100}%`;

  return (
    <section aria-label="Timeline" className="grid min-h-0 grid-rows-[auto_minmax(0,1fr)] overflow-hidden rounded-lg border border-line bg-panel">
      <div className="flex items-center gap-2 border-b border-line px-3 py-2.5 text-xs text-ink3">
        <b className="font-mono text-[11px] tracking-[.08em] text-ink2 uppercase">Timeline</b>
        <span>A scrub strip for now: the real timeline is designed next. Click a scene or an action to edit it.</span>
      </div>
      <div className="p-3">
        <div
          ref={strip}
          onPointerDown={down}
          onPointerMove={move}
          className="relative h-[108px] cursor-ew-resize touch-none select-none"
          role="slider"
          aria-label="Scrub"
          aria-valuemin={0}
          aria-valuemax={length}
          aria-valuenow={t}
          data-testid="scrub"
        >
          <div className="absolute inset-x-0 top-0 h-5">
            {ticks.map((i) => (
              <span key={i} className="absolute bottom-0 h-2 border-l border-line2" style={{ left: pc(i) }}>
                {i % 2 === 0 && <span className="absolute -top-3.5 left-1 font-mono text-[10px] text-ink3">{i}s</span>}
              </span>
            ))}
          </div>
          <div className="absolute inset-x-0 top-7 h-[52px]">
            {(plan?.scenes ?? []).map((s) => (
              <div
                key={s.i}
                data-scene={s.i}
                data-testid={`scene-${s.i}`}
                className={cn(
                  'absolute inset-y-0 cursor-pointer overflow-hidden rounded-[8px] border border-track-scene/55 bg-track-scene/20 px-2 py-1.5 text-xs',
                  sel?.type === 'scene' && sel.i === s.i && 'border-accent',
                )}
                style={{ left: `calc(${pc(s.s)} + 1px)`, width: `calc(${pc(s.e - s.s)} - 2px)` }}
              >
                <b className="block truncate font-semibold">{s.label}</b>
                <span className="font-mono text-[10px] text-ink3">{(s.e - s.s).toFixed(1)} s</span>
              </div>
            ))}
          </div>
          <div className="absolute inset-x-0 top-[86px] h-4">
            {(plan?.actions ?? []).map((a, n) => {
              const on = sel?.type === 'action' && sameKey(sel.key, a);
              return (
                <button
                  key={n}
                  title={`${a.kind} · line ${a.line + 1} · “${a.anchor}”`}
                  aria-label={`${a.kind} on “${a.anchor}”`}
                  data-testid={`action-${a.kind}-${a.line}`}
                  onClick={() => select({ type: 'action', key: keyOf(a) })}
                  className={cn(
                    'absolute top-0.5 size-2.5 -translate-x-1/2 rotate-45 rounded-[2px]',
                    isMotion(a.kind) ? 'bg-track-motion/70 hover:bg-track-motion' : 'bg-track-act/70 hover:bg-track-act',
                    on && 'bg-white ring-2 ring-accent',
                  )}
                  style={{ left: pc(a.t) }}
                />
              );
            })}
          </div>
          <div className="pointer-events-none absolute inset-y-0 w-0.5 -translate-x-1/2 bg-accent" style={{ left: pc(t) }}>
            <span className="absolute -top-0.5 left-1/2 size-2.5 -translate-x-1/2 rotate-45 bg-accent" />
          </div>
        </div>
      </div>
    </section>
  );
}
