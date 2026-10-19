import { useCallback, useEffect, useState } from 'react';
import { api, isNarrated } from '@/api/client';
import { usePlan, useSpecs, useStudioState } from '@/api/queries';
import { Library } from '@/components/Library';
import { Preview } from '@/components/Preview';
import { Rail, type Tab } from '@/components/Rail';
import { ScrubStrip } from '@/components/ScrubStrip';
import { TopBar } from '@/components/TopBar';
import { TooltipProvider } from '@/components/ui/tooltip';
import { clock } from '@/store/clock';
import { useEditor } from '@/store/editor';

const REEL_KEY = 'blaqreel-editor-reel';

/** The studio's editor: rail and library left, preview centre, inspector right, the timeline across the foot. */
export function App() {
  const [tab, setTab] = useState<Tab>('script');
  const open = useOpenReel();
  useFirstReel(open);
  usePlanOnClock();
  useKeys();

  return (
    <TooltipProvider delayDuration={300}>
      <div className="grid h-full grid-cols-[minmax(0,1fr)] grid-rows-[54px_minmax(0,1fr)_minmax(170px,32%)] gap-2.5 p-2.5">
        <TopBar onOpen={open} />
        <div className="grid min-h-0 grid-cols-[58px_300px_minmax(0,1fr)_300px] gap-2.5">
          <Rail tab={tab} onTab={setTab} />
          <Library tab={tab} />
          <Preview />
          <aside aria-label="Inspector" className="flex min-w-0 flex-col overflow-hidden rounded-lg border border-line bg-panel">
            <div className="flex items-center gap-2.5 border-b border-line px-4 pt-3.5 pb-2.5">
              <h2 className="m-0 text-[15px] font-bold">Inspector</h2>
            </div>
            <p className="px-4 py-3 text-xs text-ink3">Not built in the new editor yet.</p>
          </aside>
        </div>
        <ScrubStrip />
      </div>
    </TooltipProvider>
  );
}

/** Opens a reel: reads its spec and puts it in the editor. */
function useOpenReel() {
  return useCallback(async (name: string) => {
    clock.pause();
    const spec = await api.spec(name);
    if (!spec) return;
    delete spec.name;
    useEditor.getState().open(name, spec);
    clock.seek(0);
    try {
      localStorage.setItem(REEL_KEY, name);
    } catch {
      // Private window: the reel is not remembered.
    }
    history.replaceState(null, '', `?reel=${encodeURIComponent(name)}`);
  }, []);
}

/** On start, the reel in the address, else the last one, else the studio's, else the first. */
function useFirstReel(open: (name: string) => void) {
  const { data: specs } = useSpecs();
  const { data: state } = useStudioState();
  const reel = useEditor((s) => s.reel);
  useEffect(() => {
    if (reel || !specs || !state) return;
    const narrated = specs.filter(isNarrated);
    let want = new URLSearchParams(location.search).get('reel');
    try {
      want ??= localStorage.getItem(REEL_KEY);
    } catch {
      // No storage: fall through to the studio's reel.
    }
    const base = want?.split('.')[0];
    const pick =
      (want && base && narrated.some((x) => x.name === base) ? want : null) ??
      narrated.find((x) => x.name === state.reel)?.name ??
      narrated[0]?.name;
    if (pick) open(pick);
  }, [reel, specs, state, open]);
}

/** The plan's length, scenes and take, on the clock. */
function usePlanOnClock() {
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const saved = useEditor((s) => s.saved);
  const { data: plan } = usePlan(reel, format, saved);
  useEffect(() => {
    if (!plan) return;
    clock.setLength(plan.length);
    clock.setScenes(plan.scenes);
    const take = plan.studio?.take;
    clock.setTake(take?.exists ? take.url : null, plan.studio?.voiceAt ?? 0);
  }, [plan]);
}

/** Space plays, [ and ] skip scenes, L loops. */
function useKeys() {
  useEffect(() => {
    const on = (e: KeyboardEvent) => {
      const el = e.target as HTMLElement;
      if (el.closest('input, textarea, select, [contenteditable]')) return;
      if (e.key === ' ') {
        e.preventDefault();
        clock.toggle();
      }
    };
    addEventListener('keydown', on);
    return () => removeEventListener('keydown', on);
  }, []);
}
