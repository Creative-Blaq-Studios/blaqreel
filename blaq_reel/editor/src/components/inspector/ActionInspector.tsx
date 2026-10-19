import { Trash2 } from 'lucide-react';
import { toast } from 'sonner';
import { useCatalogue } from '@/api/queries';
import type { PlanAction } from '@/api/types';
import { DIAGRAMS, diagramDefault, EASES, isMotion, KINDS, LIFT_FIELDS, MOTION, MOTION_RANGE, PLACED, type MotionKind } from '@/spec/kinds';
import {
  actionValue,
  anchorsOf,
  defaultFor,
  deleteAction,
  sameKey,
  setActionAnchor,
  setActionKind,
  setActionValue,
  setLiftMotion,
  setMotion,
  type ActionKey,
} from '@/spec/ops';
import { partIndex, partKey, partLabel, partUnder, sceneAt, screenOf, screenOptions, type PartRef } from '@/spec/parts';
import { change, useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { Button } from '../ui/button';
import { Choice, Field, Note, Options, SectionTitle, SwitchRow, TextArea, TextInput } from '../ui/fields';
import { SliderRow } from '../ui/slider-row';
import { Body, Head } from './common';

type Obj = Record<string, unknown>;
const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);
const isBox = (v: unknown): v is number[] => Array.isArray(v) && (v.length === 2 || v.length === 4) && v.every((x) => typeof x === 'number');

/** Where an action, as the spec writes it, aims: a box or point, or a part. */
export function aimOf(kind: string, v: unknown): { box: number[] | null; part: PartRef | null } {
  const at = kind === 'type' ? (isObj(v) ? v.into : null) : v;
  if (isBox(at)) return { box: at, part: null };
  if (isObj(at)) {
    if (isBox(at.box)) return { box: at.box, part: null };
    if (typeof at.type === 'string') return { box: null, part: at as PartRef };
  }
  return { box: null, part: null };
}

/** An action: its kind, its anchor, where it aims, and what it changes. */
export function ActionInspector({ k }: { k: ActionKey }) {
  const spec = useEditor((s) => s.spec);
  const select = useEditor((s) => s.select);
  const plan = usePlanNow();
  const { data: cat } = useCatalogue();
  const v = spec ? actionValue(spec, k) : undefined;
  const line = spec?.lines?.[k.line];
  if (v === undefined || !line) return <Gone />;

  const a: PlanAction | undefined = plan?.actions.find((x) => sameKey(x, k));
  const here = a && plan ? sceneAt(plan, a.t + 0.01)?.screen : String(line.screen ?? '');
  const scr = screenOf(cat, here);
  const screens = screenOptions(cat, plan, true);
  const { box, part } = aimOf(k.kind, v);
  const under = box ? partUnder(scr, box) : null;
  const usePart = (p: PartRef) => {
    if (k.kind === 'type') change((d) => setActionValue(d, k, { text: isObj(v) ? v.text ?? '' : String(v ?? ''), into: p }));
    else change((d) => setActionValue(d, k, isObj(v) && v.press ? { ...p, press: true } : p));
  };
  const title = k.kind === 'go' ? `Go to ${screens.find(([id]) => id === v)?.[1] ?? String(v)}` : (KINDS[k.kind]?.[0] ?? k.kind);
  const short = k.anchor.length > 22 ? `${k.anchor.slice(0, 20)}…` : k.anchor;

  return (
    <>
      <Head colour="var(--color-track-act)" title={title} sub={`on “${short}”${a ? ` · ${a.t.toFixed(2)} s` : ''}`} />
      <Body>
        <Field label="Action">
          <Options
            label="Action"
            value={k.kind}
            options={Object.entries(KINDS).map(([x, [n]]) => [x, n])}
            onChange={(kind) => {
              const ok = useEditor.getState().edit((d) => setActionKind(d, k, kind, defaultFor(kind, { from: a, here, screens: screens.map(([id]) => id) })));
              if (!ok) return toast(`“${k.anchor}” already has a ${kind}`);
              select({ type: 'action', key: { ...k, kind } });
            }}
          />
          <Note>{KINDS[k.kind]?.[1]}</Note>
        </Field>
        <Field label="Anchor word">
          <Choice
            label="Anchor"
            value={k.anchor}
            options={anchorsOf(String(line.say ?? '')).map((x) => [x, x])}
            onChange={(anchor) => {
              let ok = false;
              useEditor.getState().edit((d) => {
                ok = setActionAnchor(d, k, anchor);
              });
              if (!ok) return toast(`“${anchor}” already has a ${k.kind}`);
              select({ type: 'action', key: { ...k, anchor } });
            }}
          />
          <Note>It moves with this word whenever the voice changes; it fires 80 ms before it.</Note>
        </Field>

        {PLACED.has(k.kind) && (
          <Field label={k.kind === 'type' ? 'Into' : 'Where'} hint={box ? (box.length === 2 ? 'a point' : 'a box') : part ? 'a part' : 'not set'}>
            {box && <BoxInputs box={box} onCommit={(b) => change((d) => setActionValue(d, k, k.kind === 'type' ? { text: isObj(v) ? (v.text ?? '') : '', into: b } : b))} />}
            {part && scr && partIndex(scr, part) < 0 && (
              <Note tone="warn">
                {part.type}
                {part.text ? ` “${part.text}”` : ''} is not on the {scr.label ?? scr.id} screen: choose one that is.
              </Note>
            )}
            {scr?.parts?.length ? (
              <Choice
                label="Part"
                suffix="part"
                value={part && partIndex(scr, part) >= 0 ? String(partIndex(scr, part)) : ''}
                options={[['', box ? 'A place on the screen' : 'Choose a part'], ...scr.parts.map((p, n): [string, string] => [String(n), `${p.name}${p.text ? ` · ${String(p.text).slice(0, 28)}` : ''}`])]}
                onChange={(x) => x !== '' && usePart(partKey(scr.parts![+x]))}
              />
            ) : part ? (
              <div className="rounded-[9px] bg-panel2 px-2.5 py-2 text-[13px]">
                {part.type}
                {part.text ? ` · ${part.text}` : ''}
              </div>
            ) : null}
            <Note>Fractions of the screen. Picking a place on the preview comes with the Parts view.</Note>
            {under && (
              <div className="grid gap-1.5 rounded-[8px] border border-dashed border-accent px-2.5 py-2">
                <Button size="sm" onClick={() => usePart(partKey(under))}>
                  Use {partLabel(under)}
                </Button>
                <Note>A part fits what it names and follows the app’s layout; a {box!.length === 2 ? 'point' : 'box'} stays where it was measured.</Note>
              </div>
            )}
          </Field>
        )}

        {k.kind === 'tap' && part && (
          <Field>
            <SwitchRow checked={isObj(v) && !!v.press} onChange={(on) => change((d) => setActionValue(d, k, { ...(v as Obj), press: on || undefined }))}>
              The app really receives the tap
            </SwitchRow>
          </Field>
        )}
        {k.kind === 'type' && (
          <Field label="What appears">
            <TextInput
              label="What appears"
              value={isObj(v) ? String(v.text ?? '') : String(v ?? '')}
              placeholder="R760"
              onCommit={(t) => change((d) => setActionValue(d, k, isObj(v) ? { ...v, text: t } : t))}
            />
          </Field>
        )}
        {k.kind === 'hear' && <HearFields k={k} v={v} cues={plan?.studio ? ((plan.studio as unknown as { cues?: string[] | null }).cues ?? null) : null} />}
        {k.kind === 'go' && (
          <Field label="Next screen">
            <Choice label="Next screen" value={String(v)} options={screens} onChange={(x) => change((d) => setActionValue(d, k, x))} />
            <Note>After a tap on the same word it arrives 0.34 s later.</Note>
          </Field>
        )}
        {k.kind === 'scroll' && (
          <Field label="Scroll to (logical pixels)">
            <TextInput label="Scroll to" mono value={String(isObj(v) ? (v.to ?? 240) : (v ?? 240))} onCommit={(t) => change((d) => setActionValue(d, k, +t || 0))} />
          </Field>
        )}
        {(k.kind === 'hero' || k.kind === 'clip') && (
          <Field label={k.kind === 'hero' ? 'Hero scene' : 'Clip'}>
            <TextInput label="Name" mono value={isObj(v) ? String(v.scene ?? v.flow ?? v.file ?? '') : String(v ?? '')} onCommit={(t) => change((d) => setActionValue(d, k, t.trim()))} />
          </Field>
        )}
        {k.kind === 'diagram' && <DiagramFields k={k} v={v} here={here} />}
        {isMotion(k.kind) && <MotionFields k={k} kind={k.kind} own={isObj(v) ? v : {}} a={a} />}
        {k.kind === 'lift' && <LiftFields k={k} own={isObj(v) ? v : {}} />}

        <Field>
          <Button
            className="text-[#f87171]"
            onClick={() => {
              change((d) => deleteAction(d, k));
              select({ type: 'line', i: k.line });
              toast('Action deleted (⌘Z undoes)');
            }}
          >
            <Trash2 className="size-3.5" />
            Delete action
          </Button>
        </Field>
      </Body>
    </>
  );
}

function Gone() {
  return (
    <>
      <Head colour="var(--color-track-act)" title="Action" />
      <Body>
        <Note>This action is no longer in the script.</Note>
      </Body>
    </>
  );
}

/** A box or point as percentages, to type exactly. */
function BoxInputs({ box, onCommit }: { box: number[]; onCommit: (b: number[]) => void }) {
  const names = box.length === 2 ? ['x', 'y'] : ['l', 't', 'w', 'h'];
  return (
    <div className="grid grid-cols-2 gap-1.5">
      {box.map((x, n) => (
        <TextInput
          key={n}
          mono
          label={names[n]}
          suffix={`${names[n]}%`}
          value={(x * 100).toFixed(1)}
          onCommit={(t) => {
            const next = [...box];
            next[n] = Math.round(Math.max(0, Math.min(100, parseFloat(t) || 0)) * 10) / 1000;
            onCommit(next);
          }}
        />
      ))}
    </div>
  );
}

/** A camera, lens or part move: its values (one, or keyframes) and its timing. */
function MotionFields({ k, kind, own, a }: { k: ActionKey; kind: MotionKind; own: Obj; a?: PlanAction }) {
  const nums = (t: string) => t.split(/[,\s]+/).filter(Boolean).map(Number);
  const set = (key: string, x: unknown, final = true) => change((d) => setMotion(d, k, key, x), final);
  const time = (key: string, label: string, shown: number, unset: string, lo: number, hi: number) => {
    const o = typeof own[key] === 'number' ? (own[key] as number) : null;
    const v = o ?? shown;
    return (
      <Field key={key}>
        <SliderRow
          label={label}
          value={o}
          rest={v}
          min={Math.min(lo, v)}
          max={Math.max(hi, v)}
          step={0.05}
          unit=" s"
          unset={unset}
          onChange={(x, final) => set(key, x, final)}
          onText={(t) => {
            if (t !== '' && !(Number.isFinite(+t) && +t >= 0)) return toast('Seconds: a number from 0');
            set(key, t === '' ? null : +t);
          }}
        />
      </Field>
    );
  };
  const takes = typeof a?.for === 'number' ? a.for : 1;
  return (
    <>
      <SectionTitle>
        What it changes <span className="opacity-60">· from where it is</span>
      </SectionTitle>
      {MOTION[kind].map(([key, label, u, rest]) => {
        const [lo, hi, st] = MOTION_RANGE[kind][key];
        const raw = own[key];
        const list = Array.isArray(raw) ? (raw as number[]) : null;
        const last = list ? list[list.length - 1] : typeof raw === 'number' ? raw : null;
        return (
          <Field key={key}>
            <SliderRow
              label={label}
              value={last}
              rest={rest}
              before={list && list.length > 1 ? list.slice(0, -1) : undefined}
              text={list ? list.join(', ') : undefined}
              min={Math.min(lo, last ?? rest)}
              max={Math.max(hi, last ?? rest)}
              step={st}
              unit={u}
              unset={`${rest}${u} · at rest`}
              // Dragged: a list keeps its keyframes, the last one moving.
              onChange={(x, final) => set(key, list && list.length > 1 ? [...list.slice(0, -1), x] : x, final)}
              onText={(t) => {
                const vs = nums(t);
                if (vs.some((x) => !Number.isFinite(x))) return toast('Write a number, or numbers with commas');
                set(key, !vs.length ? null : vs.length === 1 ? vs[0] : vs);
              }}
            />
          </Field>
        );
      })}
      <Note>
        Drag a row to set where it goes (Shift for fine steps). Double-click to type: a list (<span className="font-mono">0, 120, 80</span>) is every keyframe it
        passes through, the first where it starts; empty puts it back at rest.{' '}
        {kind === 'camera' ? 'On top of the look’s own camera.' : kind === 'lens' ? 'Depth in the screen’s points: a part moved to z 120 is sharp at 120.' : 'In the screen’s points, from where the part sits.'}
      </Note>
      <SectionTitle>Timing</SectionTitle>
      <Field label="Ease">
        <Options label="Ease" value={String(own.ease ?? 'cinematic')} options={EASES} onChange={(x) => set('ease', x === 'cinematic' ? null : x)} />
        <Note>Cinematic sets off and stops without a jolt.</Note>
      </Field>
      {time('for', 'Takes', 1, '1 s', 0.1, 5)}
      {time('delay', 'Starts after its word', 0, '0 s', 0, 5)}
      <Field>
        <SwitchRow checked={!!own.stay} onChange={(on) => set('stay', on ? true : null)}>
          Stays there (until another move takes over)
        </SwitchRow>
      </Field>
      {!own.stay && (
        <>
          {time('hold', 'Holds once there', a?.e != null ? Math.max(0, a.e - a.t - takes) : 1, "to its line's end", 0, 10)}
          {time('back', 'Goes back over', typeof a?.back === 'number' ? a.back : 1, 'as long as it took', 0.1, 5)}
        </>
      )}
    </>
  );
}

/** A lift's own motion over the look's. */
function LiftFields({ k, own }: { k: ActionKey; own: Obj }) {
  const mine = LIFT_FIELDS.some(([f]) => own[f] != null);
  return (
    <>
      <SectionTitle>
        Its motion and timing <span className="opacity-60">· {mine ? 'its own' : "the look's"}</span>
      </SectionTitle>
      {LIFT_FIELDS.map(([f, label, lo, hi, st, d, u]) => (
        <Field key={f}>
          <SliderRow
            label={label}
            value={typeof own[f] === 'number' ? (own[f] as number) : null}
            rest={d}
            min={lo}
            max={hi}
            step={st}
            unit={u}
            unset="the look's"
            onChange={(x, final) => change((dr) => setLiftMotion(dr, k, f, x), final)}
            onText={(t) => change((dr) => setLiftMotion(dr, k, f, t === '' ? null : +t))}
          />
        </Field>
      ))}
      <Field>
        <Button size="sm" disabled={!mine} onClick={() => change((d) => setLiftMotion(d, k, '*'))}>
          Use the look's motion
        </Button>
        <Note>How high it rises (the screen's units), its size and angles while it is up, and when: after its word, how long it takes to rise, how long it stays up.</Note>
      </Field>
    </>
  );
}

/** What the app hears, and on which of the host's cues. */
function HearFields({ k, v, cues }: { k: ActionKey; v: unknown; cues: string[] | null }) {
  const text = isObj(v) ? String(v.text ?? '') : String(v ?? '');
  const cue = isObj(v) ? String(v.cue ?? 'speech') : 'speech';
  const value = (t: string, c: string) => (!c || c === 'speech' ? t : { text: t, cue: c });
  return (
    <Field label="What the app hears">
      <TextInput label="What the app hears" value={text} placeholder="842 at Fynbos Market" onCommit={(t) => change((d) => setActionValue(d, k, value(t, cue)))} />
      <TextInput label="Cue" value={cue} placeholder="speech" suffix="host" list={cues ?? ['speech']} onCommit={(c) => change((d) => setActionValue(d, k, value(text, c.trim())))} />
      {cues && !cues.includes(cue) && (
        <Note tone="warn">
          {cues.length ? `The host offers ${cues.map((c) => `“${c}”`).join(', ')}, not “${cue}”.` : 'The host offers no cues: add one to ReelHost(cues: …) in app_reels/host.dart, or type the words instead.'}
        </Note>
      )}
      <Note>Written as the phone’s recogniser writes it (“842”, not “eight forty-two”). The app hears each word 0.45 s after it is said and its own code makes what follows.</Note>
    </Field>
  );
}

/** A product diagram: its form, and its settings as JSON. */
function DiagramFields({ k, v, here }: { k: ActionKey; v: unknown; here?: string }) {
  const own = isObj(v) ? v : {};
  const form = DIAGRAMS.map(([f]) => f).find((f) => f in own) ?? 'flow';
  return (
    <>
      <Field label="Form">
        <Options label="Form" value={form} options={DIAGRAMS} onChange={(f) => f !== form && change((d) => setActionValue(d, k, { [f]: diagramDefault(f, here) }))} />
      </Field>
      <Field label="Settings">
        <TextArea
          label="Settings"
          mono
          rows={8}
          value={JSON.stringify(own[form] ?? {}, null, 2)}
          onCommit={(t) => {
            try {
              const x = JSON.parse(t);
              change((d) => setActionValue(d, k, { [form]: x }));
            } catch {
              toast('Settings: not JSON yet');
            }
          }}
        />
        <Note>
          Pieces: <b>"home/PaymentRow"</b> (every match on a screen), <b>{'{"part": "home/PaymentRow", "nth": 2}'}</b>, <b>{'{"screen": "check"}'}</b> or words
          for a chip. Every form takes <b>"hold"</b> (seconds).
        </Note>
      </Field>
    </>
  );
}
