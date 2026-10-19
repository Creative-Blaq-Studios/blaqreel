import { toast } from 'sonner';
import { create } from 'zustand';
import { api, StudioError } from '@/api/client';
import { queries } from '@/api/queryClient';
import type { Job } from '@/api/types';

/**
 * The jobs the editor started, by key: `voice` (the reel), `voice:3` (a
 * line), `align`, `translate`, `draft`. Each is polled until it ends; a
 * voicing or aligning that ends has the plan worked out again.
 */
export const useJobs = create<{ jobs: Record<string, Partial<Job>> }>(() => ({ jobs: {} }));

const set = (key: string, j: Partial<Job>) => useJobs.setState((s) => ({ jobs: { ...s.jobs, [key]: j } }));

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));

/** Starts [kind] with [body] under [key]; resolves with the job as it ended, or null when it did not start. */
export async function runJob(kind: string, key: string, body: Record<string, unknown>, said?: { start?: string; done?: string }): Promise<Job | null> {
  let id: string;
  try {
    id = (await api.startJob(kind, body)).id;
  } catch (e) {
    const err = e as StudioError;
    const unimplemented = !!(err.body as { unimplemented?: boolean } | undefined)?.unimplemented;
    set(key, { state: 'failed', error: err.message, unimplemented });
    toast.error(err.message || 'It did not start');
    return null;
  }
  set(key, { id, state: 'queued', log: [] });
  if (said?.start) toast(said.start);
  for (;;) {
    await sleep(900);
    let j: Job;
    try {
      j = await api.job(id);
    } catch {
      set(key, { id, state: 'failed', error: 'The studio lost the job' });
      return null;
    }
    set(key, j);
    if (j.state === 'done') {
      if (kind === 'voice' || kind === 'align') void queries.invalidateQueries({ queryKey: ['plan'] });
      if (said?.done) toast.success(said.done);
      return j;
    }
    if (j.state === 'failed') {
      toast.error(j.error ?? 'It failed');
      return j;
    }
  }
}
