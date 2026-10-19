import { create } from 'zustand';

/** What the preview shows over the reel: the safe zone, and the screen's parts to pick. */
export const usePreviewView = create<{ safe: boolean; parts: boolean; setSafe: (v: boolean) => void; setParts: (v: boolean) => void }>((set) => ({
  safe: false,
  parts: false,
  setSafe: (safe) => set({ safe }),
  setParts: (parts) => set({ parts }),
}));
