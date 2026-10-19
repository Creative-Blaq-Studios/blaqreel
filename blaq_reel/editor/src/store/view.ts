import { create } from 'zustand';

/** What the preview shows over the reel: the safe zone, and the screen's parts to pick. */
export const usePreviewView = create<{
  safe: boolean;
  parts: boolean;
  /** `live`: the app's screens drawn in the page; `rendered`: the renderer's own frames and videos. */
  mode: 'live' | 'rendered';
  /** A move waiting for its part: clicking a part on the preview adds it. */
  pickKind?: string | null;
  setSafe: (v: boolean) => void;
  setParts: (v: boolean) => void;
  setMode: (m: 'live' | 'rendered') => void;
}>((set) => ({
  safe: false,
  parts: false,
  mode: 'live',
  setMode: (mode) => set({ mode }),
  setSafe: (safe) => set({ safe }),
  setParts: (parts) => set({ parts }),
}));
