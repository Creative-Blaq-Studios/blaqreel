import { Switch } from 'radix-ui';

/** A labelled on/off switch, as the preview's Parts, Safe zone and Sound. */
export function Toggle({ checked, onChange, label, title }: { checked: boolean; onChange: (v: boolean) => void; label: string; title?: string }) {
  return (
    <label className="inline-flex cursor-pointer items-center gap-[7px] text-xs whitespace-nowrap text-ink2" title={title}>
      <Switch.Root
        checked={checked}
        onCheckedChange={onChange}
        className="relative h-[18px] w-[30px] flex-none rounded-full bg-panel3 transition-colors data-[state=checked]:bg-accent"
      >
        <Switch.Thumb className="block size-3.5 translate-x-0.5 rounded-full bg-[#d4d4d8] transition-transform data-[state=checked]:translate-x-[14px] data-[state=checked]:bg-white" />
      </Switch.Root>
      {label}
    </label>
  );
}
