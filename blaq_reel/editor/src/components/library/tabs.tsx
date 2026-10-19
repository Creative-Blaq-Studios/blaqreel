import { Activity, ArrowLeftRight, Mic, Music, Search } from 'lucide-react';
import { useState, type ReactNode } from 'react';
import { create } from 'zustand';
import { api } from '@/api/client';
import { useClock } from '@/store/clock';
import { toast } from 'sonner';
import { useLooks } from '@/api/queries';
import type { Look, Plan, Spec } from '@/api/types';
import { cn } from '@/lib/cn';
import { KINDS, PROVIDERS, SOUNDS } from '@/spec/kinds';
import { applyLook, lookTarget, musicFile, setMusicFile, targetName, type LookTarget } from '@/spec/looks';
import { addAction, anchorsOf, defaultFor, lineAtCut, lineBorrowAt, setBorrow, setLinesBorrow, setReel, setVoice, type ActionKey } from '@/spec/ops';
import { clock } from '@/store/clock';
import { change, useEditor, type Selection } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { LookCard } from '../looks/LookCard';
import { Button } from '../ui/button';
import { Note, Options, SectionTitle, TextInput } from '../ui/fields';
import { SliderRow } from '../ui/slider-row';
import { scopeOf } from './scope';

const MOVE_NAMES: Record<string, string> = {
  push: 'push',
  morph: 'morph',
  zoomThrough: 'zoom through',
  cut: 'cut',
  fly: 'fly through',
  spoken: 'words light as said',
  type: 'typed',
  mask: 'masked',
  swap: 'colour swap',
  beside: 'line beside the phone',
  plate: 'line on a plate',
  pill: 'caption pill',
  cards: 'word cards',
  over: 'over the screen',
};

/** A row in a library list: an icon, a name and a line, a thing on the right. */
function Row({ icon, title, sub, on, onClick, right, testid }: { icon: ReactNode; title: ReactNode; sub?: ReactNode; on?: boolean; onClick?: () => void; right?: ReactNode; testid?: string }) {
  return (
    <button
      onClick={onClick}
      data-testid={testid}
      className={cn('mb-2 grid w-full grid-cols-[34px_minmax(0,1fr)_auto] items-center gap-2.5 rounded-[10px] border border-transparent bg-panel2 p-[9px] text-left hover:border-line2', on && 'border-accent hover:border-accent')}
    >
      <span className="grid size-[34px] place-items-center rounded-[9px] bg-panel3 text-ink2">{icon}</span>
      <span className="min-w-0">
        <b className="block text-[13px] font-semibold">{title}</b>
        {sub && <small className="block text-[11.5px] text-ink3">{sub}</small>}
      </span>
      {right ?? <span />}
    </button>
  );
}

/* ---------- Looks ---------- */

/** Where a look picked in the library goes: the band or line selected, else the band at the playhead. */
function lookTargetNow(spec: Spec, plan: Plan, sel: Selection | null): LookTarget {
  if (sel?.type === 'look') return lookTarget(spec, plan, sel.i);
  if (sel?.type === 'line') return { line: sel.i };
  const t = clock.now();
  const bi = plan.looks.findIndex((m) => t >= m.s && t < m.e);
  return bi >= 0 ? lookTarget(spec, plan, bi) : { reel: true };
}

const FILTERS = ['All', 'Packs', 'New', 'Light', 'Dark'];

export function LooksTab() {
  const looks = useLooks().data?.looks ?? [];
  const plan = usePlanNow();
  const spec = useEditor((s) => s.spec);
  const sel = useEditor((s) => s.selection);
  const [filter, setFilter] = useState('All');
  const [q, setQ] = useState('');
  if (!plan || !spec) return null;
  const target = lookTargetNow(spec, plan, sel);
  const cur = sel?.type === 'look' ? plan.looks[sel.i]?.look : sel?.type === 'line' ? spec.lines?.[sel.i]?.look : null;
  const list = looks.filter(
    (l) =>
      (filter === 'All' || (filter === 'Packs' && l.origin === 'pack') || (filter === 'New' && l.origin !== 'pack') || (filter === 'Dark' && l.preview?.dark) || (filter === 'Light' && !l.preview?.dark)) &&
      (!q || `${l.name} ${l.about}`.toLowerCase().includes(q.toLowerCase())),
  );
  const pick = (l: Look) => {
    change((d) => applyLook(d, target, l.id));
    toast(`${l.name}: ${targetName(target)}`);
  };
  const real = useRealFrames();
  return (
    <>
      <SearchBox value={q} onChange={setQ} placeholder="Search looks" />
      <div className="my-2.5 flex flex-wrap gap-1">
        {FILTERS.map((f) => (
          <button key={f} onClick={() => setFilter(f)} className={cn('rounded-[8px] bg-panel2 px-2.5 py-[5px] text-xs text-ink2', f === filter && 'bg-panel3 text-ink shadow-[inset_0_0_0_1px_var(--color-line2)]')}>
            {f}
          </button>
        ))}
      </div>
      <Note>
        Applies to <b>{targetName(target)}</b>. Select a band on the Look track, or a line, to choose where a look goes.
      </Note>
      <div className="mt-2 flex items-center gap-2">
        <Button size="sm" disabled={real.running} onClick={() => void real.draw(list)}>
          Real frames at {real.t.toFixed(2)} s
        </Button>
        <span className="min-w-0 truncate text-xs text-ink3">{real.note}</span>
      </div>
      <div className="mt-2.5 grid grid-cols-[repeat(auto-fill,minmax(124px,1fr))] gap-2.5">
        {list.map((l) => (
          <LookCard key={l.id} look={l} on={cur === l.id} onPick={() => pick(l)} frame={real.frame(l.id)} />
        ))}
      </div>
    </>
  );
}

function SearchBox({ value, onChange, placeholder }: { value: string; onChange: (v: string) => void; placeholder: string }) {
  return (
    <label className="flex items-center gap-2 rounded-[10px] bg-panel2 px-2.5 text-[13px] text-ink3">
      <Search className="size-3.5 flex-none" />
      <input type="search" value={value} onChange={(e) => onChange(e.target.value)} placeholder={placeholder} aria-label={placeholder} className="min-w-0 flex-1 border-0 bg-transparent py-2 text-ink outline-0" />
    </label>
  );
}

/** The playhead's moment in each look, drawn by the renderer one after another, kept per save. */
const useLookFrames = create<{ frames: Record<string, string>; running: boolean; note: string }>(() => ({ frames: {}, running: false, note: '' }));

function useRealFrames() {
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const saved = useEditor((s) => s.saved);
  const t = Math.round(useClock((s) => s.t) * 100) / 100;
  const { frames, running, note } = useLookFrames();
  const key = (id: string) => `${saved}|${format}|${t}|${id}`;
  return {
    t,
    running,
    note,
    frame: (id: string) => frames[key(id)],
    draw: async (looks: Look[]) => {
      if (!reel) return;
      const todo = looks.filter((l) => !frames[key(l.id)]);
      useLookFrames.setState({ running: true });
      for (const [n, l] of todo.entries()) {
        useLookFrames.setState({ note: `Drawing ${l.name}, ${n + 1} of ${todo.length}…` });
        try {
          const r = await api.lookFrame(reel, format, t, l.id);
          if (r.ok && r.url) useLookFrames.setState((s) => ({ frames: { ...s.frames, [key(l.id)]: r.url! } }));
        } catch {
          // That look stays a thumbnail.
        }
      }
      useLookFrames.setState({ running: false, note: 'Every look at this moment, as it will render.' });
    },
  };
}

/* ---------- Borrows ---------- */

/** What [key] is borrowed from where a borrow would go now. */
function borrowNow(spec: Spec, plan: Plan, sel: Selection | null, key: string): string {
  const sc = scopeOf(sel, plan);
  if (!sc) return String((spec.borrow as Record<string, string> | undefined)?.[key] ?? '');
  const at = key === 'transition' && sel?.type === 'scene' ? lineAtCut(plan, sel.i) : sc.first;
  return lineBorrowAt(spec, at)[key] ?? '';
}

/** Borrows [key] from look [v] where it would go now; says where. */
function borrowHere(plan: Plan, sel: Selection | null, key: string, v: string): string {
  const sc = scopeOf(sel, plan);
  if (!sc) {
    change((d) => setBorrow(d, key, v));
    return 'the whole reel';
  }
  const at = key === 'transition' && sel?.type === 'scene' ? lineAtCut(plan, sel.i) : null;
  change((d) => (at != null ? setLinesBorrow(d, at, at, key, v) : setLinesBorrow(d, sc.first, sc.last, key, v)));
  return sc.name;
}

/* ---------- Motion ---------- */

export function MotionTab() {
  const looks = useLooks().data?.looks ?? [];
  const plan = usePlanNow();
  const spec = useEditor((s) => s.spec);
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  if (!plan || !spec) return null;
  const sc = scopeOf(sel, plan);
  const add = (kind: string) => {
    const li = sel?.type === 'line' ? sel.i : sel?.type === 'action' ? sel.key.line : null;
    if (li == null) return toast('Select a line first');
    const an = anchorsOf(String(spec.lines?.[li]?.say ?? ''));
    if (!an.length) return toast('That line has no [anchor] yet');
    const t = clock.now();
    const at = plan.lines[li]?.anchors.find((x) => t >= x.s - 0.1 && t <= x.e + 0.1)?.label ?? an[0];
    let key: ActionKey | null = null;
    useEditor.getState().edit((d) => {
      key = addAction(d, li, at, kind, defaultFor(kind, { anchor: at, here: String(spec.lines?.[li]?.screen ?? ''), screens: plan.scenes.map((x) => x.screen) }));
    });
    if (!key) return toast(`“${at}” already has a ${kind}`);
    select({ type: 'action', key });
    toast(`${KINDS[kind][0]} added on “${at}”`);
  };
  const cam = borrowNow(spec, plan, sel, 'camera');
  const tr = borrowNow(spec, plan, sel, 'transition');
  return (
    <>
      <SectionTitle>Actions on a word</SectionTitle>
      {Object.entries(KINDS).map(([k, [n, d]]) => (
        <Row key={k} icon={<Activity className="size-4" />} title={n} sub={d} onClick={() => add(k)} right={<Badge>add</Badge>} testid={`add-${k}`} />
      ))}
      <Note>With a line selected, adds the action on the anchor at the playhead (or its first).</Note>
      <SectionTitle>
        Camera, from a look <span className="opacity-60">· {sc ? sc.name : 'whole reel'}</span>
      </SectionTitle>
      {looks.map((l) => (
        <Row
          key={l.id}
          icon={<Activity className="size-4" />}
          title={`${l.name}'s camera`}
          sub="borrow.camera"
          on={cam === l.id}
          onClick={() => toast(`Camera: ${borrowHere(plan, sel, 'camera', cam === l.id ? '' : l.id)}`)}
        />
      ))}
      <SectionTitle>Transitions, from a look</SectionTitle>
      {looks.map((l) => (
        <Row
          key={l.id}
          icon={<ArrowLeftRight className="size-4" />}
          title={`${l.name}: ${MOVE_NAMES[l.moves?.transition ?? ''] ?? l.moves?.transition ?? ''}`}
          sub="between scenes · borrow.transition"
          on={tr === l.id}
          onClick={() => toast(`Transition: ${borrowHere(plan, sel, 'transition', tr === l.id ? '' : l.id)}`)}
        />
      ))}
      <Note>Select a scene or a line to borrow for it alone; with nothing selected it is for the whole reel.</Note>
    </>
  );
}

function Badge({ children }: { children: ReactNode }) {
  return <span className="rounded-[5px] bg-panel3 px-1.5 py-[3px] font-mono text-[9.5px] font-semibold tracking-[.06em] text-ink2 uppercase">{children}</span>;
}

/* ---------- Text styles ---------- */

/** The ways looks bring words in; picking one borrows that look's reveal, type and captions. */
const TEXT_STYLES: Record<string, [string, string, string, string]> = {
  clean: ['Karaoke line', 'The spoken line, its words lighting as they are said', 'background:#F1F1F3;color:#17181A', '<b style="opacity:.3">Tap</b> <b>the mic</b>'],
  pills: ['Caption pill', 'A coloured pill for each line of the voice', 'background:#fff5f3', '<span style="background:#e44332;color:#fff;padding:3px 8px;border-radius:8px;font-size:11px">Take a photo</span>'],
  steps: ['Step card', 'The step number and the instruction', 'background:#F7F5EF;color:#17181A', '<span style="font-size:9px;color:#2a6be0">STEP 3</span><br>Tap <span style="color:#2a6be0">Save</span>'],
  kinetic: ['Kinetic', 'Word by word, the key one in the accent', 'background:#F1F1F3;color:#17181A', 'Spend, <span style="background:#FFD97A">say it</span>'],
  wall: ['Type wall', 'Big repeated type, masked reveals', 'background:#1d39ff;color:#b8fff0', 'TYPE/<br>WALL'],
  violet: ['Typed headline', 'Typed with a caret, then glowing pills', 'background:#0e0718;color:#fff', 'Still typing<span style="color:#c084fc">|</span>'],
};

export function textStyles(looks: Look[]) {
  return looks.map((l) => {
    const t = TEXT_STYLES[l.id];
    return t
      ? { id: l.id, name: t[0], about: t[1], style: t[2], sample: t[3] }
      : {
          id: l.id,
          name: l.name,
          about: [MOVE_NAMES[l.moves?.captions ?? ''], MOVE_NAMES[l.moves?.reveal ?? '']].filter(Boolean).join(', '),
          style: `background:${l.preview?.ground ?? '#F1F1F3'};color:${l.preview?.ink ?? '#17181A'}`,
          sample: l.name.replace(/[<>&]/g, ''),
        };
  });
}

export function TextTab() {
  const looks = useLooks().data?.looks ?? [];
  const plan = usePlanNow();
  const spec = useEditor((s) => s.spec);
  const sel = useEditor((s) => s.selection);
  if (!plan || !spec) return null;
  const cur = borrowNow(spec, plan, sel, 'reveal');
  const sc = scopeOf(sel, plan);
  const pick = (id: string) => {
    for (const k of ['reveal', 'type']) borrowHere(plan, sel, k, id);
    const w = borrowHere(plan, sel, 'captions', id);
    if (id) toast(`Words: ${textStyles(looks).find((x) => x.id === id)?.name ?? id} (${w})`);
  };
  return (
    <>
      {textStyles(looks).map((t) => (
        <button
          key={t.id}
          onClick={() => pick(t.id)}
          className={cn('mb-2 grid w-full grid-cols-[86px_minmax(0,1fr)] items-center gap-2.5 rounded-[10px] border border-transparent bg-panel2 p-[9px] text-left hover:border-line2', cur === t.id && 'border-accent hover:border-accent')}
        >
          <span
            className="grid h-[54px] place-items-center rounded-[8px] p-1 text-center text-[13px] leading-tight font-bold"
            style={Object.fromEntries(t.style.split(';').filter(Boolean).map((x) => x.split(':').map((y) => y.trim())).map(([k, v]) => [k.replace(/-(\w)/g, (_, c: string) => c.toUpperCase()), v]))}
            dangerouslySetInnerHTML={{ __html: t.sample }}
          />
          <span className="min-w-0">
            <b className="block text-[13px] font-semibold">{t.name}</b>
            <small className="block text-[11.5px] text-ink3">{t.about}</small>
          </span>
        </button>
      ))}
      <Note>Borrows that look's way of bringing words in and setting them, for {sc ? sc.name : 'the whole reel'}.</Note>
      {cur && (
        <Button size="sm" className="mt-2" onClick={() => pick('')}>
          Use the look's own
        </Button>
      )}
    </>
  );
}

/* ---------- Voices ---------- */

export function VoicesTab() {
  const voice = useEditor((s) => s.spec?.voice);
  const v = (voice ?? {}) as { provider?: string; voice?: string; audio?: string; pace?: number };
  const plan = usePlanNow();
  const cur = v.provider ?? (v.audio ? 'file' : 'kokoro');
  const take = plan?.studio?.take;
  return (
    <>
      {PROVIDERS.map((x) => (
        <Row
          key={x.p}
          icon={<Mic className="size-4" />}
          title={x.n}
          sub={<span className={x.warn ? 'text-warn' : ''}>{x.d}</span>}
          on={cur === x.p}
          onClick={() =>
            change((d) => {
              setVoice(d, 'provider', x.p);
              const now = (d.voice as { voice?: string } | undefined)?.voice;
              if (x.voices.length && !x.voices.includes(now ?? '')) setVoice(d, 'voice', x.voices[0]);
              if (!x.voices.length && x.p !== 'elevenlabs') setVoice(d, 'voice', null);
            })
          }
          right={<Badge>{cur === x.p ? 'in use' : 'use'}</Badge>}
        />
      ))}
      <SectionTitle>Pace</SectionTitle>
      <SliderRow label="Pace" value={v.pace ?? null} rest={150} min={100} max={210} step={5} unit=" wpm" unset="150 wpm" onChange={(x, final) => change((d) => setVoice(d, 'pace', x), final)} />
      <Note>Words a minute: the estimate before a voice, and the target in the voice script.</Note>
      <SectionTitle>The take</SectionTitle>
      {take?.exists && take.url ? (
        <>
          <audio controls src={take.url} className="w-full" />
          <Note>
            {plan?.timing.source}
            {take.length ? ` · ${take.length.toFixed(1)} s` : ''}
            {take.stale ? ' · stale' : ''}
          </Note>
        </>
      ) : (
        <Note>No take yet: voice the reel from the inspector (nothing selected).</Note>
      )}
    </>
  );
}

/* ---------- Audio ---------- */

export function AudioTab() {
  const spec = useEditor((s) => s.spec);
  if (!spec) return null;
  const file = musicFile(spec);
  const none = spec.music === 'none';
  return (
    <>
      <SectionTitle>Music</SectionTitle>
      <Row icon={<Music className="size-4" />} title="The app's music" sub="From reel.yaml" on={!none && !file} onClick={() => change((d) => (setReel(d, 'music', null), setMusicFile(d, '')))} />
      <Row icon={<Music className="size-4" />} title="No music" sub="Voice and effects only" on={none} onClick={() => change((d) => setReel(d, 'music', 'none'))} />
      {file && <Row icon={<Music className="size-4" />} title={file.split('/').pop()} sub={file} on />}
      <TextInput label="A track file" value={file} placeholder="app_reels/sound/track.mp3" suffix="track" onCommit={(x) => change((d) => (d.music === 'none' && setReel(d, 'music', null), setMusicFile(d, x.trim())))} />
      <SectionTitle>Sound</SectionTitle>
      <Options label="Sound" value={String(spec.sound ?? 'all')} options={SOUNDS} onChange={(x) => change((d) => setReel(d, 'sound', x === 'all' ? null : x))} />
      <SectionTitle>Effects</SectionTitle>
      <Note>They follow the actions: a tap on every tap, a whoosh on every change of screen, a chime on the end card.</Note>
    </>
  );
}
