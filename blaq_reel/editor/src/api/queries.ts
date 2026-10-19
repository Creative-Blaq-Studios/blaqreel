import { useQuery } from '@tanstack/react-query';
import { api } from './client';
import type { Format } from './types';

/** What the studio is doing, asked again every second and a half. */
export const useStudioState = () =>
  useQuery({ queryKey: ['state'], queryFn: api.state, refetchInterval: 1500, retry: false });

/** Every reel in `app_reels/specs/`. */
export const useSpecs = () => useQuery({ queryKey: ['specs'], queryFn: api.specs });

/** The app's brand colours. */
export const useBrand = () => useQuery({ queryKey: ['brand'], queryFn: api.brand, staleTime: Infinity });

/**
 * The plan of [reel] in [format], worked out by the engine from the saved
 * spec; [saved] counts saves, so each one asks again. The last plan stays
 * shown while the next is worked out.
 */
export const usePlan = (reel: string | null, format: Format, saved: number) =>
  useQuery({
    queryKey: ['plan', reel, format, saved],
    queryFn: () => api.plan(reel!, format),
    enabled: !!reel,
    placeholderData: (prev) => prev,
    retry: false,
  });

/** The screens the kit offers, with their parts. */
export const useCatalogue = () => useQuery({ queryKey: ['catalogue'], queryFn: api.catalogue, staleTime: 60_000 });

/** Every look this BlaqReel draws. */
export const useLooks = () => useQuery({ queryKey: ['looks'], queryFn: api.looks, staleTime: Infinity });

/** The take's waveform, read again when the take changes ([url] carries its version). */
export const usePeaks = (reel: string | null, url: string | null) =>
  useQuery({ queryKey: ['peaks', reel, url], queryFn: () => api.peaks(reel!, 1600), enabled: !!reel && !!url, staleTime: Infinity, retry: false });

/** The music's beats, read again when the music setting changes ([music] is it, as JSON). */
export const useBeats = (reel: string | null, music: string, on: boolean) =>
  useQuery({ queryKey: ['beats', reel, music], queryFn: () => api.beats(reel!), enabled: !!reel && on, staleTime: Infinity, retry: false });
