import { produce } from 'immer';
import { describe, expect, it } from 'vitest';
import type { Spec } from '@/api/types';
import { clearPartMoves, landed, moveOf, movesOn, presetMoves, reorder, setPartMove } from './stage';

const spec = (): Spec => ({ lines: [{ screen: 'home', say: 'Your [money,] at a glance.' }] });
const w = { line: 0, anchor: 'money,' };
const card = { type: 'AppCard', text: 'Balance' };
const chip = { type: 'AppChip', text: 'Food' };

describe('parts on a stage', () => {
  it('given a part dragged with no move, then it gets a move on the word with where it went', () => {
    const s = produce(spec(), (d) => void setPartMove(d, w, card, { x: 40, y: -20 }));
    expect(s.lines![0].do!['money,'].move).toEqual({ type: 'AppCard', text: 'Balance', for: 0.8, x: 40, y: -20 });
  });

  it('given a second part moved on the same word, then both are kept as a list', () => {
    let s = produce(spec(), (d) => void setPartMove(d, w, card, { z: 120 }));
    s = produce(s, (d) => void setPartMove(d, w, chip, { z: 80 }));
    expect(movesOn(s, w).map((m) => m.value.type)).toEqual(['AppCard', 'AppChip']);
    expect(moveOf(s, w, chip)?.key).toEqual({ line: 0, anchor: 'money,', kind: 'move', n: 1 });
  });

  it("given a part moved again, then only its keys change and a null takes one out", () => {
    let s = produce(spec(), (d) => void setPartMove(d, w, card, { z: 120, x: 10, ease: 'pop' }));
    s = produce(s, (d) => void setPartMove(d, w, card, { x: 30, ease: null }));
    expect(moveOf(s, w, card)?.value).toEqual({ type: 'AppCard', text: 'Balance', for: 0.8, z: 120, x: 30 });
  });

  it('given parts cleared, then their moves go and the others stay', () => {
    let s = produce(spec(), (d) => {
      setPartMove(d, w, card, { z: 1 });
      setPartMove(d, w, chip, { z: 2 });
      setPartMove(d, w, { type: 'AppBtn' }, { z: 3 });
    });
    s = produce(s, (d) => clearPartMoves(d, w, [card, { type: 'AppBtn' }]));
    expect(s.lines![0].do!['money,'].move).toEqual({ type: 'AppChip', text: 'Food', for: 0.8, z: 2 });
  });

  it('given a move, then where it lands is its place shifted by x and y and grown by scale', () => {
    // A part 100 points wide drawn a tenth of the stage wide: 10 points are a hundredth.
    const r = landed([0.2, 0.3, 0.1, 0.05], [0, 0, 100, 50], { x: 10, y: [0, -10], scale: 2 });
    expect(r.map((v) => +v.toFixed(4))).toEqual([0.16, 0.265, 0.2, 0.1]);
  });
});

describe('presets', () => {
  const rects: [number, number, number, number][] = [
    [20, 100, 350, 120],
    [20, 260, 350, 80],
    [20, 360, 160, 60],
  ];

  it('given Pop on three parts, then each springs, the first larger, a stagger apart', () => {
    const m = presetMoves('pop', rects, [393, 852], 0.3);
    expect(m.map((x) => x.delay)).toEqual([null, 0.3, 0.6]);
    expect(m.map((x) => x.scale)).toEqual([1.08, 1.04, 1.04]);
    expect(m.every((x) => x.ease === 'pop' && x.x === null)).toBe(true);
  });

  it('given Fan, then the parts gather to the middle, rolled out from the centre and stacked in order', () => {
    const m = presetMoves('fan', rects, [393, 852]);
    expect(m.map((x) => x.roll)).toEqual([-8, null, 8].map((v) => v ?? 0));
    // The middle one lands in the middle of the screen, 30 points down from its centre for none.
    expect(m[1].x).toBeCloseTo(393 / 2 - (20 + 175), 1);
    expect((m[2].z as number) > (m[0].z as number)).toBe(true);
  });

  it('given Zoom, then only the first travels to the middle and grows', () => {
    const m = presetMoves('zoom', rects, [393, 852]);
    expect(m[0].scale).toBe(1.38);
    expect(m[1]).toMatchObject({ x: null, y: null, scale: null, z: 60 });
  });
});

describe('layer order', () => {
  it('given a part brought forward, then it trades heights with the next nearer one', () => {
    expect(reorder([100, 200, 150], 0, 1)).toEqual([150, 200, 100]);
    expect(reorder([100, 200, 150], 1, 1)).toBeNull();
  });

  it('given two at the same height, then the one brought forward steps past', () => {
    expect(reorder([100, 100], 0, 1)).toEqual([110, 100]);
  });
});
