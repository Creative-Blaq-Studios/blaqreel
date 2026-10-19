import { cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { SliderRow } from './slider-row';

afterEach(cleanup);

describe('the slider row', () => {
  it('given an arrow key, then it steps once and the change is final', () => {
    const onChange = vi.fn();
    render(<SliderRow label="Turn" value={4} min={-45} max={45} step={1} unit="°" onChange={onChange} />);
    fireEvent.keyDown(screen.getByRole('slider', { name: 'Turn' }), { key: 'ArrowRight' });
    fireEvent.keyDown(screen.getByRole('slider', { name: 'Turn' }), { key: 'ArrowLeft', shiftKey: true });
    expect(onChange.mock.calls).toEqual([
      [5, true],
      [-6, true],
    ]);
  });

  it('given a value typed and Enter pressed, then it is committed once, not again on blur', () => {
    const onText = vi.fn();
    render(<SliderRow label="Zoom" value={1.7} min={0.5} max={2} step={0.01} onChange={() => {}} onText={onText} />);
    fireEvent.doubleClick(screen.getByRole('slider', { name: 'Zoom' }));
    const input = screen.getByRole('textbox', { name: 'Zoom: type a value' });
    fireEvent.change(input, { target: { value: '1, 1.5, 1.3' } });
    fireEvent.keyDown(input, { key: 'Enter' });
    fireEvent.blur(input);
    expect(onText).toHaveBeenCalledTimes(1);
    expect(onText).toHaveBeenCalledWith('1, 1.5, 1.3');
  });

  it('given no value, then it says what happens when unset', () => {
    render(<SliderRow label="Holds once there" value={null} min={0} max={10} step={0.05} unset="to its line's end" onChange={() => {}} />);
    expect(screen.getByRole('slider', { name: 'Holds once there' }).getAttribute('aria-valuetext')).toBe("to its line's end");
  });

  it('given keyframes, then the earlier ones are shown before the value', () => {
    render(<SliderRow label="Zoom" value={1.3} before={[1, 1.5]} min={0.5} max={2} step={0.01} unit="×" onChange={() => {}} />);
    expect(screen.getByRole('slider', { name: 'Zoom' }).getAttribute('aria-valuetext')).toBe('1, 1.5, 1.30×');
  });
});
