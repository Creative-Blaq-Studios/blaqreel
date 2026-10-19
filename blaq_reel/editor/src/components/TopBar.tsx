import { ChevronDown, Clapperboard } from 'lucide-react';
import { isNarrated } from '@/api/client';
import { useSpecs, useStudioState } from '@/api/queries';
import { cn } from '@/lib/cn';
import { useEditor } from '@/store/editor';
import { Menu, MenuContent, MenuItem, MenuLabel, MenuTrigger } from './ui/menu';

/** The studio's name, the reel picker and what the studio is doing. */
export function TopBar({ onOpen }: { onOpen: (reel: string) => void }) {
  const reel = useEditor((s) => s.reel);
  return (
    <header className="flex min-w-0 items-center gap-3 rounded-lg border border-line bg-panel px-3">
      <div className="flex items-center gap-[9px] text-[15px] leading-none font-extrabold tracking-[-.01em] whitespace-nowrap">
        <i className="grid size-[26px] flex-none place-items-center rounded-[8px] bg-[conic-gradient(from_210deg,#FF6B00,#ff9a3d,#8b5cf6,#3b9eff,#FF6B00)] after:size-2.5 after:rounded-full after:bg-app after:content-['']" />
        <div>
          Blaq<span className="text-accent">Reel</span> Studio
          <small className="mt-0.5 block text-[11px] leading-tight font-medium tracking-normal text-ink3">
            {reel ? `app_reels/specs/${reel}.json` : 'app_reels'}
          </small>
        </div>
      </div>
      <ReelPicker onOpen={onOpen} />
      <StatusChip />
    </header>
  );
}

function ReelPicker({ onOpen }: { onOpen: (reel: string) => void }) {
  const reel = useEditor((s) => s.reel);
  const { data: specs = [] } = useSpecs();
  const narrated = specs.filter(isNarrated);
  const other = specs.filter((s) => !isNarrated(s));
  return (
    <Menu>
      <MenuTrigger asChild>
        <button
          className="mx-auto flex max-w-[40%] min-w-0 items-center gap-2 rounded-[10px] bg-panel2 px-3 py-[7px] text-[13px] whitespace-nowrap text-ink2 hover:text-ink"
          data-testid="reel-picker"
        >
          <Clapperboard className="size-3.5 flex-none" />
          <span>Reel /</span>
          <b className="truncate font-semibold text-ink">{reel ?? '…'}</b>
          <ChevronDown className="size-3 flex-none" />
        </button>
      </MenuTrigger>
      <MenuContent align="center">
        <MenuLabel>Narrated reels</MenuLabel>
        {narrated.length === 0 && <p className="mx-2.5 my-1 text-xs text-ink3">None yet.</p>}
        {narrated.map((s) => (
          <MenuItem key={s.name} on={s.name === reel} hint={`${s.spec?.lines?.length ?? 0} lines`} onSelect={() => onOpen(s.name)}>
            {s.name}
          </MenuItem>
        ))}
        {other.length > 0 && (
          <>
            <MenuLabel>Beats reels · render from the terminal</MenuLabel>
            {other.map((s) => (
              <MenuItem key={s.name} disabled hint={String(s.spec?.pack ?? 'beats')}>
                {s.name}
              </MenuItem>
            ))}
          </>
        )}
      </MenuContent>
    </Menu>
  );
}

function StatusChip() {
  const { data: st, isError } = useStudioState();
  const dirty = useEditor((s) => s.dirty);
  const saved = useEditor((s) => s.saved);
  const busy = !!st?.job;
  const bad = isError || /fail/i.test(st?.status ?? '');
  const text = isError
    ? 'The studio is not answering'
    : dirty
      ? 'Saving…'
      : st?.job
      ? `${st.job}${st.progress != null ? ` · ${Math.round(st.progress * 100)}%` : ''}`
      : saved && !st?.job
        ? 'Saved'
        : (st?.status ?? 'Starting');
  return (
    <span className="inline-flex max-w-[300px] min-w-0 items-center gap-[7px] rounded-[10px] bg-panel2 px-[11px] py-[7px] text-[12.5px] whitespace-nowrap text-ink2" title="What the studio is doing">
      <span className={cn('size-[7px] flex-none rounded-full', bad ? 'bg-bad' : busy ? 'dot-busy bg-warn' : 'bg-ok')} />
      <span className="truncate">{text}</span>
    </span>
  );
}
