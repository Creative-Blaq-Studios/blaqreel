import { ArrowDown, ArrowUp, Plus, Trash2 } from 'lucide-react';
import { useState } from 'react';
import { toast } from 'sonner';
import { useCatalogue } from '@/api/queries';
import { KINDS } from '@/spec/kinds';
import { addAction, addLine, anchorsOf, defaultFor, deleteLine, isSeveral, lineBorrowAt, moveLine, setLine, setLinesBorrow, setSay, SEVERAL } from '@/spec/ops';
import { useLooks } from '@/api/queries';
import { textStyles } from '../library/tabs';
import { screenOptions } from '@/spec/parts';
import { change, useEditor } from '@/store/editor';
import { usePlanNow } from '@/store/session';
import { Button } from '../ui/button';
import { Choice, Field, Marked, Note, TextArea, TextInput } from '../ui/fields';
import { SliderRow } from '../ui/slider-row';
import { Body, Head, tc, useLookOptions } from './common';
import { JobNote, voice } from './Voicing';
import { useProblems } from '@/store/problems';

/** A line: what it says, its anchors and their actions, its screen, pause and chapter. */
export function LineInspector({ i }: { i: number }) {
  const sl = useEditor((s) => s.spec?.lines?.[i]);
  const spec = useEditor((s) => s.spec);
  const looks = useLooks().data?.looks ?? [];
  const count = useEditor((s) => s.spec?.lines?.length ?? 0);
  const select = useEditor((s) => s.select);
  const plan = usePlanNow();
  const { data: cat } = useCatalogue();
  const { looksOr } = useLookOptions();
  const [typing, setTyping] = useState<string | null>(null);
  const notes = useProblems((s) => s.problems).filter((p) => p.line === i);
  if (!sl) return null;
  const ln = plan?.lines[i];
  const say = String(sl.say ?? '');
  const anchors = anchorsOf(say);
  const screens = screenOptions(cat, plan, true);

  const add = (anchor: string, kind: string) => {
    const key = useEditor.getState().edit((d) =>
      addAction(d, i, anchor, kind, defaultFor(kind, { anchor, here: String(sl.screen ?? ''), screens: screens.map(([id]) => id) })),
    );
    if (!key) return toast(`“${anchor}” already has a ${kind}`);
    select({ type: 'action', key });
  };

  return (
    <>
      <Head colour="var(--color-track-voice)" title={`Line ${i + 1}`} sub={ln ? `${tc(ln.s)}–${tc(ln.e)} · ${(ln.e - ln.s).toFixed(1)} s` : undefined} />
      <Body>
        <Field label="What it says">
          <TextArea
            label="What it says"
            value={say}
            onType={setTyping}
            onCommit={(x) => {
              setTyping(null);
              const gone = useEditor.getState().edit((d) => setSay(d, i, x)) ?? 0;
              if (gone) toast(`${gone} action${gone === 1 ? '' : 's'} went with ${gone === 1 ? 'its' : 'their'} anchor (⌘Z undoes)`);
            }}
          />
          <div className="text-[12.5px] leading-normal text-ink2">
            <Marked say={typing ?? say} />
          </div>
          <Note>Words in [brackets] are anchors: actions fire on them, 80 ms before the word.</Note>
        </Field>
        {notes.length > 0 && (
          <Field label="The drafter’s notes" hint={notes.length}>
            {notes.map((p, k) => (
              <Note key={k} tone="warn">
                {p.message}
              </Note>
            ))}
          </Field>
        )}
        <Field label="Anchors" hint={anchors.length}>
          {anchors.length ? (
            anchors.map((a) => {
              const held = sl.do?.[a] ?? {};
              const mine = Object.keys(held);
              // One pill per action: a lift written as a list is a pill per lift.
              const pills = mine.flatMap((k) => (isSeveral(k, held[k]) ? held[k].map((_, n) => ({ kind: k, n })) : [{ kind: k, n: undefined as number | undefined }]));
              return (
                <div key={a} className="grid gap-1.5 rounded-[9px] bg-panel2 px-2.5 py-2">
                  <b className="truncate text-[12.5px] font-semibold" title={a}>
                    {a}
                  </b>
                  <div className="flex flex-wrap items-center gap-1">
                    {pills.map(({ kind: k, n }) => (
                      <button
                        key={`${k}${n ?? ''}`}
                        onClick={() => select({ type: 'action', key: { line: i, anchor: a, kind: k, ...(n != null ? { n } : {}) } })}
                        className="rounded-[6px] bg-accent/16 px-1.5 py-1 font-mono text-[10px] leading-none font-semibold tracking-[.05em] text-accent2 uppercase hover:bg-accent/30"
                      >
                        {k === 'go' ? `go ${String(held.go ?? '')}` : n != null ? `${k} ${n + 1}` : k}
                      </button>
                    ))}
                    <AddAction onPick={(k) => add(a, k)} taken={mine.filter((k) => !SEVERAL.has(k))} anchor={a} />
                  </div>
                </div>
              );
            })
          ) : (
            <Note>None yet: put [brackets] round the words an action should land on.</Note>
          )}
        </Field>
        <Field label="Screen">
          <Choice label="Screen" value={String(sl.screen ?? '')} options={screens} onChange={(x) => change((d) => setLine(d, i, 'screen', x))} />
        </Field>
        <Field>
          <SliderRow
            label="Pause after"
            value={typeof sl.hold === 'number' ? sl.hold : null}
            rest={0}
            min={0}
            max={Math.max(8, sl.hold ?? 0)}
            step={0.1}
            unit=" s"
            unset="none"
            onChange={(x, final) => change((d) => setLine(d, i, 'hold', x || null), final)}
          />
        </Field>
        <Field label="Chapter">
          <TextInput label="Chapter" value={String(sl.chapter ?? '')} placeholder="starts a step: “Check it”" onCommit={(x) => change((d) => setLine(d, i, 'chapter', x.trim()))} />
        </Field>
        <Field label="Text style" hint="this line">
          <Choice
            label="Text style"
            value={lineBorrowAt(spec!, i).reveal ?? ''}
            options={[['', "The look's own"], ...textStyles(looks).map((t): [string, string] => [t.id, t.name])]}
            onChange={(x) =>
              change((d) => {
                for (const k of ['reveal', 'captions', 'type']) setLinesBorrow(d, i, i, k, x);
              })
            }
          />
          <Note>How the words arrive and sit is the look's; this borrows another look's for this line.</Note>
        </Field>
        <Field label="Look from this line">
          <Choice label="Look from this line" value={String(sl.look ?? '')} options={looksOr('Keep the look before')} onChange={(x) => change((d) => setLine(d, i, 'look', x))} />
        </Field>
        <Field label="Voice">
          <Button variant="primary" onClick={() => voice(i)}>
            Re-voice this line
          </Button>
          <Note>The rest of the take is kept.</Note>
        </Field>
        <JobNote k={`voice:${i}`} />
        <Field label="Line">
          <div className="grid grid-cols-2 gap-2">
            <Button
              onClick={() => {
                const at = useEditor.getState().edit((d) => addLine(d, i));
                if (at != null) select({ type: 'line', i: at });
              }}
            >
              <Plus className="size-3.5" />
              Add after
            </Button>
            <Button
              className="text-[#f87171]"
              disabled={count < 2}
              onClick={() => {
                change((d) => deleteLine(d, i));
                select(null);
                toast('Line deleted (⌘Z undoes)');
              }}
            >
              <Trash2 className="size-3.5" />
              Delete
            </Button>
            <Button
              disabled={i === 0}
              onClick={() => {
                change((d) => moveLine(d, i, i - 1));
                select({ type: 'line', i: i - 1 });
              }}
            >
              <ArrowUp className="size-3.5" />
              Move up
            </Button>
            <Button
              disabled={i >= count - 1}
              onClick={() => {
                change((d) => moveLine(d, i, i + 1));
                select({ type: 'line', i: i + 1 });
              }}
            >
              <ArrowDown className="size-3.5" />
              Move down
            </Button>
          </div>
        </Field>
      </Body>
    </>
  );
}

/** A small menu of every action kind an anchor does not carry yet. */
function AddAction({ onPick, taken, anchor }: { onPick: (k: string) => void; taken: string[]; anchor: string }) {
  return (
    <select
      aria-label={`Add an action on ${anchor}`}
      value=""
      onChange={(e) => e.target.value && onPick(e.target.value)}
      className="cursor-pointer rounded-[6px] border-0 bg-panel3 px-1 py-[3px] text-[11px] text-ink2"
    >
      <option value="">＋ action</option>
      {Object.entries(KINDS)
        .filter(([k]) => !taken.includes(k))
        .map(([k, [n]]) => (
          <option key={k} value={k}>
            {n}
          </option>
        ))}
    </select>
  );
}
