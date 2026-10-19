import { DropdownMenu } from 'radix-ui';
import type { ReactNode } from 'react';
import { cn } from '@/lib/cn';

/** A menu that drops from a button: the reel picker and its kin. */
export const Menu = DropdownMenu.Root;
export const MenuTrigger = DropdownMenu.Trigger;

export function MenuContent({ children, className, align = 'start' }: { children: ReactNode; className?: string; align?: 'start' | 'center' | 'end' }) {
  return (
    <DropdownMenu.Portal>
      <DropdownMenu.Content
        align={align}
        sideOffset={6}
        className={cn(
          'z-50 max-h-[70vh] w-[min(360px,calc(100vw-32px))] overflow-auto rounded-[14px] border border-line2 bg-[#1c1c20] p-2 shadow-[0_16px_40px_rgba(0,0,0,.5)]',
          className,
        )}
      >
        {children}
      </DropdownMenu.Content>
    </DropdownMenu.Portal>
  );
}

export function MenuLabel({ children }: { children: ReactNode }) {
  return <DropdownMenu.Label className="mx-2 my-1.5 font-mono text-[11px] font-semibold tracking-[.1em] text-ink3 uppercase">{children}</DropdownMenu.Label>;
}

export function MenuItem({ children, hint, on, onSelect, disabled }: { children: ReactNode; hint?: ReactNode; on?: boolean; onSelect?: () => void; disabled?: boolean }) {
  return (
    <DropdownMenu.Item
      disabled={disabled}
      onSelect={onSelect}
      className={cn(
        'flex w-full cursor-pointer justify-between gap-2.5 rounded-[8px] px-2.5 py-2 text-left text-[13px] outline-none data-[disabled]:cursor-default data-[disabled]:opacity-60 data-[highlighted]:bg-panel3',
        on && 'text-accent2',
      )}
    >
      <span className="min-w-0 truncate">{children}</span>
      {hint != null && <span className="font-mono text-[11px] text-ink3">{hint}</span>}
    </DropdownMenu.Item>
  );
}

export function MenuSeparator() {
  return <DropdownMenu.Separator className="mx-1 my-1.5 h-px bg-line" />;
}
