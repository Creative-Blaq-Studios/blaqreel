import { create } from 'zustand';
import { createJSONStorage, persist } from 'zustand/middleware';

/** How the timeline is shown: its zoom, the groups shut, the motion rows open. Kept per browser. */
type TimelineView = {
  /** Pixels a second. */
  px: number;
  /** Whether the zoom fits the reel to the width; a zoom by hand turns it off. */
  fit: boolean;
  shut: Record<string, boolean>;
  motionOpen: boolean;
  setPx: (px: number) => void;
  setFit: (fit: boolean) => void;
  toggle: (group: string) => void;
  setMotionOpen: (open: boolean) => void;
};

export const MIN_PX = 8;
export const MAX_PX = 240;

const safeStorage = createJSONStorage(() => {
  try {
    return localStorage;
  } catch {
    return { getItem: () => null, setItem: () => {}, removeItem: () => {} };
  }
});

export const useTimelineView = create<TimelineView>()(
  persist(
    (set) => ({
      px: 60,
      fit: true,
      shut: {},
      motionOpen: true,
      setPx: (px) => set({ px: Math.max(MIN_PX, Math.min(MAX_PX, px)), fit: false }),
      setFit: (fit) => set({ fit }),
      toggle: (g) => set((s) => ({ shut: { ...s.shut, [g]: !s.shut[g] } })),
      setMotionOpen: (motionOpen) => set({ motionOpen }),
    }),
    { name: 'blaqreel-timeline', storage: safeStorage, partialize: (s) => ({ shut: s.shut, motionOpen: s.motionOpen }) },
  ),
);
