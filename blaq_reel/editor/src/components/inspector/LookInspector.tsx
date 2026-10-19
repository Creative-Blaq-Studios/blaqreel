import { toast } from 'sonner';
import { useBeats, useLooks } from '@/api/queries';
import { SOUNDS } from '@/spec/kinds';
import { lookTarget, musicFile, setEndOnBeat, setMusicFile, splitLook, wholeReelLook } from '@/spec/looks';
import { setBorrow, setLine, setReel } from '@/spec/ops';
import { clock } from '@/store/clock';
import { change, useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { LookMini } from '../looks/LookCard';
import { Button } from '../ui/button';
import { Choice, Field, Note, Options, SwitchRow, TextInput } from '../ui/fields';
import { Body, Head, useLookOptions } from './common';
import { BackgroundField } from './Background';

/** A band of the Look track: the look, where it is set, and what the whole reel borrows. */
export function LookInspector({ i }: { i: number }) {
  const plan = usePlanNow();
  const spec = useEditor((s) => s.spec)!;
  const select = useEditor((s) => s.select);
  const looks = useLooks().data?.looks ?? [];
  const { cameras, transitions } = useLookOptions();
  const m = plan?.looks[i];
  if (!plan || !m) return null;
  const look = looks.find((l) => l.id === m.look);
  const tg = lookTarget(spec, plan, i);
  const bo = (spec.borrow ?? {}) as Record<string, string>;
  const ofLooks = (what: string): [string, string][] => [['', 'Its own'], ...looks.map((l): [string, string] => [l.id, `${l.name} ${what}`])];
  const where = 'end' in tg ? "the end card's look (end.look)" : 'intro' in tg ? "the intro's look" : 'line' in tg ? `line ${tg.line + 1}'s look (lines[${tg.line}].look)` : "the reel's look (look)";
  return (
    <>
      <Head colour="var(--color-track-look)" title={look?.name ?? m.look} sub={`${m.part} · ${(m.e - m.s).toFixed(1)} s`} />
      <Body>
        <Field>
          {look && <LookMini look={look} className="rounded-[10px]" />}
          <Note>{look?.about ?? 'Not a look this BlaqReel draws: the render will refuse it. Pick one from the library.'}</Note>
        </Field>
        <Field label="Set on">
          <Note>This band comes from {where}. Pick any look in the Looks library to change it.</Note>
        </Field>
        <Field label="Borrow a move" hint="whole reel">
          <Choice label="Camera" suffix="camera" value={bo.camera ?? ''} options={cameras} onChange={(x) => change((d) => setBorrow(d, 'camera', x))} />
          <Choice label="Words" suffix="words" value={bo.reveal ?? ''} options={ofLooks('words')} onChange={(x) => change((d) => setBorrow(d, 'reveal', x))} />
          <Choice label="Type" suffix="type" value={bo.type ?? ''} options={ofLooks('type')} onChange={(x) => change((d) => setBorrow(d, 'type', x))} />
          <Choice label="Transition" suffix="transition" value={bo.transition ?? ''} options={transitions} onChange={(x) => change((d) => setBorrow(d, 'transition', x))} />
        </Field>
        <Field>
          <div className="grid grid-cols-2 gap-2">
            <Button
              onClick={() => {
                const t = clock.now();
                let li = 0;
                plan.lines.forEach((l, k) => {
                  if (t >= l.s - 0.3) li = k;
                });
                const showing = plan.looks.find((b) => t >= b.s && t < b.e)?.look ?? '';
                change((d) => splitLook(d, li, showing));
                select({ type: 'line', i: li });
                toast(`Line ${li + 1} starts a look: pick one in the library`);
              }}
            >
              New look at the playhead
            </Button>
            <Button
              onClick={() => {
                change((d) => wholeReelLook(d, m.look));
                toast(`${look?.name ?? m.look} for the whole reel (the end card keeps its own)`);
              }}
            >
              Whole reel
            </Button>
          </div>
          {'line' in tg && (
            <Button className="text-[#f87171]" onClick={() => change((d) => setLine(d, tg.line, 'look', null))}>
              Remove this change of look
            </Button>
          )}
        </Field>
        <BackgroundField />
      </Body>
    </>
  );
}

/** The music: its track, the sound, and snapping to its beats. */
export function MusicInspector() {
  const spec = useEditor((s) => s.spec)!;
  const reel = useEditor((s) => s.reel);
  const plan = usePlanNow();
  const select = useEditor((s) => s.select);
  const m = spec.music;
  const on = m !== 'none' && spec.sound !== 'effects' && spec.sound !== 'silent';
  const bt = useBeats(reel, JSON.stringify(m ?? null), on).data;
  const pb = plan?.beats;
  const endOnBeat = !!(m && typeof m === 'object' && (m as { endOnBeat?: boolean }).endOnBeat);
  const heard = !bt
    ? ''
    : bt.available
      ? `${bt.bpm?.toFixed(1)} BPM, ${bt.beatsPerBar}/4${pb ? `; ${pb.moved ?? 0} moved, music starts ${(pb.offset ?? 0).toFixed(2)} s in` : ''}`
      : (bt.reason ?? 'No beats to show.');
  return (
    <>
      <Head colour="var(--color-track-music)" title="Music" sub="whole reel" />
      <Body>
        <Field label="Track">
          <TextInput label="Track" value={musicFile(spec)} placeholder="the app's music (reel.yaml)" onCommit={(x) => change((d) => setMusicFile(d, x.trim()))} />
        </Field>
        <Field label="Sound">
          <Options label="Sound" value={String(spec.sound ?? 'all')} options={SOUNDS} onChange={(x) => change((d) => setReel(d, 'sound', x === 'all' ? null : x))} />
        </Field>
        <Field label="Beats">
          <SwitchRow checked={!!spec.beats} onChange={(v) => change((d) => setReel(d, 'beats', v ? true : null))}>
            Snap screen changes to the beat
          </SwitchRow>
          <SwitchRow checked={endOnBeat} onChange={(v) => change((d) => setEndOnBeat(d, v))}>
            A bar lands on the end card
          </SwitchRow>
          {heard && (
            <Note>
              <b>{heard}</b>
            </Note>
          )}
          <Note>Screen changes, look changes and the end card move onto a beat when one is near and the move keeps every tap before its word; the spoken words never move.</Note>
        </Field>
        <Field>
          <Button
            onClick={() => {
              change((d) => setReel(d, 'music', 'none'));
              select(null);
            }}
          >
            No music
          </Button>
          <Note>It ducks under exactly the stretches someone is speaking.</Note>
        </Field>
      </Body>
    </>
  );
}

/** A sound effect: where it comes from. */
export function SfxInspector({ i }: { i: number }) {
  const plan = usePlanNow();
  const spec = useEditor((s) => s.spec)!;
  const f = plan?.sfx[i];
  if (!f) return null;
  return (
    <>
      <Head colour="var(--color-track-sfx)" title="Effect" sub={f.sound} />
      <Body>
        <Field label="Sound" hint={f.sound}>
          <Note>
            At {f.t.toFixed(2)} s. Effects come from the actions: a tap on every tap, a whoosh on every change of screen, a chime on the end card. Move the action and its
            sound follows.
          </Note>
        </Field>
        <Field label="Sound">
          <Options label="Sound" value={String(spec.sound ?? 'all')} options={SOUNDS} onChange={(x) => change((d) => setReel(d, 'sound', x === 'all' ? null : x))} />
        </Field>
      </Body>
    </>
  );
}
