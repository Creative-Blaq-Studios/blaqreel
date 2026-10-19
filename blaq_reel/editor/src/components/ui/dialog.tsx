import { X } from 'lucide-react';
import { Dialog as D } from 'radix-ui';
import type { ReactNode } from 'react';
import { cn } from '@/lib/cn';

/** A dialog over the editor: a title, a close button, its body. */
export function Dialog({
  open,
  onOpenChange,
  title,
  children,
  wide,
}: {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  title: ReactNode;
  children: ReactNode;
  wide?: boolean;
}) {
  return (
    <D.Root open={open} onOpenChange={onOpenChange}>
      <D.Portal>
        <D.Overlay className="fixed inset-0 z-40 bg-black/55 backdrop-blur-[2px]" />
        <D.Content
          className={cn(
            'fixed top-1/2 left-1/2 z-50 grid max-h-[86vh] w-[min(520px,calc(100vw-32px))] -translate-x-1/2 -translate-y-1/2 gap-3.5 overflow-auto rounded-[18px] border border-line2 bg-panel p-5 shadow-[0_24px_60px_rgba(0,0,0,.6)]',
            wide && 'w-[min(760px,calc(100vw-32px))]',
          )}
          aria-describedby={undefined}
        >
          <div className="flex items-center justify-between gap-3">
            <D.Title className="m-0 text-[17px] font-bold">{title}</D.Title>
            <D.Close aria-label="Close" className="grid size-7 place-items-center rounded-[8px] text-ink3 hover:bg-panel3 hover:text-ink">
              <X className="size-4" />
            </D.Close>
          </div>
          {children}
        </D.Content>
      </D.Portal>
    </D.Root>
  );
}

export const DialogClose = D.Close;
