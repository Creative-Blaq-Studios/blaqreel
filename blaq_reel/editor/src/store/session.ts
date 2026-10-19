import { usePlan } from '@/api/queries';
import { useEditor } from './editor';

/** The plan of the reel open, as last worked out from the saved spec. */
export function usePlanNow() {
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const saved = useEditor((s) => s.saved);
  return usePlan(reel, format, saved).data ?? null;
}
