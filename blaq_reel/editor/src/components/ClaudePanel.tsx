import { Sparkles, X } from 'lucide-react';
import { toast } from 'sonner';
import { create } from 'zustand';
import { useStudioState } from '@/api/queries';
import { cn } from '@/lib/cn';

/** Whether the Claude Code panel is open. */
export const useClaudePanel = create<{ open: boolean; show: (v: boolean) => void }>((set) => ({ open: false, show: (open) => set({ open }) }));

/** The chip in the top bar: what Claude Code is doing; opens the panel. */
export function ClaudeChip() {
  const { data: st } = useStudioState();
  const open = useClaudePanel((s) => s.open);
  const show = useClaudePanel((s) => s.show);
  const a = st?.agent;
  const busy = !!a && !a.done;
  return (
    <button
      onClick={() => show(!open)}
      title="The Claude Code panel"
      className="inline-flex items-center gap-[7px] rounded-[10px] bg-panel2 px-[11px] py-[7px] text-[12.5px] whitespace-nowrap text-ink2 hover:text-ink"
      data-testid="claude-chip"
    >
      <span className={cn('size-[7px] flex-none rounded-full bg-ok', busy && 'dot-busy bg-warn', a?.done && !a.ok && 'bg-bad')} />
      {busy ? 'Claude Code · working' : 'Claude Code'}
    </button>
  );
}

/** What Claude Code is doing for the studio, live: its steps, the files it changed, how it ended. */
export function ClaudePanel() {
  const open = useClaudePanel((s) => s.open);
  const show = useClaudePanel((s) => s.show);
  const { data: st } = useStudioState();
  if (!open) return null;
  const a = st?.agent;
  return (
    <div role="log" aria-label="Claude Code" className="fixed right-4 bottom-4 z-40 grid max-h-[50vh] w-[min(380px,calc(100vw-32px))] gap-2 overflow-auto rounded-[14px] border border-line2 bg-[#1c1c20] p-3.5 shadow-[0_16px_40px_rgba(0,0,0,.5)]">
      <div className="flex items-center gap-2 text-[13px] font-semibold">
        <Sparkles className="size-4 text-accent" />
        <span className="min-w-0 flex-1 truncate">Claude Code · {a?.task ?? 'ready'}</span>
        <button aria-label="Close" onClick={() => show(false)} className="grid size-6 place-items-center rounded-[6px] text-ink3 hover:bg-panel3 hover:text-ink">
          <X className="size-3.5" />
        </button>
      </div>
      {a ? (
        <>
          <ol className="m-0 grid gap-1 pl-5 text-xs text-ink2">
            {(a.steps ?? []).slice(-12).map((s, k) => (
              <li key={k}>{s.text}</li>
            ))}
            {!(a.steps ?? []).length && <li>Starting…</li>}
          </ol>
          {!!a.files?.length && <p className="m-0 text-xs text-ink3">Changed: {a.files.join(', ')}</p>}
          {a.done && <p className={cn('m-0 text-xs', a.ok ? 'text-ok' : 'text-bad')}>{a.ok ? (a.result ?? 'Done') : (a.error ?? 'It stopped')}</p>}
          {a.resume && (
            <code
              title="Copy to reopen it in a terminal"
              onClick={() => navigator.clipboard?.writeText(a.resume!).then(() => toast('Copied'), () => toast('Select it to copy'))}
              className="cursor-pointer rounded-[7px] bg-panel2 px-2 py-1 font-mono text-[11px] text-ink2 select-text"
            >
              {a.resume}
            </code>
          )}
        </>
      ) : (
        <p className="m-0 text-xs text-ink3">Nothing has run yet. Ask from the AI tab: it runs on your own Claude Code in the app’s folder.</p>
      )}
    </div>
  );
}
