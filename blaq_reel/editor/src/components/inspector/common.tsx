import type { ReactNode } from 'react';
import { useLooks } from '@/api/queries';
import type { Look } from '@/api/types';

/** The inspector's head: a swatch in the track's colour, a title, a note. */
export function Head({ colour, title, sub }: { colour: string; title: string; sub?: ReactNode }) {
  return (
    <div className="flex min-w-0 items-center gap-2.5 border-b border-line px-4 pt-3.5 pb-2.5">
      <span className="size-2.5 flex-none rounded-[3px]" style={{ background: colour }} />
      <h2 className="m-0 max-w-[70%] flex-[1_0_auto] truncate text-[15px] leading-tight font-bold" data-testid="inspector-title">
        {title}
      </h2>
      {sub != null && <small className="min-w-0 truncate font-mono text-[11px] text-ink3">{sub}</small>}
    </div>
  );
}

export function Body({ children }: { children: ReactNode }) {
  return <div className="flex-1 overflow-auto px-4 pt-1.5 pb-4">{children}</div>;
}

const MOVE_NAMES: Record<string, string> = {
  push: 'push',
  morph: 'morph',
  zoomThrough: 'zoom through',
  cut: 'cut',
  fly: 'fly through',
};

/** The looks as choices, and the moves each lends. */
export function useLookOptions() {
  const looks: Look[] = useLooks().data?.looks ?? [];
  const name = (id: string) => looks.find((l) => l.id === id)?.name ?? id;
  return {
    looks,
    name,
    looksOr: (blank: string): [string, string][] => [['', blank], ...looks.map((l): [string, string] => [l.id, l.name])],
    cameras: [['', 'Its own'], ...looks.map((l): [string, string] => [l.id, `${l.name}'s camera`])] as [string, string][],
    transitions: [
      ['', 'Its own'],
      ...looks.map((l): [string, string] => [l.id, `${l.name}: ${MOVE_NAMES[l.moves?.transition ?? ''] ?? l.moves?.transition ?? ''}`]),
    ] as [string, string][],
  };
}

/** `mm:ss.t`. */
export const tc = (t: number) => {
  const x = Math.max(0, t || 0);
  const m = Math.floor(x / 60);
  return `${String(m).padStart(2, '0')}:${(x - m * 60).toFixed(1).padStart(4, '0')}`;
};
