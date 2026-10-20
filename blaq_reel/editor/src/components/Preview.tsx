import { Camera, Pause, Play, Redo2, Repeat, SkipBack, SkipForward, Undo2 } from 'lucide-react';
import { toast } from 'sonner';
import { api } from '@/api/client';
import { useEffect, useRef, useState } from 'react';
import { useStore } from 'zustand';
import { useStudioState } from '@/api/queries';
import { FORMAT_NAME, FORMAT_RATIO, FORMATS, type Format } from '@/api/types';
import { useLive } from '@/live/bridge';
import { cn } from '@/lib/cn';
import { clock, timecode, useClock } from '@/store/clock';
import { redo, undo, useEditor } from '@/store/editor';
import { LiveFrame } from './LiveFrame';
import { MarksLayer } from './Overlays';
import { PartsLayer } from './StageLayer';
import { useDroppable } from '@dnd-kit/core';
import { dropFiles } from './media/add';
import { renderAll, renderLine, RenderedFrame, useRendered } from './Rendered';
import { usePlanNow } from '@/store/session';
import { Button } from './ui/button';
import { usePreviewView } from '@/store/view';
import { Segmented } from './ui/segmented';
import { Toggle } from './ui/toggle';
import { Tooltip } from './ui/tooltip';

/** The preview: the format, the live stage, its status and the transport. */
export function Preview() {
  const format = useEditor((s) => s.format);
  const setFormat = useEditor((s) => s.setFormat);
  const safe = usePreviewView((s) => s.safe);
  const setSafe = usePreviewView((s) => s.setSafe);
  const parts = usePreviewView((s) => s.parts);
  const setParts = usePreviewView((s) => s.setParts);
  const mode = usePreviewView((s) => s.mode);
  const setMode = usePreviewView((s) => s.setMode);
  // With no live preview to show, the renderer's frames.
  const { data: st } = useStudioState();
  const l = st?.live;
  useEffect(() => {
    if (l && !l.ready && (l.state === 'off' || l.state === 'failed')) setMode('rendered');
  }, [l?.ready, l?.state, l, setMode]);
  const sound = useClock((s) => s.sound);

  return (
    <section aria-label="Preview" className="grid min-h-0 min-w-0 grid-rows-[auto_auto_minmax(0,1fr)_auto] overflow-hidden rounded-lg border border-line bg-panel">
      <div className="flex flex-wrap items-center gap-2 px-3 py-2.5">
        <Segmented<Format>
          label="Format"
          value={format}
          onChange={setFormat}
          items={FORMATS.map((f) => ({ value: f, label: FORMAT_NAME[f] }))}
        />
        <Segmented<'live' | 'rendered'>
          label="What the preview shows"
          value={mode}
          onChange={setMode}
          items={[
            { value: 'live', label: 'Live', title: 'The real reel, drawn live in the page as you play and edit' },
            { value: 'rendered', label: 'Rendered', title: "The renderer's own frames: a check that the file matches the preview" },
          ]}
        />
        <span className="flex-1" />
        <Toggle checked={parts} onChange={setParts} label="Parts" title="The screen as a stage of parts: click to pick, Shift-click for more, drag to place, right-click for other moves (P)" />
        <Toggle checked={safe} onChange={setSafe} label="Safe zone" />
        <Toggle checked={sound} onChange={clock.setSound} label="Sound" />
      </div>
      <LiveStatus />
      <Stage format={format} safe={safe} />
      <Transport />
    </section>
  );
}

/** The stage, as large as its box allows at the format's shape. */
function Stage({ format, safe }: { format: Format; safe: boolean }) {
  const mode = usePreviewView((s) => s.mode);
  const box = useRef<HTMLDivElement>(null);
  const [width, setWidth] = useState(0);
  const ratio = FORMAT_RATIO[format];

  useEffect(() => {
    const el = box.current;
    if (!el) return;
    const fit = () => setWidth(Math.max(120, Math.min(el.clientWidth - 32, (el.clientHeight - 12) * ratio)));
    fit();
    const ro = new ResizeObserver(fit);
    ro.observe(el);
    return () => ro.disconnect();
  }, [ratio]);

  const safeInset = format === 'vertical' ? '8% 6% 20% 6%' : format === 'portrait' ? '6%' : '5% 6%';
  // Logos and pictures from the bin land here; so do pictures from the computer.
  const { setNodeRef, isOver } = useDroppable({ id: 'stage' });
  const [filesOver, setFilesOver] = useState(false);
  return (
    <div ref={box} className="relative grid min-h-0 place-items-center overflow-hidden px-4 py-1.5 select-none">
      <div
        ref={setNodeRef}
        className={cn('relative overflow-hidden rounded-[10px] bg-app shadow-[0_20px_50px_rgba(0,0,0,.45)]', (isOver || filesOver) && 'outline-2 outline-offset-2 outline-accent outline-dashed')}
        style={{ width, aspectRatio: String(ratio) }}
        data-testid="stage"
        onDragOver={(e) => {
          if (!e.dataTransfer.types.includes('Files')) return;
          e.preventDefault();
          e.dataTransfer.dropEffect = 'copy';
          setFilesOver(true);
        }}
        onDragLeave={() => setFilesOver(false)}
        onDrop={(e) => {
          setFilesOver(false);
          const files = Array.from(e.dataTransfer.files ?? []);
          if (!files.length) return;
          e.preventDefault();
          const r = e.currentTarget.getBoundingClientRect();
          void dropFiles(files, (e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height);
        }}
      >
        <div className={mode === 'rendered' ? 'invisible' : undefined}>
          <LiveFrame />
        </div>
        {mode === 'rendered' && <RenderedFrame />}
        <MarksLayer />
        <PartsLayer />
        <StageVeil />
        {safe && (
          <div className="pointer-events-none absolute z-[6] rounded-[4px] border border-dashed border-accent/80" style={{ inset: safeInset }}>
            <span className="absolute top-1 left-1.5 font-mono text-[9px] font-semibold tracking-[.1em] text-accent">SAFE ZONE</span>
          </div>
        )}
      </div>
    </div>
  );
}

/** What covers the stage until the live preview draws. */
function StageVeil() {
  const loaded = useLive((s) => s.loaded);
  const error = useLive((s) => s.error);
  const mode = usePreviewView((s) => s.mode);
  if (mode === 'rendered' || (loaded && !error)) return null;
  return (
    <div className="absolute inset-0 z-[5] grid place-items-center bg-app/80 p-6 text-center text-[13px] text-ink2">
      {error ? <p className="max-w-sm text-bad">{error}</p> : <p>The live preview is starting…</p>}
    </div>
  );
}

/** One line on what the preview shows, and whether it is current. */
function LiveStatus() {
  const mode = usePreviewView((s) => s.mode);
  if (mode === 'rendered') return <RenderedStatus />;
  return <LiveStatusLine />;
}

/** What Rendered mode shows, and the buttons to render the line at the playhead or the whole preview. */
function RenderedStatus() {
  const busy = useRendered((s) => s.busy);
  const line = useRendered((s) => s.line);
  const plan = usePlanNow();
  const { data: st } = useStudioState();
  const t = useClock((s) => s.t);
  const pv = plan?.studio?.preview;
  let li = 0;
  plan?.lines.forEach((l, k) => {
    if (t >= l.s - 0.3) li = k;
  });
  const rendering = st?.job === 'Rendering the preview';
  const [tone, text] =
    busy === 'line'
      ? ['busy', `Rendering line ${(line ?? 0) + 1} moving…`]
      : rendering
        ? ['busy', 'Rendering the whole preview…']
        : busy === 'frame'
          ? ['busy', st && !st.renderer && !st.frames ? 'Starting the renderer: the first frame waits for the app to build, about half a minute' : `Drawing the real frame at ${t.toFixed(2)} s…`]
          : ['ok', `Rendered · the renderer's frame at ${t.toFixed(2)} s${pv?.exists ? (pv.stale ? '; the whole preview is out of date' : '; the whole preview plays') : ''}`];
  return (
    <div role="status" aria-live="polite" className="flex h-8 min-w-0 items-center gap-2 border-y border-line pr-3 pl-3.5 text-xs text-ink3">
      <span className={cn('size-[7px] flex-none rounded-full', tone === 'busy' ? 'dot-busy bg-accent' : 'bg-ok')} aria-hidden />
      <span className="min-w-0 flex-1 truncate" data-testid="live-status">
        {text}
      </span>
      <Button size="sm" className="h-6" disabled={busy === 'line'} onClick={() => void renderLine(li)}>
        Render line
      </Button>
      <Button size="sm" variant="primary" className="h-6" disabled={rendering} onClick={() => void renderAll()}>
        Render all
      </Button>
    </div>
  );
}

function LiveStatusLine() {
  const { data: state, isError } = useStudioState();
  const live = useLive();
  const playing = useClock((s) => s.playing);
  const l = state?.live;

  let tone: 'ok' | 'busy' | 'warn' | 'bad' | '' = '';
  let head = '';
  let rest = '';
  if (isError) [tone, head, rest] = ['bad', 'The studio is not answering', ''];
  else if (live.error) [tone, head, rest] = ['bad', 'The live preview could not draw this', `: ${live.error}`];
  else if (!l) [tone, head] = ['busy', 'Starting the studio…'];
  else if (l.state === 'off' && !l.ready) [tone, head, rest] = ['warn', 'No live preview', `: ${l.error ?? 'the app cannot build one'}`];
  else if (!live.loaded) {
    if (l.state === 'failed' && !l.ready) [tone, head, rest] = ['bad', 'The live preview did not build', `: ${(l.error ?? '').split('\n')[0]}`];
    else if (l.ready) [tone, head] = ['busy', 'Starting the live preview…'];
    else [tone, head, rest] = ['busy', 'Building the live preview', ': the app compiles for the browser, about a minute the first time'];
  } else {
    const extra = l.state === 'building' ? ' · rebuilding with your code change' : l.state === 'failed' ? ' · your last code change did not build' : '';
    head = 'Live';
    rest = ` · ${playing && live.fps ? `${Math.round(live.fps)} fps` : 'the real reel'}, every edit in${extra}`;
    tone = live.loading || l.state === 'building' ? 'busy' : l.state === 'failed' ? 'warn' : 'ok';
  }
  const colour = { ok: 'text-ok', busy: 'text-accent2', warn: 'text-warn', bad: 'text-bad', '': 'text-ink2' }[tone];
  const dot = { ok: 'bg-ok', busy: 'bg-accent dot-busy', warn: 'bg-warn', bad: 'bg-bad', '': 'bg-line2' }[tone];
  return (
    <div role="status" aria-live="polite" className="flex h-8 min-w-0 items-center gap-2 border-y border-line pr-3 pl-3.5 text-xs text-ink3">
      <span className={cn('size-[7px] flex-none rounded-full', dot)} aria-hidden />
      <span className="min-w-0 flex-1 truncate" data-testid="live-status">
        <b className={cn('font-semibold', colour)}>{head}</b>
        {rest}
      </span>
    </div>
  );
}

/** Renders a full-size still at the playhead and opens it. */
export async function still() {
  const { reel, format } = useEditor.getState();
  if (!reel) return;
  const t = clock.now();
  toast(`Rendering a still at ${t.toFixed(2)} s`);
  try {
    const r = await api.still(reel, format, t);
    if (!r.ok) throw new Error('see the log');
    toast.success(`Still saved: ${r.path.split('/').slice(-3).join('/')}`);
    window.open(r.url, '_blank');
  } catch (e) {
    toast.error(`The still failed: ${(e as Error).message}`);
  }
}

/** The time, play and scene skipping, and looping the scene. */
function Transport() {
  const t = useClock((s) => s.t);
  const length = useClock((s) => s.length);
  const playing = useClock((s) => s.playing);
  const loop = useClock((s) => s.loop);
  const canUndo = useStore(useEditor.temporal, (s) => s.pastStates.length > 0);
  const canRedo = useStore(useEditor.temporal, (s) => s.futureStates.length > 0);
  const round = 'grid size-[34px] flex-none place-items-center rounded-full bg-panel2 text-ink2 hover:bg-panel3 hover:text-ink';

  return (
    <div className="flex items-center gap-2.5 border-t border-line px-3.5 py-2.5">
      <span className="rounded-[9px] bg-panel2 px-2.5 py-1.5 font-mono text-[13px] font-semibold whitespace-nowrap tabular-nums" data-testid="time">
        {timecode(t)} <span className="text-ink3">/ {timecode(length)}</span>
      </span>
      <div className="mx-auto flex items-center gap-2">
        <Tooltip label="Previous scene ([)">
          <button className={round} onClick={clock.prevScene} aria-label="Previous scene">
            <SkipBack className="size-[15px]" fill="currentColor" />
          </button>
        </Tooltip>
        <Tooltip label={playing ? 'Pause (Space)' : 'Play (Space)'}>
          <button
            className="grid size-[42px] place-items-center rounded-full bg-white text-app hover:bg-[#ffe9db]"
            onClick={clock.toggle}
            aria-label={playing ? 'Pause' : 'Play'}
            data-testid="play"
          >
            {playing ? <Pause className="size-4" fill="currentColor" /> : <Play className="size-4 translate-x-px" fill="currentColor" />}
          </button>
        </Tooltip>
        <Tooltip label="Next scene (])">
          <button className={round} onClick={clock.nextScene} aria-label="Next scene">
            <SkipForward className="size-[15px]" fill="currentColor" />
          </button>
        </Tooltip>
        <Tooltip label="Loop the scene (L)">
          <button className={cn(round, loop && 'text-accent')} onClick={() => clock.setLoop(!loop)} aria-label="Loop the scene" aria-pressed={loop}>
            <Repeat className="size-[15px]" />
          </button>
        </Tooltip>
      </div>
      <div className="flex justify-end gap-1">
        <Tooltip label="Render a full-size still at the playhead (S)">
          <button className={round} onClick={still} aria-label="Still" data-testid="still">
            <Camera className="size-[15px]" />
          </button>
        </Tooltip>
        <Tooltip label="Undo (⌘Z)">
          <button className={round} onClick={() => undo()} disabled={!canUndo} aria-label="Undo" data-testid="undo">
            <Undo2 className="size-[15px]" />
          </button>
        </Tooltip>
        <Tooltip label="Redo (⇧⌘Z)">
          <button className={round} onClick={() => redo()} disabled={!canRedo} aria-label="Redo" data-testid="redo">
            <Redo2 className="size-[15px]" />
          </button>
        </Tooltip>
      </div>
    </div>
  );
}
