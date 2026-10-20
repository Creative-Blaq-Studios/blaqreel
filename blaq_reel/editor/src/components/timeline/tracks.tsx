import { useState, type ReactNode } from 'react';
import { toast } from 'sonner';
import { useBeats, useLooks, usePeaks } from '@/api/queries';
import type { PlanAction } from '@/api/types';
import { cn } from '@/lib/cn';
import { isMotion, KINDS } from '@/spec/kinds';
import { keyOf, moveAction, sameKey, sceneEnder, setLine, setMotion, setSceneEnd, type ActionKey } from '@/spec/ops';
import { clock } from '@/store/clock';
import { change, useEditor, type Selection } from '@/store/editor';
import { onPart } from '@/spec/stage';
import { useTL } from './context';
import { startDrag } from './drag';
import { nearestAnchor, packRows, spanOf, TRIM, type MotionRow } from './model';
import { TransitionChip } from './TransitionPicker';
import { ActionMenu, LineMenu, LookMenu, SceneMenu } from './menus';
import { mediaName, mediaThumb, setMediaSpan, specMedia } from '@/spec/media';

const r2 = (v: number) => Math.round(v * 100) / 100;
const clamp = (x: number, a: number, b: number) => Math.max(a, Math.min(b, x));

/** Whether [k] is the action selected. */
function useIsSelected(k: ActionKey) {
  return useEditor((s) => s.selection?.type === 'action' && sameKey(s.selection.key, k));
}

/* ---------- Look ---------- */

export function LookLane() {
  const { plan, px } = useTL();
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  const looks = useLooks().data?.looks ?? [];
  const name = (id: string) => looks.find((l) => l.id === id)?.name ?? id;
  return (
    <>
      {plan.looks.map((m, i) => (
        <LookMenu key={i} i={i}>
        <div
          data-hit
          onClick={() => {
            select({ type: 'look', i });
            clock.seek(m.s + 0.02);
          }}
          title={`${name(m.look)} · ${m.part}${m.borrow ? ` · borrows ${Object.entries(m.borrow).map(([k, v]) => `${k} from ${name(v)}`).join(', ')}` : ''}`}
          className={cn(
            'absolute inset-y-1 cursor-pointer truncate rounded-[6px] border border-track-look/35 bg-track-look/10 px-1.5 text-[10.5px] leading-[16px] text-ink2 hover:border-track-look/70',
            sel?.type === 'look' && sel.i === i && 'border-accent hover:border-accent',
          )}
          data-testid={`tl-look-${i}`}
          style={{ left: m.s * px + 1, width: Math.max(4, (m.e - m.s) * px - 2) }}
        >
          <b className="font-semibold text-ink">{name(m.look)}</b> <span className="font-mono text-[9.5px] text-ink3">{m.part}</span>
        </div>
        </LookMenu>
      ))}
    </>
  );
}

/* ---------- Scenes ---------- */

/** The scenes; drag a right edge to hold a screen longer, click a chip for its way in. */
export function SceneLane() {
  const { plan, spec, px, tip } = useTL();
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  // A drag under way: scene [i]'s end moves by [dv] seconds, and everything after it.
  const [trim, setTrim] = useState<{ i: number; dv: number } | null>(null);
  const shift = (i: number) => (trim && i > trim.i ? trim.dv : 0);

  const grab = (e: React.PointerEvent, i: number) => {
    const sc = plan.scenes[i];
    const how = sceneEnder(spec, plan, i);
    if (!how) {
      e.stopPropagation();
      return toast('This scene ends with the reel: its length follows the lines');
    }
    const len = sc.e - sc.s;
    let v = how.now;
    startDrag(e, {
      move: (dx, ev) => {
        v = Math.round(clamp(how.now + dx / px, 0, how.kind === 'end' ? 20 : 8) * 10) / 10;
        setTrim({ i, dv: v - how.now });
        tip(ev, `${sc.label}: ${(len + v - how.now).toFixed(1)} s on screen`);
        clock.seek(Math.max(0, sc.e + v - how.now - 0.05));
      },
      end: (moved) => {
        tip(null);
        setTrim(null);
        if (!moved || Math.abs(v - how.now) < 0.05) return;
        change((d) => setSceneEnd(d, how, v));
        toast(`${sc.label}: ${(len + v - how.now).toFixed(1)} s on screen`);
      },
    });
  };

  return (
    <>
      {plan.scenes.map((sc, i) => {
        const on = sel?.type === 'scene' && sel.i === i;
        const w = (sc.e - sc.s + (trim?.i === i ? trim.dv : 0)) * px;
        return (
          <SceneMenu key={i} i={i}>
          <div
            data-hit
            data-testid={`tl-scene-${i}`}
            onClick={() => {
              select({ type: 'scene', i });
              clock.seek(sc.s + 0.02);
            }}
            className={cn(
              'absolute inset-y-[6px] cursor-pointer overflow-hidden rounded-[8px] border border-track-scene/55 bg-track-scene/20 px-2 py-1 text-xs hover:border-track-scene',
              sc.screen === 'end' && 'border-track-scene/40 bg-track-scene/12',
              on && 'border-accent shadow-[0_0_0_1px_var(--color-accent)] hover:border-accent',
            )}
            style={{ left: (sc.s + shift(i)) * px + 1, width: Math.max(6, w - 2) }}
          >
            <b className="block truncate font-semibold">{sc.label}</b>
            <span className="font-mono text-[10px] text-ink3">{(sc.e - sc.s + (trim?.i === i ? trim.dv : 0)).toFixed(1)} s</span>
            <span
              role="separator"
              aria-label={`Hold ${sc.label} longer`}
              title="Drag to hold this screen longer"
              onPointerDown={(e) => grab(e, i)}
              onClick={(e) => e.stopPropagation()}
              className={cn(
                'absolute inset-y-0 right-0 w-2.5 cursor-ew-resize bg-[linear-gradient(90deg,transparent_4px,rgba(255,255,255,.3)_4px_6px,transparent_6px)] hover:bg-[linear-gradient(90deg,transparent_3px,var(--color-accent)_3px_7px,transparent_7px)]',
                trim?.i === i && 'bg-[linear-gradient(90deg,transparent_3px,var(--color-accent)_3px_7px,transparent_7px)]',
              )}
              data-testid={`tl-scene-edge-${i}`}
            />
          </div>
          </SceneMenu>
        );
      })}
      {plan.scenes.slice(1).map((sc, k) => (
        <TransitionChip key={k + 1} i={k + 1} left={(sc.s + shift(k + 1)) * px} />
      ))}
    </>
  );
}

/* ---------- Words ---------- */

/** Each line's words, its anchors marked; drag the hatched end to change the pause after it. */
export function WordsLane() {
  const { plan, spec, px, tip } = useTL();
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  const [drag, setDrag] = useState<{ i: number; h: number } | null>(null);

  const grab = (e: React.PointerEvent, i: number) => {
    const h0 = +(spec.lines?.[i]?.hold ?? 0) || 0;
    let h = h0;
    startDrag(e, {
      move: (dx, ev) => {
        h = Math.round(clamp(h0 + dx / px, 0, 8) * 10) / 10;
        setDrag({ i, h });
        tip(ev, `Pause after line ${i + 1}: ${h.toFixed(1)} s`);
      },
      end: (moved) => {
        tip(null);
        setDrag(null);
        if (!moved || Math.abs(h - h0) < 0.05) return;
        change((d) => setLine(d, i, 'hold', h || null));
        toast(h ? `Line ${i + 1}: ${h.toFixed(1)} s pause after it` : `Line ${i + 1}: no pause after it`);
      },
    });
  };

  return (
    <>
      {(plan.introParts ?? []).map((q, k) => (
        <div
          key={`intro${k}`}
          data-hit
          onClick={() => {
            select({ type: 'mark', id: q.kind === 'logo' ? 'open.logo' : 'open.lines' });
            clock.seek((q.s + q.e) / 2);
          }}
          title={`The intro's ${q.kind === 'logo' ? 'logo' : `line ${(q.i ?? 0) + 1}`}: click to edit it`}
          className={cn(
            'absolute inset-y-[5px] cursor-pointer truncate rounded-[7px] border border-accent/55 bg-accent/16 px-1.5 pt-[13px] text-[10px] leading-none text-ink hover:border-accent',
            sel?.type === 'mark' && sel.id.startsWith('open.') && 'border-accent',
          )}
          style={{ left: q.s * px, width: Math.max(8, (q.e - q.s) * px - 2) }}
        >
          {q.kind === 'logo' ? 'Logo' : q.text.replace(/[{}]/g, '')}
        </div>
      ))}
      {plan.lines.map((ln, i) => {
        const on = (sel?.type === 'line' && sel.i === i) || (sel?.type === 'action' && sel.key.line === i);
        const hold = drag?.i === i ? drag.h : +(spec.lines?.[i]?.hold ?? ln.hold ?? 0) || 0;
        return (
          <LineMenu key={i} i={i}>
          <div
            data-hit
            data-testid={`tl-line-${i}`}
            onClick={() => {
              select({ type: 'line', i });
              clock.seek((ln.show?.s ?? ln.s) + 0.02);
            }}
            className={cn('absolute inset-y-[5px] flex cursor-pointer rounded-[7px] border border-track-words/45 bg-track-words/12 hover:border-track-words', on && 'border-accent hover:border-accent')}
            style={{ left: ln.s * px, width: Math.max(8, (ln.e - ln.s + hold) * px) }}
          >
            <div className="relative h-full overflow-hidden" style={{ width: Math.max(4, (ln.e - ln.s) * px) }}>
              {ln.words.map((w, k) => (
                <span
                  key={k}
                  className={cn('absolute inset-y-0 overflow-hidden border-l border-track-words/25 pt-[13px] pl-0.5 text-[10px] leading-none whitespace-nowrap text-ink2', w.anchor && 'bg-accent/20 text-ink')}
                  style={{ left: (w.s - ln.s) * px, width: Math.max(1, (w.e - w.s) * px) }}
                >
                  {w.w}
                </span>
              ))}
              <span className="absolute top-0.5 left-1 font-mono text-[8.5px] text-ink3">{i + 1}</span>
            </div>
            <div
              role="separator"
              aria-label={`Pause after line ${i + 1}`}
              title="Drag to change the pause after this line"
              onPointerDown={(e) => grab(e, i)}
              onClick={(e) => e.stopPropagation()}
              className="relative h-full min-w-2.5 flex-1 cursor-ew-resize rounded-r-[6px] bg-[repeating-linear-gradient(135deg,rgba(255,255,255,.07)_0_4px,transparent_4px_8px)] hover:bg-accent/15"
              data-testid={`tl-hold-${i}`}
            >
              {hold > 0 && hold * px > 30 && <span className="absolute top-1/2 left-1 -translate-y-1/2 font-mono text-[9px] text-ink3">{hold.toFixed(1)}s</span>}
            </div>
          </div>
          </LineMenu>
        );
      })}
    </>
  );
}

/* ---------- Actions ---------- */

/** Drags action [a] along the timeline onto another anchor, in any line. */
function useMoveToAnchor() {
  const { plan, px, tip } = useTL();
  const [guide, setGuide] = useState<{ i: number; t: number; label: string } | null>(null);
  const begin = (e: React.PointerEvent, a: PlanAction, i: number, onClick: () => void) => {
    const x0 = e.clientX;
    let target: ReturnType<typeof nearestAnchor> = null;
    const at = (ev: PointerEvent) => a.t + (ev.clientX - x0) / px;
    startDrag(e, {
      cursor: 'grabbing',
      move: (_dx, ev) => {
        target = nearestAnchor(plan, at(ev));
        if (!target) return;
        setGuide({ i, t: target.t - 0.08, label: target.anchor });
        tip(ev, `${a.kind}: line ${target.line + 1}, on “${target.anchor}”`);
      },
      end: (moved) => {
        tip(null);
        setGuide(null);
        if (!moved) return onClick();
        if (!target || (target.line === a.line && target.anchor === a.anchor)) return;
        const k = keyOf(a);
        const to = target;
        let nk: ActionKey | null = null;
        useEditor.getState().edit((d) => {
          nk = moveAction(d, k, to.line, to.anchor);
        });
        if (!nk) return toast(`“${to.anchor}” already has a ${a.kind}`);
        useEditor.getState().select({ type: 'action', key: nk });
        toast(`${KINDS[a.kind]?.[0] ?? a.kind} moved to “${to.anchor}”${to.line !== a.line ? `, line ${to.line + 1}` : ''}`);
      },
    });
  };
  return { guide, begin };
}

function Guide({ g }: { g: { t: number; label: string } }) {
  const { px } = useTL();
  return (
    <div className="pointer-events-none absolute inset-y-0 z-[6] border-l border-dashed border-accent" style={{ left: g.t * px }}>
      <span className="absolute top-0.5 left-1 rounded-[4px] bg-accent px-1.5 py-0.5 font-mono text-[9.5px] whitespace-nowrap text-app">on “{g.label}”</span>
    </div>
  );
}

const ROW_H = 22;

/** How tall the Actions lane is: a row per overlap. */
export function actionRows(plan: ReturnType<typeof useTL>['plan'], px: number) {
  const items = plan.actions.map((a, i) => ({ a, i })).filter(({ a }) => !isMotion(a.kind));
  const rows = packRows(
    items.map(({ a }) => {
      const sp = spanOf(a);
      return { x: a.t * px, w: Math.max(chipWidth(a), sp.e != null ? (sp.e - sp.s) * px : 0) };
    }),
  );
  return { items, rows, count: Math.max(1, ...rows.map((r) => r + 1)) };
}

const chipLabel = (a: PlanAction) => (a.kind === 'go' ? `→ ${String(a.screen)}` : a.kind);
const chipWidth = (a: PlanAction) => chipLabel(a).length * 6.4 + 16;

/** The actions on words (not motion): chips, or bars for those that last; drag one to another word. */
export function ActionsLane() {
  const { plan, px, tip } = useTL();
  const select = useEditor((s) => s.select);
  const { guide, begin } = useMoveToAnchor();
  const { items, rows } = actionRows(plan, px);
  const [trim, setTrim] = useState<{ i: number; side: 'l' | 'r'; t: number } | null>(null);

  const grabEdge = (e: React.PointerEvent, a: PlanAction, i: number, side: 'l' | 'r') => {
    const end0 = typeof a.e === 'number' ? a.e : a.t + 0.7;
    const base = a.t - (+(a.delay ?? 0) || 0);
    let val: number | null = null;
    startDrag(e, {
      move: (dx, ev) => {
        if (side === 'r') {
          const e2 = Math.max(a.t + 0.3, end0 + dx / px);
          val = r2(e2 - a.t);
          setTrim({ i, side, t: e2 });
          tip(ev, `${a.kind}: up for ${val.toFixed(2)} s`);
          clock.seek(e2 - 0.04);
        } else {
          const t2 = clamp(a.t + dx / px, base, end0 - 0.3);
          val = r2(t2 - base);
          setTrim({ i, side, t: t2 });
          tip(ev, `${a.kind}: ${val.toFixed(2)} s after its word`);
          clock.seek(t2 + 0.25);
        }
      },
      end: (moved) => {
        tip(null);
        setTrim(null);
        if (!moved || val == null) return;
        const k = keyOf(a);
        const v = val;
        change((d) => setMotion(d, k, side === 'r' ? 'hold' : 'delay', side === 'l' && v <= 0.005 ? null : v));
      },
    });
  };

  return (
    <>
      {items.map(({ a, i }, n) => (
        <ActionChip key={i} a={a} i={i} row={rows[n]} trim={trim?.i === i ? trim : null} onGrab={begin} onEdge={grabEdge} onSelect={() => select({ type: 'action', key: keyOf(a) })} />
      ))}
      {guide && <Guide g={guide} />}
    </>
  );
}

function ActionChip({
  a,
  i,
  row,
  trim,
  onGrab,
  onEdge,
  onSelect,
}: {
  a: PlanAction;
  i: number;
  row: number;
  trim: { side: 'l' | 'r'; t: number } | null;
  onGrab: (e: React.PointerEvent, a: PlanAction, i: number, onClick: () => void) => void;
  onEdge: (e: React.PointerEvent, a: PlanAction, i: number, side: 'l' | 'r') => void;
  onSelect: () => void;
}) {
  const { px } = useTL();
  const on = useIsSelected(keyOf(a));
  const sp = spanOf(a);
  const s = trim?.side === 'l' ? trim.t : a.t;
  const e = trim?.side === 'r' ? trim.t : sp.e;
  const bar = e != null;
  const trims = TRIM.has(a.kind);
  return (
    <ActionMenu k={keyOf(a)}>
    <div
      data-hit
      data-testid={`tl-act-${a.kind}-${a.line}`}
      title={`${KINDS[a.kind]?.[0] ?? a.kind} on “${a.anchor ?? `line ${a.line + 1}`}” · ${a.t.toFixed(2)} s`}
      onPointerDown={(ev) => onGrab(ev, a, i, onSelect)}
      className={cn(
        'absolute flex h-[18px] cursor-grab items-center overflow-hidden rounded-[6px] border px-1.5 font-mono text-[9.5px] font-semibold tracking-[.04em] whitespace-nowrap uppercase',
        a.kind === 'go' ? 'border-track-scene/60 bg-track-scene/18 text-[#cbb7ff]' : 'border-track-act/60 bg-track-act/18 text-accent2',
        on && 'border-accent bg-accent text-app',
      )}
      style={{ left: s * px - 2, top: 4 + row * ROW_H, width: bar ? Math.max(chipWidth(a), (e! - s) * px) : undefined }}
    >
      {chipLabel(a)}
      {bar && trims && (
        <>
          {a.kind === 'lift' && <EdgeHandle side="l" onDown={(ev) => onEdge(ev, a, i, 'l')} />}
          <EdgeHandle side="r" onDown={(ev) => onEdge(ev, a, i, 'r')} />
        </>
      )}
    </div>
    </ActionMenu>
  );
}

function EdgeHandle({ side, onDown }: { side: 'l' | 'r'; onDown: (e: React.PointerEvent) => void }) {
  return (
    <span
      onPointerDown={(e) => {
        e.stopPropagation();
        onDown(e);
      }}
      className={cn('absolute inset-y-0 w-2 cursor-ew-resize hover:bg-white/40', side === 'l' ? 'left-0' : 'right-0')}
      aria-hidden
    />
  );
}

/* ---------- Motion ---------- */

/** The summary: a thin bar per camera, lens or part move, one line per row. */
export function MotionSummaryLane({ rows }: { rows: MotionRow[] }) {
  const { plan, px } = useTL();
  const select = useEditor((s) => s.select);
  const sel = useEditor((s) => s.selection);
  return (
    <>
      {rows.map((r, n) =>
        r.actions.map((i) => {
          const a = plan.actions[i];
          const sp = spanOf(a);
          const on = (sel?.type === 'action' && sameKey(sel.key, a)) || inStage(sel, a);
          return (
            <button
              key={i}
              data-hit
              title={`${r.name} on “${a.anchor}”`}
              aria-label={`${r.name} on “${a.anchor}”`}
              onClick={() => {
                select({ type: 'action', key: keyOf(a) });
              }}
              className={cn('absolute h-[5px] rounded-full bg-track-motion/60 hover:bg-track-motion', on && 'bg-accent hover:bg-accent')}
              style={{ left: sp.s * px, width: Math.max(4, ((sp.e ?? sp.s + 1) - sp.s) * px), top: 5 + n * 8 }}
            />
          );
        }),
      )}
    </>
  );
}

/**
 * One motion row open: each move as its shape (rising over `for`, held,
 * going back), with its points to drag: the start (`delay`), when it
 * arrives (`for`), when it lets go (`hold`) and when it is back (`back`).
 */
export function MotionRowLane({ row }: { row: MotionRow }) {
  const { plan, px, tip } = useTL();
  const select = useEditor((s) => s.select);
  const { guide, begin } = useMoveToAnchor();
  const [drag, setDrag] = useState<{ i: number; key: string; v: number } | null>(null);
  const sel = useEditor((s) => s.selection);
  const isSel = (k: ActionKey, a?: PlanAction) => (sel?.type === 'action' && sameKey(sel.key, k)) || (!!a && inStage(sel, a));

  return (
    <>
      {row.actions.map((i) => {
        const a = plan.actions[i];
        const k = keyOf(a);
        const d = drag?.i === i ? drag : null;
        const delay0 = +(a.delay ?? 0) || 0;
        const word = a.t - delay0;
        const start = d?.key === 'delay' ? word + d.v : a.t;
        const go = d?.key === 'for' ? d.v : +(a.for ?? 1) || 1;
        const holdNow = typeof a.e === 'number' ? Math.max(0, a.e - a.t - (+(a.for ?? 1) || 1)) : 1;
        const hold = d?.key === 'hold' ? d.v : holdNow;
        const back = a.stay ? 0 : d?.key === 'back' ? d.v : +(a.back ?? go) || go;
        const arrive = start + go;
        const letGo = arrive + hold;
        const done = letGo + back;
        const x = (t: number) => (t - start) * px;
        const w = Math.max(6, (done - start) * px);
        const point = (key: string, t: number, label: string, fn: (dx: number) => number) => (
          <span
            key={key}
            data-hit
            role="slider"
            aria-label={`${row.name}: ${label}`}
            aria-valuenow={r2(t)}
            title={label}
            onPointerDown={(e) => {
              let v: number | null = null;
              startDrag(e, {
                move: (dx, ev) => {
                  v = r2(fn(dx));
                  setDrag({ i, key, v });
                  tip(ev, `${label}: ${v.toFixed(2)} s`);
                },
                end: (moved) => {
                  tip(null);
                  setDrag(null);
                  if (!moved || v == null) return;
                  const val = v;
                  change((dr) => setMotion(dr, k, key, key === 'delay' && val <= 0.005 ? null : val));
                  select({ type: 'action', key: k });
                },
              });
            }}
            className="absolute top-1/2 z-[3] size-[9px] -translate-x-1/2 -translate-y-1/2 rotate-45 cursor-ew-resize border border-app bg-track-motion hover:scale-125 hover:bg-white"
            style={{ left: t * px }}
          />
        );
        return (
          <div key={i} className="contents">
            <div
              data-hit
              data-testid={`tl-motion-${a.kind}-${a.line}`}
              onPointerDown={(e) => begin(e, a, i, () => select({ type: 'action', key: k }))}
              className={cn('absolute inset-y-[4px] cursor-grab overflow-hidden rounded-[6px] border border-track-motion/50 bg-track-motion/8', isSel(k, a) && 'border-accent')}
              style={{ left: start * px, width: w }}
              title={`${row.name} on “${a.anchor}”: drag to move it to another word`}
            >
              <svg className="absolute inset-0 size-full" viewBox={`0 0 ${w} 22`} preserveAspectRatio="none" aria-hidden>
                <path
                  d={`M0 21 C ${x(start + go / 2)} 21 ${x(start + go / 2)} 3 ${x(arrive)} 3 L ${x(letGo)} 3 C ${x(letGo + back / 2)} 3 ${x(letGo + back / 2)} 21 ${x(done)} 21 Z`}
                  fill="rgba(163,230,53,.2)"
                  stroke="var(--color-track-motion)"
                  strokeWidth="1.2"
                  vectorEffect="non-scaling-stroke"
                />
              </svg>
            </div>
            {point('delay', start, 'Starts after its word', (dx) => clamp(delay0 + dx / px, 0, 5))}
            {point('for', arrive, 'Takes', (dx) => clamp(go + dx / px, 0.1, 5))}
            {!a.stay && point('hold', letGo, 'Holds once there', (dx) => clamp(holdNow + dx / px, 0, 10))}
            {!a.stay && point('back', done, 'Goes back over', (dx) => clamp((+(a.back ?? go) || go) + dx / px, 0.1, 5))}
          </div>
        );
      })}
      {guide && <Guide g={guide} />}
    </>
  );
}


/** Whether [a] is the move of a part picked on the preview's stage, on its word. */
function inStage(sel: Selection | null, a: PlanAction) {
  return sel?.type === 'stage' && a.kind === 'move' && a.line === sel.line && a.anchor === sel.anchor && sel.parts.some((p) => onPart(a.part, p.ref));
}

/* ---------- Sound ---------- */

/** The take's waveform, where the voice starts. */
export function VoiceLane() {
  const { plan, px } = useTL();
  const reel = useEditor((s) => s.reel);
  const take = plan.studio?.take;
  const { data: peaks } = usePeaks(reel, take?.exists ? take.url : null);
  if (!take?.exists) return <Quiet>{plan.timing.source === 'read' || !plan.timing.source ? 'No take: the reel is timed by its reading pace' : 'No take yet: voice the reel to hear it'}</Quiet>;
  if (!peaks?.peaks.length) return <Quiet>Reading the take…</Quiet>;
  const at = plan.studio?.voiceAt ?? 0;
  const w = peaks.length * px;
  const n = peaks.peaks.length;
  const top = peaks.peaks.map((p, k) => `${((k / n) * w).toFixed(1)} ${(50 - p * 46).toFixed(1)}`).join(' L');
  const bottom = peaks.peaks.map((_, k) => `${(((n - 1 - k) / n) * w).toFixed(1)} ${(50 + peaks.peaks[n - 1 - k] * 46).toFixed(1)}`).join(' L');
  return (
    <svg className="absolute top-1 bottom-1" style={{ left: at * px, width: w, height: 'calc(100% - 8px)' }} viewBox={`0 0 ${w} 100`} preserveAspectRatio="none" aria-label="The take">
      <path d={`M${top} L${bottom} Z`} fill="rgba(59,158,255,.5)" />
      {take.stale && <title>The words changed since this take</title>}
    </svg>
  );
}

/** The music: its beats and bars when it has them. */
export function MusicLane() {
  const { plan, spec, px } = useTL();
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  const reel = useEditor((s) => s.reel);
  const m = spec.music;
  const on = m !== 'none' && spec.sound !== 'effects' && spec.sound !== 'silent';
  const { data: beats } = useBeats(reel, JSON.stringify(m ?? null), on);
  if (!on) return <Quiet>{spec.sound === 'silent' ? 'Silent: no music or effects' : 'No music'}</Quiet>;
  const file = typeof m === 'object' && m ? String((m as { file?: string }).file ?? '') : typeof m === 'string' ? m : '';
  const off = plan.beats?.offset ?? (typeof m === 'object' && m && typeof (m as { offset?: unknown }).offset === 'number' ? (m as { offset: number }).offset : 0);
  const bars = new Set((beats?.downbeats ?? []).map((t) => t.toFixed(3)));
  const dense = beats?.bpm ? (60 / beats.bpm) * px < 7 : false;
  return (
    <>
      <div
        data-hit
        onClick={() => select({ type: 'music' })}
        className={cn('absolute inset-y-[5px] left-0 cursor-pointer rounded-[6px] border border-track-music/40 bg-track-music/10 hover:border-track-music', sel?.type === 'music' && 'border-accent')}
        style={{ width: plan.length * px }}
        data-testid="tl-music"
      >
        <span className="absolute top-1/2 left-2 -translate-y-1/2 truncate text-[10.5px] text-ink2">
          {file ? file.split('/').pop() : "The app's music"}
          {beats && !beats.available && <span className="text-ink3"> · {beats.reason}</span>}
          {beats?.available && beats.bpm && <span className="font-mono text-[9.5px] text-ink3"> · {beats.bpm.toFixed(0)} BPM</span>}
        </span>
      </div>
      {beats?.available &&
        (beats.beats ?? []).map((t, k) => {
          const v = t - off;
          if (v < 0 || v > plan.length) return null;
          const bar = bars.has(t.toFixed(3));
          if (!bar && dense) return null;
          return <span key={k} className={cn('absolute bottom-[6px] w-px', bar ? 'top-[6px] bg-track-music/90' : 'top-[16px] bg-track-music/45')} style={{ left: v * px }} />;
        })}
    </>
  );
}

/** The sound effects the actions bring. */
export function EffectsLane() {
  const { plan, spec, px } = useTL();
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  if (spec.sound === 'silent') return <Quiet>Silent</Quiet>;
  return (
    <>
      {plan.sfx.map((f, k) => (
        <button
          key={k}
          data-hit
          title={`${f.sound} at ${f.t.toFixed(2)} s`}
          aria-label={`${f.sound} at ${f.t.toFixed(2)} s`}
          onClick={() => select({ type: 'sfx', i: k })}
          className={cn('absolute top-1/2 size-2.5 -translate-x-1/2 -translate-y-1/2 rounded-full bg-track-sfx hover:scale-125', sel?.type === 'sfx' && sel.i === k && 'ring-2 ring-accent')}
          style={{ left: f.t * px }}
        />
      ))}
    </>
  );
}

function Quiet({ children }: { children: ReactNode }) {
  return <span className="absolute top-1/2 left-2 -translate-y-1/2 text-[11px] text-ink3">{children}</span>;
}


/* ---------- Media ---------- */

/** Pictures and logos over the reel: drag one along to move it in time, or its ends to trim it. */
export function MediaLane() {
  const { spec, plan, px, tip } = useTL();
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  const [drag, setDrag] = useState<{ i: number; a: number; u: number } | null>(null);
  const items = specMedia(spec);
  if (!items.length) return <Quiet>Drag a logo or picture onto the frame to put it over the reel</Quiet>;

  const grab = (e: React.PointerEvent, i: number, side: 'l' | 'm' | 'r') => {
    const m = items.find((x) => x.i === i)!.m;
    const a0 = +(m.at ?? 0) || 0;
    const u0 = m.until != null ? +m.until : plan.length;
    let a = a0;
    let u = u0;
    startDrag(e, {
      cursor: side === 'm' ? 'grabbing' : 'ew-resize',
      move: (dx, ev) => {
        const dt = dx / px;
        if (side === 'm') {
          a = clamp(a0 + dt, 0, plan.length - (u0 - a0));
          u = a + (u0 - a0);
        } else if (side === 'l') a = clamp(a0 + dt, 0, u0 - 0.3);
        else u = clamp(u0 + dt, a0 + 0.3, plan.length);
        setDrag({ i, a, u });
        tip(ev, `${mediaName(m)}: ${a.toFixed(2)}–${u.toFixed(2)} s`);
        clock.seek(side === 'r' ? u - 0.05 : a + 0.3);
      },
      end: (moved) => {
        tip(null);
        setDrag(null);
        if (!moved) {
          select({ type: 'media', i });
          return clock.seek(a0 + 0.3);
        }
        change((d) => setMediaSpan(d, i, a, u));
      },
    });
  };

  return (
    <>
      {items.map(({ m, i }) => {
        const d = drag?.i === i ? drag : null;
        const a = d ? d.a : +(m.at ?? 0) || 0;
        const u = d ? d.u : m.until != null ? +m.until : plan.length;
        const th = mediaThumb(m);
        return (
          <div
            key={i}
            data-hit
            data-testid={`tl-media-${i}`}
            onPointerDown={(e) => grab(e, i, 'm')}
            title={`${mediaName(m)}: drag to move it in time, its ends to trim it`}
            className={cn(
              'absolute inset-y-[5px] flex cursor-grab items-center gap-1.5 overflow-hidden rounded-[7px] border border-track-media/50 bg-track-media/14 px-2 text-[10.5px] text-ink2 hover:border-track-media',
              sel?.type === 'media' && sel.i === i && 'border-accent hover:border-accent',
            )}
            style={{ left: a * px, width: Math.max(8, (u - a) * px - 2) }}
          >
            {th && <img src={th} alt="" className="h-4 max-w-6 object-contain" draggable={false} />}
            <span className="truncate">{mediaName(m)}</span>
            <EdgeHandle side="l" onDown={(e) => grab(e, i, 'l')} />
            <EdgeHandle side="r" onDown={(e) => grab(e, i, 'r')} />
          </div>
        );
      })}
    </>
  );
}
