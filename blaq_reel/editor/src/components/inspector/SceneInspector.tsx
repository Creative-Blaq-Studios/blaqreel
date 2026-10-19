import { useCatalogue } from '@/api/queries';
import { lineAtCut, lineBorrowAt, linesOfScene, setLinesBorrow, setLinesLook, setSceneScreen } from '@/spec/ops';
import { screenOf, screenOptions } from '@/spec/parts';
import { clock } from '@/store/clock';
import { change, useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { Choice, Field, Marked, Note, TextInput } from '../ui/fields';
import { Body, Head, tc, useLookOptions } from './common';

type End = { line?: string; logo?: string; url?: string; look?: string };

/** A scene: the screen it shows, its lines, and its look, camera and way in. */
export function SceneInspector({ i }: { i: number }) {
  const spec = useEditor((s) => s.spec)!;
  const select = useEditor((s) => s.select);
  const plan = usePlanNow();
  const { data: cat } = useCatalogue();
  const { looksOr, cameras, transitions } = useLookOptions();
  const sc = plan?.scenes[i];
  if (!plan || !sc) return null;
  const ks = sc.screen === 'end' ? [] : linesOfScene(plan, i);
  const cut = lineAtCut(plan, i);
  const scr = screenOf(cat, sc.screen);
  const first = ks[0];
  const last = ks[ks.length - 1];

  if (sc.screen === 'end') {
    const end = (spec.end ?? {}) as End;
    const logos = Object.keys(cat?.logos ?? {});
    const setEnd = (key: keyof End, v: string) =>
      change((d) => {
        const e = { ...((d.end ?? {}) as End) };
        if (v.trim()) e[key] = v.trim();
        else delete e[key];
        d.end = e;
      });
    return (
      <>
        <Head colour="var(--color-track-scene)" title="End card" sub={`${tc(sc.s)}–${tc(sc.e)}`} />
        <Body>
          <Field label="Closing line">
            <TextInput label="Closing line" value={end.line ?? ''} placeholder="Spend, say it, done." onCommit={(x) => setEnd('line', x)} />
          </Field>
          <Field label="Logo">
            <Choice label="Logo" value={end.logo ?? ''} options={[['', 'None'], ...logos.map((x): [string, string] => [x, x])]} onChange={(x) => setEnd('logo', x)} />
          </Field>
          <Field label="Address">
            <TextInput label="Address" value={end.url ?? ''} placeholder="your site" onCommit={(x) => setEnd('url', x)} />
          </Field>
          <Field label="Look">
            <Choice label="End card look" value={end.look ?? ''} options={looksOr('Keep the look before')} onChange={(x) => setEnd('look', x)} />
            <Note>
              A <b>go: "end"</b> action on the last line brings it in.
            </Note>
          </Field>
        </Body>
      </>
    );
  }

  // The look the line after the scene showed, so it keeps it.
  const next = plan.lines[last + 1];
  const nextAt = next ? (next.show?.s ?? next.s) + 0.001 : null;
  const back = nextAt == null ? null : (plan.looks.find((m) => nextAt >= m.s && nextAt < m.e)?.look ?? null);

  return (
    <>
      <Head colour="var(--color-track-scene)" title={sc.label || sc.screen} sub={`${tc(sc.s)}–${tc(sc.e)}`} />
      <Body>
        {scr && (
          <Field>
            <img src={`/catalogue/${scr.image}`} alt="" className="w-[46%] justify-self-center rounded-[12px]" />
          </Field>
        )}
        <Field label="Screen">
          <Choice label="Screen" value={sc.screen} options={screenOptions(cat, plan, false)} onChange={(x) => change((d) => setSceneScreen(d, plan, i, x))} />
          <Note>Changes the lines on this scene and the go that brings it in.</Note>
        </Field>
        <Field label="Lines" hint={ks.length}>
          {ks.map((k) => (
            <button
              key={k}
              onClick={() => {
                select({ type: 'line', i: k });
                clock.seek(plan.lines[k].show?.s ?? plan.lines[k].s);
              }}
              className="block w-full rounded-[10px] border border-transparent bg-panel2 px-[11px] py-2.5 text-left text-[13px] leading-normal hover:border-line2"
            >
              <span className="mb-1 flex justify-between font-mono text-[10.5px] text-ink3">
                <span>{String(k + 1).padStart(2, '0')}</span>
                <span>{tc(plan.lines[k].s)}</span>
              </span>
              <Marked say={String(spec.lines?.[k]?.say ?? '')} />
            </button>
          ))}
        </Field>
        {ks.length > 0 && (
          <>
            <Field label="Look" hint="this scene">
              <Choice label="Look" value={String(spec.lines?.[first]?.look ?? '')} options={looksOr('Keep the look before')} onChange={(x) => change((d) => setLinesLook(d, first, last, x, back))} />
              <Note>Set on line {first + 1}; the line after the scene keeps the look it had.</Note>
            </Field>
            <Field label="Camera" hint="this scene">
              <Choice label="Camera" value={lineBorrowAt(spec, first).camera ?? ''} options={cameras} onChange={(x) => change((d) => setLinesBorrow(d, first, last, 'camera', x))} />
            </Field>
            <Field label="Transition in" hint="this scene">
              <Choice label="Transition" value={lineBorrowAt(spec, cut).transition ?? ''} options={transitions} onChange={(x) => change((d) => setLinesBorrow(d, cut, cut, 'transition', x))} />
              <Note>The look moves the camera and brings the screen in; these borrow another look's, for this scene only.</Note>
            </Field>
          </>
        )}
      </Body>
    </>
  );
}
