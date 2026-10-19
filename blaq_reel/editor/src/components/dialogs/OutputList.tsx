import { api } from '@/api/client';
import type { Output } from '@/api/types';
import { Button } from '../ui/button';
import { Note } from '../ui/fields';

export const size = (b: number) => (b < 1048576 ? `${Math.max(1, Math.round(b / 1024))} KB` : `${(b / 1048576).toFixed(1)} MB`);

/** The files a reel's renders left in `app_reels/out/`: to view, open or reveal. */
export function OutputList({ items }: { items?: Output[] }) {
  if (!items) return <Note>Reading app_reels/out/…</Note>;
  if (!items.length) return <Note>Nothing rendered yet.</Note>;
  return (
    <div className="grid max-h-[220px] gap-1.5 overflow-auto">
      {items.map((o) => (
        <div key={o.file} className="flex items-center gap-2 rounded-[9px] bg-panel2 px-2.5 py-1.5 text-[12.5px]">
          {/\.jpg$/.test(o.file) && <img src={`${o.url}?v=${encodeURIComponent(o.modified)}`} alt="" className="h-7 rounded-[4px]" />}
          <span className="min-w-0 flex-1 truncate" title={o.file}>
            {o.file} <em className="font-mono text-[10.5px] text-ink3 not-italic">{size(o.bytes)}</em>
          </span>
          <a href={o.url} target="_blank" rel="noopener" className="rounded-[8px] bg-panel3 px-2.5 py-1 text-[11.5px] font-semibold hover:bg-[#303037]">
            View
          </a>
          <Button size="sm" onClick={() => api.openFile(o.file)}>
            Open
          </Button>
          <Button size="sm" onClick={() => api.reveal(o.file)}>
            Reveal
          </Button>
        </div>
      ))}
    </div>
  );
}
