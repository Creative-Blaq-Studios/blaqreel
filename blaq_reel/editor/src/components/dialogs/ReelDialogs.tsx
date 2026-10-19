import { useQuery } from '@tanstack/react-query';
import { useEffect, useState } from 'react';
import { toast } from 'sonner';
import { api } from '@/api/client';
import { queries } from '@/api/queryClient';
import { useCatalogue, useSpecs } from '@/api/queries';
import type { Spec } from '@/api/types';
import { useDialogs } from '@/store/dialogs';
import { useEditor } from '@/store/editor';
import { runJob, useJobs } from '@/store/jobs';
import { Button } from '../ui/button';
import { Dialog } from '../ui/dialog';
import { Note, TextInput } from '../ui/fields';

const NAME = /^[a-z0-9][a-z0-9_-]{0,60}$/;

/** A name for a reel: lowercase letters, digits, - and _. */
function NameField({ value, onChange, onDone }: { value: string; onChange: (v: string) => void; onDone: () => void }) {
  return (
    <input
      autoFocus
      value={value}
      onChange={(e) => onChange(e.target.value.toLowerCase())}
      onKeyDown={(e) => e.key === 'Enter' && onDone()}
      aria-label="Reel name"
      className="rounded-[9px] border border-line2 bg-panel2 px-3 py-2 font-mono text-[13px] text-ink outline-0 focus:border-accent"
    />
  );
}

/** Starts a new narrated reel on the first staged screen, and opens it. */
export function NewReelDialog({ onOpen }: { onOpen: (reel: string) => void }) {
  const open = useDialogs((s) => s.open === 'newReel');
  const show = useDialogs((s) => s.show);
  const { data: specs = [] } = useSpecs();
  const { data: cat } = useCatalogue();
  const [name, setName] = useState('');
  useEffect(() => {
    if (!open) return;
    let n = 1;
    while (specs.some((x) => x.name === `narrated-${n}`)) n++;
    setName(`narrated-${n}`);
  }, [open, specs]);
  const bad = !NAME.test(name) ? 'Lowercase letters, digits, - and _' : specs.some((x) => x.name === name) ? `There is already a reel called ${name}` : '';
  const make = async () => {
    if (bad) return;
    const first = cat?.screens.find((s) => (s.kind ?? 'screen') === 'screen');
    const spec: Spec = {
      arc: 'walkthrough',
      format: 'wide',
      timing: 'voice',
      voice: { provider: 'kokoro', voice: 'af_heart', pace: 150 },
      lines: [{ screen: first?.id ?? 'home', say: 'Here is what it does.', hold: 0.3 }],
      end: { line: '' },
    };
    try {
      await api.saveSpec(name, spec);
      await queries.invalidateQueries({ queryKey: ['specs'] });
      show(null);
      onOpen(name);
    } catch (e) {
      toast.error(`Could not make it: ${(e as Error).message}`);
    }
  };
  return (
    <Dialog open={open} onOpenChange={(o) => show(o ? 'newReel' : null)} title="New narrated reel">
      <NameField value={name} onChange={setName} onDone={make} />
      <Note tone={bad ? 'bad' : undefined}>{bad || 'It starts with one line on the first staged screen; write the script from there.'}</Note>
      <div className="flex justify-end gap-2">
        <Button onClick={() => show(null)}>Cancel</Button>
        <Button variant="primary" disabled={!!bad} onClick={make}>
          Make it
        </Button>
      </div>
    </Dialog>
  );
}

/** Renames the reel open: its spec moves to the new name. */
export function RenameDialog({ onOpen }: { onOpen: (reel: string) => void }) {
  const open = useDialogs((s) => s.open === 'rename');
  const show = useDialogs((s) => s.show);
  const reel = useEditor((s) => s.reel);
  const { data: specs = [] } = useSpecs();
  const [name, setName] = useState('');
  useEffect(() => {
    if (open) setName(reel ?? '');
  }, [open, reel]);
  const bad = !NAME.test(name) ? 'Lowercase letters, digits, - and _' : name !== reel && specs.some((x) => x.name === name) ? `There is already a reel called ${name}` : '';
  const go = async () => {
    const { spec } = useEditor.getState();
    if (bad || !reel || !spec || name === reel) return show(null);
    try {
      await api.renameSpec(name, reel, spec);
      await queries.invalidateQueries({ queryKey: ['specs'] });
      show(null);
      toast.success(`Renamed to ${name}`);
      onOpen(name);
    } catch (e) {
      toast.error(`Could not rename it: ${(e as Error).message}`);
    }
  };
  return (
    <Dialog open={open} onOpenChange={(o) => show(o ? 'rename' : null)} title={`Rename ${reel ?? ''}`}>
      <NameField value={name} onChange={setName} onDone={go} />
      {bad && <Note tone="bad">{bad}</Note>}
      <div className="flex justify-end gap-2">
        <Button onClick={() => show(null)}>Cancel</Button>
        <Button variant="primary" disabled={!!bad} onClick={go}>
          Rename
        </Button>
      </div>
    </Dialog>
  );
}

/** Times a recording you made: every word is found in it. */
export function AlignDialog() {
  const open = useDialogs((s) => s.open === 'align');
  const show = useDialogs((s) => s.show);
  const reel = useEditor((s) => s.reel);
  const audio = useEditor((s) => String((s.spec?.voice as { audio?: string } | undefined)?.audio ?? ''));
  const [path, setPath] = useState('');
  useEffect(() => {
    if (open) setPath(audio);
  }, [open, audio]);
  return (
    <Dialog open={open} onOpenChange={(o) => show(o ? 'align' : null)} title="Align a recording">
      <TextInput label="Recording" value={path} onCommit={setPath} placeholder="app_reels/voice/recording.wav" suffix="file" />
      <Note>Relative to the app. Empty times the take already there.</Note>
      <div className="flex justify-end gap-2">
        <Button onClick={() => show(null)}>Cancel</Button>
        <Button
          variant="primary"
          onClick={() => {
            show(null);
            void runJob('align', 'align', { reel, ...(path.trim() ? { audio: path.trim() } : {}) }, { start: 'Aligning the recording', done: 'Aligned: every word has its time' });
          }}
        >
          Align
        </Button>
      </div>
    </Dialog>
  );
}

/** The voice script and the text for a voice tool, written beside the reel. */
export function ScriptDialog() {
  const open = useDialogs((s) => s.open === 'script');
  const show = useDialogs((s) => s.show);
  const reel = useEditor((s) => s.reel);
  const q = useQuery({ queryKey: ['script', reel, open], queryFn: () => api.script(reel!), enabled: open && !!reel, gcTime: 0 });
  const copy = (t: string) => navigator.clipboard?.writeText(t).then(() => toast('Copied'), () => toast('Select the text to copy it'));
  return (
    <Dialog open={open} onOpenChange={(o) => show(o ? 'script' : null)} title="The voice script" wide>
      {q.isLoading && <Note>Writing it…</Note>}
      {q.isError && <Note tone="bad">{(q.error as Error).message}</Note>}
      {q.data && (
        <>
          <Note>Written to {q.data.files.join(', ')}.</Note>
          <pre className="max-h-[34vh] overflow-auto rounded-[10px] bg-panel2 p-3 font-mono text-xs whitespace-pre-wrap text-ink2 select-text">{q.data.script}</pre>
          <Note>For a voice tool</Note>
          <pre className="max-h-[18vh] overflow-auto rounded-[10px] bg-panel2 p-3 font-mono text-xs whitespace-pre-wrap text-ink2 select-text">{q.data.tts}</pre>
          <div className="flex justify-end gap-2">
            <Button onClick={() => copy(q.data!.script)}>Copy the script</Button>
            <Button variant="primary" onClick={() => show(null)}>
              Done
            </Button>
          </div>
        </>
      )}
    </Dialog>
  );
}

/** Translates the reel with Claude Code into the languages chosen; each is a spec beside it. */
export function TranslateDialog({ onOpen }: { onOpen: (reel: string) => void }) {
  const open = useDialogs((s) => s.open === 'translate');
  const show = useDialogs((s) => s.show);
  const reel = useEditor((s) => s.reel);
  const base = (reel ?? '').split('.')[0];
  const v = useQuery({ queryKey: ['variants', base], queryFn: () => api.variants(base), enabled: open && !!base });
  const job = useJobs((s) => s.jobs.translate);
  const [picked, setPicked] = useState<Set<string>>(new Set());
  const [other, setOther] = useState('');
  const [force, setForce] = useState(false);
  const running = job?.state === 'queued' || job?.state === 'running';
  const have = new Set((v.data?.languages ?? []).map((x) => x.lang));
  const go = async () => {
    const to = [...picked, ...other.split(',').map((x) => x.trim().toLowerCase()).filter(Boolean)];
    if (!to.length) return toast('Pick a language');
    const j = await runJob('translate', 'translate', { reel: base, to, force });
    if (j?.state !== 'done') return;
    const made = ((j.result?.translations as { lang: string; name?: string; skipped?: boolean; problems?: unknown[] }[]) ?? []).filter((x) => !x.skipped);
    const fix = made.reduce((n, x) => n + (x.problems?.length ?? 0), 0);
    void v.refetch();
    toast.success(made.length ? `Translated into ${made.map((x) => x.name ?? x.lang).join(', ')}${fix ? ` · ${fix} to fix` : ''}` : 'Nothing new to translate');
    show(null);
    if (made.length) onOpen(`${base}.${made[0].lang}`);
  };
  return (
    <Dialog open={open} onOpenChange={(o) => show(o ? 'translate' : null)} title={`Translate ${base}`} wide>
      <Note>
        Claude Code translates each line for speech and moves every anchor onto the words its action lands on in that language. Each language is a file beside the reel:
        app_reels/specs/{base}.&lt;lang&gt;.json.
      </Note>
      <div className="grid grid-cols-[repeat(auto-fill,minmax(150px,1fr))] gap-1.5">
        {(v.data?.suggest ?? []).map((x) => (
          <label key={x.lang} className="flex items-center gap-2 text-[12.5px] text-ink2" title={x.kokoro ? 'Kokoro voices it, free' : 'Kokoro cannot voice it: Azure does (a key)'}>
            <input
              type="checkbox"
              className="accent-accent"
              checked={picked.has(x.lang)}
              onChange={(e) => setPicked((p) => (e.target.checked ? new Set([...p, x.lang]) : new Set([...p].filter((y) => y !== x.lang))))}
            />
            {x.name}
            {!x.kokoro && <small className="text-warn">Azure</small>}
            {have.has(x.lang) && <small className="text-ink3">has it</small>}
          </label>
        ))}
      </div>
      <TextInput label="Other languages" value={other} onCommit={setOther} placeholder="other languages, comma between: ko, sv" />
      <label className="flex items-center gap-2 text-[12.5px] text-ink2">
        <input type="checkbox" className="accent-accent" checked={force} onChange={(e) => setForce(e.target.checked)} />
        Translate again the languages it already has
      </label>
      {job && job.state !== 'done' && (
        <div className="grid gap-1.5">
          <Note tone={job.state === 'failed' ? 'bad' : undefined}>{job.state === 'failed' ? job.error : 'Claude Code is translating…'}</Note>
          <ol className="m-0 grid max-h-[20vh] gap-0.5 overflow-auto pl-5 text-xs text-ink2">
            {(job.log ?? []).slice(-8).map((l, k) => (
              <li key={k}>{l}</li>
            ))}
          </ol>
        </div>
      )}
      <div className="flex justify-end gap-2">
        <Button onClick={() => show(null)}>{running ? 'Hide' : 'Cancel'}</Button>
        <Button variant="primary" disabled={running} onClick={go}>
          {running ? 'Translating…' : job?.state === 'failed' ? 'Try again' : 'Translate'}
        </Button>
      </div>
    </Dialog>
  );
}
