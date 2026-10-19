import { useQuery } from '@tanstack/react-query';
import { useState } from 'react';
import { api } from '@/api/client';
import type { CleanPlan } from '@/api/types';
import { useDialogs } from '@/store/dialogs';
import { Button } from '../ui/button';
import { Dialog } from '../ui/dialog';
import { Note } from '../ui/fields';
import { size } from './OutputList';

/** Every finished video of the app: watch it here, open or reveal it, and clean up what can go. */
export function RendersDialog() {
  const open = useDialogs((s) => s.open === 'renders');
  const show = useDialogs((s) => s.show);
  const lib = useQuery({ queryKey: ['library'], queryFn: api.library, enabled: open });
  const [playing, setPlaying] = useState<string | null>(null);
  const [finals, setFinals] = useState(false);
  const [plan, setPlan] = useState<CleanPlan | null>(null);
  const [note, setNote] = useState('');
  const videos = lib.data?.videos ?? [];

  return (
    <Dialog
      open={open}
      onOpenChange={(o) => {
        show(o ? 'renders' : null);
        setPlaying(null);
        setPlan(null);
        setNote('');
      }}
      title="Every render"
      wide
    >
      {playing && (
        <div className="grid gap-1.5">
          <video src={`/out/${encodeURIComponent(playing)}`} controls autoPlay playsInline className="max-h-[46vh] w-full rounded-[10px] bg-black" />
          <Note>{playing}</Note>
        </div>
      )}
      <div className="grid max-h-[46vh] gap-2 overflow-auto">
        {lib.isLoading && <Note>Reading app_reels/out/…</Note>}
        {!lib.isLoading && !videos.length && <Note>Nothing rendered yet.</Note>}
        {videos.map((v) => (
          <div key={v.file} className="flex items-center gap-3 rounded-[10px] bg-panel2 p-2">
            <button onClick={() => setPlaying(v.file)} title="Play it here" className="h-12 w-20 flex-none overflow-hidden rounded-[6px] bg-black">
              <img src={`/thumbs/${encodeURIComponent(v.file.replace(/\.mp4$/, '.jpg'))}`} alt="" loading="lazy" className="size-full object-cover" />
            </button>
            <span className="min-w-0 flex-1">
              <b className="block truncate text-[13px] font-semibold">{v.file}</b>
              <small className="text-[11.5px] text-ink3">
                {v.reel} · {v.format}
                {v.duration ? ` · ${v.duration.toFixed(1)} s` : ''} · {size(v.bytes)} · {new Date(v.modified).toLocaleString()}
              </small>
            </span>
            <Button size="sm" onClick={() => setPlaying(v.file)}>
              Watch
            </Button>
            <Button size="sm" onClick={() => api.openFile(v.file)}>
              Open
            </Button>
            <Button size="sm" onClick={() => api.reveal(v.file)}>
              Reveal
            </Button>
          </div>
        ))}
      </div>
      <div className="flex flex-wrap items-center justify-between gap-2 border-t border-line pt-3">
        <label className="flex items-center gap-2 text-xs text-ink2">
          <input type="checkbox" checked={finals} onChange={(e) => (setFinals(e.target.checked), setPlan(null))} className="accent-accent" />
          Older finals too
        </label>
        {plan ? (
          <div className="flex flex-wrap items-center gap-2">
            <Note>
              Remove {plan.items.length} files ({size(plan.total)})? {finals ? 'Older finals go too; the newest of each stays.' : 'Finished videos stay.'}
            </Note>
            <Button size="sm" onClick={() => setPlan(null)}>
              Keep them
            </Button>
            <Button
              size="sm"
              variant="primary"
              onClick={async () => {
                const r = await api.clean(finals).catch(() => null);
                setNote(r ? `Freed ${size(r.freed)}.` : 'Could not clean up: see the log');
                setPlan(null);
                void lib.refetch();
              }}
            >
              Remove
            </Button>
          </div>
        ) : (
          <div className="flex items-center gap-2">
            {note && <Note>{note}</Note>}
            <Button
              onClick={async () => {
                const p = await api.cleanPlan(finals);
                if (!p.items.length) setNote('Nothing to clean up: drafts, previews and stills are already gone.');
                else setPlan(p);
              }}
            >
              Clean up…
            </Button>
          </div>
        )}
      </div>
    </Dialog>
  );
}
