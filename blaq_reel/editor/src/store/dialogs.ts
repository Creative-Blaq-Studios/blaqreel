import { create } from 'zustand';

/** Which dialog is open, so anything can open one. */
export type DialogName = 'render' | 'renders' | 'translate' | 'newReel' | 'rename' | 'align' | 'script' | 'draft' | 'intro' | null;

export const useDialogs = create<{ open: DialogName; show: (d: DialogName) => void }>((set) => ({
  open: null,
  show: (open) => set({ open }),
}));
