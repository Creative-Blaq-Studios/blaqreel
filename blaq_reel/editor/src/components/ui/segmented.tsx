import { ToggleGroup } from 'radix-ui';
import { cn } from '@/lib/cn';

/** A row of choices, one chosen: the format and mode switches. */
export function Segmented<T extends string>({
  value,
  onChange,
  items,
  label,
  className,
}: {
  value: T;
  onChange: (v: T) => void;
  items: { value: T; label: string; title?: string }[];
  label: string;
  className?: string;
}) {
  return (
    <ToggleGroup.Root
      type="single"
      value={value}
      onValueChange={(v) => v && onChange(v as T)}
      aria-label={label}
      className={cn('flex gap-0.5 rounded-[10px] bg-panel2 p-[3px]', className)}
    >
      {items.map((it) => (
        <ToggleGroup.Item
          key={it.value}
          value={it.value}
          title={it.title}
          className="rounded-[8px] px-2.5 py-[5px] text-xs whitespace-nowrap text-ink2 hover:text-ink data-[state=on]:bg-panel3 data-[state=on]:text-ink data-[state=on]:shadow-[inset_0_0_0_1px_var(--color-line2)]"
        >
          {it.label}
        </ToggleGroup.Item>
      ))}
    </ToggleGroup.Root>
  );
}
