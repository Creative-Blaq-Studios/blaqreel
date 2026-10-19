import { useQuery } from '@tanstack/react-query';
import { ChevronDown, Clapperboard, Film, Globe, Upload } from 'lucide-react';
import { api, isNarrated } from '@/api/client';
import { useSpecs, useStudioState } from '@/api/queries';
import { cn } from '@/lib/cn';
import { useDialogs } from '@/store/dialogs';
import { useEditor } from '@/store/editor';
import { Button } from './ui/button';
import { ClaudeChip } from './ClaudePanel';
import { Menu, MenuContent, MenuItem, MenuLabel, MenuSeparator, MenuTrigger } from './ui/menu';

/** The studio's name, the reel picker, its languages, what the studio is doing, the renders and Render. */
export function TopBar({ onOpen }: { onOpen: (reel: string) => void }) {
  const reel = useEditor((s) => s.reel);
  const show = useDialogs((s) => s.show);
  return (
    <header className="flex min-w-0 items-center gap-3 rounded-lg border border-line bg-panel px-3">
      <div className="flex items-center gap-[9px] text-[15px] leading-none font-extrabold tracking-[-.01em] whitespace-nowrap">
        <i className="grid size-[26px] flex-none place-items-center rounded-[8px] bg-[conic-gradient(from_210deg,#FF6B00,#ff9a3d,#8b5cf6,#3b9eff,#FF6B00)] after:size-2.5 after:rounded-full after:bg-app after:content-['']" />
        <div>
          Blaq<span className="text-accent">Reel</span> Studio
          <small className="mt-0.5 block text-[11px] leading-tight font-medium tracking-normal text-ink3">{reel ? `app_reels/specs/${reel}.json` : 'app_reels'}</small>
        </div>
      </div>
      <div className="mx-auto flex min-w-0 items-center gap-2">
        <ReelPicker onOpen={onOpen} />
        {reel && <VariantChip onOpen={onOpen} />}
      </div>
      <StatusChip />
      <ClaudeChip />
      <Button variant="chip" size="md" className="text-[12.5px]" onClick={() => show('renders')} title="Every rendered video of this app">
        <Film className="size-[13px]" />
        Renders
      </Button>
      <Button variant="white" size="lg" onClick={() => show('render')} disabled={!reel} data-testid="render">
        <Upload className="size-[15px]" />
        Render
      </Button>
    </header>
  );
}

function ReelPicker({ onOpen }: { onOpen: (reel: string) => void }) {
  const reel = useEditor((s) => s.reel);
  const show = useDialogs((s) => s.show);
  const { data: specs = [] } = useSpecs();
  const narrated = specs.filter(isNarrated);
  const other = specs.filter((s) => !isNarrated(s));
  return (
    <Menu>
      <MenuTrigger asChild>
        <button className="flex max-w-[320px] min-w-0 items-center gap-2 rounded-[10px] bg-panel2 px-3 py-[7px] text-[13px] whitespace-nowrap text-ink2 hover:text-ink" data-testid="reel-picker">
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
          <MenuItem key={s.name} on={s.name === reel?.split('.')[0]} hint={`${s.spec?.lines?.length ?? 0} lines`} onSelect={() => onOpen(s.name)}>
            {s.name}
          </MenuItem>
        ))}
        <MenuItem onSelect={() => show('newReel')}>＋ New narrated reel</MenuItem>
        {reel && (
          <MenuItem hint={reel} onSelect={() => show('rename')}>
            Rename this reel…
          </MenuItem>
        )}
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
        <MenuSeparator />
        <MenuItem hint="watch, reveal, clean up" onSelect={() => show('renders')}>
          Every render
        </MenuItem>
      </MenuContent>
    </Menu>
  );
}

/** The reel's language and opening: its translations and hooks, each opened as a reel of its own. */
function VariantChip({ onOpen }: { onOpen: (reel: string) => void }) {
  const reel = useEditor((s) => s.reel)!;
  const show = useDialogs((s) => s.show);
  const base = reel.split('.')[0];
  const parts = reel.split('.');
  const lang = parts.length > 1 && !/^hook\d+$/.test(parts[1]) ? parts[1] : null;
  const hook = /\.hook(\d+)$/.exec(reel)?.[1] ?? null;
  const { data: v } = useQuery({ queryKey: ['variants', base], queryFn: () => api.variants(base) });
  const at = lang ? `${base}.${lang}` : base;
  const tag = (x: NonNullable<typeof v>['languages'][number]) =>
    [x.take ? 'voiced' : 'not voiced', x.current === false ? 'reel changed' : '', x.problems?.length ? `${x.problems.length} to fix` : '', x.appHasIt === false ? `screens stay ${v?.own ?? 'en'}` : '']
      .filter(Boolean)
      .join(' · ');
  return (
    <Menu>
      <MenuTrigger asChild>
        <button className="flex items-center gap-1.5 rounded-[10px] bg-panel2 px-[11px] py-[7px] text-[12.5px] text-ink2 hover:text-ink" title="Languages and hooks" data-testid="variants">
          <Globe className="size-[13px]" />
          <b className="font-mono text-[11px] font-semibold tracking-[.06em] text-ink uppercase">
            {lang ?? v?.own ?? 'en'}
            {hook ? ` · hook ${hook}` : ''}
          </b>
        </button>
      </MenuTrigger>
      <MenuContent align="center">
        <MenuLabel>Language</MenuLabel>
        <MenuItem on={!lang} hint="the reel’s own" onSelect={() => base !== reel && onOpen(base)}>
          {v?.ownName ?? 'English'}
        </MenuItem>
        {(v?.languages ?? []).map((x) => (
          <MenuItem key={x.id} on={x.lang === lang} hint={tag(x)} onSelect={() => x.id !== reel && onOpen(x.id)}>
            {x.own} <small className="text-ink3">{x.lang}</small>
          </MenuItem>
        ))}
        <MenuItem hint="with Claude Code" onSelect={() => show('translate')}>
          Translate…
        </MenuItem>
        <MenuLabel>Opening</MenuLabel>
        <MenuItem on={!hook} hint="line 1" onSelect={() => at !== reel && onOpen(at)}>
          As written
        </MenuItem>
        {(v?.hooks ?? []).map((x) => (
          <MenuItem key={x.id} on={String(x.n) === hook} hint={x.say.length > 34 ? `${x.say.slice(0, 33)}…` : x.say} onSelect={() => x.id !== reel && onOpen(x.id)}>
            Hook {x.n}
          </MenuItem>
        ))}
        {!v?.hooks.length && <p className="mx-2.5 my-1 text-xs text-ink3">No hooks: add "hooks" to the spec, or draft them.</p>}
        <p className="mx-2.5 mt-1.5 mb-0.5 text-xs text-ink3">A hook is previewed, not edited; render them all with render {base} --hooks.</p>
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
        : saved
          ? 'Saved'
          : (st?.status ?? 'Starting');
  return (
    <span className="inline-flex max-w-[280px] min-w-0 items-center gap-[7px] rounded-[10px] bg-panel2 px-[11px] py-[7px] text-[12.5px] whitespace-nowrap text-ink2" title="What the studio is doing">
      <span className={cn('size-[7px] flex-none rounded-full', bad ? 'bg-bad' : busy ? 'dot-busy bg-warn' : 'bg-ok')} />
      <span className="truncate">{text}</span>
    </span>
  );
}

/** A thin bar across the top while the studio renders. */
export function JobBar() {
  const { data: st } = useStudioState();
  if (!st?.job) return null;
  return (
    <div className="fixed inset-x-0 top-0 z-[90] h-[3px] bg-accent/15" role="progressbar" aria-label={st.job} aria-valuenow={st.progress != null ? Math.round(st.progress * 100) : undefined}>
      <i className={cn('block h-full bg-accent transition-[width] duration-500', st.progress == null && 'dot-busy w-full')} style={st.progress != null ? { width: `${st.progress * 100}%` } : undefined} />
    </div>
  );
}
