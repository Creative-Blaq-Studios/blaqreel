import { useRef, useState } from 'react';
import { cn } from '@/lib/cn';

export type SliderRowProps = {
  label: string;
  /** The value; null when unset (the row then says [unset]). */
  value: number | null;
  /** Where the slider starts when unset. */
  rest?: number;
  min: number;
  max: number;
  step: number;
  unit?: string;
  /** What an unset row says: "0 · at rest", "to its line's end". */
  unset?: string;
  /** Keyframes before the last: shown before the value; dragging moves the last. */
  before?: number[];
  /**
   * A new value: while dragging [final] is false and the edit is shown at
   * once; on release, an arrow key or a typed value it is true.
   */
  onChange: (v: number, final: boolean) => void;
  /** Typed text, when the row takes more than a number (a list, or empty to clear). */
  onText?: (text: string) => void;
  /** What a double-click starts typing from. */
  text?: string;
  className?: string;
};

const clamp = (x: number, a: number, b: number) => Math.max(a, Math.min(b, x));

/**
 * A slider row: the label on the left, the value on the right, filled to
 * the value (from zero when the range spans it). Drag anywhere on it (Shift
 * for fine steps), use the arrow keys, or double-click (or Enter) to type.
 */
export function SliderRow({ label, value, rest, min, max, step, unit = '', unset, before, onChange, onText, text, className }: SliderRowProps) {
  const box = useRef<HTMLDivElement>(null);
  const [typing, setTyping] = useState(false);
  // Enter ends typing and the input's blur would end it again: once only.
  const ended = useRef(false);
  const [drag, setDrag] = useState(false);
  const isUnset = value == null;
  const v = value ?? rest ?? min;
  const dec = (String(step).split('.')[1] ?? '').length;
  const zero = min < 0 && max > 0 ? 0 : min;
  const pct = (x: number) => ((clamp(x, min, max) - min) / (max - min)) * 100;
  const snap = (x: number) => +(Math.round(clamp(x, min, max) / step) * step).toFixed(dec);
  const a = pct(Math.min(v, zero));
  const b = pct(Math.max(v, zero));
  const shown = isUnset ? unset : `${before?.length ? `${before.join(', ')}, ` : ''}${v.toFixed(dec)}${unit}`;

  const down = (e: React.PointerEvent<HTMLDivElement>) => {
    if (e.button !== 0 || typing) return;
    e.preventDefault();
    const el = e.currentTarget;
    el.focus();
    el.setPointerCapture(e.pointerId);
    const x0 = e.clientX;
    const w = el.clientWidth;
    let moved = false;
    let last = v;
    const move = (ev: PointerEvent) => {
      const dx = ev.clientX - x0;
      if (!moved && Math.abs(dx) < 3) return;
      moved = true;
      setDrag(true);
      const next = snap(v + (dx / w) * (max - min) * (ev.shiftKey ? 0.2 : 1));
      if (next !== last || isUnset) {
        last = next;
        onChange(next, false);
      }
    };
    const up = () => {
      el.removeEventListener('pointermove', move);
      el.removeEventListener('pointerup', up);
      el.removeEventListener('pointercancel', up);
      setDrag(false);
      if (moved) onChange(last, true);
    };
    el.addEventListener('pointermove', move);
    el.addEventListener('pointerup', up);
    el.addEventListener('pointercancel', up);
  };

  const key = (e: React.KeyboardEvent) => {
    const k = ({ ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 } as Record<string, number>)[e.key];
    if (k) {
      e.preventDefault();
      onChange(snap(v + k * step * (e.shiftKey ? 10 : 1)), true);
    } else if (e.key === 'Enter') {
      e.preventDefault();
      start();
    }
  };

  const start = () => {
    ended.current = false;
    setTyping(true);
  };

  const done = (t: string, keep: boolean) => {
    if (ended.current) return;
    ended.current = true;
    setTyping(false);
    box.current?.focus();
    if (!keep) return;
    const s = t.trim();
    if (onText) return onText(s);
    if (s !== '' && Number.isFinite(+s)) onChange(snap(+s), true);
  };

  return (
    <div
      ref={box}
      role="slider"
      tabIndex={0}
      aria-label={label}
      aria-valuemin={min}
      aria-valuemax={max}
      aria-valuenow={v}
      aria-valuetext={shown}
      onPointerDown={down}
      onKeyDown={key}
      onDoubleClick={start}
      className={cn(
        'group relative flex h-10 cursor-ew-resize touch-none items-center gap-2.5 overflow-hidden rounded-[12px] border border-line bg-panel2 px-3.5 outline-0 select-none hover:border-line2 focus-visible:border-accent',
        className,
      )}
    >
      <div className={cn('absolute inset-y-0 rounded-[11px] transition-colors', isUnset ? 'bg-transparent' : 'bg-panel3')} style={{ left: `${a}%`, width: `${b - a}%` }} />
      {min < 0 && max > 0 && <i className="absolute inset-y-3 w-px bg-line2" style={{ left: `${pct(0)}%` }} />}
      <i
        className={cn('absolute inset-y-[11px] w-0.5 rounded-[1px] bg-white/45 group-hover:bg-white', drag && 'bg-white', isUnset && 'opacity-0')}
        style={{ left: `calc(${pct(v)}% + ${v > zero || zero === min ? -9 : 9}px)` }}
      />
      <span className="relative text-[13px] font-medium whitespace-nowrap text-ink2">{label}</span>
      <span
        className="relative h-1 flex-1 opacity-45"
        style={{ background: 'radial-gradient(circle, var(--color-ink3) 1.2px, transparent 1.7px) center / 22px 4px repeat-x' }}
      />
      {typing ? (
        <input
          autoFocus
          defaultValue={isUnset ? '' : (text ?? String(v))}
          placeholder={unset}
          onFocus={(e) => e.currentTarget.select()}
          onPointerDown={(e) => e.stopPropagation()}
          onKeyDown={(e) => {
            e.stopPropagation();
            if (e.key === 'Enter') done(e.currentTarget.value, true);
            if (e.key === 'Escape') done('', false);
          }}
          onBlur={(e) => done(e.currentTarget.value, true)}
          className="relative w-[120px] border-0 bg-transparent text-right font-mono text-[13px] font-semibold text-ink outline-0"
          aria-label={`${label}: type a value`}
        />
      ) : (
        <span className={cn('relative font-mono text-[13px] whitespace-nowrap tabular-nums', isUnset ? 'font-medium text-ink3' : 'font-semibold text-ink')}>{shown}</span>
      )}
    </div>
  );
}
