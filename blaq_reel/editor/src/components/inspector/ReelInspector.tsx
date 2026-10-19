import { FORMAT_NAME, FORMATS, type Format } from '@/api/types';
import { ARCS, PROVIDERS, SOUNDS, TIMINGS } from '@/spec/kinds';
import { setFormatLook, setReel, setVoice } from '@/spec/ops';
import { change, useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { Choice, Field, Note, Options, TextInput } from '../ui/fields';
import { SliderRow } from '../ui/slider-row';
import { Body, Head, useLookOptions } from './common';
import { TakeField } from './Voicing';
import { BackgroundField, GroundFields } from './Background';
import { groundGet } from '@/spec/ground';
import { Button } from '../ui/button';

type Voice = { provider?: string; voice?: string; audio?: string; pace?: number; speed?: number; tone?: string };

/** With nothing selected: the reel's own settings. */
export function ReelInspector() {
  const reel = useEditor((s) => s.reel);
  const s = useEditor((st) => st.spec)!;
  const setFormat = useEditor((st) => st.setFormat);
  const select = useEditor((st) => st.select);
  const plan = usePlanNow();
  const { looksOr } = useLookOptions();
  const v = (s.voice ?? {}) as Voice;
  const timing = String(s.timing ?? 'voice');
  const read = timing === 'read';
  const length = plan?.length ?? 0;
  const fitted = typeof s.length === 'number' ? s.length : null;
  const prov = v.provider ?? (v.audio ? 'file' : 'kokoro');
  const P = PROVIDERS.find((x) => x.p === prov) ?? PROVIDERS[0];
  const formats = (s.formats ?? {}) as Record<string, { look?: string }>;

  return (
    <>
      <Head colour="var(--color-accent)" title="Reel" sub={reel} />
      <Body>
        <Field label="Pieces">
          <div className="grid grid-cols-3 gap-1.5">
            <Button size="sm" onClick={() => select({ type: 'mark', id: 'open.lines' })}>
              Intro
            </Button>
            <Button size="sm" onClick={() => select({ type: 'mark', id: 'words' })}>
              Spoken words
            </Button>
            <Button size="sm" onClick={() => select({ type: 'mark', id: 'end.line' })}>
              End card
            </Button>
          </div>
          <Note>Or click one on the paused preview to pick it, and drag it to move it.</Note>
        </Field>
        <Field label="Arc">
          <Choice label="Arc" value={String(s.arc ?? 'walkthrough')} options={ARCS} onChange={(x) => change((d) => setReel(d, 'arc', x))} />
        </Field>
        <Field label="Timing" hint={plan?.timing.source}>
          <Options label="Timing" value={timing} options={TIMINGS} onChange={(x) => change((d) => setReel(d, 'timing', x))} />
        </Field>
        {read ? (
          <Field label="Length" hint={fitted ? 'fitted' : 'by its pace'}>
            <SliderRow
              label="Fit to"
              value={fitted}
              rest={+length.toFixed(1)}
              min={5}
              max={Math.max(120, fitted ?? 0)}
              step={0.5}
              unit=" s"
              unset={`${length.toFixed(1)} s · by its pace`}
              onChange={(x, final) => change((d) => setReel(d, 'length', x), final)}
              onText={(t) => change((d) => setReel(d, 'length', t === '' ? null : Math.max(5, +t)))}
            />
            <Note>{fitted ? `Fitted to ${fitted} s, whatever you change. Empty it to let the pace set the length.` : 'Set a length to fit the reel to it: the reading pace follows. The intro and end card are in it.'}</Note>
          </Field>
        ) : (
          <Field label="Length" hint={`${length.toFixed(1)} s · ${(s.lines ?? []).length} lines`}>
            <Note>Set by the voice.</Note>
          </Field>
        )}
        <Field label="Voice">
          <Choice
            label="Voice provider"
            value={prov}
            options={PROVIDERS.map((x) => [x.p, x.n + (x.warn ? ' · drafts only' : '')])}
            // A voice belongs to its provider: switching drops it (and the model).
            onChange={(x) =>
              change((d) => {
                setVoice(d, 'provider', x);
                setVoice(d, 'voice', null);
                setVoice(d, 'model', null);
              })
            }
          />
          <TextInput label="Voice" value={v.voice ?? ''} placeholder={P.voices[0] ?? 'voice id'} list={P.voices} suffix="voice" onCommit={(x) => change((d) => setVoice(d, 'voice', x.trim()))} />
          {(prov === 'file' || timing === 'audio') && (
            <TextInput label="Recording" value={v.audio ?? ''} placeholder="app_reels/voice/recording.wav" suffix="file" onCommit={(x) => change((d) => setVoice(d, 'audio', x.trim()))} />
          )}
          <Note tone={P.warn ? 'warn' : undefined}>{P.d}</Note>
        </Field>
        {!(read && fitted) && (
          <Field>
            <SliderRow
              label="Pace"
              value={v.pace ?? null}
              rest={150}
              min={read ? 60 : 100}
              max={read ? 400 : 210}
              step={5}
              unit=" wpm"
              unset="150 wpm"
              onChange={(x, final) => change((d) => setVoice(d, 'pace', x), final)}
            />
          </Field>
        )}
        <Field>
          <SliderRow
            label="Speed"
            value={v.speed ?? null}
            rest={1}
            min={0.7}
            max={1.4}
            step={0.05}
            unit="×"
            unset="1×"
            onChange={(x, final) => change((d) => setVoice(d, 'speed', x === 1 ? null : x), final)}
          />
        </Field>
        <TakeField />
        <Field label="Tone">
          <TextInput label="Tone" value={v.tone ?? ''} placeholder="warm, unhurried" onCommit={(x) => change((d) => setVoice(d, 'tone', x.trim()))} />
        </Field>
        <Field label="Look">
          <Choice label="Look" value={String(s.look ?? '')} options={looksOr('Default')} onChange={(x) => change((d) => setReel(d, 'look', x))} />
          <Note>Lines can change look from where they start: select a line or a scene.</Note>
        </Field>
        <Field label="A look per format">
          {FORMATS.map((f) => (
            <Choice
              key={f}
              label={`Look for ${FORMAT_NAME[f]}`}
              suffix={FORMAT_NAME[f]}
              value={formats[f]?.look ?? ''}
              options={looksOr('Same as the reel')}
              onChange={(x) => change((d) => setFormatLook(d, f, x))}
            />
          ))}
        </Field>
        <Field label="Format">
          <Options
            label="Format"
            value={String(s.format ?? 'wide')}
            options={FORMATS.map((f) => [f, FORMAT_NAME[f]])}
            onChange={(x) => {
              change((d) => setReel(d, 'format', x));
              setFormat(x as Format);
            }}
          />
        </Field>
        <Field label="Sound">
          <Options label="Sound" value={String(s.sound ?? 'all')} options={SOUNDS} onChange={(x) => change((d) => setReel(d, 'sound', x === 'all' ? null : x))} />
        </Field>
        <BackgroundField />
        {!groundGet(s) && <GroundFields />}
      </Body>
    </>
  );
}
