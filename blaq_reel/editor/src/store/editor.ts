import { produce } from 'immer';
import { temporal } from 'zundo';
import { create } from 'zustand';
import type { Format, Spec } from '@/api/types';
import { FORMATS } from '@/api/types';

/** What is selected: a line, a scene, an action of the plan, or the reel. */
export type Selection =
  | { type: 'reel' }
  | { type: 'line'; i: number }
  | { type: 'scene'; i: number }
  | { type: 'action'; i: number };

export type EditorState = {
  /** The reel open, by name; null before one is chosen. */
  reel: string | null;
  /** The frame being previewed. */
  format: Format;
  /** The reel's spec as the editor holds it, unsaved edits and all. */
  spec: Spec | null;
  /** How many saves have landed: the plan is worked out again after each. */
  saved: number;
  /** Whether the spec has edits the studio has not saved yet. */
  dirty: boolean;
  selection: Selection | null;

  /** Opens [reel] with its [spec], forgetting the last reel's history. */
  open: (reel: string, spec: Spec) => void;
  setFormat: (f: Format) => void;
  select: (s: Selection | null) => void;
  /** Changes the spec through [fn] (an immer draft); one step of undo. */
  edit: (fn: (draft: Spec) => void) => void;
  markSaved: () => void;
};

export const useEditor = create<EditorState>()(
  temporal(
    (set) => ({
      reel: null,
      format: 'wide',
      spec: null,
      saved: 0,
      dirty: false,
      selection: null,
      open: (reel, spec) => {
        const format = FORMATS.includes(spec.format as Format) ? (spec.format as Format) : 'wide';
        set({ reel, spec, format, dirty: false, selection: null });
        useEditor.temporal.getState().clear();
      },
      setFormat: (format) => set({ format }),
      select: (selection) => set({ selection }),
      edit: (fn) =>
        set((s) => (s.spec ? { spec: produce(s.spec, fn), dirty: true } : {})),
      markSaved: () => set((s) => ({ saved: s.saved + 1, dirty: false })),
    }),
    {
      // Only the spec is history: the format, the selection and the
      // bookkeeping are not undone.
      partialize: (s) => ({ spec: s.spec }),
      equality: (a, b) => a.spec === b.spec,
      limit: 200,
    },
  ),
);

/** Undoes the last edit; false when there was none. */
export function undo(): boolean {
  const t = useEditor.temporal.getState();
  if (!t.pastStates.length) return false;
  t.undo();
  useEditor.setState({ dirty: true });
  return true;
}

/** Redoes the last undone edit; false when there was none. */
export function redo(): boolean {
  const t = useEditor.temporal.getState();
  if (!t.futureStates.length) return false;
  t.redo();
  useEditor.setState({ dirty: true });
  return true;
}
