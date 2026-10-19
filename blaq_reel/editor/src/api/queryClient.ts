import { QueryClient } from '@tanstack/react-query';

/** The editor's one query client: stores outside React refresh through it. */
export const queries = new QueryClient({ defaultOptions: { queries: { refetchOnWindowFocus: false } } });
