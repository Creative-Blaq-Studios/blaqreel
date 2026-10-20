import { useEditor } from '@/store/editor';
import { ActionInspector } from './ActionInspector';
import { Body, Head } from './common';
import { LineInspector } from './LineInspector';
import { LookInspector, MusicInspector, SfxInspector } from './LookInspector';
import { EndInspector, IntroInspector, markInspectorFor, SpokenWordsInspector } from './Marks';
import { MediaInspector } from './MediaInspector';
import { ReelInspector } from './ReelInspector';
import { SceneInspector } from './SceneInspector';
import { StageInspector } from './StageInspector';

/** The inspector: what is selected, or the reel. */
export function Inspector() {
  const sel = useEditor((s) => s.selection);
  const has = useEditor((s) => !!s.spec);
  return (
    <aside aria-label="Inspector" className="flex min-w-0 flex-col overflow-hidden rounded-lg border border-line bg-panel">
      {!has ? (
        <>
          <Head colour="var(--color-accent)" title="Reel" />
          <Body>
            <p className="mt-3 text-xs text-ink3">Open or start a narrated reel to edit it.</p>
          </Body>
        </>
      ) : sel?.type === 'line' ? (
        <LineInspector key={`l${sel.i}`} i={sel.i} />
      ) : sel?.type === 'action' ? (
        <ActionInspector key={`a${sel.key.line}${sel.key.anchor}${sel.key.kind}${sel.key.n ?? ''}`} k={sel.key} />
      ) : sel?.type === 'stage' ? (
        <StageInspector key={`p${sel.line}${sel.anchor}`} sel={sel} />
      ) : sel?.type === 'scene' ? (
        <SceneInspector key={`s${sel.i}`} i={sel.i} />
      ) : sel?.type === 'look' ? (
        <LookInspector key={`k${sel.i}`} i={sel.i} />
      ) : sel?.type === 'music' ? (
        <MusicInspector />
      ) : sel?.type === 'mark' ? (
        markInspectorFor(sel.id) === 'intro' ? (
          <IntroInspector />
        ) : markInspectorFor(sel.id) === 'end' ? (
          <EndInspector />
        ) : (
          <SpokenWordsInspector />
        )
      ) : sel?.type === 'media' ? (
        <MediaInspector key={`m${sel.i}`} i={sel.i} />
      ) : sel?.type === 'sfx' ? (
        <SfxInspector key={`f${sel.i}`} i={sel.i} />
      ) : (
        <ReelInspector />
      )}
    </aside>
  );
}
