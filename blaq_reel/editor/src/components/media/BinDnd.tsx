import { DndContext, DragOverlay, PointerSensor, useSensor, useSensors, type DragEndEvent, type DragStartEvent } from '@dnd-kit/core';
import { useState, type ReactNode } from 'react';
import { addMediaAt, type BinDrag } from './add';

/**
 * Dragging from the media bin onto the frame: the tile follows the
 * pointer, and lands where it is let go over the stage.
 */
export function BinDnd({ children }: { children: ReactNode }) {
  const sensors = useSensors(useSensor(PointerSensor, { activationConstraint: { distance: 5 } }));
  const [dragging, setDragging] = useState<BinDrag | null>(null);
  const start = (e: DragStartEvent) => setDragging((e.active.data.current as BinDrag) ?? null);
  const end = (e: DragEndEvent) => {
    setDragging(null);
    const d = e.active.data.current as BinDrag | undefined;
    if (!d || e.over?.id !== 'stage') return;
    const p = e.activatorEvent as PointerEvent;
    const r = e.over.rect;
    const x = (p.clientX + e.delta.x - r.left) / r.width;
    const y = (p.clientY + e.delta.y - r.top) / r.height;
    void addMediaAt(d, Math.max(0, Math.min(1, x)), Math.max(0, Math.min(1, y)));
  };
  return (
    <DndContext sensors={sensors} onDragStart={start} onDragEnd={end} onDragCancel={() => setDragging(null)}>
      {children}
      <DragOverlay dropAnimation={null}>
        {dragging && (
          <div className="grid h-[54px] w-[90px] place-items-center rounded-[8px] bg-[#e9e9ec] shadow-[0_12px_30px_rgba(0,0,0,.5)]">
            <img src={dragging.item.url} alt="" className="max-h-[42px] max-w-[80%] object-contain" />
          </div>
        )}
      </DragOverlay>
    </DndContext>
  );
}
