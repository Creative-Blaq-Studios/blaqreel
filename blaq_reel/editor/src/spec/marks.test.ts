import { produce } from 'immer';
import { describe, expect, it } from 'vitest';
import type { Spec } from '@/api/types';
import { colourAt, groundGet, groundPut } from './ground';
import { addMoveOnLine, moveMark, resetMarkPlace, scaleMark, setWords } from './marks';

const spec = (): Spec => ({ lines: [{ screen: 'a', say: 'Tap [the mic.]' }, { screen: 'a', say: 'Then talk.' }], open: { logo: 'mark' } });

describe('marks', () => {
  it('given the end line dragged in 9:16 twice, then its place adds up there alone', () => {
    let s = produce(spec(), (d) => moveMark(d, 'end.line', 'vertical', 4, -2.04));
    s = produce(s, (d) => moveMark(d, 'end.line', 'vertical', 1, 0));
    expect(s.end).toEqual({ lineWords: { places: { vertical: { dx: 5, dy: -2 } } } });
    s = produce(s, (d) => resetMarkPlace(d, 'end.line', 'vertical'));
    expect(s.end).toEqual({ lineWords: {} });
  });

  it('given a logo, the words and a text resized, then each keeps its own measure', () => {
    const s = produce(spec(), (d) => {
      scaleMark(d, 'open.logo', 'wide', 1.5);
      scaleMark(d, 'words', 'wide', 0.5);
      scaleMark(d, 'end.url', 'wide', 2);
    });
    expect((s.open as { logoScale: number }).logoScale).toBe(1.5);
    expect((s.words as { scale: number }).scale).toBe(0.5);
    expect((s.end as { urlWords: { size: number } }).urlWords.size).toBe(28);
  });

  it('given a picture moved and resized, then its box changes', () => {
    const s = produce({ ...spec(), media: [{ image: 'a.png', box: [10, 10, 20, 20] }] }, (d) => {
      moveMark(d, 'media.0', 'wide', 5, -5);
      scaleMark(d, 'media.0', 'wide', 2);
    });
    expect((s.media as { box: number[] }[])[0].box).toEqual([15, 5, 40, 40]);
  });

  it('given the words’ colour set and cleared, then words goes when empty', () => {
    let s = produce(spec(), (d) => setWords(d, 'color', '#FF0000'));
    expect(s.words).toEqual({ color: '#FF0000' });
    s = produce(s, (d) => setWords(d, 'color', ''));
    expect(s.words).toBeUndefined();
  });
});

describe('a move on a part', () => {
  it('given a line with an anchor, then the move lands on it; a line with none becomes one', () => {
    let at: unknown;
    let s = produce(spec(), (d) => {
      at = addMoveOnLine(d, 0, 'lift', { type: 'AppCard' });
    });
    expect(at).toMatchObject({ anchor: 'the mic.' });
    expect(s.lines![0].do!['the mic.'].lift).toEqual({ type: 'AppCard' });
    s = produce(s, (d) => {
      at = addMoveOnLine(d, 1, 'tap', { type: 'AppBtn' });
    });
    expect(s.lines![1].say).toBe('[Then talk.]');
    expect(at).toMatchObject({ anchor: 'Then talk.' });
  });

  it('given every anchor taken for a kind a word holds one of, then it says so', () => {
    let at: unknown;
    produce(spec(), (d) => {
      addMoveOnLine(d, 0, 'tap', {});
      at = addMoveOnLine(d, 0, 'tap', {});
    });
    expect(at).toHaveProperty('error');
  });

  it('given a second lift on the same word, then both are kept as a list, each with its own key', () => {
    let a: unknown;
    let b: unknown;
    const s = produce(spec(), (d) => {
      a = addMoveOnLine(d, 0, 'lift', { type: 'AppCard' });
      b = addMoveOnLine(d, 0, 'lift', { type: 'AppBtn' });
    });
    expect(s.lines![0].do!['the mic.'].lift).toEqual([{ type: 'AppCard' }, { type: 'AppBtn' }]);
    expect(a).toMatchObject({ key: { kind: 'lift' } });
    expect(b).toMatchObject({ key: { kind: 'lift', n: 1 } });
  });
});

describe('the background', () => {
  it('given one colour, then it is written as a string; more as a sorted map', () => {
    let s = produce(spec(), (d) => groundPut(d, { colors: ['#111111'], stops: [0], angle: 180 }));
    expect(s.colors).toEqual({ ground: '#111111' });
    s = produce(s, (d) => groundPut(d, { colors: ['#FFFFFF', '#000000'], stops: [1, 0], angle: -90 }));
    expect(s.colors).toEqual({ ground: { colors: ['#000000', '#FFFFFF'], stops: [0, 1], angle: 270 } });
    expect(groundGet(s)).toEqual({ colors: ['#000000', '#FFFFFF'], stops: [0, 1], angle: 270 });
    expect(colourAt(groundGet(s)!, 0.5)).toBe('#808080');
    s = produce(s, (d) => groundPut(d, null));
    expect(s.colors).toBeUndefined();
  });
});
