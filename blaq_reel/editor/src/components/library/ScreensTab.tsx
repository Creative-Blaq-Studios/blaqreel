import { useQuery } from '@tanstack/react-query';
import { Search } from 'lucide-react';
import { useState } from 'react';
import { toast } from 'sonner';
import { api } from '@/api/client';
import { queries } from '@/api/queryClient';
import { useCatalogue, useStudioState } from '@/api/queries';
import type { CatalogueScreen } from '@/api/types';
import { cn } from '@/lib/cn';
import { setLine, setSceneScreen } from '@/spec/ops';
import { clock } from '@/store/clock';
import { change, useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { useClaudePanel } from '../ClaudePanel';
import { Button } from '../ui/button';
import { Note, SectionTitle } from '../ui/fields';

const KINDS: [string, string][] = [
  ['all', 'All'],
  ['screen', 'Screens'],
  ['sheet', 'Sheets'],
  ['dialog', 'Dialogs'],
  ['component', 'Components'],
];
const BUSY: Record<string, string> = {
  scan: 'Claude is reading the app for its screens, sheets, dialogs and components…',
  find: 'Claude is looking for it…',
  stage: 'Claude is staging them, then the screens are drawn again: a few minutes.',
  draw: 'Drawing the screens again…',
};

/** Everything in the app: what the kit stages (click one to put the line or scene on it), and the rest to stage with Claude. */
export function ScreensTab() {
  const { data: cat, isLoading } = useCatalogue();
  const inv = useQuery({ queryKey: ['inventory'], queryFn: api.inventory });
  const plan = usePlanNow();
  const spec = useEditor((s) => s.spec);
  const sel = useEditor((s) => s.selection);
  const { data: st } = useStudioState();
  const [kind, setKind] = useState('all');
  const [q, setQ] = useState('');
  const [pick, setPick] = useState<Set<string>>(new Set());
  const [busy, setBusy] = useState('');
  const [find, setFind] = useState('');
  const showClaude = useClaudePanel((s) => s.show);
  const screens = cat?.screens ?? [];
  const isComp = (s: { kind?: string }) => (s.kind ?? 'screen') === 'component';
  const match = (s: CatalogueScreen) => (kind === 'all' || (kind === 'component' ? isComp(s) : !isComp(s))) && (!q || `${s.id} ${s.label}`.toLowerCase().includes(q.toLowerCase()));
  const used = new Set(plan?.scenes.map((s) => s.screen));
  const cur = sel?.type === 'scene' ? plan?.scenes[sel.i]?.screen : sel?.type === 'line' ? spec?.lines?.[sel.i]?.screen : null;

  const use = (id: string, label: string) => {
    const sc = plan?.scenes.find((x) => x.screen === id);
    if (sel?.type === 'line' && spec?.lines?.[sel.i]?.screen !== id) {
      change((d) => setLine(d, sel.i, 'screen', id));
      toast(`Line ${sel.i + 1}: ${label}`);
    } else if (sel?.type === 'scene' && plan && plan.scenes[sel.i].screen !== 'end' && !sc) change((d) => setSceneScreen(d, plan, sel.i, id));
    else if (sc) clock.seek(sc.s + 0.05);
    else toast('Select a line or a scene to put it on this screen');
  };
  const job = async (k: string, run: () => Promise<void>) => {
    if (busy) return;
    setBusy(k);
    showClaude(k !== 'draw');
    try {
      await run();
    } catch (e) {
      toast.error((e as Error).message);
    } finally {
      setBusy('');
      void inv.refetch();
    }
  };
  const rest = (inv.data?.items ?? []).filter(
    (i) => !i.staged && (kind === 'all' || (i.kind ?? 'screen') === kind) && (!q || [i.name, i.description, i.route, i.file].some((v) => String(v ?? '').toLowerCase().includes(q.toLowerCase()))),
  );

  return (
    <>
      <label className="flex items-center gap-2 rounded-[10px] bg-panel2 px-2.5 text-[13px] text-ink3">
        <Search className="size-3.5 flex-none" />
        <input type="search" value={q} onChange={(e) => setQ(e.target.value)} placeholder="Search screens" aria-label="Search screens" className="min-w-0 flex-1 border-0 bg-transparent py-2 text-ink outline-0" />
      </label>
      <div className="my-2.5 flex flex-wrap gap-1">
        {KINDS.map(([k, n]) => (
          <button key={k} onClick={() => setKind(k)} className={cn('rounded-[8px] bg-panel2 px-2.5 py-[5px] text-xs text-ink2', k === kind && 'bg-panel3 text-ink shadow-[inset_0_0_0_1px_var(--color-line2)]')}>
            {n}
          </button>
        ))}
      </div>
      {(['Screens', 'Components'] as const).map((g) => {
        const list = screens.filter(match).filter((s) => (g === 'Components') === isComp(s));
        if (!list.length) return null;
        return (
          <div key={g}>
            <SectionTitle>
              {g} in the studio · {list.length}
            </SectionTitle>
            <div className="grid grid-cols-[repeat(auto-fill,minmax(110px,1fr))] gap-2.5">
              {list.map((s) => (
                <button
                  key={s.id}
                  onClick={() => use(s.id, s.label ?? s.id)}
                  title={used.has(s.id) ? 'In the reel: click to go to it' : 'Click to use it for the selected line'}
                  data-testid={`screen-${s.id}`}
                  className={cn('grid overflow-hidden rounded-[12px] border border-transparent bg-panel2 text-left hover:border-line2', cur === s.id && 'border-accent shadow-[0_0_0_1px_var(--color-accent)]')}
                >
                  <span className="grid aspect-[4/5] place-items-center bg-[#0b0b0d]">
                    <img src={`/catalogue/${s.image}`} alt="" loading="lazy" className="h-[92%] max-w-[92%] rounded-[8px] object-contain shadow-[0_6px_16px_rgba(0,0,0,.4)]" />
                  </span>
                  <span className="flex min-w-0 items-center justify-between gap-1.5 px-2 py-1.5 text-xs">
                    <b className="truncate font-semibold">{s.label ?? s.id}</b>
                    {isComp(s) ? <Badge>part</Badge> : used.has(s.id) ? <Badge ok>in reel</Badge> : null}
                  </span>
                </button>
              ))}
            </div>
          </div>
        );
      })}
      {!screens.length && <Note>{isLoading || st?.job === 'Drawing the screens' ? 'Drawing the app’s screens… this takes a minute the first time.' : 'Nothing staged yet: pick from the app below and Claude stages it.'}</Note>}

      <SectionTitle>In the app · not staged{inv.data ? ` · ${rest.length}` : ''}</SectionTitle>
      {busy && <Note>{BUSY[busy]}</Note>}
      {!inv.data ? (
        <Note>Reading the inventory…</Note>
      ) : !inv.data.taken && !busy ? (
        <Note>No inventory yet: read the app below.</Note>
      ) : (
        <div className="grid max-h-[300px] gap-1.5 overflow-auto">
          {rest.map((i) => (
            <label key={i.name} className="grid cursor-pointer grid-cols-[auto_minmax(0,1fr)_auto] items-center gap-2 rounded-[9px] bg-panel2 px-2.5 py-2 text-[12.5px]">
              <input type="checkbox" className="accent-accent" checked={pick.has(i.name)} onChange={(e) => setPick((p) => (e.target.checked ? new Set([...p, i.name]) : new Set([...p].filter((x) => x !== i.name))))} />
              <span className="min-w-0">
                <b className="block truncate font-semibold">{i.name}</b>
                <small className="block truncate text-[11px] text-ink3">{i.description ?? i.route ?? i.file}</small>
              </span>
              <Badge>{i.kind ?? 'screen'}</Badge>
            </label>
          ))}
          {!rest.length && <Note>{q || kind !== 'all' ? 'Nothing here matches.' : 'Everything the app has is staged.'}</Note>}
        </div>
      )}
      <Button
        variant="primary"
        className="mt-2.5 w-full"
        disabled={!pick.size || !!busy}
        onClick={() =>
          job('stage', async () => {
            const items = (inv.data?.items ?? []).filter((i) => pick.has(i.name) && !i.staged);
            toast(`Claude is staging ${items.length}; a few minutes`);
            const r = await api.stage(items);
            if (!r.ok) throw new Error(`Could not stage them: ${r.error ?? 'see the log'}`);
            setPick(new Set());
            await queries.invalidateQueries({ queryKey: ['catalogue'] });
            toast.success(`Staged: ${String(r.summary ?? '').split('\n')[0]}`);
          })
        }
      >
        {busy === 'stage' ? 'Staging…' : pick.size ? `Stage ${pick.size} with Claude` : 'Stage with Claude'}
      </Button>
      <input
        value={find}
        onChange={(e) => setFind(e.target.value)}
        placeholder="Not listed? Describe it: the sheet that confirms a payment"
        aria-label="Describe something in the app"
        className="mt-2.5 w-full rounded-[9px] border border-transparent bg-panel2 px-2.5 py-2 text-[13px] text-ink outline-0 focus:border-line2"
        id="inv-find"
      />
      <div className="mt-1.5 flex flex-wrap gap-1.5">
        <Button
          size="sm"
          disabled={!!busy}
          onClick={() => {
            if (!find.trim()) return toast('Describe what to look for');
            void job('find', async () => {
              const r = await api.findInApp(find.trim());
              const added = r.added ?? [];
              setPick((p) => new Set([...p, ...added.map((i) => i.name)]));
              setKind('all');
              setQ('');
              toast(added.length ? `Found: ${added.map((i) => i.name).join(', ')} (ticked, ready to stage)` : 'Nothing matched that');
            });
          }}
        >
          Ask Claude to find it
        </Button>
        <Button
          size="sm"
          disabled={!!busy}
          onClick={() =>
            job('scan', async () => {
              const r = await api.scanInventory();
              toast(`${r.items.length} places in the app`);
            })
          }
        >
          Read the app again
        </Button>
        <Button
          size="sm"
          disabled={!!busy}
          onClick={() =>
            job('draw', async () => {
              await api.drawScreens();
              for (let n = 0; n < 240; n++) {
                await new Promise((r) => setTimeout(r, 1500));
                if ((await api.state()).job !== 'Drawing the screens') break;
              }
              await queries.invalidateQueries({ queryKey: ['catalogue'] });
              toast('Screens drawn again');
            })
          }
        >
          Draw the screens again
        </Button>
      </div>
      <Note>
        {inv.data?.taken ? `${inv.data.items.length} places, read ${new Date(inv.data.taken).toLocaleString()}. ` : ''}Staging puts a screen in the kit with the demo state it needs; then it is drawn from
        its live widgets, and a line can go on it.
      </Note>
    </>
  );
}

function Badge({ children, ok }: { children: string; ok?: boolean }) {
  return (
    <span className={cn('rounded-[5px] bg-panel3 px-1.5 py-[3px] font-mono text-[9.5px] font-semibold tracking-[.06em] whitespace-nowrap text-ink2 uppercase', ok && 'bg-ok/14 text-ok')}>{children}</span>
  );
}
