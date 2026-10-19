import { useRef, useState } from 'react';
import { useBrand } from '@/api/queries';
import { cn } from '@/lib/cn';
import { colourAt, GROUND_PRESETS, gradientCss, groundGet, groundPresets, groundPut, setGround, sorted, type Gradient } from '@/spec/ground';
import { change, useEditor } from '@/store/editor';
import { ColourPicker } from '../ui/colour';
import { Choice, Field, Note, Options, SectionTitle, SwitchRow, TextInput } from '../ui/fields';
import { SliderRow } from '../ui/slider-row';

const ARROWS: [number, string][] = [
  [0, '↑'],
  [45, '↗'],
  [90, '→'],
  [135, '↘'],
  [180, '↓'],
  [225, '↙'],
  [270, '←'],
  [315, '↖'],
];

/**
 * The background behind every look: a gradient of as many colours as you
 * like. Click the bar to add a colour, drag one along to move it or down
 * off the bar to remove it, pick its colour and the direction.
 */
export function BackgroundField() {
  const spec = useEditor((s) => s.spec)!;
  const palette = useBrand().data?.palette;
  const g = groundGet(spec);
  const [at, setAt] = useState(0);
  const bar = useRef<HTMLDivElement>(null);
  const [drag, setDrag] = useState<{ i: number; p: number; gone: boolean } | null>(null);
  const sel = g && at < g.colors.length ? at : 0;
  const put = (x: Gradient | null, final = true) => change((d) => groundPut(d, x), final);
  // While a stop is dragged, the gradient as it would be.
  const shown: Gradient | null = g && drag ? (drag.gone ? { colors: g.colors.filter((_, k) => k !== drag.i), stops: g.stops.filter((_, k) => k !== drag.i), angle: g.angle } : { ...g, stops: g.stops.map((s, k) => (k === drag.i ? drag.p : s)) }) : g;

  const add = (e: React.MouseEvent) => {
    const r = bar.current!.getBoundingClientRect();
    const p = Math.max(0, Math.min(1, (e.clientX - r.left) / r.width));
    if (!g) {
      const pr = groundPresets(palette)[0];
      setAt(0);
      return put({ ...pr });
    }
    const c = colourAt(g, p);
    const next = { colors: [...g.colors, c], stops: [...g.stops, Math.round(p * 1000) / 1000], angle: g.angle };
    setAt(sorted(next).findIndex(([q, cc]) => q === next.stops[next.stops.length - 1] && cc === c));
    put(next);
  };

  const grab = (e: React.PointerEvent, i: number) => {
    if (!g) return;
    e.preventDefault();
    e.stopPropagation();
    setAt(i);
    const r = bar.current!.getBoundingClientRect();
    const y0 = e.clientY;
    let moved = false;
    let last = { i, p: g.stops[i], gone: false };
    const mv = (ev: PointerEvent) => {
      moved = true;
      last = { i, p: Math.round(Math.max(0, Math.min(1, (ev.clientX - r.left) / r.width)) * 1000) / 1000, gone: g.colors.length > 1 && ev.clientY - y0 > 36 };
      setDrag(last);
    };
    const up = () => {
      removeEventListener('pointermove', mv);
      removeEventListener('pointerup', up);
      setDrag(null);
      if (!moved) return;
      if (last.gone) {
        setAt(0);
        return put({ colors: g.colors.filter((_, k) => k !== i), stops: g.stops.filter((_, k) => k !== i), angle: g.angle });
      }
      const next = { ...g, stops: g.stops.map((s, k) => (k === i ? last.p : s)) };
      setAt(sorted(next).findIndex(([q, c]) => q === last.p && c === g.colors[i]));
      put(next);
    };
    addEventListener('pointermove', mv);
    addEventListener('pointerup', up);
  };

  const ordered = g ? sorted(g) : [];
  const selHex = g ? ordered[sel]?.[1] ?? g.colors[0] : '';
  const setColour = (c: string, final: boolean) => {
    if (!g) return;
    const o = sorted(g);
    o[sel] = [o[sel][0], c];
    put({ colors: o.map((x) => x[1]), stops: o.map((x) => x[0]), angle: g.angle }, final);
  };

  return (
    <>
      <SectionTitle>Background</SectionTitle>
      <Field label="Gradient" hint={g ? `${g.colors.length} colour${g.colors.length > 1 ? 's' : ''} · ${Math.round(g.angle)}°` : "the look's"}>
        <div className="grid grid-cols-[34px_minmax(0,1fr)] items-start gap-2.5">
          <div className={cn('h-[60px] w-[34px] rounded-[7px] shadow-[inset_0_0_0_1px_rgba(255,255,255,.18)]', !shown && 'bg-[repeating-conic-gradient(#3a3a42_0%_25%,#26262b_0%_50%)] bg-[length:10px_10px]')} style={shown ? { background: gradientCss(shown) } : undefined} />
          <div className="relative pb-[22px]">
            <div
              ref={bar}
              onClick={add}
              title="Click to add a colour here"
              data-testid="gradient-bar"
              className={cn('h-[30px] cursor-copy rounded-[8px] shadow-[inset_0_0_0_1px_rgba(255,255,255,.18)]', !shown && 'bg-[repeating-conic-gradient(#3a3a42_0%_25%,#26262b_0%_50%)] bg-[length:10px_10px]')}
              style={shown ? { background: gradientCss(shown, 90) } : undefined}
            />
            {g &&
              ordered.map(([p, c], k) => {
                const i = g.colors.findIndex((cc, n) => cc === c && g.stops[n] === p);
                const d = drag?.i === i ? drag : null;
                return (
                  <button
                    key={k}
                    aria-label={`Colour ${k + 1}: ${c}, drag to move it`}
                    onPointerDown={(e) => grab(e, i)}
                    onClick={() => setAt(k)}
                    className={cn(
                      'absolute top-6 h-5 w-4 -translate-x-1/2 cursor-ew-resize touch-none rounded-[4px_4px_6px_6px] shadow-[0_0_0_2px_var(--color-panel),0_0_0_3px_rgba(255,255,255,.5)]',
                      k === sel && 'shadow-[0_0_0_2px_var(--color-panel),0_0_0_4px_var(--color-accent)]',
                      d?.gone && 'translate-y-2 opacity-35',
                    )}
                    style={{ left: `${(d ? d.p : p) * 100}%`, background: c }}
                  />
                );
              })}
          </div>
        </div>
        <Note>{g ? 'Click the bar to add a colour; drag one along to move it, or down off the bar to remove it.' : 'Start from one of these, or click the bar.'}</Note>
        <div className="flex flex-wrap items-center gap-1.5">
          {groundPresets(palette).map((pr, k) => (
            <button
              key={k}
              onClick={() => (setAt(0), put({ ...pr }))}
              aria-label={`Gradient ${k + 1}`}
              title="Use this gradient"
              className="h-6 w-[34px] rounded-[6px] shadow-[inset_0_0_0_1px_rgba(255,255,255,.2)] hover:shadow-[0_0_0_2px_var(--color-accent)]"
              style={{ background: gradientCss(pr) }}
            />
          ))}
          {g && (
            <button onClick={() => put(null)} className="rounded-[7px] bg-panel2 px-2 py-1 text-[11px] text-ink2 hover:text-ink" title="Back to the look's own background">
              Look's
            </button>
          )}
        </div>
      </Field>
      {g && (
        <>
          <Field label="This colour" hint={`${selHex} · at ${Math.round((ordered[sel]?.[0] ?? 0) * 100)}%`}>
            <ColourPicker value={selHex} onChange={setColour} />
            {g.colors.length > 1 && (
              <button
                onClick={() => {
                  const o = sorted(g).filter((_, k) => k !== sel);
                  setAt(0);
                  put({ colors: o.map((x) => x[1]), stops: o.map((x) => x[0]), angle: g.angle });
                }}
                className="justify-self-start rounded-[7px] bg-panel2 px-2 py-1 text-[11px] text-ink2 hover:text-ink"
              >
                Remove this colour
              </button>
            )}
          </Field>
          <Field label="Direction" hint={`${Math.round(g.angle)}°`}>
            <div className="flex flex-wrap gap-1.5">
              {ARROWS.map(([a, t]) => (
                <button
                  key={a}
                  aria-label={`${a} degrees`}
                  onClick={() => put({ ...g, angle: a })}
                  className={cn('size-7 rounded-[7px] border border-transparent bg-panel2 text-sm text-ink2 hover:text-ink', Math.round(g.angle) === a && 'border-accent text-ink')}
                >
                  {t}
                </button>
              ))}
            </div>
            <SliderRow label="Angle" value={Math.round(g.angle)} min={0} max={359} step={1} unit="°" onChange={(x, final) => put({ ...g, angle: x }, final)} />
          </Field>
        </>
      )}
      <Note>Behind every look in the reel, drawn as it is here; the words turn to read on it.</Note>
    </>
  );
}

type Ground = { preset?: string; pattern?: string; mood?: string; speed?: number; grain?: boolean; seed?: number };

/** The reel's moving ground, in the app's own colours: a pattern and a mood, no hexes. */
export function GroundFields() {
  const spec = useEditor((s) => s.spec)!;
  const g = (spec.ground && typeof spec.ground === 'object' ? spec.ground : {}) as Ground;
  const pre = g.preset ?? g.pattern ?? '';
  const set = (fn: (o: Record<string, unknown>) => void, final = true) => change((d) => setGround(d, fn), final);
  return (
    <>
      <SectionTitle>Ground · moving, in the app's colours</SectionTitle>
      <Field label="Pattern">
        <Choice
          label="Ground pattern"
          value={pre}
          options={[['', "The look's own"], ...GROUND_PRESETS.map((x): [string, string] => [x, x[0].toUpperCase() + x.slice(1)])]}
          onChange={(x) =>
            set((o) => {
              delete o.pattern;
              if (x) {
                o.preset = x;
                o.mood ??= 'match';
              } else delete o.preset;
            })
          }
        />
        <Note>It dresses the reel's own look; a look with its own scenery keeps it.</Note>
      </Field>
      {pre && (
        <>
          <Field label="Mood">
            <Options
              label="Mood"
              value={g.mood ?? 'match'}
              options={[
                ['match', 'Match'],
                ['lifted', 'Lifted'],
                ['deep', 'Deep'],
                ['bold', 'Bold'],
              ]}
              onChange={(x) => set((o) => void (o.mood = x))}
            />
          </Field>
          <Field>
            <SliderRow label="Speed" value={g.speed ?? null} rest={1} min={0.25} max={3} step={0.05} unit="×" unset="1×" onChange={(x, final) => set((o) => void (o.speed = x), final)} />
          </Field>
          <Field>
            <SwitchRow checked={!!g.grain} onChange={(v) => set((o) => (v ? (o.grain = true) : delete o.grain))}>
              Film grain
            </SwitchRow>
          </Field>
          <Field label="Variation">
            <TextInput label="Variation" mono value={String(g.seed ?? 7)} onCommit={(x) => set((o) => void (o.seed = Math.max(0, Math.round(+x || 0))))} />
          </Field>
        </>
      )}
    </>
  );
}
