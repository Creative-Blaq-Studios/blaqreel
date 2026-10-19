/**
 * Follows a drag that starts on [e]: [move] hears how far it has gone (in
 * pixels, once past a few, so a click stays a click), [end] whether it
 * moved at all. While it runs nothing on the page is selected and the
 * cursor stays [cursor].
 */
export function startDrag(
  e: React.PointerEvent,
  { move, end, cursor = 'ew-resize' }: { move: (dx: number, ev: PointerEvent) => void; end: (moved: boolean, ev: PointerEvent) => void; cursor?: string },
) {
  if (e.button !== 0) return;
  e.preventDefault();
  e.stopPropagation();
  const x0 = e.clientX;
  let moved = false;
  const style = document.body.style;
  const was = [style.cursor, style.userSelect];
  const mv = (ev: PointerEvent) => {
    const dx = ev.clientX - x0;
    if (!moved && Math.abs(dx) < 3) return;
    if (!moved) {
      moved = true;
      style.cursor = cursor;
      style.userSelect = 'none';
    }
    move(dx, ev);
  };
  const up = (ev: PointerEvent) => {
    removeEventListener('pointermove', mv);
    removeEventListener('pointerup', up);
    removeEventListener('pointercancel', up);
    [style.cursor, style.userSelect] = was;
    end(moved, ev);
  };
  addEventListener('pointermove', mv);
  addEventListener('pointerup', up);
  addEventListener('pointercancel', up);
}
