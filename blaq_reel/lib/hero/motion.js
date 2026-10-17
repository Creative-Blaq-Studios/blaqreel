// Keyframes and eases for hero scenes. Everything is a function of the
// scene's time in seconds, so a frame renders the same every time.

// The eases BlaqReel's engine names (lib/src/time.dart), by the same names.
function bezier(x1, y1, x2, y2) {
  const cx = 3 * x1, bx = 3 * (x2 - x1) - cx, ax = 1 - cx - bx;
  const cy = 3 * y1, by = 3 * (y2 - y1) - cy, ay = 1 - cy - by;
  const sx = (t) => ((ax * t + bx) * t + cx) * t;
  const sy = (t) => ((ay * t + by) * t + cy) * t;
  const dx = (t) => (3 * ax * t + 2 * bx) * t + cx;
  return (x) => {
    if (x <= 0) return 0;
    if (x >= 1) return 1;
    let t = x;
    for (let i = 0; i < 8; i++) {
      const e = sx(t) - x, d = dx(t);
      if (Math.abs(e) < 1e-6) break;
      if (Math.abs(d) < 1e-6) break;
      t -= e / d;
    }
    // Bisection where Newton wandered off.
    if (t < 0 || t > 1 || Math.abs(sx(t) - x) > 1e-4) {
      let lo = 0, hi = 1;
      t = x;
      for (let i = 0; i < 40; i++) {
        if (sx(t) < x) lo = t; else hi = t;
        t = (lo + hi) / 2;
      }
    }
    return sy(t);
  };
}

export const EASES = {
  out: bezier(0.16, 1, 0.3, 1),
  arrive: bezier(0.3, 0.1, 0.1, 1),
  inOut: (x) => (x < 0.5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2),
  leave: bezier(0.7, 0, 0.84, 0),
  linear: (x) => x,
  drift: (x) => Math.sin((x * Math.PI) / 2),
  pop: bezier(0.34, 1.56, 0.64, 1),
};

const clamp01 = (x) => Math.min(1, Math.max(0, x));
const lerp = (a, b, u) => a + (b - a) * u;

// A value of [keys] at [t]: held before the first key and after the last,
// eased between them by the later key's ease. [pick] reads the value from a
// key (a number or an array of numbers); keys without it are skipped.
export function sample(keys, t, pick) {
  const ks = keys.filter((k) => pick(k) !== undefined);
  if (!ks.length) return undefined;
  if (t <= ks[0].at) return pick(ks[0]);
  for (let i = 1; i < ks.length; i++) {
    const a = ks[i - 1], b = ks[i];
    if (t <= b.at) {
      const span = b.at - a.at;
      const u = span <= 0 ? 1 : (EASES[b.ease || 'inOut'] || EASES.inOut)(clamp01((t - a.at) / span));
      const va = pick(a), vb = pick(b);
      if (Array.isArray(va)) return va.map((x, j) => lerp(x, vb[j], u));
      return lerp(va, vb, u);
    }
  }
  return pick(ks[ks.length - 1]);
}

// A gentle bob and sway, so a held object is never quite still: [f] is
// `{amp, speed}` (units, cycles a second), offset by [phase].
export function floatAt(f, t, phase) {
  if (!f || !f.amp) return { y: 0, rx: 0, rz: 0 };
  const w = 2 * Math.PI * (f.speed || 0.2);
  return {
    y: f.amp * Math.sin(w * t + phase),
    rx: f.amp * 1.4 * Math.sin(w * 0.8 * t + phase + 1.3),
    rz: f.amp * 1.1 * Math.sin(w * 0.7 * t + phase + 2.1),
  };
}
