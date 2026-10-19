import { useEffect, useRef } from 'react';
import { useStudioState } from '@/api/queries';
import { live, useLive } from '@/live/bridge';
import { clock, useClock } from '@/store/clock';
import { useEditor } from '@/store/editor';
import { usePreviewView } from '@/store/view';

/**
 * The live preview in its frame, filling the stage: the real reel, with the
 * app's own screens, drawn as the editor plays and edits it.
 */
export function LiveFrame() {
  const ref = useRef<HTMLIFrameElement>(null);
  const { data: state } = useStudioState();
  const build = useLive((s) => s.build);
  const up = useLive((s) => s.up);
  const loaded = useLive((s) => s.loaded);
  const reel = useEditor((s) => s.reel);
  const format = useEditor((s) => s.format);
  const spec = useEditor((s) => s.spec);
  const l = state?.live;

  // A new build: the frame opens it.
  useEffect(() => {
    live.attach(ref.current);
    if (!l?.ready || l.build === build || !ref.current) return;
    live.booted(l.build);
    ref.current.src = `/live/index.html?root=${encodeURIComponent(l.root)}&b=${l.build}`;
  }, [l?.ready, l?.build, l?.root, build]);

  useEffect(() => {
    const on = (e: MessageEvent) => {
      const kind = live.receive(e);
      if (kind === 'loaded') {
        const c = useClock.getState();
        live.time(c.t, c.playing, usePreviewView.getState().parts);
      }
    };
    addEventListener('message', on);
    return () => removeEventListener('message', on);
  }, []);

  // Flutter focuses itself as a reel loads, which would take every key
  // (Space, ⌘Z) from the editor after each edit: focus goes straight back
  // to what had it.
  useEffect(() => {
    let last: HTMLElement | null = null;
    const keep = (e: FocusEvent) => {
      if (e.target instanceof HTMLElement && e.target !== ref.current) last = e.target;
    };
    const back = () =>
      setTimeout(() => {
        if (document.activeElement !== ref.current) return;
        ref.current?.blur();
        if (last?.isConnected) last.focus({ preventScroll: true });
      });
    // A press on the page's background lets go of the last control.
    const press = () => {
      last = null;
    };
    addEventListener('pointerdown', press, true);
    addEventListener('focusin', keep);
    addEventListener('blur', back);
    return () => {
      removeEventListener('pointerdown', press, true);
      removeEventListener('focusin', keep);
      removeEventListener('blur', back);
    };
  }, []);

  // The spec as it is edited, unsaved edits and all; at once when the
  // frame comes up, else a moment after the last edit.
  useEffect(() => {
    if (!up || !reel || !spec) return;
    const t = setTimeout(() => live.load(reel, format, spec, clock.now()), 40);
    return () => clearTimeout(t);
  }, [up, reel, format, spec]);

  // The playhead, every frame while playing.
  useEffect(() => {
    if (!loaded) return;
    const c = useClock.getState();
    const parts = () => usePreviewView.getState().parts;
    live.time(c.t, c.playing, parts());
    const offClock = useClock.subscribe((s, was) => {
      if (s.t !== was.t || s.playing !== was.playing) live.time(s.t, s.playing, parts());
    });
    // Parts turned on: ask for the screen's at once.
    const offView = usePreviewView.subscribe((v, was) => {
      if (v.parts && !was.parts) live.askParts();
    });
    return () => {
      offClock();
      offView();
    };
  }, [loaded]);

  return (
    <iframe
      ref={ref}
      title="The live preview"
      tabIndex={-1}
      inert
      className="pointer-events-none absolute inset-0 block size-full border-0 bg-app"
      style={{ visibility: loaded ? 'visible' : 'hidden' }}
    />
  );
}
