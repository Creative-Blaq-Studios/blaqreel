import { produce } from 'immer';
import { temporal } from 'zundo';
import { create } from 'zustand';
import type { Format, Spec } from '@/api/types';
import { FORMATS } from '@/api/types';
import type { ActionKey } from '@/spec/ops';
import type { PartRef } from '@/spec/parts';
import { useProblems } from './problems';

/**
 * What is selected: a line, a scene, an action (by its line, anchor and
 * kind, so it stays selected when the plan is worked out again), or
 * nothing, which is the reel.
 */
export type Selection =
  | { type: 'line'; i: number }
  | { type: 'scene'; i: number }
  | { type: 'action'; key: ActionKey }
  | { type: 'look'; i: number }
  | { type: 'music' }
  | { type: 'sfx'; i: number }
  | { type: 'mark'; id: string }
  | { type: 'media'; i: number }
  /** Parts of the screen picked on the preview, moved by the word [anchor] of line [line]; each with its place on the screen (points). */
  | { type: 'stage'; line: number; anchor: string; parts: StagePart[] };

export type StagePart = { ref: PartRef; rect: [number, number, number, number] };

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
  /** Whether a drag is changing the spec: it is saved when the drag ends. */
  dragging: boolean;
  selection: Selection | null;

  /** Opens [reel] with its [spec], forgetting the last reel's history. */
  open: (reel: string, spec: Spec) => void;
  setFormat: (f: Format) => void;
  select: (s: Selection | null) => void;
  /** Changes the spec through [fn] (an immer draft); one step of undo. Returns what [fn] did. */
  edit: <T>(fn: (draft: Spec) => T) => T | undefined;
  /** Changes the spec while a drag is under way: shown at once, one undo step when [commit]ted. */
  preview: (fn: (draft: Spec) => void) => void;
  /** Ends a drag: everything it changed becomes one undo step. */
  commit: () => void;
  /** A save of [spec] landed. */
  markSaved: (spec: Spec) => void;
};

/** The spec when the drag under way started. */
let dragStart: Spec | null = null;

export const useEditor = create<EditorState>()(
  temporal(
    (set, get) => ({
      reel: null,
      format: 'wide',
      spec: null,
      saved: 0,
      dirty: false,
      dragging: false,
      selection: null,
      open: (reel, spec) => {
        const format = FORMATS.includes(spec.format as Format) ? (spec.format as Format) : 'wide';
        dragStart = null;
        set({ reel, spec, format, dirty: false, dragging: false, selection: null });
        useProblems.setState({ problems: [], target: null });
        useEditor.temporal.getState().clear();
      },
      setFormat: (format) => set({ format }),
      select: (selection) => set({ selection }),
      edit: (fn) => {
        const spec = get().spec;
        if (!spec) return undefined;
        let out: ReturnType<typeof fn> | undefined;
        const next = produce(spec, (d) => {
          out = fn(d);
        });
        if (next !== spec) set({ spec: next, dirty: true });
        return out;
      },
      preview: (fn) => {
        const spec = get().spec;
        if (!spec) return;
        if (!dragStart) {
          dragStart = spec;
          useEditor.temporal.getState().pause();
        }
        set({ spec: produce(spec, (d) => void fn(d)), dirty: true, dragging: true });
      },
      commit: () => {
        if (!dragStart) return;
        const end = get().spec;
        set({ spec: dragStart });
        dragStart = null;
        useEditor.temporal.getState().resume();
        set({ spec: end, dragging: false, dirty: true });
      },
      markSaved: (spec) => set((s) => ({ saved: s.saved + 1, dirty: s.spec !== spec })),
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

/**
 * Applies [fn] to the spec: shown at once while a drag is under way
 * ([final] false), and an undo step once it ends or for a single change.
 */
export function change(fn: (draft: Spec) => void, final = true) {
  const s = useEditor.getState();
  if (!final) s.preview(fn);
  else if (s.dragging) {
    s.preview(fn);
    s.commit();
  } else s.edit(fn);
}
