import { beforeEach, describe, expect, it } from 'vitest';
import type { Spec } from '@/api/types';
import { redo, undo, useEditor } from './editor';

const spec = (): Spec => ({ format: 'vertical', lines: [{ screen: 'home', say: 'Hello [there.]' }] });

describe('the editor store', () => {
  beforeEach(() => useEditor.getState().open('demo', spec()));

  it('given a reel opened, then its format is the spec’s and nothing is dirty or undoable', () => {
    const s = useEditor.getState();
    expect(s.reel).toBe('demo');
    expect(s.format).toBe('vertical');
    expect(s.dirty).toBe(false);
    expect(undo()).toBe(false);
  });

  it('given an edit, when undone and redone, then the spec goes back and forth and stays dirty', () => {
    useEditor.getState().edit((d) => {
      d.lines![0].hold = 0.8;
    });
    expect(useEditor.getState().spec!.lines![0].hold).toBe(0.8);
    expect(useEditor.getState().dirty).toBe(true);

    expect(undo()).toBe(true);
    expect(useEditor.getState().spec!.lines![0].hold).toBeUndefined();
    expect(redo()).toBe(true);
    expect(useEditor.getState().spec!.lines![0].hold).toBe(0.8);
    expect(useEditor.getState().dirty).toBe(true);
  });

  it('given an edit, then the old spec is left untouched (edits are immutable)', () => {
    const before = useEditor.getState().spec!;
    useEditor.getState().edit((d) => {
      d.lines![0].say = 'Changed.';
    });
    expect(before.lines![0].say).toBe('Hello [there.]');
  });

  it('given the format or the selection changed, then there is nothing to undo', () => {
    useEditor.getState().setFormat('wide');
    useEditor.getState().select({ type: 'line', i: 0 });
    expect(undo()).toBe(false);
  });

  it('given a drag that changes the spec many times, then it is one undo step and shows at once', () => {
    const { preview, commit } = useEditor.getState();
    for (const h of [0.2, 0.5, 0.9]) {
      preview((d) => {
        d.lines![0].hold = h;
      });
      expect(useEditor.getState().spec!.lines![0].hold).toBe(h);
    }
    expect(useEditor.getState().dragging).toBe(true);
    commit();
    expect(useEditor.getState().dragging).toBe(false);
    expect(useEditor.getState().spec!.lines![0].hold).toBe(0.9);
    expect(undo()).toBe(true);
    expect(useEditor.getState().spec!.lines![0].hold).toBeUndefined();
    expect(undo()).toBe(false);
  });

  it('given a save of an older spec, then the newer edit is still unsaved', () => {
    const before = useEditor.getState().spec!;
    useEditor.getState().edit((d) => {
      d.look = 'glass';
    });
    useEditor.getState().markSaved(before);
    expect(useEditor.getState().dirty).toBe(true);
    useEditor.getState().markSaved(useEditor.getState().spec!);
    expect(useEditor.getState().dirty).toBe(false);
  });

  it('given another reel opened, then the last reel’s history is gone', () => {
    useEditor.getState().edit((d) => {
      d.look = 'glass';
    });
    useEditor.getState().open('other', spec());
    expect(undo()).toBe(false);
  });
});
