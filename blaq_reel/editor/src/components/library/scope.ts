import type { Plan } from '@/api/types';
import { linesOfScene } from '@/spec/ops';
import type { Selection } from '@/store/editor';

/** Where a borrow from the library goes: the selected scene's lines, the selected line, or the whole reel (null). */
export function scopeOf(sel: Selection | null, plan: Plan | null): { first: number; last: number; name: string; cut?: number } | null {
  if (!plan || !sel) return null;
  if (sel.type === 'scene') {
    const sc = plan.scenes[sel.i];
    const ks = sc && sc.screen !== 'end' ? linesOfScene(plan, sel.i) : [];
    if (ks.length) return { first: ks[0], last: ks[ks.length - 1], name: `scene ${sel.i + 1}` };
  }
  if (sel.type === 'line') return { first: sel.i, last: sel.i, name: `line ${sel.i + 1}` };
  if (sel.type === 'action') return { first: sel.key.line, last: sel.key.line, name: `line ${sel.key.line + 1}` };
  return null;
}
