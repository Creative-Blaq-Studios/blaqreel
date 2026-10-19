import { toast } from 'sonner';
import { api } from '@/api/client';
import { queries } from '@/api/queryClient';
import type { BinItem } from '@/api/types';
import { addMedia, mediaName, placed, type MediaEntry } from '@/spec/media';
import { clock, useClock } from '@/store/clock';
import { useEditor } from '@/store/editor';

/** What is dragged from the bin: a logo of the app, or a picture kept in app_reels/media/. */
export type BinDrag = { kind: 'logo' | 'file'; item: BinItem };

/** A picture's size, read from its file when the bin does not know it. */
const sizeOf = (url: string) =>
  new Promise<[number, number]>((res) => {
    const im = new Image();
    im.onload = () => res([im.naturalWidth, im.naturalHeight]);
    im.onerror = () => res([0, 0]);
    im.src = url;
  });

/** Puts [d] on the frame centred at ([fx], [fy]), fractions of it, from the playhead for three seconds. */
export async function addMediaAt(d: BinDrag, fx: number, fy: number) {
  const { spec, format } = useEditor.getState();
  if (!spec) return;
  let entry: MediaEntry;
  let w = d.item.w ?? 0;
  let h = d.item.h ?? 0;
  if (d.kind === 'logo') {
    try {
      const r = await api.brandLogo(d.item.id!);
      entry = { frames: r.frames, fps: r.fps, loop: false, move: 'none' };
      [w, h] = [r.w, r.h];
    } catch (e) {
      return toast.error(`Could not use that logo: ${(e as Error).message}`);
    }
  } else {
    entry = { image: d.item.path, move: 'pop' };
    if (!w || !h) [w, h] = await sizeOf(d.item.url);
  }
  const e = placed(entry, d.kind === 'logo', w, h, format, fx, fy, clock.now(), useClock.getState().length);
  const i = useEditor.getState().edit((s) => addMedia(s, e));
  if (i == null) return;
  useEditor.getState().select({ type: 'media', i });
  toast(`${mediaName(e)} added at ${Number(e.at).toFixed(2)} s: drag it on the frame, or its clip on the Media track`);
}

/** Keeps [file] in app_reels/media/; what the bin calls it. */
export async function uploadPicture(file: File): Promise<BinItem | null> {
  try {
    const got = await api.upload(file);
    await queries.invalidateQueries({ queryKey: ['media'] });
    toast(`${got.name} is in app_reels/media/`);
    return got;
  } catch {
    toast.error(`Could not keep ${file.name}`);
    return null;
  }
}

/** Pictures dropped from the computer onto the frame at ([fx], [fy]): each kept, then placed. */
export async function dropFiles(files: File[], fx: number, fy: number) {
  const pics = files.filter((f) => /^image\/(png|jpeg|webp)$/.test(f.type));
  for (const [n, f] of pics.entries()) {
    const got = await uploadPicture(f);
    if (got) await addMediaAt({ kind: 'file', item: got }, Math.min(1, fx + n * 0.04), Math.min(1, fy + n * 0.04));
  }
}
