import { Activity, Image, LayoutGrid, ListChecks, Mic, Music, Smartphone, Sparkles, Type, type LucideIcon } from 'lucide-react';
import { cn } from '@/lib/cn';
import { Tooltip } from './ui/tooltip';

export type Tab = 'screens' | 'script' | 'looks' | 'motion' | 'text' | 'voice' | 'audio' | 'media' | 'ai';

/** The library's sections, in the rail's order. */
export const TABS: { k: Tab; n: string; icon: LucideIcon }[] = [
  { k: 'screens', n: 'Screens', icon: Smartphone },
  { k: 'script', n: 'Script', icon: ListChecks },
  { k: 'looks', n: 'Looks', icon: LayoutGrid },
  { k: 'motion', n: 'Motion', icon: Activity },
  { k: 'text', n: 'Text styles', icon: Type },
  { k: 'voice', n: 'Voices', icon: Mic },
  { k: 'audio', n: 'Audio', icon: Music },
  { k: 'media', n: 'Media', icon: Image },
  { k: 'ai', n: 'AI', icon: Sparkles },
];

export function Rail({ tab, onTab }: { tab: Tab; onTab: (t: Tab) => void }) {
  return (
    <nav aria-label="Library sections" className="flex flex-col items-center gap-1 rounded-lg border border-line bg-panel py-2.5">
      {TABS.map(({ k, n, icon: Icon }) => (
        <Tooltip key={k} label={n} side="right">
          <button
            aria-label={n}
            aria-pressed={tab === k}
            onClick={() => onTab(k)}
            className={cn(
              'relative grid size-[42px] place-items-center rounded-[12px] text-ink3 hover:bg-panel2 hover:text-ink',
              tab === k && 'bg-panel3 text-ink before:absolute before:top-2.5 before:bottom-2.5 before:-left-[9px] before:w-[3px] before:rounded-[2px] before:bg-accent',
            )}
          >
            <Icon className="size-[19px]" strokeWidth={1.8} />
          </button>
        </Tooltip>
      ))}
    </nav>
  );
}
