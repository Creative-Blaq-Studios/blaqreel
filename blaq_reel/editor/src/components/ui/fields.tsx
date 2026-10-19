import { Check, ChevronDown } from 'lucide-react';
import { Select, Switch } from 'radix-ui';
import { useEffect, useState, type ReactNode } from 'react';
import { cn } from '@/lib/cn';

/** A field of the inspector: a label, what edits it, a note. */
export function Field({ label, hint, children, className }: { label?: ReactNode; hint?: ReactNode; children: ReactNode; className?: string }) {
  return (
    <div className={cn('grid min-w-0 gap-2 border-b border-line py-3 last:border-b-0', className)}>
      {label != null && (
        <div className="flex justify-between gap-2 text-xs font-semibold text-ink2">
          <span>{label}</span>
          {hint != null && <span className="truncate text-right font-mono text-[11.5px] font-normal text-ink">{hint}</span>}
        </div>
      )}
      {children}
    </div>
  );
}

export function Note({ children, tone }: { children: ReactNode; tone?: 'warn' | 'bad' }) {
  return <p className={cn('m-0 text-xs leading-[1.45] text-ink3 [&_b]:font-semibold [&_b]:text-ink', tone === 'warn' && 'text-warn', tone === 'bad' && 'text-[#f87171]')}>{children}</p>;
}

export function SectionTitle({ children }: { children: ReactNode }) {
  return <div className="mt-3.5 mb-1 font-mono text-[11px] leading-none font-semibold tracking-[.1em] text-ink3 uppercase">{children}</div>;
}

const NONE = '__none__';

/** One of a list, from a menu: screens, looks, anchors. An empty value is allowed. */
export function Choice({
  value,
  onChange,
  options,
  label,
  suffix,
}: {
  value: string;
  onChange: (v: string) => void;
  options: [string, string][];
  label: string;
  suffix?: string;
}) {
  const v = value === '' ? NONE : value;
  const known = options.some(([o]) => o === value);
  const all: [string, string][] = known || !value ? options : [...options, [value, value]];
  return (
    <Select.Root value={v} onValueChange={(x) => onChange(x === NONE ? '' : x)}>
      <Select.Trigger
        aria-label={label}
        className="flex w-full min-w-0 items-center gap-2 rounded-[9px] border border-transparent bg-panel2 px-2.5 py-2 text-left text-[13px] hover:border-line2 focus-visible:border-line2 data-[state=open]:border-line2"
      >
        <span className="min-w-0 flex-1 truncate">
          <Select.Value />
        </span>
        {suffix && <em className="font-mono text-[11px] text-ink3 not-italic">{suffix}</em>}
        <ChevronDown className="size-3.5 flex-none text-ink3" />
      </Select.Trigger>
      <Select.Portal>
        <Select.Content position="popper" sideOffset={4} className="z-50 max-h-[min(420px,var(--radix-select-content-available-height))] min-w-[var(--radix-select-trigger-width)] overflow-hidden rounded-[12px] border border-line2 bg-[#1c1c20] shadow-[0_16px_40px_rgba(0,0,0,.5)]">
          <Select.Viewport className="p-1.5">
            {all.map(([o, n]) => (
              <Select.Item
                key={o || NONE}
                value={o === '' ? NONE : o}
                className="relative flex cursor-pointer items-center rounded-[7px] py-1.5 pr-2.5 pl-7 text-[13px] outline-none data-[highlighted]:bg-panel3 data-[state=checked]:text-accent2"
              >
                <Select.ItemIndicator className="absolute left-2">
                  <Check className="size-3.5" />
                </Select.ItemIndicator>
                <Select.ItemText>{n}</Select.ItemText>
              </Select.Item>
            ))}
          </Select.Viewport>
        </Select.Content>
      </Select.Portal>
    </Select.Root>
  );
}

/** A few choices as buttons, one on: the arc, the timing, the ease, the kind. */
export function Options({ value, onChange, options, label }: { value: string; onChange: (v: string) => void; options: [string, string][]; label: string }) {
  return (
    <div role="radiogroup" aria-label={label} className="flex flex-wrap gap-1.5">
      {options.map(([o, n]) => (
        <button
          key={o}
          role="radio"
          aria-checked={o === value}
          onClick={() => onChange(o)}
          className={cn(
            'rounded-[8px] border border-transparent bg-panel2 px-2.5 py-1.5 text-xs text-ink2 hover:text-ink',
            o === value && 'border-accent bg-accent/10 text-ink',
          )}
        >
          {n}
        </button>
      ))}
    </div>
  );
}

/** Text that is saved when it is left or Enter is pressed, not on every key. */
export function TextInput({
  value,
  onCommit,
  placeholder,
  label,
  suffix,
  list,
  mono,
}: {
  value: string;
  onCommit: (v: string) => void;
  placeholder?: string;
  label: string;
  suffix?: string;
  list?: string[];
  mono?: boolean;
}) {
  const [text, setText] = useState(value);
  useEffect(() => setText(value), [value]);
  const id = list ? `dl-${label.replace(/\W+/g, '-')}` : undefined;
  return (
    <div className="flex min-w-0 items-center gap-2 rounded-[9px] border border-transparent bg-panel2 px-2.5 py-2 text-[13px] focus-within:border-line2 hover:border-line2">
      <input
        aria-label={label}
        value={text}
        placeholder={placeholder}
        list={id}
        onChange={(e) => setText(e.target.value)}
        onBlur={() => text !== value && onCommit(text)}
        onKeyDown={(e) => {
          if (e.key === 'Enter') e.currentTarget.blur();
          if (e.key === 'Escape') {
            setText(value);
            e.currentTarget.blur();
          }
        }}
        className={cn('w-full min-w-0 flex-1 border-0 bg-transparent text-ink outline-0 placeholder:text-ink3', mono && 'font-mono')}
      />
      {list && (
        <datalist id={id}>
          {list.map((x) => (
            <option key={x} value={x} />
          ))}
        </datalist>
      )}
      {suffix && <em className="font-mono text-[11px] text-ink3 not-italic">{suffix}</em>}
    </div>
  );
}

/** Longer text, saved when it is left (or ⌘Enter). [onType] sees every key. */
export function TextArea({
  value,
  onCommit,
  onType,
  label,
  mono,
  rows = 3,
}: {
  value: string;
  onCommit: (v: string) => void;
  onType?: (v: string) => void;
  label: string;
  mono?: boolean;
  rows?: number;
}) {
  const [text, setText] = useState(value);
  useEffect(() => setText(value), [value]);
  return (
    <textarea
      aria-label={label}
      value={text}
      rows={rows}
      spellCheck={!mono}
      onChange={(e) => {
        setText(e.target.value);
        onType?.(e.target.value);
      }}
      onBlur={() => text !== value && onCommit(text)}
      onKeyDown={(e) => {
        if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) e.currentTarget.blur();
      }}
      className={cn(
        'w-full resize-y rounded-[9px] border border-transparent bg-panel2 px-2.5 py-2 text-[13px] leading-normal text-ink outline-0 focus:border-line2',
        mono && 'font-mono text-xs',
      )}
    />
  );
}

/** A switch with what it does beside it. */
export function SwitchRow({ checked, onChange, children }: { checked: boolean; onChange: (v: boolean) => void; children: ReactNode }) {
  return (
    <label className="inline-flex cursor-pointer items-center gap-2 text-[12.5px] text-ink2">
      <Switch.Root
        checked={checked}
        onCheckedChange={onChange}
        className="relative h-[18px] w-[30px] flex-none rounded-full bg-panel3 transition-colors data-[state=checked]:bg-accent"
      >
        <Switch.Thumb className="block size-3.5 translate-x-0.5 rounded-full bg-[#d4d4d8] transition-transform data-[state=checked]:translate-x-[14px] data-[state=checked]:bg-white" />
      </Switch.Root>
      {children}
    </label>
  );
}

/** Words with their [anchors] marked, as the script reads. */
export function Marked({ say }: { say: string }) {
  const parts = String(say ?? '').split(/(\[[^\]]+\])/g);
  return (
    <>
      {parts.map((p, i) =>
        p.startsWith('[') && p.endsWith(']') ? (
          <mark key={i} className="rounded-[3px] border-b border-accent bg-accent/18 px-0.5 text-ink">
            {p.slice(1, -1)}
          </mark>
        ) : (
          <span key={i}>{p}</span>
        ),
      )}
    </>
  );
}
