import { createContext, useContext } from 'react';
import type { Plan, Spec } from '@/api/types';

/** What every track needs: the plan, the spec, the scale, and a tip that follows a drag. */
export type TimelineContext = {
  plan: Plan;
  spec: Spec;
  /** Pixels a second. */
  px: number;
  /** The time under a pointer at [clientX]. */
  timeAt: (clientX: number) => number;
  /** Shows [text] beside the pointer, or hides the tip. */
  tip: (ev: PointerEvent | null, text?: string) => void;
};

export const TL = createContext<TimelineContext | null>(null);

export function useTL() {
  const c = useContext(TL);
  if (!c) throw new Error('A track is drawn outside the timeline');
  return c;
}

/** The width of the track names, left of the lanes. */
export const HEAD_W = 140;
