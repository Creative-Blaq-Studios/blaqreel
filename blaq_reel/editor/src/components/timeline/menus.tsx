import { ContextMenu } from 'radix-ui';
import type { ReactNode } from 'react';
import { toast } from 'sonner';
import { useLooks } from '@/api/queries';
import { cn } from '@/lib/cn';
import { KINDS } from '@/spec/kinds';
import { applyLook, lookTarget, wholeReelLook } from '@/spec/looks';
import { addMoveOnLine } from '@/spec/marks';
import { defaultFor, deleteAction, linesOfScene, setActionKind, setLinesBorrow, setLinesLook, setVia, type ActionKey } from '@/spec/ops';
import { clock } from '@/store/clock';
import { change, useEditor } from '@/store/editor';
import { usePreviewView } from '@/store/view';
import { useLookOptions } from '../inspector/common';
import { textStyles } from '../library/tabs';
import { renderLine } from '../Rendered';
import { useTL } from './context';
import { END_TRANSITIONS, TRANSITIONS } from './model';

const item = 'flex cursor-pointer items-center justify-between gap-3 rounded-[7px] px-2.5 py-1.5 text-[12.5px] outline-none data-[disabled]:opacity-50 data-[highlighted]:bg-panel3 data-[state=open]:bg-panel3';
const content = 'z-50 max-h-[60vh] min-w-[200px] overflow-auto rounded-[12px] border border-line2 bg-[#1c1c20] p-1.5 shadow-[0_16px_40px_rgba(0,0,0,.5)]';

function Item({ children, onSelect, on, hint }: { children: ReactNode; onSelect: () => void; on?: boolean; hint?: string }) {
  return (
    <ContextMenu.Item className={cn(item, on && 'text-accent2')} onSelect={onSelect}>
      <span className="truncate">{children}</span>
      {hint && <span className="font-mono text-[10.5px] text-ink3">{hint}</span>}
    </ContextMenu.Item>
  );
}

function Sub({ label, children }: { label: string; children: ReactNode }) {
  return (
    <ContextMenu.Sub>
      <ContextMenu.SubTrigger className={item}>
        {label} <span className="text-ink3">›</span>
      </ContextMenu.SubTrigger>
      <ContextMenu.Portal>
        <ContextMenu.SubContent className={content} sideOffset={4}>
          {children}
        </ContextMenu.SubContent>
      </ContextMenu.Portal>
    </ContextMenu.Sub>
  );
}

function Menu({ children, items }: { children: ReactNode; items: ReactNode }) {
  return (
    <ContextMenu.Root>
      <ContextMenu.Trigger asChild>{children}</ContextMenu.Trigger>
      <ContextMenu.Portal>
        <ContextMenu.Content className={content}>{items}</ContextMenu.Content>
      </ContextMenu.Portal>
    </ContextMenu.Root>
  );
}

const Sep = () => <ContextMenu.Separator className="my-1 h-px bg-line" />;

/** A scene's menu: its look, its camera and how it comes in. */
export function SceneMenu({ i, children }: { i: number; children: ReactNode }) {
  const { plan, spec } = useTL();
  const looks = useLooks().data?.looks ?? [];
  const { cameras } = useLookOptions();
  const select = useEditor((s) => s.select);
  const sc = plan.scenes[i];
  const ks = sc.screen === 'end' ? [] : linesOfScene(plan, i);
  const end = sc.screen === 'end';
  return (
    <Menu
      items={
        <>
          <Sub label="Look">
            {looks.map((l) => (
              <Item
                key={l.id}
                onSelect={() => {
                  if (end) change((d) => void (d.end = { ...((d.end as object) ?? {}), look: l.id }));
                  else if (ks.length) change((d) => setLinesLook(d, ks[0], ks[ks.length - 1], l.id));
                  toast(`Look: ${l.name}`);
                }}
              >
                {l.name}
              </Item>
            ))}
          </Sub>
          {!end && ks.length > 0 && (
            <Sub label="Camera">
              {cameras.map(([k, n]) => (
                <Item key={k || 'own'} onSelect={() => change((d) => setLinesBorrow(d, ks[0], ks[ks.length - 1], 'camera', k))}>
                  {n}
                </Item>
              ))}
            </Sub>
          )}
          {i > 0 && (
            <Sub label="Comes in by">
              {(end ? END_TRANSITIONS : TRANSITIONS).map(([k, n]) => (
                <Item key={k} on={(sc.via ?? (end ? 'cut' : 'push')) === k} onSelect={() => change((d) => void setVia(d, plan, i, k))}>
                  {n}
                </Item>
              ))}
              <Sep />
              <Item onSelect={() => change((d) => void setVia(d, plan, i, ''))}>The look's own</Item>
            </Sub>
          )}
          <Sep />
          <Item onSelect={() => select({ type: 'scene', i })}>Edit the scene</Item>
          {spec && null}
        </>
      }
    >
      {children}
    </Menu>
  );
}

/** A line's menu: a move on it, its look from there, its text style, a render of it. */
export function LineMenu({ i, children }: { i: number; children: ReactNode }) {
  const { plan } = useTL();
  const looks = useLooks().data?.looks ?? [];
  const select = useEditor((s) => s.select);
  const ln = plan.lines[i];
  const add = (kind: string) => {
    if (['tap', 'focus', 'lift', 'move'].includes(kind)) {
      select({ type: 'line', i });
      clock.seek((ln.show?.s ?? ln.s) + 0.3);
      usePreviewView.setState({ parts: true, mode: 'live', pickKind: kind });
      return toast(`Click the part to ${kind === 'move' ? 'move' : kind}`);
    }
    const t = clock.now();
    const here = ln.anchors.find((x) => t >= x.s - 0.1 && t <= x.e + 0.1)?.label;
    const res = useEditor.getState().edit((d) => addMoveOnLine(d, i, kind, defaultFor(kind, { here: ln.screen, screens: plan.scenes.map((x) => x.screen) }), here));
    if (!res) return;
    if ('error' in res) return toast(res.error);
    select({ type: 'action', key: { line: i, anchor: res.anchor, kind } });
  };
  return (
    <Menu
      items={
        <>
          <Sub label="Add a move">
            {Object.entries(KINDS).map(([k, [n]]) => (
              <Item key={k} onSelect={() => add(k)}>
                {['tap', 'focus', 'lift', 'move'].includes(k) ? `${n} a part…` : n}
              </Item>
            ))}
          </Sub>
          <Sub label="Look from here">
            {looks.map((l) => (
              <Item key={l.id} onSelect={() => change((d) => applyLook(d, { line: i }, l.id))}>
                {l.name}
              </Item>
            ))}
          </Sub>
          <Sub label="Text style">
            <Item onSelect={() => change((d) => ['reveal', 'captions', 'type'].forEach((k) => setLinesBorrow(d, i, i, k, '')))}>The look's own</Item>
            <Sep />
            {textStyles(looks).map((t) => (
              <Item key={t.id} onSelect={() => change((d) => ['reveal', 'captions', 'type'].forEach((k) => setLinesBorrow(d, i, i, k, t.id)))}>
                {t.name}
              </Item>
            ))}
          </Sub>
          <Sep />
          <Item onSelect={() => void renderLine(i)}>Render this line</Item>
          <Item onSelect={() => select({ type: 'line', i })}>Edit the line</Item>
        </>
      }
    >
      {children}
    </Menu>
  );
}

/** A move's menu: change its kind, or delete it. */
export function ActionMenu({ k, children }: { k: ActionKey; children: ReactNode }) {
  const { plan } = useTL();
  const select = useEditor((s) => s.select);
  return (
    <Menu
      items={
        <>
          <Sub label="Change to">
            {Object.entries(KINDS).map(([kind, [n]]) => (
              <Item
                key={kind}
                on={kind === k.kind}
                onSelect={() => {
                  const a = plan.actions.find((x) => x.line === k.line && x.anchor === k.anchor && x.kind === k.kind);
                  const ok = useEditor.getState().edit((d) => setActionKind(d, k, kind, defaultFor(kind, { from: a, screens: plan.scenes.map((x) => x.screen) })));
                  if (!ok) return toast(`“${k.anchor}” already has a ${kind}`);
                  select({ type: 'action', key: { ...k, kind } });
                }}
              >
                {n}
              </Item>
            ))}
          </Sub>
          <Item onSelect={() => select({ type: 'action', key: k })}>Edit it</Item>
          <Sep />
          <Item
            onSelect={() => {
              change((d) => deleteAction(d, k));
              select({ type: 'line', i: k.line });
              toast('Action deleted (⌘Z undoes)');
            }}
          >
            Delete
          </Item>
        </>
      }
    >
      {children}
    </Menu>
  );
}

/** A look band's menu: change its look, or make it the whole reel's. */
export function LookMenu({ i, children }: { i: number; children: ReactNode }) {
  const { plan, spec } = useTL();
  const looks = useLooks().data?.looks ?? [];
  return (
    <Menu
      items={
        <>
          <Sub label="Change the look">
            {looks.map((l) => (
              <Item key={l.id} on={plan.looks[i]?.look === l.id} onSelect={() => change((d) => applyLook(d, lookTarget(spec, plan, i), l.id))}>
                {l.name}
              </Item>
            ))}
          </Sub>
          <Item onSelect={() => change((d) => wholeReelLook(d, plan.looks[i].look))}>This look for the whole reel</Item>
        </>
      }
    >
      {children}
    </Menu>
  );
}
