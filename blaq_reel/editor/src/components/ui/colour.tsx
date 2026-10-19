import { HexColorInput, HexColorPicker } from 'react-colorful';
import { Popover } from 'radix-ui';
import { useBrand } from '@/api/queries';
import { cn } from '@/lib/cn';
import { brandSwatches } from '@/spec/ground';

const CHECKER = 'repeating-conic-gradient(#3a3a42 0% 25%, #26262b 0% 50%) 50% / 10px 10px';

/**
 * A colour: a well that opens a picker (drag in it to see the colour live;
 * letting go keeps it as one undo step), a hex to type, and the app's own
 * colours. [onChange]'s [final] is false while dragging.
 */
export function ColourPicker({ value, onChange }: { value: string; onChange: (hex: string, final: boolean) => void }) {
  const swatches = brandSwatches(useBrand().data?.palette);
  const hex = value.toUpperCase();
  return (
    <div className="grid gap-2.5">
      <div onPointerUp={() => onChange(hex, true)} className="[&_.react-colorful]:!w-full [&_.react-colorful__hue]:!h-3 [&_.react-colorful__pointer]:!size-4 [&_.react-colorful__saturation]:!rounded-[8px]">
        <HexColorPicker color={hex} onChange={(c) => onChange(c.toUpperCase(), false)} />
      </div>
      <div className="flex items-center gap-2">
        <span className="font-mono text-xs text-ink3">#</span>
        <HexColorInput
          color={hex}
          onChange={(c) => onChange(c.toUpperCase(), true)}
          aria-label="Hex"
          className="w-full rounded-[8px] border border-line2 bg-panel2 px-2 py-1.5 font-mono text-xs text-ink uppercase outline-0 focus:border-accent"
        />
      </div>
      <div className="flex flex-wrap gap-1.5">
        {swatches.map((c) => (
          <button
            key={c}
            title={c}
            aria-label={c}
            onClick={() => onChange(c, true)}
            className={cn('size-5 rounded-full shadow-[inset_0_0_0_1px_rgba(255,255,255,.28)] hover:scale-110', hex === c && 'ring-2 ring-accent ring-offset-2 ring-offset-[#1c1c20]')}
            style={{ background: c }}
          />
        ))}
      </div>
    </div>
  );
}

/** A colour setting in the inspector: the well, None where it has one, and back to the look's. */
export function ColourField({
  label,
  value,
  onChange,
  none,
}: {
  label: string;
  /** A hex, `false` or `'none'` for none, or empty for the look's. */
  value: string | false | undefined;
  onChange: (v: string | false | null, final: boolean) => void;
  none?: boolean;
}) {
  const off = value === false || value === 'none';
  const hex = typeof value === 'string' && value.startsWith('#') ? value.toUpperCase() : '';
  return (
    <div className="grid gap-2 border-b border-line py-3 last:border-b-0">
      <div className="flex justify-between gap-2 text-xs font-semibold text-ink2">
        <span>{label}</span>
        <span className="font-mono text-[11.5px] font-normal text-ink">{off ? 'none' : hex || "the look's"}</span>
      </div>
      <div className="flex flex-wrap items-center gap-1.5">
        <Popover.Root onOpenChange={(o) => !o && hex && onChange(hex, true)}>
          <Popover.Trigger asChild>
            <button aria-label={`${label}: pick a colour`} className="size-[30px] flex-none rounded-[8px] shadow-[inset_0_0_0_1px_rgba(255,255,255,.2)]" style={{ background: hex || CHECKER }} />
          </Popover.Trigger>
          <Popover.Portal>
            <Popover.Content side="left" sideOffset={8} collisionPadding={12} className="z-50 w-[220px] rounded-[14px] border border-line2 bg-[#1c1c20] p-3 shadow-[0_16px_40px_rgba(0,0,0,.5)]">
              <ColourPicker value={hex || '#888888'} onChange={(c, final) => onChange(c, final)} />
            </Popover.Content>
          </Popover.Portal>
        </Popover.Root>
        {none && (
          <button onClick={() => onChange(false, true)} className={cn('rounded-[7px] border border-transparent bg-panel2 px-2 py-1 text-[11px] text-ink2', off && 'border-accent text-ink')}>
            None
          </button>
        )}
        {(hex || off) && (
          <button onClick={() => onChange(null, true)} className="rounded-[7px] bg-panel2 px-2 py-1 text-[11px] text-ink2 hover:text-ink" title="Back to the look's own">
            Look's
          </button>
        )}
      </div>
    </div>
  );
}
