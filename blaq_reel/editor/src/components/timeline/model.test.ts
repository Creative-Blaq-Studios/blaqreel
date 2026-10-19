import { describe, expect, it } from 'vitest';
import type { Plan, PlanAction } from '@/api/types';
import { motionRows, nearestAnchor, packRows, spanOf, tickStep } from './model';

describe('the timeline’s arithmetic', () => {
  it('given a zoom, then labelled ticks are at least 56 px apart', () => {
    expect(tickStep(120)).toEqual({ major: 0.5, minor: 0.25 });
    expect(tickStep(40)).toEqual({ major: 2, minor: 1 });
    expect(tickStep(8)).toEqual({ major: 10, minor: 2 });
  });

  it('given items that overlap, then they go on separate rows, and one that fits goes back up', () => {
    expect(packRows([{ x: 0, w: 50 }, { x: 20, w: 50 }, { x: 60, w: 30 }, { x: 75, w: 10 }])).toEqual([0, 1, 0, 1]);
  });

  it('given a camera move, then its span runs to when it is back; a stay ends when it arrives and holds', () => {
    const a = { t: 1, kind: 'camera', line: 0, anchor: 'x', for: 1.2, back: 0.8, e: 3 } as PlanAction;
    expect(spanOf(a)).toEqual({ s: 1, e: 3.8 });
    expect(spanOf({ ...a, stay: true })).toEqual({ s: 1, e: 3 });
    expect(spanOf({ t: 2, kind: 'tap', line: 0, anchor: 'x' } as PlanAction)).toEqual({ s: 2, e: null });
  });

  it('given moves on the camera, the lens and two parts, then each has a row, camera first', () => {
    const plan = {
      actions: [
        { t: 1, kind: 'move', part: { type: 'AppCard', text: 'Code' } },
        { t: 1, kind: 'lens' },
        { t: 1, kind: 'camera' },
        { t: 5, kind: 'camera' },
        { t: 6, kind: 'move', part: { type: 'Row', text: 'Fynbos' } },
        { t: 7, kind: 'tap' },
      ],
    } as unknown as Plan;
    expect(motionRows(plan).map((r) => [r.name, r.actions])).toEqual([
      ['Camera', [2, 3]],
      ['Lens', [1]],
      ['Code', [0]],
      ['Fynbos', [4]],
    ]);
  });

  it('given a time, then the nearest anchor of any line is found', () => {
    const plan = { lines: [{ anchors: [{ label: 'one', s: 1, e: 2 }] }, { anchors: [{ label: 'two', s: 5, e: 6 }] }] } as unknown as Plan;
    expect(nearestAnchor(plan, 3.6)).toEqual({ line: 1, anchor: 'two', t: 5 });
  });
});
