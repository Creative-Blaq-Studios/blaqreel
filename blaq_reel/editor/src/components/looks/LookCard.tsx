import { useEffect, useRef, useState } from 'react';
import { FORMAT_RATIO, type Look } from '@/api/types';
import { useEditor } from '@/store/editor';
import { cn } from '@/lib/cn';
import { lookMini } from './previews';
import './minis.css';

/** A look's moving thumbnail, which plays only while it is on screen. */
export function LookMini({ look, className }: { look: Look; className?: string }) {
  const ref = useRef<HTMLDivElement>(null);
  const [play, setPlay] = useState(false);
  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    const io = new IntersectionObserver(([e]) => setPlay(e.isIntersecting), { rootMargin: '40px' });
    io.observe(el);
    return () => io.disconnect();
  }, []);
  return (
    <div ref={ref} className={cn('relative aspect-video overflow-hidden', play && 'play', className)}>
      <div className="mini absolute inset-0" data-k={look.id} dangerouslySetInnerHTML={{ __html: lookMini(look) }} />
    </div>
  );
}

/** A look in the library: its thumbnail and name; on when it is the one in force where it would go. */
export function LookCard({ look, on, onPick, frame }: { look: Look; on: boolean; onPick: () => void; frame?: string }) {
  const format = useEditor((s) => s.format);
  return (
    <button
      onClick={onPick}
      title={look.about}
      className={cn('grid overflow-hidden rounded-[12px] border border-transparent bg-panel2 text-left hover:border-line2', on && 'border-accent shadow-[0_0_0_1px_var(--color-accent)]')}
      data-testid={`look-${look.id}`}
    >
      {frame ? (
        // A real frame takes the format's shape.
        <span className="relative block bg-black" style={{ aspectRatio: String(FORMAT_RATIO[format]) }}>
          <img src={frame} alt={`${look.name} at the playhead`} className="absolute inset-0 size-full object-contain" />
        </span>
      ) : (
        <LookMini look={look} />
      )}
      <span className="flex min-w-0 items-center justify-between gap-1.5 px-2.5 py-2 text-xs">
        <b className="truncate text-[12.5px] font-semibold">{look.name}</b>
        {look.origin !== 'pack' && <span className="rounded-[5px] bg-accent/18 px-1.5 py-0.5 font-mono text-[9.5px] font-semibold tracking-[.06em] text-accent2 uppercase">new</span>}
      </span>
    </button>
  );
}
