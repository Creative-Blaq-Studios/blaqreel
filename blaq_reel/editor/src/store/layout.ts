import { create } from 'zustand';
import { createJSONStorage, persist } from 'zustand/middleware';

/** The panels' sizes, dragged by their gaps and kept per browser; null is the default. */
type Layout = { lib: number | null; insp: number | null; tl: number | null; set: (k: 'lib' | 'insp' | 'tl', v: number | null) => void };

export const LIMITS = { lib: [220, 560], insp: [260, 560], tl: [170, 640] } as const;
export const DEFAULTS = { lib: 300, insp: 300 } as const;

const safeStorage = createJSONStorage(() => {
  try {
    return localStorage;
  } catch {
    return { getItem: () => null, setItem: () => {}, removeItem: () => {} };
  }
});

export const useLayout = create<Layout>()(
  persist(
    (set) => ({
      lib: null,
      insp: null,
      tl: null,
      set: (k, v) => set({ [k]: v == null ? null : Math.round(Math.max(LIMITS[k][0], Math.min(LIMITS[k][1], v))) } as Partial<Layout>),
    }),
    { name: 'blaqreel-layout', storage: safeStorage, partialize: (s) => ({ lib: s.lib, insp: s.insp, tl: s.tl }) },
  ),
);
