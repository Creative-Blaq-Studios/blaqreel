import { useCallback, useEffect, useState } from 'react';
import { api, isNarrated } from '@/api/client';
import { usePlan, useSpecs, useStudioState } from '@/api/queries';
import { Inspector } from '@/components/inspector/Inspector';
import { Library } from '@/components/Library';
import { Preview } from '@/components/Preview';
import { Rail, type Tab } from '@/components/Rail';
import { Timeline } from '@/components/timeline/Timeline';
import { BinDnd } from '@/components/media/BinDnd';
import { JobBar, TopBar } from '@/components/TopBar';
import { RenderDialog } from '@/components/dialogs/RenderDialog';
import { RendersDialog } from '@/components/dialogs/RendersDialog';
import { AlignDialog, NewReelDialog, RenameDialog, ScriptDialog, TranslateDialog } from '@/components/dialogs/ReelDialogs';
import { still } from '@/components/Preview';
import { DraftDialog, IntroDialog } from '@/components/dialogs/AiDialogs';
import { ClaudePanel } from '@/components/ClaudePanel';
import { usePreviewView } from '@/store/view';
import { TooltipProvider } from '@/components/ui/tooltip';
import { clock, useClock } from '@/store/clock';
import { useAutosave } from '@/store/autosave';
import { redo, undo, useEditor } from '@/store/editor';
import { deleteAction, deleteLine, sameKey } from '@/spec/ops';
import { Toaster, toast } from 'sonner';

const REEL_KEY = 'blaqreel-editor-reel';

/** The studio's editor: rail and library left, preview centre, inspector right, the timeline across the foot. */
export function App() {
  const [tab, setTab] = useState<Tab>('script');
  const open = useOpenReel();
  useFirstReel(open);
  usePlanOnClock();
  useAutosave();
  useSeekOnSelect();
  useKeys();

  return (
    <TooltipProvider delayDuration={300}>
      <BinDnd>
      <div className="grid h-full grid-cols-[minmax(0,1fr)] grid-rows-[54px_minmax(0,1fr)_minmax(200px,38%)] gap-2.5 p-2.5">
        <TopBar onOpen={open} />
        <div className="grid min-h-0 grid-cols-[58px_300px_minmax(0,1fr)_300px] gap-2.5">
          <Rail tab={tab} onTab={setTab} />
          <Library tab={tab} onTab={setTab} />
          <Preview />
          <Inspector />
        </div>
        <Timeline />
      </div>
      </BinDnd>
      <JobBar />
      <RenderDialog />
      <RendersDialog />
      <NewReelDialog onOpen={open} />
      <RenameDialog onOpen={open} />
      <AlignDialog />
      <ScriptDialog />
      <TranslateDialog onOpen={open} />
      <DraftDialog onOpen={open} />
      <IntroDialog />
      <ClaudePanel />
      <Toaster theme="dark" position="top-center" toastOptions={{ style: { background: '#1c1c20', border: '1px solid #35353d', color: '#f3f3f5', fontFamily: 'Outfit, sans-serif' } }} />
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

/** Selecting an action goes to its moment. */
function useSeekOnSelect() {
  const sel = useEditor((s) => s.selection);
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const saved = useEditor((s) => s.saved);
  const { data: plan } = usePlan(reel, format, saved);
  const key = sel?.type === 'action' ? JSON.stringify(sel.key) : null;
  useEffect(() => {
    if (!key || !plan) return;
    const k = JSON.parse(key);
    const a = plan.actions.find((x) => sameKey(x, k));
    if (a && !useClock.getState().playing) clock.seek(a.t + 0.02);
    // Only when the selection changes, not when the plan is worked out again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key]);
}

/** Space plays, [ and ] skip scenes, L loops, ⌘Z undoes, ⇧⌘Z redoes, Esc lets go, Delete deletes. */
function useKeys() {
  useEffect(() => {
    const on = (e: KeyboardEvent) => {
      const el = e.target as HTMLElement;
      const mod = e.metaKey || e.ctrlKey;
      const typing = !!el.closest('input, textarea, select, [contenteditable]');
      if (mod && e.key.toLowerCase() === 'z' && !typing) {
        e.preventDefault();
        if (e.shiftKey ? !redo() : !undo()) toast(e.shiftKey ? 'Nothing to redo' : 'Nothing to undo');
        return;
      }
      if (mod && e.key.toLowerCase() === 'y' && !typing) {
        e.preventDefault();
        if (!redo()) toast('Nothing to redo');
        return;
      }
      if (typing || mod) return;
      const ed = useEditor.getState();
      if (e.key === ' ') {
        e.preventDefault();
        clock.toggle();
      } else if (e.key === 'Escape') ed.select(null);
      else if (e.key === 'l' || e.key === 'L') clock.setLoop(!useClock.getState().loop);
      else if (e.key === 's' || e.key === 'S') void still();
      else if (e.key === 'p' || e.key === 'P') usePreviewView.getState().setParts(!usePreviewView.getState().parts);
      else if (e.key === '[') clock.prevScene();
      else if (e.key === ']') clock.nextScene();
      else if (e.key === 'Delete' || e.key === 'Backspace') {
        const sel = ed.selection;
        if (sel?.type === 'action') {
          const k = sel.key;
          ed.edit((d) => deleteAction(d, k));
          ed.select({ type: 'line', i: k.line });
          toast('Action deleted (⌘Z undoes)');
        } else if (sel?.type === 'line' && (ed.spec?.lines?.length ?? 0) > 1) {
          ed.edit((d) => deleteLine(d, sel.i));
          ed.select(null);
          toast('Line deleted (⌘Z undoes)');
        }
      }
    };
    addEventListener('keydown', on);
    return () => removeEventListener('keydown', on);
  }, []);
}
