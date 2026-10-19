import { useDraggable } from '@dnd-kit/core';
import { useQuery } from '@tanstack/react-query';
import { Image as ImageIcon, Plus } from 'lucide-react';
import { useRef, useState } from 'react';
import { toast } from 'sonner';
import { api } from '@/api/client';
import type { BinItem } from '@/api/types';
import { cn } from '@/lib/cn';
import { mediaName, mediaThumb, specMedia } from '@/spec/media';
import { useEditor } from '@/store/editor';
import { Button } from '../ui/button';
import { Dialog } from '../ui/dialog';
import { Note, SectionTitle } from '../ui/fields';
import { addMediaAt, uploadPicture, type BinDrag } from './add';

/** A logo or picture to drag onto the frame, or click to add in the middle. */
function Tile({ d }: { d: BinDrag }) {
  const id = `bin:${d.kind}:${d.item.id ?? d.item.path}`;
  const { attributes, listeners, setNodeRef, isDragging } = useDraggable({ id, data: d });
  return (
    <button
      ref={setNodeRef}
      {...attributes}
      {...listeners}
      onClick={() => void addMediaAt(d, 0.5, 0.3)}
      title="Drag onto the frame, or click to add it at the playhead"
      data-testid={`bin-${d.item.id ?? d.item.name}`}
      className={cn('grid gap-1 overflow-hidden rounded-[10px] border border-transparent bg-panel2 p-1.5 text-left text-[11px] text-ink2 hover:border-line2', isDragging && 'opacity-40')}
    >
      <span className={cn('grid h-[54px] place-items-center rounded-[7px]', d.item.tone === 'light' ? 'bg-[#2a2a30]' : 'bg-[#e9e9ec]')}>
        <img src={d.item.url} alt="" loading="lazy" className="max-h-[42px] max-w-[90%] object-contain" draggable={false} />
      </span>
      <span className="truncate">{d.kind === 'logo' ? `${d.item.name} · ${d.item.tone}` : d.item.name}</span>
    </button>
  );
}

/** The media bin: the app's logos and your pictures; what is over the reel; hero and device clips. */
export function MediaTab() {
  const spec = useEditor((s) => s.spec);
  const format = useEditor((s) => s.format);
  const select = useEditor((s) => s.select);
  const bin = useQuery({ queryKey: ['media'], queryFn: api.media });
  const heroes = useQuery({ queryKey: ['heroes', format], queryFn: () => api.heroes(format), refetchInterval: (q) => (Object.values(q.state.data?.jobs ?? {}).some((j) => j.state === 'rendering') ? 1200 : false) });
  const clips = useQuery({ queryKey: ['clips'], queryFn: api.clips, refetchInterval: (q) => (Object.values(q.state.data?.jobs ?? {}).some((j) => j.state === 'recording') ? 1500 : false) });
  const file = useRef<HTMLInputElement>(null);
  const [playing, setPlaying] = useState<string | null>(null);
  if (!spec) return null;
  const tile = (it: BinItem, kind: 'logo' | 'file') => <Tile key={`${kind}${it.id ?? it.path}`} d={{ kind, item: it }} />;
  return (
    <>
      <Note>Drag one onto the frame: it lands where you drop it, at the playhead, and its clip shows on the Media track.</Note>
      <SectionTitle>Brand</SectionTitle>
      {bin.data?.logos.length ? (
        <div className="grid grid-cols-2 gap-2">{bin.data.logos.map((l) => tile(l, 'logo'))}</div>
      ) : (
        <Note>{bin.isLoading ? 'Reading…' : 'The catalogue has drawn no logos: add them to the kit, then draw the screens again.'}</Note>
      )}
      <SectionTitle>Pictures</SectionTitle>
      <div className="grid grid-cols-2 gap-2">
        {(bin.data?.files ?? []).map((f) => tile(f, 'file'))}
        <button onClick={() => file.current?.click()} className="grid min-h-[82px] place-items-center rounded-[10px] border border-dashed border-line2 text-[11px] text-ink2 hover:border-ink3 hover:text-ink">
          <span className="grid justify-items-center gap-1">
            <Plus className="size-4" />
            Add a picture
          </span>
        </button>
      </div>
      <input
        ref={file}
        type="file"
        accept="image/png,image/jpeg,image/webp"
        multiple
        hidden
        onChange={async (e) => {
          for (const f of Array.from(e.target.files ?? [])) await uploadPicture(f);
          e.target.value = '';
        }}
      />
      <Note>Or drop pictures from your computer onto the frame. They are kept in app_reels/media/.</Note>
      <SectionTitle>Over the reel</SectionTitle>
      {specMedia(spec).length ? (
        specMedia(spec).map(({ m, i }) => (
          <button key={i} onClick={() => select({ type: 'media', i })} className="mb-2 grid w-full grid-cols-[34px_minmax(0,1fr)] items-center gap-2.5 rounded-[10px] bg-panel2 p-[9px] text-left hover:bg-panel3">
            <span className="grid size-[34px] place-items-center overflow-hidden rounded-[9px] bg-panel3">{mediaThumb(m) ? <img src={mediaThumb(m)} alt="" className="max-h-[26px] max-w-[26px]" /> : <ImageIcon className="size-4" />}</span>
            <span className="min-w-0">
              <b className="block truncate text-[13px] font-semibold">{mediaName(m)}</b>
              <small className="text-[11.5px] text-ink3">
                {Number(m.at ?? 0).toFixed(1)}–{m.until != null ? `${Number(m.until).toFixed(1)} s` : 'the end'}
                {m.behind ? ' · behind' : ''}
              </small>
            </span>
          </button>
        ))
      ) : (
        <Note>No pictures or clips over the reel yet.</Note>
      )}
      <SectionTitle>3D hero clips</SectionTitle>
      {(heroes.data?.scenes ?? []).length ? (
        heroes.data!.scenes.map((x) => {
          const j = heroes.data!.jobs[x.name];
          const busy = j?.state === 'rendering';
          const clip = x.video ?? x.draftVideo;
          return (
            <div key={x.name} className="mb-2 flex items-center gap-2 rounded-[10px] bg-panel2 p-2.5 text-[12.5px]">
              <span className="min-w-0 flex-1">
                <b className="block font-semibold">{x.name}</b>
                <small className={cn('text-[11.5px] text-ink3', j?.state === 'failed' && 'text-bad')}>
                  {x.mood} · {x.format} · {busy ? `drawing ${j.done ?? 0}/${j.total ?? '…'}` : j?.state === 'failed' ? j.error : x.status}
                </small>
              </span>
              {clip && (
                <Button size="sm" onClick={() => setPlaying(clip)}>
                  Play
                </Button>
              )}
              <Button
                size="sm"
                disabled={busy}
                onClick={() =>
                  api.draftHero(x.name, format).then(
                    () => void heroes.refetch(),
                    (e) => toast.error((e as Error).message),
                  )
                }
              >
                Draft
              </Button>
            </div>
          );
        })
      ) : (
        <Note>No hero scenes yet: dart run blaq_reel hero new orbit --mood orbit</Note>
      )}
      <Note>Place one with "open": {'{'}"hero": …{'}'} or the 3D hero clip action on a word.</Note>
      <SectionTitle>Device clips</SectionTitle>
      {(clips.data?.clips ?? []).length ? (
        clips.data!.clips.map((x) => {
          const j = clips.data!.jobs[x.name];
          const busy = j?.state === 'recording';
          return (
            <div key={x.name} className="mb-2 flex items-center gap-2 rounded-[10px] bg-panel2 p-2.5 text-[12.5px]">
              <span className="min-w-0 flex-1">
                <b className="block font-semibold">{x.name}</b>
                <small className={cn('text-[11.5px] text-ink3', j?.state === 'failed' && 'text-bad')}>
                  {busy ? (j.log ?? 'recording') : j?.state === 'failed' ? j.error : x.recorded ? `${x.length} s · ${x.device}` : x.state}
                </small>
              </span>
              {x.video && (
                <Button size="sm" onClick={() => setPlaying(x.video!)}>
                  Play
                </Button>
              )}
              {x.source === 'flow' && (
                <Button
                  size="sm"
                  disabled={busy}
                  onClick={() =>
                    api.recordClip(x.name).then(
                      () => (toast('Recording on the simulator; it shuts down when done'), void clips.refetch()),
                      (e) => toast.error((e as Error).message),
                    )
                  }
                >
                  {x.recorded ? 'Record again' : 'Record'}
                </Button>
              )}
            </div>
          );
        })
      ) : (
        <Note>No device clips yet: dart run blaq_reel clip new share --from &lt;reel&gt; --line 2</Note>
      )}
      <Dialog open={!!playing} onOpenChange={(o) => !o && setPlaying(null)} title={playing?.split('/').pop() ?? ''}>
        {playing && <video src={`/out/${playing}`} controls autoPlay loop muted playsInline className="w-full rounded-[12px] bg-black" />}
      </Dialog>
    </>
  );
}
