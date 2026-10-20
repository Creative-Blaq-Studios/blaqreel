import { ArrowDown, ArrowUp, ChevronRight, X } from 'lucide-react';
import { useState } from 'react';
import { useCatalogue } from '@/api/queries';
import type { Spec } from '@/api/types';
import { cn } from '@/lib/cn';
import { anchorsOf } from '@/spec/ops';
import { screenOf } from '@/spec/parts';
import { clearPartMoves, moveOf, PRESETS, presetMoves, reorder, setPartMove, STAGGER, type Preset, type StageWord } from '@/spec/stage';
import { clock } from '@/store/clock';
import { change, useEditor, type StagePart } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { Button } from '../ui/button';
import { Choice, Field, Note } from '../ui/fields';
import { SliderRow } from '../ui/slider-row';
import { Body, Head } from './common';

type Sel = { line: number; anchor: string; parts: StagePart[] };
type Obj = Record<string, unknown>;

const EASES: [string, string][] = [
  ['', 'Cinematic'],
  ['smooth', 'Smooth'],
  ['out', 'Out'],
  ['in', 'In'],
  ['arrive', 'Arrive'],
  ['drift', 'Drift'],
  ['pop', 'Pop'],
  ['linear', 'Linear'],
];

const num = (v: unknown) => (Array.isArray(v) ? (v[v.length - 1] as number) : typeof v === 'number' ? v : null);
const name = (p: StagePart) => (p.ref.text ? `“${String(p.ref.text).slice(0, 26)}”` : p.ref.type);

/** Plays the preview up to where the moves on [w] have landed, when it is before. */
export function seekToLanded(spec: Spec | null, w: StageWord, at: number | undefined) {
  if (!spec || at == null) return;
  const v = spec.lines?.[w.line]?.do?.[w.anchor]?.move;
  const items = (Array.isArray(v) ? v : v ? [v] : []) as Obj[];
  const end = Math.max(0, ...items.map((m) => (num(m.delay) ?? 0) + (num(m.for) ?? 1)));
  const t = at - 0.08 + end + 0.05;
  if (clock.now() < t) clock.seek(t);
}

/**
 * Parts picked on the preview, moved together by one word: arrange them
 * with a preset and a stagger, set each one's place, height, size, angle
 * and timing, and their order front to back.
 */
export function StageInspector({ sel }: { sel: Sel }) {
  const spec = useEditor((s) => s.spec);
  const select = useEditor((s) => s.select);
  const plan = usePlanNow();
  const { data: cat } = useCatalogue();
  const [preset, setPreset] = useState<Preset | null>(null);
  const [stagger, setStagger] = useState<number | null>(null);
  const [open, setOpen] = useState<number | null>(sel.parts.length === 1 ? 0 : null);
  if (!spec) return null;
  const w: StageWord = { line: sel.line, anchor: sel.anchor };
  const ln = spec.lines?.[sel.line];
  const at = plan?.lines[sel.line]?.anchors.find((a) => a.label === sel.anchor)?.s;
  const scr = screenOf(cat, String(ln?.screen ?? ''));
  const size: [number, number] = [scr?.width || 393, scr?.height || 852];
  const moves = sel.parts.map((p) => moveOf(spec, w, p.ref)?.value ?? null);
  const zs = moves.map((m) => num(m?.z) ?? 0);
  const front = sel.parts.map((_, k) => k).sort((a, b) => zs[b] - zs[a] || b - a);
  const all = (patch: Obj, final: boolean) => change((d) => sel.parts.forEach((p) => setPartMove(d, w, p.ref, patch)), final);
  const arrange = (p: Preset, gap = stagger ?? STAGGER[p]) => {
    setPreset(p);
    const ms = presetMoves(p, sel.parts.map((x) => x.rect), size, gap);
    change((d) => sel.parts.forEach((x, k) => setPartMove(d, w, x.ref, ms[k])));
    seekToLanded(useEditor.getState().spec, w, at);
  };
  const shared = (key: string) => {
    const vs = moves.map((m) => m?.[key]);
    return vs.every((v) => v === vs[0]) ? vs[0] : undefined;
  };

  return (
    <>
      <Head colour="var(--color-track-act)" title={sel.parts.length === 1 ? name(sel.parts[0]) : `${sel.parts.length} parts`} sub={`on “${sel.anchor}” · line ${sel.line + 1}`} />
      <Body>
        <Note>Drag a part on the preview to place it, its corner to size it. Shift-click adds a part; each moves from the word below with its own timing.</Note>
        <Field label="Moved by the word">
          <Choice
            label="Moved by the word"
            value={sel.anchor}
            options={anchorsOf(String(ln?.say ?? '')).map((x) => [x, x])}
            onChange={(anchor) => select({ type: 'stage', line: sel.line, anchor, parts: sel.parts })}
          />
        </Field>

        <Field label="Arrange" hint={preset ? PRESETS.find((p) => p[0] === preset)?.[1] : sel.parts.length > 1 ? 'in the order picked' : undefined}>
          <div className="grid grid-cols-3 gap-1.5" data-testid="stage-presets">
            {PRESETS.map(([id, n, blurb]) => (
              <Button key={id} variant="chip" size="sm" title={blurb} className={cn('justify-center', preset === id && 'bg-accent/16 text-accent2')} onClick={() => arrange(id)}>
                {n}
              </Button>
            ))}
          </div>
          {sel.parts.length > 1 && (
            <SliderRow
              label="Stagger"
              value={stagger}
              rest={preset ? STAGGER[preset] : 0.25}
              unset={`${(preset ? STAGGER[preset] : 0.25).toFixed(2)} s`}
              min={0}
              max={1.5}
              step={0.05}
              unit=" s"
              onChange={(x, final) => {
                setStagger(x);
                if (preset) {
                  const ms = presetMoves(preset, sel.parts.map((p) => p.rect), size, x);
                  change((d) => sel.parts.forEach((p, k) => setPartMove(d, w, p.ref, { delay: ms[k].delay })), final);
                } else change((d) => sel.parts.forEach((p, k) => setPartMove(d, w, p.ref, { delay: k ? +(x * k).toFixed(2) : null })), final);
              }}
            />
          )}
        </Field>

        <Field label={sel.parts.length > 1 ? 'Together' : 'Timing'}>
          <SliderRow label="Takes" value={num(shared('for')) ?? null} rest={0.8} unset="mixed" min={0.1} max={4} step={0.05} unit=" s" onChange={(x, f) => all({ for: x }, f)} />
          {sel.parts.length > 1 ? null : (
            <SliderRow label="Delay" value={num(shared('delay'))} rest={0} unset="on the word" min={0} max={4} step={0.05} unit=" s" onChange={(x, f) => all({ delay: x || null }, f)} />
          )}
          <SliderRow label="Holds" value={num(shared('hold'))} rest={1} unset="to the line’s end" min={0} max={8} step={0.1} unit=" s" onChange={(x, f) => all({ hold: x }, f)} />
          <Choice label="Ease" value={String(shared('ease') ?? '')} options={EASES} onChange={(x) => all({ ease: x || null }, true)} />
        </Field>

        <Field label="Parts" hint="front first">
          <div className="grid gap-1.5" data-testid="stage-parts">
            {front.map((k) => (
              <PartRow
                key={k}
                p={sel.parts[k]}
                m={moves[k]}
                open={open === k}
                onOpen={() => setOpen(open === k ? null : k)}
                onDepth={(dir) => {
                  const nz = reorder(zs, k, dir);
                  if (nz) change((d) => sel.parts.forEach((p, j) => nz[j] !== zs[j] && setPartMove(d, w, p.ref, { z: nz[j] })));
                }}
                onDrop={() => select(sel.parts.length > 1 ? { ...sel, type: 'stage', parts: sel.parts.filter((_, j) => j !== k) } : null)}
                onEdit={(patch, final) => change((d) => void setPartMove(d, w, sel.parts[k].ref, patch), final)}
                onMove={() => {
                  const key = moveOf(spec, w, sel.parts[k].ref)?.key;
                  if (key) select({ type: 'action', key });
                }}
              />
            ))}
          </div>
        </Field>
        <Button
          variant="ghost"
          size="sm"
          className="mt-3 text-bad"
          disabled={moves.every((m) => !m)}
          onClick={() => {
            change((d) => clearPartMoves(d, w, sel.parts.map((p) => p.ref)));
            setPreset(null);
          }}
        >
          Take {sel.parts.length > 1 ? 'their' : 'its'} moves off this word
        </Button>
      </Body>
    </>
  );
}

function PartRow({
  p,
  m,
  open,
  onOpen,
  onDepth,
  onDrop,
  onEdit,
  onMove,
}: {
  p: StagePart;
  m: Obj | null;
  open: boolean;
  onOpen: () => void;
  onDepth: (dir: 1 | -1) => void;
  onDrop: () => void;
  onEdit: (patch: Obj, final: boolean) => void;
  onMove: () => void;
}) {
  const row = (label: string, key: string, rest: number, min: number, max: number, step: number, unit: string, unset: string) => (
    <SliderRow label={label} value={num(m?.[key])} rest={rest} unset={unset} min={min} max={max} step={step} unit={unit} onChange={(x, f) => onEdit({ [key]: x }, f)} />
  );
  return (
    <div className="grid gap-1 rounded-[9px] bg-panel2 px-2 py-1.5" data-testid="stage-part">
      <div className="flex min-w-0 items-center gap-1">
        <button className="flex min-w-0 flex-1 items-center gap-1 text-left text-[12.5px] font-semibold" onClick={onOpen} aria-expanded={open}>
          <ChevronRight className={cn('size-3.5 flex-none text-ink3 transition-transform', open && 'rotate-90')} />
          <span className="truncate">{name(p)}</span>
        </button>
        <small className="font-mono text-[10.5px] whitespace-nowrap text-ink3">{m ? `z ${num(m.z) ?? 0} · ${(num(m.delay) ?? 0).toFixed(2)} s` : 'still'}</small>
        <IconBtn label="Nearer" onClick={() => onDepth(1)}>
          <ArrowUp className="size-3" />
        </IconBtn>
        <IconBtn label="Further" onClick={() => onDepth(-1)}>
          <ArrowDown className="size-3" />
        </IconBtn>
        <IconBtn label="Leave it out" onClick={onDrop}>
          <X className="size-3" />
        </IconBtn>
      </div>
      {open && (
        <div className="grid gap-0.5 pt-1">
          {row('Across', 'x', 0, -400, 400, 1, ' pt', '0 · in place')}
          {row('Down', 'y', 0, -800, 800, 1, ' pt', '0 · in place')}
          {row('Height', 'z', 0, -200, 600, 1, ' pt', '0 · on the glass')}
          {row('Size', 'scale', 1, 0.2, 3, 0.01, '×', '1×')}
          {row('Turn', 'turn', 0, -60, 60, 1, '°', '0°')}
          {row('Tilt', 'tilt', 0, -60, 60, 1, '°', '0°')}
          {row('Roll', 'roll', 0, -45, 45, 1, '°', '0°')}
          {row('Opacity', 'opacity', 1, 0, 1, 0.05, '', '1')}
          {row('Delay', 'delay', 0, 0, 4, 0.05, ' s', 'on the word')}
          {row('Takes', 'for', 0.8, 0.1, 4, 0.05, ' s', '0.8 s')}
          <button className="justify-self-start py-1 text-xs text-accent2 hover:underline" onClick={onMove} disabled={!m}>
            Every setting of this move →
          </button>
        </div>
      )}
    </div>
  );
}

function IconBtn({ label, onClick, children }: { label: string; onClick: () => void; children: React.ReactNode }) {
  return (
    <button aria-label={label} title={label} onClick={onClick} className="grid size-6 flex-none place-items-center rounded-[6px] text-ink3 hover:bg-panel3 hover:text-ink">
      {children}
    </button>
  );
}
