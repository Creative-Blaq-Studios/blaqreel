import { DropdownMenu } from 'radix-ui';
import { useState } from 'react';
import { toast } from 'sonner';
import { live, useLive, type LiveMark } from '@/live/bridge';
import { cn } from '@/lib/cn';
import { MARK_NAMES, mediaIndex, moveMark, scaleMark } from '@/spec/marks';
import { setActionValue, type ActionKey } from '@/spec/ops';
import type { PartRef } from '@/spec/parts';
import { useClock } from '@/store/clock';
import { change, useEditor } from '@/store/editor';
import { usePreviewView } from '@/store/view';
import { useRenderedMarks } from './Rendered';

const clamp = (x: number, a: number, b: number) => Math.max(a, Math.min(b, x));

/** What a mark is called: a picture by its file, the rest by what it is. */
function markName(id: string, media: unknown) {
  const mi = mediaIndex(id);
  if (mi != null) {
    const m = (Array.isArray(media) ? media[mi] : null) as { image?: string; frames?: string } | null;
    return String(m?.image ?? m?.frames ?? 'Picture').split('/').pop();
  }
  return MARK_NAMES[id] ?? id;
}

/**
 * The marked pieces where the live preview drew them (paused): click one to
 * edit it, drag it to move it in this format, drag its corner to size it.
 */
export function MarksLayer() {
  const liveMarks = useLive((s) => s.marks);
  const loaded = useLive((s) => s.loaded);
  const mode = usePreviewView((s) => s.mode);
  const renderedMarks = useRenderedMarks();
  const marks = mode === 'rendered' ? renderedMarks : liveMarks;
  const playing = useClock((s) => s.playing);
  const parts = usePreviewView((s) => s.parts);
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  const format = useEditor((s) => s.format);
  const media = useEditor((s) => s.spec?.media);
  const [drag, setDrag] = useState<{ id: string; dx: number; dy: number; k: number } | null>(null);
  if ((mode === 'live' && !loaded) || playing || parts) return null;

  const pick = (id: string) => {
    const mi = mediaIndex(id);
    select(mi != null ? { type: 'media', i: mi } : { type: 'mark', id });
  };
  const down = (e: React.PointerEvent, m: LiveMark, resize: boolean) => {
    if (e.button !== 0) return;
    e.preventDefault();
    e.stopPropagation();
    pick(m.id);
    const stage = (e.currentTarget as HTMLElement).closest('[data-testid=stage]')!.getBoundingClientRect();
    const x0 = e.clientX;
    const y0 = e.clientY;
    const w0 = m.rect[2] * stage.width;
    const h0 = m.rect[3] * stage.height;
    let moved = false;
    let last = { id: m.id, dx: 0, dy: 0, k: 1 };
    const mv = (ev: PointerEvent) => {
      const dx = ev.clientX - x0;
      const dy = ev.clientY - y0;
      if (!moved && Math.abs(dx) + Math.abs(dy) < 4) return;
      moved = true;
      last = resize ? { id: m.id, dx: 0, dy: 0, k: clamp(Math.max((w0 + dx) / w0, (h0 + dy) / h0), 0.2, 5) } : { id: m.id, dx: (dx / stage.width) * 100, dy: (dy / stage.height) * 100, k: 1 };
      setDrag(last);
    };
    const up = () => {
      removeEventListener('pointermove', mv);
      removeEventListener('pointerup', up);
      setDrag(null);
      if (!moved) return;
      if (resize) {
        change((d) => scaleMark(d, m.id, format, last.k));
        toast(`${markName(m.id, media)} resized`);
      } else {
        change((d) => moveMark(d, m.id, format, last.dx, last.dy));
        toast(`${markName(m.id, media)} moved (${format})`);
      }
    };
    addEventListener('pointermove', mv);
    addEventListener('pointerup', up);
  };

  const on = (id: string) => (sel?.type === 'mark' && sel.id === id) || (sel?.type === 'media' && mediaIndex(id) === sel.i);
  return (
    <div className="pointer-events-none absolute inset-0 z-[6]" data-testid="marks">
      {[...marks]
        // The smaller on top, so one never hides under another.
        .sort((a, b) => b.rect[2] * b.rect[3] - a.rect[2] * a.rect[3])
        .map((m) => {
        const d = drag?.id === m.id ? drag : null;
        return (
          <div
            key={m.id}
            onPointerDown={(e) => down(e, m, false)}
            title={`${markName(m.id, media)}: drag to move, the corner to resize`}
            data-testid={`mark-${m.id}`}
            className={cn(
              'group pointer-events-auto absolute cursor-move touch-none rounded-[4px] border border-dashed border-transparent hover:border-[rgba(95,176,255,.95)] hover:bg-[rgba(95,176,255,.07)]',
              (on(m.id) || d) && 'border-solid border-accent bg-accent/7 hover:border-accent',
            )}
            style={{
              left: `calc(${m.rect[0] * 100}% + ${d ? d.dx : 0}%)`,
              top: `calc(${m.rect[1] * 100}% + ${d ? d.dy : 0}%)`,
              width: `${m.rect[2] * 100 * (d?.k ?? 1)}%`,
              height: `${m.rect[3] * 100 * (d?.k ?? 1)}%`,
            }}
          >
            <b className={cn('pointer-events-none absolute bottom-full -left-px rounded-t-[3px] bg-[rgba(28,72,130,.95)] px-[5px] py-px font-mono text-[9.5px] whitespace-nowrap text-white opacity-0 group-hover:opacity-100', on(m.id) && 'bg-accent text-app opacity-100')}>
              {markName(m.id, media)}
            </b>
            <i
              onPointerDown={(e) => down(e, m, true)}
              className={cn('absolute -right-1.5 -bottom-1.5 hidden size-3 cursor-nwse-resize rounded-[3px] border-2 border-[#111] bg-accent group-hover:block', on(m.id) && 'block')}
            />
          </div>
        );
      })}
    </div>
  );
}

/** What a part on the preview offers on a right-click: moves to make on it, or to use it for the selected one. */
export function PartMenu({ part, line, selAction, selPress, onAdd }: { part: PartRef; line: number | null; selAction: ActionKey | null; selPress: boolean; onAdd: (kind: string, v: PartRef) => void }) {
  const item = 'flex cursor-pointer justify-between gap-2 rounded-[7px] px-2.5 py-1.5 text-[12.5px] outline-none data-[highlighted]:bg-panel3';
  const hint = line == null ? '' : `line ${line + 1}`;
  return (
    <>
      {selAction && ['tap', 'focus', 'lift', 'move'].includes(selAction.kind) && (
        <>
          <DropdownMenu.Item className={item} onSelect={() => change((d) => setActionValue(d, selAction, selAction.kind === 'tap' && selPress ? { ...part, press: true } : part))}>
            Use it for the selected {selAction.kind} <span className="font-mono text-[10.5px] text-ink3">line {selAction.line + 1}</span>
          </DropdownMenu.Item>
          <DropdownMenu.Separator className="my-1 h-px bg-line" />
        </>
      )}
      {line == null ? (
        <DropdownMenu.Item disabled className={cn(item, 'opacity-60')}>
          No line is on this screen
        </DropdownMenu.Item>
      ) : (
        (
          [
            ['Lift it', 'lift', part],
            ['Move it in 3D', 'move', { ...part, z: 80, for: 0.8 }],
            ['Focus on it', 'focus', part],
            ['Tap it', 'tap', part],
            ['Press it for real', 'tap', { ...part, press: true }],
          ] as [string, string, PartRef][]
        ).map(([n, k, v]) => (
          <DropdownMenu.Item key={n} className={item} onSelect={() => onAdd(k, v)}>
            {n} <span className="font-mono text-[10.5px] text-ink3">{hint}</span>
          </DropdownMenu.Item>
        ))
      )}
      <DropdownMenu.Separator className="my-1 h-px bg-line" />
      <DropdownMenu.Item
        className={item}
        onSelect={() =>
          navigator.clipboard?.writeText(JSON.stringify(part)).then(
            () => toast('Copied'),
            () => toast('Could not copy'),
          )
        }
      >
        Copy how a spec names it
      </DropdownMenu.Item>
    </>
  );
}

/** Asks the live preview for the parts again (after a change of screen while paused). */
export const refreshParts = () => live.askParts();
