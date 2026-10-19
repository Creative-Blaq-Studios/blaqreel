import { X } from 'lucide-react';
import { Popover } from 'radix-ui';
import { toast } from 'sonner';
import { cn } from '@/lib/cn';
import { setVia, viaOwn } from '@/spec/ops';
import { clock } from '@/store/clock';
import { useEditor } from '@/store/editor';
import { useTL } from './context';
import { END_TRANSITIONS, TRANSITIONS, viaName } from './model';

/** The chip where scene [i] comes in: click it to pick how. Each pick plays at once. */
export function TransitionChip({ i, left }: { i: number; left: number }) {
  const { plan, spec } = useTL();
  const sc = plan.scenes[i];
  const prev = plan.scenes[i - 1];
  const end = sc.screen === 'end';
  const own = viaOwn(spec, plan, i);
  const cur = end ? (sc.via === 'morph' ? 'morph' : 'cut') : (sc.via ?? 'push');
  const opts = end ? END_TRANSITIONS : TRANSITIONS;
  const show = () => clock.playSpan(Math.max(0, sc.s - 1), sc.s + 1.2);
  const pick = (via: string) => {
    let ok = false;
    useEditor.getState().edit((d) => {
      ok = setVia(d, plan, i, via);
    });
    if (!ok) return toast('This screen change is not in the script yet: wait for the save, then try again');
    // The live preview has the edit at once: give it a moment to build, then play the change.
    setTimeout(show, 450);
  };

  return (
    <Popover.Root onOpenChange={(o) => o && show()}>
      <Popover.Trigger asChild>
        <button
          data-hit
          title={`How ${sc.label} comes in`}
          className={cn(
            'absolute top-[-1px] z-[4] -translate-x-1/2 rounded-[5px] border px-[5px] py-[3px] font-mono text-[9px] leading-none font-semibold tracking-[.04em] uppercase',
            own ? 'border-accent/80 bg-[#3a2410] text-accent2' : 'border-track-scene/70 bg-[#2a1d38] text-[#d8c7ff]',
            'hover:border-accent data-[state=open]:border-accent data-[state=open]:text-ink',
          )}
          style={{ left }}
          data-testid={`via-${i}`}
        >
          {viaName(sc.screen, sc.via)}
        </button>
      </Popover.Trigger>
      <Popover.Portal>
        <Popover.Content side="top" sideOffset={8} collisionPadding={12} className="z-50 grid w-[300px] gap-2.5 rounded-[14px] border border-line2 bg-[#1c1c20] p-3 shadow-[0_16px_40px_rgba(0,0,0,.5)]">
          <div className="flex items-center justify-between gap-2 text-[12.5px] text-ink2">
            <span className="truncate">
              {prev ? prev.label : 'Intro'} <em className="text-ink3 not-italic">→</em> <b className="font-semibold text-ink">{sc.label}</b>
            </span>
            <Popover.Close aria-label="Close" className="grid size-6 place-items-center rounded-[6px] text-ink3 hover:bg-panel3 hover:text-ink">
              <X className="size-3.5" />
            </Popover.Close>
          </div>
          <div className="grid grid-cols-2 gap-1.5">
            {opts.map(([k, n, d]) => (
              <button
                key={k}
                title={d}
                onClick={() => pick(k)}
                className={cn('rounded-[9px] border border-transparent bg-panel2 px-2.5 py-2 text-left text-[12.5px] hover:border-line2', own && k === cur && 'border-accent bg-accent/10')}
              >
                <b className="block font-semibold">{n}</b>
                <span className="text-[11px] leading-tight text-ink3">{d}</span>
              </button>
            ))}
          </div>
          <button
            onClick={() => pick('')}
            className={cn('rounded-[9px] border border-dashed border-line2 px-2.5 py-2 text-left text-xs text-ink2 hover:text-ink', !own && 'border-solid border-accent text-ink')}
          >
            The look's own{own ? '' : ` · ${viaName(sc.screen, sc.via)}`}
          </button>
          <p className="m-0 text-[11.5px] text-ink3">Each pick plays here as soon as you make it.</p>
        </Popover.Content>
      </Popover.Portal>
    </Popover.Root>
  );
}
