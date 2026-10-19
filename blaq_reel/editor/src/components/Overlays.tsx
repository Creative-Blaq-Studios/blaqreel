import { DropdownMenu } from 'radix-ui';
import { useState } from 'react';
import { toast } from 'sonner';
import { live, useLive, type LiveMark, type LivePart } from '@/live/bridge';
import { cn } from '@/lib/cn';
import { KINDS } from '@/spec/kinds';
import { addMoveOnLine, MARK_NAMES, mediaIndex, moveMark, scaleMark } from '@/spec/marks';
import { keyOf, sameKey, setActionValue, type ActionKey } from '@/spec/ops';
import { partKey, partLabel, sceneAt, type PartRef } from '@/spec/parts';
import { clock, useClock } from '@/store/clock';
import { change, useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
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

/**
 * The screen's named parts where the live preview draws them (paused, with
 * Parts on): click one a move uses to edit that move; any other gives a
 * menu of moves to make on it.
 */
export function PartsLayer() {
  const on = usePreviewView((s) => s.parts && s.mode === 'live');
  const loaded = useLive((s) => s.loaded);
  const parts = useLive((s) => s.parts);
  const playing = useClock((s) => s.playing);
  const plan = usePlanNow();
  const spec = useEditor((s) => s.spec);
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  const [menu, setMenu] = useState<{ p: LivePart; x: number; y: number } | null>(null);
  if (!on || !loaded || playing || !plan || !spec) return null;

  const t = clock.now();
  const screen = sceneAt(plan, t + 0.01)?.screen ?? '';
  const onScreen = (k: number) => spec.lines?.[k]?.screen === screen;
  const lineHere = (() => {
    if (sel?.type === 'line' && onScreen(sel.i)) return sel.i;
    let at = -1;
    plan.lines.forEach((l, k) => {
      if (t >= l.s - 0.3) at = k;
    });
    if (at >= 0 && onScreen(at)) return at;
    const k = (spec.lines ?? []).findIndex((_, n) => onScreen(n));
    return k < 0 ? null : k;
  })();
  const keyOfPart = (p: LivePart): PartRef => partKey({ name: p.name, text: p.text, rect: [0, 0, 0, 0], pick: p.pick as string | Record<string, unknown> | undefined });
  const same = (a: PartRef | undefined, b: PartRef) => !!a && (a.type === b.type || a.type === b.name) && (a.text == null || a.text === b.text) && (a.nth ?? 0) === (b.nth ?? 0);
  const movesOn = (p: LivePart) => {
    const k = keyOfPart(p);
    return plan.actions.filter((a) => ['tap', 'focus', 'lift', 'type', 'move'].includes(a.kind) && plan.lines[a.line]?.screen === screen && same(a.part as PartRef | undefined, k));
  };
  const sorted = [...parts].sort((a, b) => b.stage[2] * b.stage[3] - a.stage[2] * a.stage[3]);
  const selAction = sel?.type === 'action' ? plan.actions.find((a) => sameKey(a, sel.key)) : null;
  const add = (kind: string, value: PartRef) => {
    if (lineHere == null) return;
    const here = plan.lines[lineHere]?.anchors.find((x) => t >= x.s - 0.1 && t <= x.e + 0.1)?.label;
    const res = useEditor.getState().edit((d) => addMoveOnLine(d, lineHere, kind, value, here));
    if (!res) return;
    if ('error' in res) return toast(res.error);
    select({ type: 'action', key: { line: lineHere, anchor: res.anchor, kind } });
    toast(`${KINDS[kind][0]} on “${res.anchor}”`);
  };

  return (
    <div className="absolute inset-0 z-[7]" data-testid="parts">
      {sorted.map((p, j) => {
        const used = movesOn(p);
        const r = p.stage;
        return (
          <button
            key={j}
            title={partLabel({ name: p.name, text: p.text, rect: [0, 0, 0, 0] })}
            aria-label={partLabel({ name: p.name, text: p.text, rect: [0, 0, 0, 0] })}
            onClick={(e) => {
              const waiting = usePreviewView.getState().pickKind;
              if (waiting && lineHere != null) {
                usePreviewView.setState({ pickKind: null });
                const k = keyOfPart(p);
                return add(waiting, waiting === 'move' ? { ...k, z: 80, for: 0.8 } : k);
              }
              if (used.length) {
                select({ type: 'action', key: keyOf(used[0]) });
                return toast(`${used.length > 1 ? `${used.length} moves use it: ` : ''}editing the ${used[0].kind} on line ${used[0].line + 1}`);
              }
              setMenu({ p, x: e.clientX, y: e.clientY });
            }}
            className={cn(
              'group absolute rounded-[3px] border border-[rgba(95,176,255,.9)] bg-[rgba(95,176,255,.06)] p-0 hover:z-[3] hover:bg-[rgba(95,176,255,.22)]',
              used.length && 'z-[2] border-[1.5px] border-accent bg-accent/12',
            )}
            style={{ left: `${r[0] * 100}%`, top: `${r[1] * 100}%`, width: `${r[2] * 100}%`, height: `${r[3] * 100}%` }}
          >
            <b className="pointer-events-none absolute bottom-full left-0 hidden rounded-t-[3px] bg-[rgba(28,72,130,.95)] px-1 font-mono text-[9px] whitespace-nowrap text-white group-hover:block">
              {used.length ? used.map((a) => `${a.kind} · line ${a.line + 1}`).join(' · ') : partLabel({ name: p.name, text: p.text, rect: [0, 0, 0, 0] })}
            </b>
          </button>
        );
      })}
      <DropdownMenu.Root open={!!menu} onOpenChange={(o) => !o && setMenu(null)}>
        <DropdownMenu.Trigger asChild>
          <span className="fixed size-px" style={{ left: menu?.x ?? 0, top: menu?.y ?? 0 }} />
        </DropdownMenu.Trigger>
        <DropdownMenu.Portal>
          <DropdownMenu.Content sideOffset={4} className="z-50 w-[260px] rounded-[12px] border border-line2 bg-[#1c1c20] p-1.5 shadow-[0_16px_40px_rgba(0,0,0,.5)]">
            {menu && <PartMenu part={keyOfPart(menu.p)} line={lineHere} selAction={selAction ? keyOf(selAction) : null} selPress={!!selAction?.press} onAdd={add} />}
          </DropdownMenu.Content>
        </DropdownMenu.Portal>
      </DropdownMenu.Root>
    </div>
  );
}

function PartMenu({ part, line, selAction, selPress, onAdd }: { part: PartRef; line: number | null; selAction: ActionKey | null; selPress: boolean; onAdd: (kind: string, v: PartRef) => void }) {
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
