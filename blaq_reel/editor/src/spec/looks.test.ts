import { produce } from 'immer';
import { describe, expect, it } from 'vitest';
import type { Plan, Spec } from '@/api/types';
import { applyLook, lookTarget, musicFile, setEndOnBeat, setMusicFile, wholeReelLook } from './looks';

const plan = {
  lines: [
    { i: 0, s: 0.4, e: 2 },
    { i: 1, s: 4, e: 6 },
  ],
  looks: [
    { s: 0, e: 0.4, look: 'clean', part: 'Intro' },
    { s: 0.4, e: 4, look: 'clean', part: 'Hook' },
    { s: 4, e: 8, look: 'glass', part: 'Steps' },
    { s: 8, e: 11, look: 'neon', part: 'End card' },
  ],
} as unknown as Plan;
const spec = (): Spec => ({ look: 'clean', lines: [{ screen: 'a', say: 'x' }, { screen: 'b', say: 'y', look: 'glass' }], end: { look: 'neon' } });

describe('looks', () => {
  it('given each band, then it comes from the intro, the reel, a line or the end card', () => {
    expect(lookTarget(spec(), plan, 0)).toEqual({ intro: true });
    expect(lookTarget(spec(), plan, 1)).toEqual({ reel: true });
    expect(lookTarget(spec(), plan, 2)).toEqual({ line: 1 });
    expect(lookTarget(spec(), plan, 3)).toEqual({ end: true });
  });

  it('given a look applied to each, then the right key is written', () => {
    const s = produce(spec(), (d) => {
      applyLook(d, { intro: true }, 'kinetic');
      applyLook(d, { line: 1 }, 'pills');
      applyLook(d, { end: true }, 'violet');
      applyLook(d, { reel: true }, 'glow');
    });
    expect(s.chapters).toEqual({ intro: { look: 'kinetic' } });
    expect(s.lines![1].look).toBe('pills');
    expect(s.end).toEqual({ look: 'violet' });
    expect(s.look).toBe('glow');
  });

  it('given a look for the whole reel, then no line keeps its own', () => {
    const s = produce(spec(), (d) => wholeReelLook(d, 'glass'));
    expect(s.lines!.some((l) => l.look)).toBe(false);
    expect(s.look).toBe('glass');
  });
});

describe('music', () => {
  it('given a track set, then music is its path; with a bar on the end card it becomes a map; cleared, it goes', () => {
    let s = produce(spec(), (d) => setMusicFile(d, 'app_reels/sound/bed.mp3'));
    expect(s.music).toBe('app_reels/sound/bed.mp3');
    s = produce(s, (d) => setEndOnBeat(d, true));
    expect(s.music).toEqual({ file: 'app_reels/sound/bed.mp3', endOnBeat: true });
    expect(musicFile(s)).toBe('app_reels/sound/bed.mp3');
    s = produce(s, (d) => {
      setEndOnBeat(d, false);
      setMusicFile(d, '');
    });
    expect(s.music).toBeUndefined();
  });
});
