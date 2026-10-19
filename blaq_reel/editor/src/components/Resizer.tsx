import { cn } from '@/lib/cn';
import { useLayout } from '@/store/layout';

/**
 * A gap between panels that sizes them: drag it, use the arrow keys
 * (Shift for bigger steps), or double-click to put it back.
 */
export function Resizer({ k, current, className, style }: { k: 'lib' | 'insp' | 'tl'; current: () => number; className?: string; style?: React.CSSProperties }) {
  const set = useLayout((s) => s.set);
  const rows = k === 'tl';
  // Which way grows the panel: the library grows right, the inspector left, the timeline up.
  const sign = k === 'lib' ? 1 : -1;
  const down = (e: React.PointerEvent) => {
    if (e.button !== 0) return;
    e.preventDefault();
    const start = rows ? e.clientY : e.clientX;
    const v0 = current();
    const body = document.body.style;
    const was = [body.cursor, body.userSelect];
    body.cursor = rows ? 'row-resize' : 'col-resize';
    body.userSelect = 'none';
    const mv = (ev: PointerEvent) => set(k, v0 + sign * ((rows ? ev.clientY : ev.clientX) - start));
    const up = () => {
      removeEventListener('pointermove', mv);
      removeEventListener('pointerup', up);
      [body.cursor, body.userSelect] = was;
    };
    addEventListener('pointermove', mv);
    addEventListener('pointerup', up);
  };
  const key = (e: React.KeyboardEvent) => {
    const step = e.shiftKey ? 64 : 16;
    const grow = { lib: 'ArrowRight', insp: 'ArrowLeft', tl: 'ArrowUp' }[k];
    const shrink = { lib: 'ArrowLeft', insp: 'ArrowRight', tl: 'ArrowDown' }[k];
    if (e.key === grow || e.key === shrink) {
      e.preventDefault();
      set(k, current() + (e.key === grow ? step : -step));
    } else if (e.key === 'Enter' || e.key === 'Home') set(k, null);
  };
  const label = { lib: 'Library width', insp: 'Inspector width', tl: 'Timeline height' }[k];
  return (
    <div
      role="separator"
      aria-orientation={rows ? 'horizontal' : 'vertical'}
      aria-label={`${label}: drag, or use the arrow keys; double-click to reset`}
      tabIndex={0}
      title="Drag to resize · double-click to reset"
      onPointerDown={down}
      onDoubleClick={() => set(k, null)}
      onKeyDown={key}
      className={cn(
        'group absolute z-[9] touch-none outline-none',
        rows ? 'inset-x-0 h-2.5 cursor-row-resize' : 'inset-y-0 w-2.5 cursor-col-resize',
        className,
      )}
      style={style}
    >
      <i
        className={cn(
          'absolute rounded-[2px] bg-accent opacity-0 transition-opacity group-hover:opacity-90 group-focus-visible:opacity-90',
          rows ? 'inset-x-6 top-1 h-0.5' : 'inset-y-[18px] left-1 w-0.5',
        )}
      />
    </div>
  );
}
