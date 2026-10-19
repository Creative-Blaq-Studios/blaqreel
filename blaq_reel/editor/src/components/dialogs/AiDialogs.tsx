import { useEffect, useState } from 'react';
import { toast } from 'sonner';
import { api } from '@/api/client';
import { queries } from '@/api/queryClient';
import { useSpecs } from '@/api/queries';
import type { Problem, Spec } from '@/api/types';
import { useDialogs } from '@/store/dialogs';
import { useEditor } from '@/store/editor';
import { runJob, useJobs } from '@/store/jobs';
import { useProblems } from '@/store/problems';
import { useClaudePanel } from '../ClaudePanel';
import { Button } from '../ui/button';
import { Dialog } from '../ui/dialog';
import { Note, Options, TextArea, TextInput } from '../ui/fields';
import { SliderRow } from '../ui/slider-row';

type Draft = { spec: Spec; problems?: Problem[]; words?: number; seconds?: number; target?: { seconds: number; pace: number } };

/**
 * Drafts the script with Claude Code from a brief: the lines, the screen
 * each plays on and the actions on their words. Into this reel as one
 * change ⌘Z undoes, or as a new reel; the drafter's notes stay on their
 * lines until they are put right.
 */
export function DraftDialog({ onOpen }: { onOpen: (reel: string) => void }) {
  const open = useDialogs((s) => s.open === 'draft');
  const show = useDialogs((s) => s.show);
  const spec = useEditor((s) => s.spec);
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const { data: specs = [] } = useSpecs();
  const job = useJobs((s) => s.jobs.draft);
  const voice = (spec?.voice ?? {}) as { pace?: number; tone?: string };
  const pace = voice.pace ?? 150;
  const [fresh, setFresh] = useState(false);
  const [brief, setBrief] = useState('');
  const [name, setName] = useState('');
  const [arc, setArc] = useState('walkthrough');
  const [seconds, setSeconds] = useState(30);
  const [tone, setTone] = useState('');
  const [revise, setRevise] = useState(false);
  const running = job?.state === 'queued' || job?.state === 'running';
  useEffect(() => {
    if (!open) return;
    setFresh(!spec);
    let n = 1;
    while (specs.some((x) => x.name === `draft-${n}`)) n++;
    setName(`draft-${n}`);
    setArc(spec?.arc === 'explainer' ? 'explainer' : 'walkthrough');
    setTone(voice.tone ?? '');
    // Only on opening.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open]);
  const w = (seconds * pace) / 60;

  const go = async () => {
    if (!brief.trim()) return toast('Say what the reel shows');
    const target = fresh ? name : reel!;
    if (fresh && !/^[a-z0-9][a-z0-9_-]{0,60}$/.test(target)) return toast('A reel name is lowercase letters, digits, - and _');
    useClaudePanel.getState().show(true);
    const j = await runJob('draft', 'draft', { reel: target, brief: brief.trim(), arc, seconds, pace, tone: tone.trim(), format, revise });
    if (j?.state !== 'done' || !j.result) return;
    const res = j.result as unknown as Draft;
    const n = res.spec.lines?.length ?? 0;
    if (fresh || !useEditor.getState().spec) {
      await api.saveSpec(target, res.spec);
      await queries.invalidateQueries({ queryKey: ['specs'] });
      onOpen(target);
    } else {
      useEditor.getState().edit((d) => {
        for (const k of Object.keys(d)) delete d[k];
        Object.assign(d, structuredClone(res.spec));
      });
      useEditor.getState().select(null);
    }
    useProblems.setState({ problems: res.problems ?? [], target: res.target ? { seconds: res.target.seconds, pace: res.target.pace } : null });
    const left = res.problems?.length ?? 0;
    toast.success(`Drafted ${n} lines, ${res.words} words, about ${Math.round(res.seconds ?? 0)} s${left ? ` · ${left} to put right, shown on their lines` : ''}${fresh ? '' : ' (⌘Z undoes)'}`);
    show(null);
  };

  return (
    <Dialog open={open} onOpenChange={(o) => show(o ? 'draft' : null)} title="Draft the script" wide>
      <Note>Claude Code writes the lines, the screen each one plays on and the actions on their words, from your brief. {fresh ? 'It makes a new reel.' : 'It replaces this reel’s script; ⌘Z brings the old one back.'}</Note>
      {spec && (
        <label className="flex items-center gap-2 text-[12.5px] text-ink2">
          <input type="checkbox" className="accent-accent" checked={fresh} onChange={(e) => setFresh(e.target.checked)} />
          As a new reel
        </label>
      )}
      <TextArea label="The brief" rows={4} value={brief} onType={setBrief} onCommit={setBrief} />
      <Note>What the reel shows, who it is for, and the one thing to remember.</Note>
      {fresh && <TextInput label="Reel name" mono value={name} onCommit={(x) => setName(x.trim().toLowerCase())} suffix="name" />}
      <Options
        label="Arc"
        value={arc}
        onChange={setArc}
        options={[
          ['walkthrough', 'Walkthrough'],
          ['explainer', 'Explainer'],
        ]}
      />
      <SliderRow label="Length" value={seconds} min={10} max={90} step={5} unit=" s" onChange={(x) => setSeconds(x)} />
      <Note>
        About {Math.round(w)} words at {pace} a minute ({Math.ceil(w * 0.9)} to {Math.floor(w * 1.1)}), in {Math.max(3, Math.round(seconds / 12))} to {Math.max(7, Math.round(seconds / 6))} lines.
      </Note>
      <TextInput label="Tone" value={tone} onCommit={setTone} placeholder="warm, plain, unhurried, like showing a friend" suffix="tone" />
      {!fresh && (spec?.lines?.length ?? 0) > 1 && (
        <label className="flex items-center gap-2 text-[12.5px] text-ink2">
          <input type="checkbox" className="accent-accent" checked={revise} onChange={(e) => setRevise(e.target.checked)} />
          Start from the current script and revise it
        </label>
      )}
      {job && job.state !== 'done' && (
        <div className="grid gap-1.5">
          <Note tone={job.state === 'failed' ? 'bad' : undefined}>{job.state === 'failed' ? job.error : 'Claude Code is writing the script…'}</Note>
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
          {running ? 'Drafting…' : job?.state === 'failed' ? 'Try again' : 'Draft the script'}
        </Button>
      </div>
    </Dialog>
  );
}

/** Up to three hook lines before the voice, written by Claude Code, as one change ⌘Z undoes. */
export function IntroDialog() {
  const open = useDialogs((s) => s.open === 'intro');
  const show = useDialogs((s) => s.show);
  const [asks, setAsks] = useState('');
  const [busy, setBusy] = useState(false);
  const go = async () => {
    const spec = useEditor.getState().spec;
    if (!spec) return;
    setBusy(true);
    useClaudePanel.getState().show(true);
    toast('Claude is writing the intro');
    try {
      const r = await api.writeIntro(spec, asks);
      if (!r.ok) throw new Error(r.error ?? 'no answer');
      const d = r.intro ?? {};
      useEditor.getState().edit((s) => {
        const o = (s.open && typeof s.open === 'object' ? { ...(s.open as Record<string, unknown>) } : {}) as Record<string, unknown>;
        const lines = (d.lines ?? []).map((x) => String(x).trim()).filter(Boolean);
        if (lines.length) o.lines = lines;
        else delete o.lines;
        if (d.logo === null || d.logo === 'none') o.logo = null;
        else if (d.logo) o.logo = d.logo;
        if (typeof d.length === 'number') o.length = Math.round(Math.max(1.2, Math.min(10, d.length)) * 10) / 10;
        if (d.reveal) o.reveal = d.reveal === 'type' ? 'typewriter' : d.reveal;
        delete o.off;
        s.open = o;
      });
      useEditor.getState().select({ type: 'mark', id: 'open.lines' });
      toast.success(d.note ?? 'Intro written: the voice starts after it');
      show(null);
    } catch (e) {
      toast.error(`It did not work: ${(e as Error).message}`);
    } finally {
      setBusy(false);
    }
  };
  return (
    <Dialog open={open} onOpenChange={(o) => show(o ? 'intro' : null)} title="Write the intro">
      <TextArea label="What should the intro do?" rows={3} value={asks} onType={setAsks} onCommit={setAsks} />
      <Note>Empty: a strong opening. It runs on your own Claude Code in the app’s folder.</Note>
      <div className="flex justify-end gap-2">
        <Button onClick={() => show(null)}>Cancel</Button>
        <Button variant="primary" disabled={busy} onClick={go}>
          {busy ? 'Writing…' : 'Write it'}
        </Button>
      </div>
    </Dialog>
  );
}
