import { closestCenter, DndContext, KeyboardSensor, PointerSensor, useSensor, useSensors, type DragEndEvent } from '@dnd-kit/core';
import { SortableContext, sortableKeyboardCoordinates, useSortable, verticalListSortingStrategy } from '@dnd-kit/sortable';
import { CSS } from '@dnd-kit/utilities';
import { GripVertical, Plus } from 'lucide-react';
import type { PlanLine, SpecLine } from '@/api/types';
import { cn } from '@/lib/cn';
import { addLine, moveLine } from '@/spec/ops';
import { clock, useClock } from '@/store/clock';
import { useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { tc } from './inspector/common';
import { Marked } from './ui/fields';
import { useProblems } from '@/store/problems';

/**
 * The script: every line in order. Click one to edit it (and go to it),
 * drag its grip to move it; the line at the playhead is marked.
 */
const NO_LINES: SpecLine[] = [];

export function ScriptPanel() {
  const lines = useEditor((s) => s.spec?.lines ?? NO_LINES);
  const sel = useEditor((s) => s.selection);
  const select = useEditor((s) => s.select);
  const edit = useEditor((s) => s.edit);
  const plan = usePlanNow();
  const t = useClock((s) => s.t);
  const sensors = useSensors(useSensor(PointerSensor, { activationConstraint: { distance: 4 } }), useSensor(KeyboardSensor, { coordinateGetter: sortableKeyboardCoordinates }));
  let cur = -1;
  plan?.lines.forEach((l, i) => {
    if (t >= (l.show?.s ?? l.s) - 0.3) cur = i;
  });
  const on = sel?.type === 'line' ? sel.i : sel?.type === 'action' ? sel.key.line : -1;
  const ids = lines.map((_, i) => `line-${i}`);

  const end = (e: DragEndEvent) => {
    if (!e.over || e.active.id === e.over.id) return;
    const from = ids.indexOf(String(e.active.id));
    const to = ids.indexOf(String(e.over.id));
    edit((d) => moveLine(d, from, to));
    select({ type: 'line', i: to });
  };

  const problems = useProblems((s) => s.problems);
  const whole = problems.filter((p) => p.line == null);
  return (
    <div className="grid gap-2" data-testid="script">
      {problems.length > 0 && (
        <div className="grid gap-1 rounded-[10px] border border-warn/30 bg-warn/8 px-[11px] py-2.5 text-xs leading-snug text-ink2">
          <span>
            <b className="text-ink">{problems.length} to put right</b> from the drafter. Each sits on its line and clears when you fix it.
          </span>
          {whole.map((p, k) => (
            <span key={k}>{p.message}</span>
          ))}
        </div>
      )}
      <DndContext sensors={sensors} collisionDetection={closestCenter} onDragEnd={end}>
        <SortableContext items={ids} strategy={verticalListSortingStrategy}>
          {lines.map((l, i) => (
            <LineCard
              key={ids[i]}
              id={ids[i]}
              i={i}
              line={l}
              planned={plan?.lines[i]}
              notes={problems.filter((p) => p.line === i).map((p) => p.message)}
              current={i === cur}
              selected={i === on}
              onSelect={() => {
                select({ type: 'line', i });
                const p = plan?.lines[i];
                if (p) clock.seek((p.show?.s ?? p.s) + 0.02);
              }}
            />
          ))}
        </SortableContext>
      </DndContext>
      <button
        onClick={() => {
          const at = edit((d) => addLine(d, lines.length - 1));
          if (at != null) select({ type: 'line', i: at });
        }}
        className="mt-1 flex w-full items-center justify-center gap-2 rounded-[10px] border border-dashed border-line2 p-2.5 text-[13px] text-ink2 hover:border-ink3 hover:text-ink"
      >
        <Plus className="size-3.5" />
        Add a line
      </button>
    </div>
  );
}

function LineCard({
  id,
  i,
  line,
  planned,
  notes,
  current,
  selected,
  onSelect,
}: {
  id: string;
  i: number;
  line: SpecLine;
  planned?: PlanLine;
  notes: string[];
  current: boolean;
  selected: boolean;
  onSelect: () => void;
}) {
  const { attributes, listeners, setNodeRef, transform, transition, isDragging } = useSortable({ id });
  return (
    <div
      ref={setNodeRef}
      style={{ transform: CSS.Transform.toString(transform), transition }}
      className={cn(
        'group relative flex rounded-[10px] border border-transparent bg-panel2 hover:border-line2',
        notes.length > 0 && 'border-warn/40',
        current && 'border-track-words',
        selected && 'border-accent',
        isDragging && 'z-10 shadow-[0_12px_30px_rgba(0,0,0,.5)]',
      )}
    >
      <button
        {...attributes}
        {...listeners}
        aria-label={`Move line ${i + 1}`}
        className="flex w-5 flex-none cursor-grab touch-none items-start justify-center pt-2.5 text-ink3 opacity-40 group-hover:opacity-100 active:cursor-grabbing"
      >
        <GripVertical className="size-3.5" />
      </button>
      <button onClick={onSelect} className="min-w-0 flex-1 py-2.5 pr-[11px] text-left text-[13px] leading-normal" data-testid={`line-${i}`}>
        <span className="mb-1 flex justify-between gap-2 font-mono text-[10.5px] text-ink3">
          <span className="truncate">
            {String(i + 1).padStart(2, '0')} · {line.screen}
            {line.chapter ? ` · ${line.chapter}` : ''}
          </span>
          <span>{planned ? tc(planned.s) : ''}</span>
        </span>
        <Marked say={String(line.say ?? '')} />
        {notes.map((n, k) => (
          <span key={k} className="mt-1.5 block border-t border-dashed border-line2 pt-1.5 text-[11.5px] leading-snug text-warn">
            {n}
          </span>
        ))}
      </button>
    </div>
  );
}
