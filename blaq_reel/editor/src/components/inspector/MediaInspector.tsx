import { Trash2 } from 'lucide-react';
import { toast } from 'sonner';
import { deleteMedia, mediaName, mediaThumb, setMedia, setMediaSpan, type MediaEntry } from '@/spec/media';
import { clock, useClock } from '@/store/clock';
import { change, useEditor } from '@/store/editor';
import { Button } from '../ui/button';
import { Field, Note, Options } from '../ui/fields';
import { SliderRow } from '../ui/slider-row';
import { Body, Head } from './common';

const MOVES: [string, string][] = [
  ['none', 'Still'],
  ['pop', 'Pop'],
  ['rise', 'Rise'],
  ['float', 'Float'],
  ['drift', 'Drift'],
  ['zoom', 'Zoom'],
  ['spin', 'Spin'],
];

/** A picture or logo over the reel: when, how it comes in, in front or behind, its fit and opacity. */
export function MediaInspector({ i }: { i: number }) {
  const m = useEditor((s) => (s.spec?.media as MediaEntry[] | undefined)?.[i]);
  const select = useEditor((s) => s.select);
  const length = useClock((s) => s.length);
  if (!m) return null;
  const th = mediaThumb(m);
  const at = +(m.at ?? 0) || 0;
  const until = m.until != null ? +m.until : null;
  return (
    <>
      <Head colour="var(--color-track-media)" title={m.frames ? 'Logo' : 'Picture'} sub={mediaName(m)} />
      <Body>
        {th && (
          <Field>
            <div className={/paper|light/.test(mediaName(m)) ? 'grid h-24 place-items-center rounded-[10px] bg-[#2a2a30]' : 'grid h-24 place-items-center rounded-[10px] bg-[#e9e9ec]'}>
              <img src={th} alt="" className="max-h-20 max-w-[80%] object-contain" />
            </div>
          </Field>
        )}
        <Field label="When">
          <SliderRow label="From" value={at} min={0} max={length} step={0.05} unit=" s" onChange={(x, final) => change((d) => setMediaSpan(d, i, Math.min(x, (until ?? length) - 0.3), until ?? length), final)} />
          <SliderRow
            label="Until"
            value={until}
            rest={length}
            min={0}
            max={length}
            step={0.05}
            unit=" s"
            unset="the end"
            onChange={(x, final) => change((d) => setMediaSpan(d, i, at, Math.max(x, at + 0.3)), final)}
            onText={(t) => change((d) => setMedia(d, i, 'until', t === '' ? null : Math.max(+t, at + 0.3)))}
          />
        </Field>
        <Field label="Comes in">
          <Options
            label="Comes in"
            value={String(m.move ?? 'none')}
            options={MOVES}
            onChange={(v) => {
              change((d) => setMedia(d, i, 'move', v === 'none' ? null : v));
              clock.seek(at + 0.02);
            }}
          />
        </Field>
        <Field label="Where">
          <Options
            label="Where"
            value={m.behind ? 'behind' : ''}
            options={[
              ['', 'In front'],
              ['behind', 'Behind the screens'],
            ]}
            onChange={(v) => change((d) => setMedia(d, i, 'behind', v ? true : null))}
          />
        </Field>
        <Field label="Fit in its box">
          <Options
            label="Fit in its box"
            value={String(m.fit ?? 'contain')}
            options={[
              ['contain', 'Whole'],
              ['cover', 'Fill, cropped'],
              ['fill', 'Stretch'],
            ]}
            onChange={(v) => change((d) => setMedia(d, i, 'fit', v === 'contain' ? null : v))}
          />
        </Field>
        <Field>
          <SliderRow
            label="Opacity"
            value={Math.round((m.opacity != null ? +m.opacity : 1) * 100)}
            min={5}
            max={100}
            step={5}
            unit="%"
            onChange={(x, final) => change((d) => setMedia(d, i, 'opacity', x >= 100 ? null : x / 100), final)}
          />
        </Field>
        <Field>
          <Note>Drag it on the paused frame to place it; its corner resizes it. On the Media track, drag it in time or trim its ends.</Note>
          <Button
            className="justify-self-start text-[#f87171]"
            onClick={() => {
              change((d) => deleteMedia(d, i));
              select(null);
              toast('Removed: ⌘Z brings it back');
            }}
          >
            <Trash2 className="size-3.5" />
            Remove it
          </Button>
        </Field>
      </Body>
    </>
  );
}
