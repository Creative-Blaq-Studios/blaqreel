import { produce } from 'immer';
import { describe, expect, it } from 'vitest';
import type { Plan, Spec } from '@/api/types';
import {
  addAction,
  addLine,
  anchorsOf,
  deleteAction,
  keepOwn,
  lineBorrowAt,
  moveLine,
  setActionAnchor,
  setActionKind,
  setActionValue,
  setFormatLook,
  setLiftMotion,
  setLinesBorrow,
  setMotion,
  setSay,
  setSceneScreen,
  setVoice,
} from './ops';

const spec = (): Spec => ({
  lines: [
    { screen: 'invite', say: 'Share a wallet [with a code.]', do: { 'with a code.': { tap: [0.5, 0.4], camera: { zoom: 1.7, for: 1.2 } } } },
    { screen: 'budgets', say: 'Budgets that [warn you] early.', chapter: 'Budgets' },
    { screen: 'budgets', say: 'And [more.]' },
  ],
});
const edit = (s: Spec, fn: (d: Spec) => void) => produce(s, fn);
const k0 = { line: 0, anchor: 'with a code.', kind: 'tap' };

describe('the words a line says', () => {
  it('given [brackets], then they are its anchors', () => {
    expect(anchorsOf('Tap [the mic] and [say it.]')).toEqual(['the mic', 'say it.']);
    expect(anchorsOf(undefined)).toEqual([]);
  });

  it('given an anchor rewritten, then its actions go with it and are counted', () => {
    let gone = 0;
    const s = edit(spec(), (d) => {
      gone = setSay(d, 0, 'Share a wallet [by code.]');
    });
    expect(gone).toBe(2);
    expect(s.lines![0].do).toBeUndefined();
    expect(s.lines![0].say).toBe('Share a wallet [by code.]');
  });

  it('given the anchor kept, then its actions stay', () => {
    const s = edit(spec(), (d) => void setSay(d, 0, 'Now share it [with a code.]'));
    expect(Object.keys(s.lines![0].do!['with a code.'])).toEqual(['tap', 'camera']);
  });
});

describe('lines', () => {
  it('given a line added after the last, then it is on the same screen and selected next', () => {
    let at = -1;
    const s = edit(spec(), (d) => {
      at = addLine(d, 2);
    });
    expect(at).toBe(3);
    expect(s.lines![3].screen).toBe('budgets');
  });

  it('given a line moved, then the order changes and nothing else does', () => {
    const s = edit(spec(), (d) => moveLine(d, 0, 2));
    expect(s.lines!.map((l) => l.say)).toEqual(['Budgets that [warn you] early.', 'And [more.]', 'Share a wallet [with a code.]']);
    expect(s.lines![2].do).toBeDefined();
  });
});

describe('actions', () => {
  it('given an action added on an anchor that has one of its kind, then it is refused', () => {
    let ok = true;
    edit(spec(), (d) => {
      ok = addAction(d, 0, 'with a code.', 'tap', [0.1, 0.1]);
    });
    expect(ok).toBe(false);
  });

  it('given an action changed to a kind its anchor already has, then nothing changes', () => {
    let ok = true;
    const s = edit(spec(), (d) => {
      ok = setActionKind(d, k0, 'camera', {});
    });
    expect(ok).toBe(false);
    expect(s.lines![0].do!['with a code.'].tap).toEqual([0.5, 0.4]);
  });

  it('given a tap changed to a focus, then the focus takes its place', () => {
    const s = edit(spec(), (d) => void setActionKind(d, k0, 'focus', [0.1, 0.2, 0.3, 0.4]));
    const d = s.lines![0].do!['with a code.'];
    expect(d.tap).toBeUndefined();
    expect(d.focus).toEqual([0.1, 0.2, 0.3, 0.4]);
  });

  it('given an action moved to another anchor, then it is there and the old anchor tidies away', () => {
    const s = edit(
      { lines: [{ screen: 'a', say: '[One] and [two]', do: { One: { tap: [0.5, 0.5] } } }] },
      (d) => void setActionAnchor(d, { line: 0, anchor: 'One', kind: 'tap' }, 'two'),
    );
    expect(s.lines![0].do).toEqual({ two: { tap: [0.5, 0.5] } });
  });

  it('given a tap that really presses aimed somewhere new, then it still presses', () => {
    expect(keepOwn('tap', { type: 'AppBtn', press: true }, { type: 'AppCard' })).toEqual({ type: 'AppCard', press: true });
    expect(keepOwn('lift', { box: [0, 0, 1, 1], z: 120 }, [0.1, 0.1, 0.2, 0.2])).toEqual({ box: [0.1, 0.1, 0.2, 0.2], z: 120 });
    expect(keepOwn('go', 'home', 'end')).toBe('end');
  });

  it('given the last action of a line deleted, then its do goes', () => {
    const s = edit({ lines: [{ screen: 'a', say: '[One]', do: { One: { tap: [0.5, 0.5] } } }] }, (d) =>
      deleteAction(d, { line: 0, anchor: 'One', kind: 'tap' }),
    );
    expect(s.lines![0].do).toBeUndefined();
  });

  it('given a new target for an action, then its value is replaced', () => {
    const s = edit(spec(), (d) => setActionValue(d, k0, { type: 'AppCard', text: 'INVITE CODE' }));
    expect(s.lines![0].do!['with a code.'].tap).toEqual({ type: 'AppCard', text: 'INVITE CODE' });
  });
});

describe('motion', () => {
  const cam = { line: 0, anchor: 'with a code.', kind: 'camera' };

  it('given a value, keyframes and a clear, then the camera move holds each in turn', () => {
    let s = edit(spec(), (d) => setMotion(d, cam, 'turn', -12));
    expect(s.lines![0].do!['with a code.'].camera).toEqual({ zoom: 1.7, for: 1.2, turn: -12 });
    s = edit(s, (d) => setMotion(d, cam, 'zoom', [1, 1.4, 1.2]));
    expect((s.lines![0].do!['with a code.'].camera as { zoom: number[] }).zoom).toEqual([1, 1.4, 1.2]);
    s = edit(s, (d) => setMotion(d, cam, 'zoom', null));
    expect(s.lines![0].do!['with a code.'].camera).toEqual({ for: 1.2, turn: -12 });
  });

  it('given a tap written as a point, when it gets a setting, then the point becomes its box', () => {
    const s = edit(spec(), (d) => setMotion(d, k0, 'press', true));
    expect(s.lines![0].do!['with a code.'].tap).toEqual({ box: [0.5, 0.4], press: true });
  });

  it("given a lift's own motion cleared, then it goes back to its box alone", () => {
    const lift = { line: 0, anchor: 'with a code.', kind: 'lift' };
    let s = edit(spec(), (d) => void addAction(d, 0, 'with a code.', 'lift', [0.1, 0.2, 0.3, 0.4]));
    s = edit(s, (d) => setLiftMotion(d, lift, 'z', 200));
    expect(s.lines![0].do!['with a code.'].lift).toEqual({ box: [0.1, 0.2, 0.3, 0.4], z: 200 });
    s = edit(s, (d) => setLiftMotion(d, lift, '*'));
    expect(s.lines![0].do!['with a code.'].lift).toEqual([0.1, 0.2, 0.3, 0.4]);
  });
});

describe('the reel', () => {
  it('given the last voice setting cleared, then the voice goes', () => {
    let s = edit(spec(), (d) => setVoice(d, 'pace', 160));
    expect(s.voice).toEqual({ pace: 160 });
    s = edit(s, (d) => setVoice(d, 'pace', null));
    expect(s.voice).toBeUndefined();
  });

  it('given a look per format set and cleared, then formats is left out when empty', () => {
    let s = edit(spec(), (d) => setFormatLook(d, 'vertical', 'pills'));
    expect(s.formats).toEqual({ vertical: { look: 'pills' } });
    s = edit(s, (d) => setFormatLook(d, 'vertical', ''));
    expect(s.formats).toBeUndefined();
  });
});

describe('borrows', () => {
  it('given a camera borrowed on one line, then the next keeps what it had and nothing repeats', () => {
    const s = edit(spec(), (d) => setLinesBorrow(d, 1, 1, 'camera', 'glass'));
    expect(s.lines![1].borrow).toEqual({ camera: 'glass' });
    expect(s.lines![2].borrow).toEqual({});
    expect(lineBorrowAt(s, 2)).toEqual({});
    const back = edit(s, (d) => setLinesBorrow(d, 1, 1, 'camera', ''));
    expect(back.lines!.every((l) => l.borrow === undefined)).toBe(true);
  });
});

describe('scenes', () => {
  it('given a scene put on another screen, then its lines and the go that brings it move', () => {
    const plan = {
      lines: [
        { i: 0, s: 0, e: 2, screen: 'invite' },
        { i: 1, s: 2.5, e: 4, screen: 'budgets' },
        { i: 2, s: 4.2, e: 5, screen: 'budgets' },
      ],
      scenes: [
        { i: 0, s: 0, e: 2.4, screen: 'invite', label: 'Invite' },
        { i: 1, s: 2.4, e: 5.5, screen: 'budgets', label: 'Budgets' },
      ],
      actions: [{ t: 2.4, kind: 'go', line: 0, anchor: 'with a code.', screen: 'budgets' }],
    } as unknown as Plan;
    const s = edit(spec(), (d) => setSceneScreen(d, plan, 1, 'goals'));
    expect(s.lines!.map((l) => l.screen)).toEqual(['invite', 'goals', 'goals']);
    expect(s.lines![0].do!['with a code.'].go).toBe('goals');
  });
});
