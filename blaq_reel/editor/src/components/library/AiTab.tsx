import { Sparkles } from 'lucide-react';
import { useDialogs } from '@/store/dialogs';
import { Note } from '../ui/fields';
import type { Tab } from '../Rail';

/** What Claude Code can do for the reel, on your own Claude Code in the app's folder. */
export function AiTab({ onTab }: { onTab: (t: Tab) => void }) {
  const show = useDialogs((s) => s.show);
  const rows: [string, string, () => void][] = [
    ['Write the intro', 'Up to three hook lines before the voice', () => show('intro')],
    ['Find a screen in the app', 'Describe it; Claude looks and adds it to the inventory', () => (onTab('screens'), setTimeout(() => document.getElementById('inv-find')?.focus(), 80))],
    ['Read the app again', 'List every screen, sheet and dialog', () => onTab('screens')],
    ['Draft the script', 'Lines, screens and actions from a brief', () => show('draft')],
  ];
  return (
    <>
      {rows.map(([n, d, fn]) => (
        <button key={n} onClick={fn} className="mb-2 grid w-full grid-cols-[34px_minmax(0,1fr)] items-center gap-2.5 rounded-[10px] border border-transparent bg-panel2 p-[9px] text-left hover:border-line2">
          <span className="grid size-[34px] place-items-center rounded-[9px] bg-panel3 text-ink2">
            <Sparkles className="size-4" />
          </span>
          <span>
            <b className="block text-[13px] font-semibold">{n}</b>
            <small className="block text-[11.5px] text-ink3">{d}</small>
          </span>
        </button>
      ))}
      <Note>Runs on your own Claude Code in the app’s folder; each step shows live in the Claude Code panel.</Note>
    </>
  );
}
