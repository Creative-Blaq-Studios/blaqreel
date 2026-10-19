import { useCatalogue, useLooks } from '@/api/queries';
import type { Format } from '@/api/types';
import { FORMAT_NAME } from '@/api/types';
import { markGet, placeGet, resetMarkPlace, setMark, setMarkPlace, setWords, textDefault } from '@/spec/marks';
import { clock } from '@/store/clock';
import { change, useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { Button } from '../ui/button';
import { ColourField } from '../ui/colour';
import { Choice, Field, Note, Options, SectionTitle, SwitchRow, TextArea, TextInput } from '../ui/fields';
import { SliderRow } from '../ui/slider-row';
import { Body, Head, useLookOptions } from './common';

type Obj = Record<string, unknown>;
const isObj = (v: unknown): v is Obj => !!v && typeof v === 'object' && !Array.isArray(v);
const WEIGHTS: [string, string][] = [
  ['', "The look's"],
  ['400', 'Regular'],
  ['500', 'Medium'],
  ['600', 'Semibold'],
  ['700', 'Bold'],
  ['800', 'Extra bold'],
  ['900', 'Black'],
];

/** Where a piece sits in this format, as percent of the frame; drag it on the preview too. */
function PlaceFields({ id }: { id: string }) {
  const spec = useEditor((s) => s.spec)!;
  const format = useEditor((s) => s.format);
  const p = placeGet(spec, id, format);
  const num = (k: string) => (typeof p[k] === 'number' ? (p[k] as number) : null);
  return (
    <Field label="Place" hint={`${FORMAT_NAME[format]} · % of the frame`}>
      <SliderRow label="Across" value={num('dx')} rest={0} min={-50} max={50} step={0.5} unit="%" unset="where the look puts it" onChange={(x, final) => change((d) => setMarkPlace(d, id, format, 'dx', x), final)} />
      <SliderRow label="Down" value={num('dy')} rest={0} min={-50} max={50} step={0.5} unit="%" unset="where the look puts it" onChange={(x, final) => change((d) => setMarkPlace(d, id, format, 'dy', x), final)} />
      <Button size="sm" className="justify-self-start" onClick={() => change((d) => resetMarkPlace(d, id, format))}>
        Back to the look's place
      </Button>
      <Note>Or drag it on the preview (paused).</Note>
    </Field>
  );
}

/** A text's style: size, weight, colour and accent, width and plate. */
function TextFields({ id }: { id: string }) {
  const spec = useEditor((s) => s.spec)!;
  const format = useEditor((s) => s.format);
  const o = markGet(spec, id);
  const p = placeGet(spec, id, format);
  return (
    <>
      <Field>
        <SliderRow
          label="Size"
          value={typeof o.size === 'number' ? o.size : null}
          rest={textDefault(id, format)}
          min={10}
          max={200}
          step={1}
          unset={`${textDefault(id, format)} · the look's`}
          onChange={(x, final) => change((d) => setMark(d, id, 'size', x), final)}
        />
      </Field>
      <Field label="Weight">
        <Choice label="Weight" value={o.weight ? String(o.weight) : ''} options={WEIGHTS} onChange={(x) => change((d) => setMark(d, id, 'weight', x ? +x : null))} />
      </Field>
      <ColourField label="Colour" value={o.color as string | undefined} onChange={(v, final) => change((d) => setMark(d, id, 'color', v || null), final)} />
      {id !== 'end.url' && <ColourField label="Accent" value={o.accent as string | undefined} onChange={(v, final) => change((d) => setMark(d, id, 'accent', v || null), final)} />}
      <Field>
        <SliderRow
          label="Width"
          value={typeof p.width === 'number' ? p.width : null}
          rest={90}
          min={20}
          max={100}
          step={1}
          unit="%"
          unset="90% · the look's"
          onChange={(x, final) => change((d) => setMarkPlace(d, id, format, 'width', x), final)}
        />
      </Field>
      <Field label="Plate">
        <Options
          label="Plate"
          value={String(o.plate ?? '')}
          options={[
            ['', "The look's"],
            ['none', 'None'],
            ['soft', 'Soft'],
            ['solid', 'Solid'],
          ]}
          onChange={(x) => change((d) => setMark(d, id, 'plate', x))}
        />
      </Field>
      <PlaceFields id={id} />
    </>
  );
}

/** A logo: which, its size, whether it zooms in, and where. */
function LogoFields({ id, sec }: { id: string; sec: 'open' | 'end' }) {
  const spec = useEditor((s) => s.spec)!;
  const { data: cat } = useCatalogue();
  const o = markGet(spec, id);
  const logos = Object.keys(cat?.logos ?? {});
  const owner = (isObj(spec[sec]) ? spec[sec] : {}) as Obj;
  const cur = owner.logo === null || owner.logo === 'none' ? 'none' : String(owner.logo ?? (sec === 'end' ? 'wordmark' : ''));
  const setSec = (fn: (o: Obj) => void) =>
    change((d) => {
      const x = (isObj(d[sec]) ? d[sec] : (d[sec] = {})) as Obj;
      fn(x);
    });
  return (
    <>
      <Field label="Logo">
        <Choice label="Logo" value={cur} options={[['none', 'None'], ...logos.map((x): [string, string] => [x, x])]} onChange={(x) => setSec((s) => void (s.logo = x === 'none' ? null : x))} />
      </Field>
      <Field>
        <SliderRow
          label="Size"
          value={typeof o.logoScale === 'number' ? o.logoScale : null}
          rest={1}
          min={0.3}
          max={2.5}
          step={0.05}
          unit="×"
          unset="1×"
          onChange={(x, final) => change((d) => setMark(d, id, 'logoScale', x === 1 ? null : x), final)}
        />
      </Field>
      <Field>
        <SwitchRow checked={owner.entrance === 'zoom'} onChange={(v) => setSec((s) => (v ? (s.entrance = 'zoom') : delete s.entrance))}>
          Zooms in as it arrives
        </SwitchRow>
      </Field>
      <PlaceFields id={id} />
    </>
  );
}

/** The spoken words, for the whole reel: the look places them; these move, size and colour them. */
export function SpokenWordsInspector() {
  const spec = useEditor((s) => s.spec)!;
  const format = useEditor((s) => s.format);
  const o = markGet(spec, 'words');
  const p = placeGet(spec, 'words', format);
  return (
    <>
      <Head colour="var(--color-track-words)" title="Spoken words" sub={`whole reel · ${FORMAT_NAME[format]}`} />
      <Body>
        <Field>
          <SliderRow label="Size" value={typeof o.scale === 'number' ? o.scale : null} rest={1} min={0.5} max={2.5} step={0.05} unit="×" unset="1×" onChange={(x, final) => change((d) => setMark(d, 'words', 'scale', x === 1 ? null : x), final)} />
        </Field>
        <Field label="Weight">
          <Choice label="Weight" value={o.weight ? String(o.weight) : ''} options={WEIGHTS} onChange={(x) => change((d) => setMark(d, 'words', 'weight', x ? +x : null))} />
        </Field>
        <ColourField label="Colour" value={Array.isArray(o.color) ? (o.color[0] as string) : (o.color as string | undefined)} onChange={(v, final) => change((d) => setWords(d, 'color', v || null), final)} />
        <ColourField label="Highlight" none value={o.marker as string | false | undefined} onChange={(v, final) => change((d) => setWords(d, 'marker', v === false ? false : v || null), final)} />
        <ColourField label="Box behind the words" none value={o.plate as string | false | undefined} onChange={(v, final) => change((d) => setWords(d, 'plate', v === false ? false : v || null), final)} />
        <Field>
          <SliderRow
            label="Width"
            value={typeof p.width === 'number' ? p.width : null}
            rest={90}
            min={20}
            max={100}
            step={1}
            unit="%"
            unset="90% · the look's"
            onChange={(x, final) => change((d) => setMarkPlace(d, 'words', format, 'width', x), final)}
          />
        </Field>
        <PlaceFields id="words" />
        <Note>The look sets where the spoken line sits; these move and size it from there, in words.</Note>
      </Body>
    </>
  );
}

/** The intro: its lines, how they arrive, how long, the logo, and every piece's place and style. */
export function IntroInspector() {
  const spec = useEditor((s) => s.spec)!;
  const plan = usePlanNow();
  const { data: cat } = useCatalogue();
  const o = isObj(spec.open) ? (spec.open as Obj) : null;
  const setOpen = (fn: (x: Obj) => void, final = true) =>
    change((d) => {
      const x = (isObj(d.open) ? d.open : (d.open = {})) as Obj;
      fn(x);
    }, final);
  if (!o)
    return (
      <>
        <Head colour="var(--color-accent)" title="Intro" sub="none" />
        <Body>
          <Note>No intro: the reel opens on its first line.</Note>
          <Button variant="primary" className="mt-3" onClick={() => change((d) => void (d.open = { logo: Object.keys(cat?.logos ?? {})[0] ?? 'mark', lines: [] }))}>
            Add an intro
          </Button>
        </Body>
      </>
    );
  const lines = Array.isArray(o.lines) ? (o.lines as string[]) : [];
  return (
    <>
      <Head colour="var(--color-accent)" title="Intro" sub={`${(plan?.intro ?? 0).toFixed(1)} s`} />
      <Body>
        <Field label="Lines" hint="one a line · {braces} for the accent">
          <TextArea label="Intro lines" value={lines.join('\n')} onCommit={(x) => setOpen((s) => void (s.lines = x.split('\n').map((l) => l.trim()).filter(Boolean)))} />
        </Field>
        <Field label="They arrive">
          <Options
            label="They arrive"
            value={String(o.reveal ?? '')}
            options={[
              ['', "The look's"],
              ['words', 'Words'],
              ['letters', 'Letters'],
              ['typewriter', 'Typed'],
              ['fade', 'Fade'],
            ]}
            onChange={(x) => setOpen((s) => (x ? (s.reveal = x) : delete s.reveal))}
          />
        </Field>
        <Field>
          <SliderRow
            label="Length"
            value={typeof o.length === 'number' ? o.length : null}
            rest={plan?.intro || 3}
            min={1.2}
            max={12}
            step={0.1}
            unit=" s"
            unset="by its lines"
            onChange={(x, final) => setOpen((s) => void (s.length = x), final)}
            onText={(t) => setOpen((s) => (t === '' ? delete s.length : (s.length = +t)))}
          />
          <SliderRow
            label="The logo holds for"
            value={typeof o.logoFor === 'number' ? o.logoFor : null}
            rest={2}
            min={0.6}
            max={8}
            step={0.1}
            unit=" s"
            unset="2 s"
            onChange={(x, final) => setOpen((s) => (x === 2 ? delete s.logoFor : (s.logoFor = x)), final)}
          />
          <Note>The lines share the time before the logo; the logo holds its own at the end.</Note>
        </Field>
        <SectionTitle>The words</SectionTitle>
        <TextFields id="open.lines" />
        <SectionTitle>The logo</SectionTitle>
        <LogoFields id="open.logo" sec="open" />
        <Field>
          <Button
            className="text-[#f87171]"
            onClick={() =>
              change((d) => {
                delete d.open;
              })
            }
          >
            Remove the intro
          </Button>
        </Field>
      </Body>
    </>
  );
}

/** Looks whose end card is the Glass card, where the line, the address and what is behind them have settings. */
const GLASS_END = ['clean', 'glass', 'story', 'steps', 'type', 'bleed', 'spot', 'pills', 'words', 'hero'];

/** The end card: its words, the logo, the address, the look, the button, and every piece's place and style. */
export function EndInspector() {
  const spec = useEditor((s) => s.spec)!;
  const plan = usePlanNow();
  const looks = useLooks().data?.looks ?? [];
  const { looksOr } = useLookOptions();
  const end = (isObj(spec.end) ? spec.end : {}) as Obj;
  const lk = String(end.look ?? plan?.looks[plan.looks.length - 1]?.look ?? '');
  const glassy = !lk || GLASS_END.includes(lk);
  const cta = isObj(end.cta) ? String(end.cta.text ?? '') : String(end.cta ?? '');
  const setEnd = (fn: (x: Obj) => void, final = true) =>
    change((d) => {
      const x = (isObj(d.end) ? d.end : (d.end = {})) as Obj;
      fn(x);
    }, final);
  const name = looks.find((l) => l.id === lk)?.name ?? lk;
  return (
    <>
      <Head colour="var(--color-track-scene)" title="End card" sub={end.off ? 'off' : name} />
      <Body>
        <Field label="Closing line">
          <TextInput label="Closing line" value={String(end.line ?? '')} placeholder="Spend, say it, done." onCommit={(x) => setEnd((e) => void (e.line = x))} />
        </Field>
        <Field label="Address">
          <TextInput
            label="Address"
            value={typeof end.url === 'string' ? end.url : ''}
            placeholder={end.url === false ? 'none' : "the kit's address"}
            onCommit={(x) => setEnd((e) => (x.trim() ? (e.url = x.trim()) : delete e.url))}
          />
          <SwitchRow checked={end.url !== false} onChange={(v) => setEnd((e) => (v ? delete e.url : (e.url = false)))}>
            Show an address
          </SwitchRow>
        </Field>
        <Field label="Look">
          <Choice label="End card look" value={String(end.look ?? '')} options={looksOr('Keep the look before')} onChange={(x) => setEnd((e) => (x ? (e.look = x) : delete e.look))} />
          <Note>
            A <b>go: "end"</b> action on the last line brings it in.
          </Note>
        </Field>
        <Field label="Button">
          <TextInput label="Button" value={cta} placeholder="Get the app (empty: none)" onCommit={(x) => setEnd((e) => (x.trim() ? (e.cta = x.trim()) : delete e.cta))} />
        </Field>
        <Field>
          <SwitchRow checked={!!end.morph} onChange={(v) => setEnd((e) => (v ? (e.morph = true) : delete e.morph))}>
            The phone folds into the logo
          </SwitchRow>
        </Field>
        <SectionTitle>The logo</SectionTitle>
        <LogoFields id="end.logo" sec="end" />
        {glassy ? (
          <>
            <SectionTitle>The closing line</SectionTitle>
            <TextFields id="end.line" />
            <SectionTitle>The address</SectionTitle>
            <TextFields id="end.url" />
            <SectionTitle>Behind it</SectionTitle>
            <Field>
              <SwitchRow checked={end.fan !== false} onChange={(v) => setEnd((e) => (v ? delete e.fan : (e.fan = false)))}>
                The reel's screens fanned behind
              </SwitchRow>
              <SliderRow label="Their blur" value={typeof end.blur === 'number' ? end.blur : null} rest={2} min={0} max={4} step={0.1} unset="2" onChange={(x, final) => setEnd((e) => void (e.blur = x), final)} />
            </Field>
          </>
        ) : (
          <Note>{name} draws its own end card: the closing line's and address's style, the fan and the blur are Glass-card settings. The logo moves and sizes in every look.</Note>
        )}
        <Field>
          <SwitchRow checked={!!end.off} onChange={(v) => setEnd((e) => (v ? (e.off = true) : delete e.off))}>
            No end card
          </SwitchRow>
        </Field>
        {plan && (
          <Button size="sm" onClick={() => clock.seek(plan.scenes[plan.scenes.length - 1].s + 1)}>
            Go to the end card
          </Button>
        )}
      </Body>
    </>
  );
}

export type MarkId = string;
export const markInspectorFor = (id: string): 'intro' | 'end' | 'words' => (id.startsWith('open.') ? 'intro' : id.startsWith('end.') ? 'end' : 'words');
export type { Format };
