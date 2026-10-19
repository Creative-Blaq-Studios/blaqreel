import { cva, type VariantProps } from 'class-variance-authority';
import type { ButtonHTMLAttributes } from 'react';
import { cn } from '@/lib/cn';

const button = cva(
  'inline-flex items-center justify-center gap-2 whitespace-nowrap font-semibold transition-colors disabled:pointer-events-none',
  {
    variants: {
      variant: {
        default: 'bg-panel3 text-ink hover:bg-[#303037]',
        primary: 'bg-accent text-app hover:bg-accent2',
        white: 'bg-white text-app hover:bg-[#ffe9db]',
        ghost: 'text-ink2 hover:bg-panel3 hover:text-ink',
        chip: 'bg-panel2 font-normal text-ink2 hover:text-ink',
      },
      size: {
        sm: 'h-7 rounded-[8px] px-2.5 text-[11.5px]',
        md: 'h-9 rounded-[10px] px-3 text-[12.5px]',
        lg: 'h-10 rounded-[11px] px-4 text-[13.5px]',
        icon: 'size-[30px] rounded-[8px]',
      },
    },
    defaultVariants: { variant: 'default', size: 'md' },
  },
);

export type ButtonProps = ButtonHTMLAttributes<HTMLButtonElement> & VariantProps<typeof button>;

export function Button({ className, variant, size, type = 'button', ...props }: ButtonProps) {
  return <button type={type} className={cn(button({ variant, size }), className)} {...props} />;
}
