import { useQueryClient } from '@tanstack/react-query';
import { useEffect } from 'react';
import { toast } from 'sonner';
import { api } from '@/api/client';
import { useEditor } from './editor';
import { recheck } from './problems';

/**
 * Saves the spec a moment after the last edit (not during a drag), then
 * the plan is worked out again from it. A hook of a reel (`promo.hook2`)
 * is previewed, never saved: it is changed in the reel's hooks.
 */
export function useAutosave() {
  const queries = useQueryClient();
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout> | undefined;
    let warned = '';
    const save = async () => {
      const { reel, spec } = useEditor.getState();
      if (!reel || !spec) return;
      try {
        await api.saveSpec(reel, spec);
        useEditor.getState().markSaved(spec);
        void queries.invalidateQueries({ queryKey: ['specs'] });
        void recheck(reel);
      } catch (e) {
        toast.error(`Could not save: ${(e as Error).message}`);
      }
    };
    return useEditor.subscribe((s, was) => {
      // A new spec, or one just marked unsaved (an undo restores it first).
      if ((s.spec === was.spec && s.dirty === was.dirty) || !s.dirty || s.dragging || !s.reel || s.reel !== was.reel) return;
      if (/\.hook\d+$/.test(s.reel)) {
        if (warned !== s.reel) toast('A hook is previewed here, not saved: change it in the reel’s hooks');
        warned = s.reel;
        return;
      }
      clearTimeout(timer);
      timer = setTimeout(save, 450);
    });
  }, [queries]);
}
