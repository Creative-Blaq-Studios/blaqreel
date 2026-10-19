import { clsx, type ClassValue } from 'clsx';
import { twMerge } from 'tailwind-merge';

/** Class names, merged so a later Tailwind class wins over an earlier one. */
export const cn = (...inputs: ClassValue[]) => twMerge(clsx(inputs));
