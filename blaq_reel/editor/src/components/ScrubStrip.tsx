import { useRef } from 'react';
import { usePlan } from '@/api/queries';
import { clock, useClock } from '@/store/clock';
import { useEditor } from '@/store/editor';

/**
 * A stand-in for the timeline until it is designed: the scenes in a strip,
 * a ruler and the playhead. Press or drag anywhere on it to scrub.
 */
export function ScrubStrip() {
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const saved = useEditor((s) => s.saved);
  const plan = usePlan(reel, format, saved).data;
  const t = useClock((s) => s.t);
  const length = useClock((s) => s.length);
  const strip = useRef<HTMLDivElement>(null);

  const at = (x: number) => {
    const r = strip.current!.getBoundingClientRect();
    return Math.max(0, Math.min(1, (x - r.left) / r.width)) * length;
  };
  const down = (e: React.PointerEvent) => {
    e.currentTarget.setPointerCapture(e.pointerId);
    clock.seek(at(e.clientX));
  };
  const move = (e: React.PointerEvent) => {
    if (e.currentTarget.hasPointerCapture(e.pointerId)) clock.seek(at(e.clientX));
  };
  const ticks = Array.from({ length: Math.floor(length) + 1 }, (_, i) => i);

  return (
    <section aria-label="Timeline" className="grid min-h-0 grid-rows-[auto_minmax(0,1fr)] overflow-hidden rounded-lg border border-line bg-panel">
      <div className="flex items-center gap-2 border-b border-line px-3 py-2.5 text-xs text-ink3">
        <b className="font-mono text-[11px] tracking-[.08em] text-ink2 uppercase">Timeline</b>
        <span>A scrub strip for now: the real timeline is designed next.</span>
      </div>
      <div className="p-3">
        <div
          ref={strip}
          onPointerDown={down}
          onPointerMove={move}
          className="relative h-[88px] cursor-ew-resize touch-none select-none"
          role="slider"
          aria-label="Scrub"
          aria-valuemin={0}
          aria-valuemax={length}
          aria-valuenow={t}
          data-testid="scrub"
        >
          <div className="absolute inset-x-0 top-0 h-5">
            {ticks.map((i) => (
              <span key={i} className="absolute bottom-0 h-2 border-l border-line2" style={{ left: `${(i / length) * 100}%` }}>
                {i % 2 === 0 && <span className="absolute -top-3.5 left-1 font-mono text-[10px] text-ink3">{i}s</span>}
              </span>
            ))}
          </div>
          <div className="absolute inset-x-0 top-7 h-[52px]">
            {(plan?.scenes ?? []).map((s) => (
              <div
                key={s.i}
                className="absolute inset-y-0 overflow-hidden rounded-[8px] border border-track-scene/55 bg-track-scene/20 px-2 py-1.5 text-xs"
                style={{ left: `calc(${(s.s / length) * 100}% + 1px)`, width: `calc(${((s.e - s.s) / length) * 100}% - 2px)` }}
              >
                <b className="block truncate font-semibold">{s.label}</b>
                <span className="font-mono text-[10px] text-ink3">{(s.e - s.s).toFixed(1)} s</span>
              </div>
            ))}
          </div>
          <div className="pointer-events-none absolute inset-y-0 w-0.5 -translate-x-1/2 bg-accent" style={{ left: `${(t / length) * 100}%` }}>
            <span className="absolute -top-0.5 left-1/2 size-2.5 -translate-x-1/2 rotate-45 bg-accent" />
          </div>
        </div>
      </div>
    </section>
  );
}
