import { TABS, type Tab } from './Rail';
import { ScriptPanel } from './ScriptPanel';
import { AudioTab, LooksTab, MotionTab, TextTab, VoicesTab } from './library/tabs';
import { MediaTab } from './media/MediaTab';
import { ScreensTab } from './library/ScreensTab';
import { AiTab } from './library/AiTab';

/** The library panel: the section the rail chose. */
export function Library({ tab, onTab }: { tab: Tab; onTab: (t: Tab) => void }) {
  const name = TABS.find((t) => t.k === tab)?.n ?? '';
  return (
    <aside aria-label="Library" className="flex min-w-0 flex-col overflow-hidden rounded-lg border border-line bg-panel">
      <div className="grid gap-2.5 px-3.5 pt-3.5 pb-2.5">
        <h2 className="m-0 text-[15px] leading-tight font-bold">{name}</h2>
      </div>
      <div className="flex-1 overflow-auto px-3.5 pt-1 pb-3.5">
        {tab === 'script' ? (
          <ScriptPanel />
        ) : tab === 'looks' ? (
          <LooksTab />
        ) : tab === 'motion' ? (
          <MotionTab />
        ) : tab === 'text' ? (
          <TextTab />
        ) : tab === 'voice' ? (
          <VoicesTab />
        ) : tab === 'audio' ? (
          <AudioTab />
        ) : tab === 'media' ? (
          <MediaTab />
        ) : tab === 'screens' ? (
          <ScreensTab />
        ) : tab === 'ai' ? (
          <AiTab onTab={onTab} />
        ) : null}
      </div>
    </aside>
  );
}
