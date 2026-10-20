import { DropdownMenu } from 'radix-ui';
import { useEffect, useRef, useState } from 'react';
import { toast } from 'sonner';
import type { Spec } from '@/api/types';
import { useLive, type LivePart } from '@/live/bridge';
import { cn } from '@/lib/cn';
import { KINDS } from '@/spec/kinds';
import { addMoveOnLine } from '@/spec/marks';
import { anchorsOf, keyOf, sameKey } from '@/spec/ops';
import { partKey, partLabel, sceneAt, type PartRef } from '@/spec/parts';
import { landed, moveOf, onPart, setPartMove, type StageWord } from '@/spec/stage';
import { clock, useClock } from '@/store/clock';
import { change, useEditor, type StagePart } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { usePreviewView } from '@/store/view';
import { seekToLanded } from './inspector/StageInspector';
import { PartMenu } from './Overlays';

type Rect = [number, number, number, number];

const num = (v: unknown, rest: number) => {
  const x = Array.isArray(v) ? v[v.length - 1] : v;
  return typeof x === 'number' ? x : rest;
};
const r1 = (v: number) => Math.round(v * 10) / 10;
const refOf = (p: LivePart): PartRef => partKey({ name: p.name, text: p.text, rect: [0, 0, 0, 0], pick: p.pick as string | Record<string, unknown> | undefined });
const sameRef = (a: PartRef, b: PartRef) => a.type === b.type && (a.text ?? null) === (b.text ?? null) && (a.nth ?? 0) === (b.nth ?? 0);
const label = (p: LivePart) => partLabel({ name: p.name, text: p.text, rect: [0, 0, 0, 0] });

/** The line's anchor [anchor], bracketing the whole line when it has none. */
function ensureAnchor(d: Spec, w: StageWord) {
  const ln = d.lines?.[w.line];
  if (ln && !anchorsOf(String(ln.say ?? '')).length) ln.say = `[${String(ln.say ?? '').trim()}]`;
}

/**
 * The screen's parts where the live preview draws them (paused, with Parts
 * on), as a stage. Click a part to pick it, Shift-click to add more; drag
 * a picked part to place where its move lands, drag its corner to size it,
 * nudge with the arrow keys. Each is a `move` on one word of the line,
 * shown where it lands as a dashed box. Right-click for the other moves.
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
  const box = useRef<HTMLDivElement>(null);
  const [menu, setMenu] = useState<{ p: LivePart; x: number; y: number } | null>(null);
  const [drag, setDrag] = useState(false);
  const stage = sel?.type === 'stage' ? sel : null;

  // The arrow keys nudge the picked parts a point (Shift: ten).
  useEffect(() => {
    if (!stage || !on) return;
    const key = (e: KeyboardEvent) => {
      const t = e.target as HTMLElement | null;
      if (t?.closest('input, textarea, select, [contenteditable=true], [role=slider]')) return;
      const d = { ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1] }[e.key];
      if (!d) return;
      e.preventDefault();
      const step = e.shiftKey ? 10 : 1;
      const w = { line: stage.line, anchor: stage.anchor };
      change((s) =>
        stage.parts.forEach((p) => {
          const m = moveOf(s, w, p.ref)?.value;
          setPartMove(s, w, p.ref, { x: r1(num(m?.x, 0) + d[0] * step) || null, y: r1(num(m?.y, 0) + d[1] * step) || null });
        }),
      );
    };
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, [stage, on]);

  if (!on || !loaded || playing || !plan || !spec) return null;

  const t = clock.now();
  const screen = sceneAt(plan, t + 0.01)?.screen ?? '';
  const onScreen = (k: number) => spec.lines?.[k]?.screen === screen;
  const lineHere = (() => {
    if (stage && onScreen(stage.line)) return stage.line;
    if (sel?.type === 'line' && onScreen(sel.i)) return sel.i;
    if (sel?.type === 'action' && onScreen(sel.key.line)) return sel.key.line;
    let at = -1;
    plan.lines.forEach((l, k) => {
      if (t >= l.s - 0.3) at = k;
    });
    if (at >= 0 && onScreen(at)) return at;
    const k = (spec.lines ?? []).findIndex((_, n) => onScreen(n));
    return k < 0 ? null : k;
  })();
  // The word the stage edits: the one picked, the selected move's, the one at the playhead, or the line's first.
  const word: StageWord | null = (() => {
    if (lineHere == null) return null;
    if (stage && stage.line === lineHere) return { line: stage.line, anchor: stage.anchor };
    if (sel?.type === 'action' && sel.key.line === lineHere) return { line: lineHere, anchor: sel.key.anchor };
    const pl = plan.lines[lineHere];
    const an = anchorsOf(String(spec.lines?.[lineHere]?.say ?? ''));
    const here = pl?.anchors.find((x) => t >= x.s - 0.1 && t <= x.e + 0.1)?.label;
    const anchor = here ?? an[0] ?? String(spec.lines?.[lineHere]?.say ?? '').trim();
    return anchor ? { line: lineHere, anchor } : null;
  })();
  const wordAt = word ? plan.lines[word.line]?.anchors.find((a) => a.label === word.anchor)?.s : undefined;

  const movesOn = (p: LivePart) => {
    const k = refOf(p);
    return plan.actions.filter((a) => ['tap', 'focus', 'lift', 'type', 'move'].includes(a.kind) && plan.lines[a.line]?.screen === screen && onPart(a.part ?? {}, k));
  };
  const picked = (p: LivePart) => !!stage?.parts.some((x) => sameRef(x.ref, refOf(p)));
  const asStage = (p: LivePart): StagePart => ({ ref: refOf(p), rect: (p.rect as Rect | undefined) ?? [0, 0, 1, 1] });
  const moveFor = (p: LivePart) => (word ? (moveOf(spec, word, refOf(p))?.value ?? null) : null);
  const sorted = [...parts].sort((a, b) => b.stage[2] * b.stage[3] - a.stage[2] * a.stage[3]);
  const selAction = sel?.type === 'action' ? plan.actions.find((a) => sameKey(a, sel.key)) : null;

  const add = (kind: string, value: PartRef) => {
    if (lineHere == null) return;
    const here = plan.lines[lineHere]?.anchors.find((x) => t >= x.s - 0.1 && t <= x.e + 0.1)?.label;
    const res = useEditor.getState().edit((d) => addMoveOnLine(d, lineHere, kind, value, here));
    if (!res) return;
    if ('error' in res) return toast(res.error);
    select({ type: 'action', key: res.key });
    toast(`${KINDS[kind][0]} on “${res.anchor}”`);
  };

  /** Picks [p]: alone, or added to (or taken from) the picked ones with Shift. */
  const pick = (p: LivePart, shift: boolean): StagePart[] | null => {
    if (!word) {
      toast('No line is on this screen');
      return null;
    }
    const me = asStage(p);
    const same = stage && stage.line === word.line && stage.anchor === word.anchor;
    let next: StagePart[];
    if (shift && same) next = picked(p) ? stage.parts.filter((x) => !sameRef(x.ref, me.ref)) : [...stage.parts, me];
    else if (picked(p) && same) next = stage.parts;
    else next = [me];
    select(next.length ? { type: 'stage', ...word, parts: next } : null);
    return next;
  };

  /**
   * Drags the picked parts ([mode] move) or sizes them by a corner ([mode]
   * scale): the edit shows as it goes and is one undo step on release; a
   * press with no drag only picks.
   */
  const begin = (e: React.PointerEvent, p: LivePart, mode: 'move' | 'scale') => {
    if (e.button !== 0) return;
    e.preventDefault();
    e.stopPropagation();
    const waiting = usePreviewView.getState().pickKind;
    if (waiting && lineHere != null) {
      usePreviewView.setState({ pickKind: null });
      const k = refOf(p);
      return add(waiting, waiting === 'move' ? { ...k, z: 80, for: 0.8 } : k);
    }
    const already = picked(p);
    const group = mode === 'scale' || (already && !e.shiftKey) ? (stage?.parts ?? [asStage(p)]) : pick(p, e.shiftKey);
    if (!group || !word || (e.shiftKey && mode === 'move')) return;
    const frame = box.current?.getBoundingClientRect();
    if (!frame) return;
    // Each part's points per pixel, and where its move starts from.
    const live = group.map((g) => parts.find((x) => sameRef(refOf(x), g.ref)));
    const from = group.map((g) => moveOf(spec, word, g.ref)?.value ?? null);
    const per = live.map((l, k) => (l ? [group[k].rect[2] / (l.stage[2] * frame.width), group[k].rect[3] / (l.stage[3] * frame.height)] : [1, 1]));
    const mine = live.findIndex((l) => l === p);
    const w0 = (mine >= 0 ? landed(p.stage, group[mine].rect, from[mine])[2] : p.stage[2]) * frame.width;
    const x0 = e.clientX;
    const y0 = e.clientY;
    const el = e.currentTarget as HTMLElement;
    el.setPointerCapture(e.pointerId);
    let moved = false;
    const at = (ev: PointerEvent) => {
      const dx = ev.clientX - x0;
      const dy = ev.clientY - y0;
      return (s: Spec) =>
        group.forEach((g, k) => {
          const m = from[k];
          if (mode === 'move') setPartMove(s, word, g.ref, { x: r1(num(m?.x, 0) + dx * per[k][0]) || null, y: r1(num(m?.y, 0) + dy * per[k][1]) || null });
          else setPartMove(s, word, g.ref, { scale: Math.max(0.2, Math.round(num(m?.scale, 1) * ((w0 + dx) / w0) * 100) / 100) });
        });
    };
    const onMove = (ev: PointerEvent) => {
      if (!moved && Math.hypot(ev.clientX - x0, ev.clientY - y0) < 3) return;
      if (!moved) {
        moved = true;
        setDrag(true);
        seekToLanded(spec, word, wordAt);
      }
      change((s) => {
        ensureAnchor(s, word);
        at(ev)(s);
      }, false);
    };
    const onUp = (ev: PointerEvent) => {
      el.removeEventListener('pointermove', onMove);
      el.removeEventListener('pointerup', onUp);
      el.removeEventListener('pointercancel', onUp);
      setDrag(false);
      if (!moved) return;
      change((s) => {
        ensureAnchor(s, word);
        at(ev)(s);
      }, true);
      seekToLanded(useEditor.getState().spec, word, wordAt);
    };
    el.addEventListener('pointermove', onMove);
    el.addEventListener('pointerup', onUp);
    el.addEventListener('pointercancel', onUp);
  };

  return (
    <div ref={box} className={cn('absolute inset-0 z-[7]', drag && 'cursor-grabbing')} data-testid="parts">
      {sorted.map((p, j) => {
        const used = movesOn(p);
        const r = p.stage;
        const on = picked(p);
        return (
          <button
            key={j}
            title={label(p)}
            aria-label={label(p)}
            aria-pressed={on}
            data-testid="part"
            onPointerDown={(e) => begin(e, p, 'move')}
            onContextMenu={(e) => {
              e.preventDefault();
              setMenu({ p, x: e.clientX, y: e.clientY });
            }}
            className={cn(
              'group absolute rounded-[3px] border border-[rgba(95,176,255,.9)] bg-[rgba(95,176,255,.06)] p-0 hover:z-[3] hover:bg-[rgba(95,176,255,.22)]',
              used.length && 'z-[2] border-[1.5px] border-[rgba(95,176,255,1)]',
              on && 'z-[4] border-2 border-accent bg-accent/10',
            )}
            style={{ left: `${r[0] * 100}%`, top: `${r[1] * 100}%`, width: `${r[2] * 100}%`, height: `${r[3] * 100}%` }}
          >
            <b className={cn('pointer-events-none absolute bottom-full left-0 hidden rounded-t-[3px] bg-[rgba(28,72,130,.95)] px-1 font-mono text-[9px] whitespace-nowrap text-white group-hover:block', on && 'bg-accent text-app')}>
              {label(p)}
              {used.length ? ` · ${used.map((a) => `${a.kind} line ${a.line + 1}`).join(', ')}` : ''}
            </b>
          </button>
        );
      })}
      {stage &&
        parts.filter(picked).map((p, j) => {
          const g = stage.parts.find((x) => sameRef(x.ref, refOf(p)))!;
          const m = moveFor(p);
          const L = landed(p.stage, g.rect, m);
          const shifted = !!m && (num(m.x, 0) !== 0 || num(m.y, 0) !== 0 || num(m.scale, 1) !== 1);
          return (
            <div
              key={`l${j}`}
              data-testid="part-landed"
              onPointerDown={(e) => begin(e, p, 'move')}
              title={`${label(p)}: where it lands. Drag to place it`}
              className={cn('absolute z-[5] cursor-grab rounded-[3px] border-2 border-dashed border-accent', shifted ? 'bg-accent/8' : 'border-transparent bg-transparent')}
              style={{ left: `${L[0] * 100}%`, top: `${L[1] * 100}%`, width: `${L[2] * 100}%`, height: `${L[3] * 100}%` }}
            >
              <span
                data-testid="part-scale"
                onPointerDown={(e) => begin(e, p, 'scale')}
                title="Drag to size it"
                className="absolute -right-[5px] -bottom-[5px] size-2.5 cursor-nwse-resize rounded-[2px] border border-app bg-accent"
              />
            </div>
          );
        })}
      <DropdownMenu.Root open={!!menu} onOpenChange={(o) => !o && setMenu(null)}>
        <DropdownMenu.Trigger asChild>
          <span className="fixed size-px" style={{ left: menu?.x ?? 0, top: menu?.y ?? 0 }} />
        </DropdownMenu.Trigger>
        <DropdownMenu.Portal>
          <DropdownMenu.Content sideOffset={4} className="z-50 w-[260px] rounded-[12px] border border-line2 bg-[#1c1c20] p-1.5 shadow-[0_16px_40px_rgba(0,0,0,.5)]">
            {menu && (
              <>
                {movesOn(menu.p).map((a, k) => (
                  <DropdownMenu.Item
                    key={k}
                    className="flex cursor-pointer justify-between gap-2 rounded-[7px] px-2.5 py-1.5 text-[12.5px] outline-none data-[highlighted]:bg-panel3"
                    onSelect={() => select({ type: 'action', key: keyOf(a) })}
                  >
                    Edit its {a.kind} <span className="font-mono text-[10.5px] text-ink3">line {a.line + 1}</span>
                  </DropdownMenu.Item>
                ))}
                {movesOn(menu.p).length > 0 && <DropdownMenu.Separator className="my-1 h-px bg-line" />}
                <PartMenu part={refOf(menu.p)} line={lineHere} selAction={selAction ? keyOf(selAction) : null} selPress={!!selAction?.press} onAdd={add} />
              </>
            )}
          </DropdownMenu.Content>
        </DropdownMenu.Portal>
      </DropdownMenu.Root>
    </div>
  );
}
