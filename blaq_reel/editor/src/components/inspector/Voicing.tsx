import { useDialogs } from '@/store/dialogs';
import { useEditor } from '@/store/editor';
import { runJob, useJobs } from '@/store/jobs';
import { usePlanNow } from '@/store/session';
import { Button } from '../ui/button';
import { Field, Note } from '../ui/fields';

type Voice = { provider?: string; voice?: string; speed?: number };

/** The voice settings a voicing is asked with. */
const voiceOf = () => {
  const v = (useEditor.getState().spec?.voice ?? {}) as Voice;
  return { provider: v.provider, voice: v.voice, speed: v.speed };
};

/** Voices the whole reel, or line [line] again (the rest of the take is kept). */
export function voice(line?: number) {
  const reel = useEditor.getState().reel;
  if (!reel) return;
  void runJob('voice', line == null ? 'voice' : `voice:${line}`, { reel, ...voiceOf(), ...(line == null ? {} : { line }) }, {
    start: line == null ? 'Voicing the reel' : `Voicing line ${line + 1} again`,
    done: 'Voiced: the timeline follows the take',
  });
}

/** What a job under [key] is doing: its state, its error, the end of its log. */
export function JobNote({ k }: { k: string }) {
  const j = useJobs((s) => s.jobs[k]);
  if (!j) return null;
  const tail = (j.log ?? []).slice(-6).join('\n');
  return (
    <Field label={k.startsWith('voice') ? 'Voicing' : 'Aligning'} hint={j.state}>
      {j.error && <Note tone={j.unimplemented ? 'warn' : 'bad'}>{j.error}</Note>}
      {tail && <pre className="m-0 max-h-[140px] overflow-auto rounded-[9px] bg-panel2 px-2.5 py-2 font-mono text-[11px] leading-[1.45] whitespace-pre-wrap text-ink2">{tail}</pre>}
    </Field>
  );
}

/** The reel's take: voice it, align a recording, write the voice script. */
export function TakeField() {
  const plan = usePlanNow();
  const show = useDialogs((s) => s.show);
  const running = useJobs((s) => ['voice', 'align'].some((k) => s.jobs[k]?.state === 'queued' || s.jobs[k]?.state === 'running'));
  const take = plan?.studio?.take;
  const tm = plan?.timing;
  return (
    <>
      <Field label="Take" hint={take?.exists ? (tm?.source ?? 'take') : 'none yet'}>
        {take?.stale && <Note tone="warn">The words changed since this take: the plan uses estimated times until it is voiced again.</Note>}
        {tm?.matched != null && (
          <Note>
            Heard {tm.matched} of {tm.total} words.
          </Note>
        )}
        <div className="grid grid-cols-2 gap-2">
          <Button variant="primary" disabled={running} onClick={() => voice()}>
            {take?.exists ? 'Voice it again' : 'Voice the reel'}
          </Button>
          <Button disabled={running} onClick={() => show('align')}>
            Align a recording
          </Button>
        </div>
        <Button onClick={() => show('script')}>Write the voice script</Button>
      </Field>
      <JobNote k="voice" />
      <JobNote k="align" />
    </>
  );
}
