import { produce } from 'immer';
import { describe, expect, it } from 'vitest';
import type { Spec } from '@/api/types';
import { addMedia, deleteMedia, mediaName, mediaThumb, placed, setMediaSpan, specMedia } from './media';

describe('media', () => {
  it('given a wide logo dropped in the middle of a 9:16 frame, then its box keeps its shape there', () => {
    const e = placed({ frames: 'app_reels/media/brand/logo-mark-ink' }, true, 240, 160, 'vertical', 0.5, 0.5, 2, 16);
    expect(e.box).toEqual([33, 43.6, 34, 12.7]);
    expect([e.at, e.until]).toEqual([2, 5]);
  });

  it('given a picture dropped near the end, then it runs to the end', () => {
    expect(placed({ image: 'a.png' }, false, 0, 0, 'wide', 0.5, 0.5, 15.9, 16)).toMatchObject({ at: 15.7, until: 16 });
  });

  it('given media added, moved in time and deleted, then the list follows and goes when empty', () => {
    let i = -1;
    let s = produce({ lines: [] } as Spec, (d) => {
      i = addMedia(d, { image: 'app_reels/media/cup.png' });
    });
    expect(i).toBe(0);
    s = produce(s, (d) => setMediaSpan(d, 0, 1.234, 4.5678));
    expect(specMedia(s)[0].m).toMatchObject({ at: 1.23, until: 4.57 });
    s = produce(s, (d) => deleteMedia(d, 0));
    expect(s.media).toBeUndefined();
  });

  it('given a logo and a picture, then each has its name and thumbnail', () => {
    expect(mediaName({ frames: 'app_reels/media/brand/logo-wordmark-paper' })).toBe('wordmark · light');
    expect(mediaThumb({ frames: 'app_reels/media/brand/logo-wordmark-paper' })).toBe('/catalogue/logo-wordmark-paper.png');
    expect(mediaThumb({ image: 'app_reels/media/cup.png' })).toBe('/media/cup.png');
  });
});
