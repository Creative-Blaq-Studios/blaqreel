import { create } from 'zustand';
import { api } from '@/api/client';
import type { Problem } from '@/api/types';

/**
 * The drafter's notes on the script after a draft: each sits on its line
 * until the line is put right. Worked out again after every save while
 * there are any; [target] is the length the draft was asked for.
 */
export const useProblems = create<{ problems: Problem[]; target: { seconds: number; pace: number } | null }>(() => ({ problems: [], target: null }));

/** Checks [reel] again against the drafter's rules. */
export async function recheck(reel: string) {
  const { problems, target } = useProblems.getState();
  if (!problems.length) return;
  try {
    const r = await api.check(reel, target);
    useProblems.setState({ problems: r.problems });
  } catch {
    // Kept as they were: the next save tries again.
  }
}
