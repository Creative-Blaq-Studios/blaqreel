// Pictures for hero scenes: whole screens for phones, parts cropped from a
// screen for cards (their corners filled with the card's own colour, so no
// page shows round them), and the app's mark made into a relief for coins.
import * as THREE from 'three';

async function image(url) {
  const img = new Image();
  img.decoding = 'sync';
  img.src = url;
  await img.decode();
  return img;
}

// The corner curve: a superellipse |x|^n + |y|^n = r^n in each corner
// (n = 2 is a circle; Flutter's continuous corner is close to n = 4).
// objects.js extrudes the same curve, so picture and mesh meet exactly.
export function cornerPoint(cx, cy, r, n, a) {
  const c = Math.cos(a), s = Math.sin(a);
  return [cx + r * Math.sign(c) * Math.pow(Math.abs(c), 2 / n), cy + r * Math.sign(s) * Math.pow(Math.abs(s), 2 / n)];
}

function cornerPath(ctx, w, h, r, n) {
  const seg = 24, pts = [];
  // Clockwise on the canvas (y down), from the top of the top-right corner.
  for (const [cx, cy, a0] of [[w - r, r, -Math.PI / 2], [w - r, h - r, 0], [r, h - r, Math.PI / 2], [r, r, Math.PI]]) {
    for (let i = 0; i <= seg; i++) pts.push(cornerPoint(cx, cy, r, n, a0 + (i / seg) * (Math.PI / 2)));
  }
  ctx.moveTo(pts[0][0], pts[0][1]);
  for (const p of pts.slice(1)) ctx.lineTo(p[0], p[1]);
  ctx.closePath();
}

const near = (a, b, tol) => Math.abs(a[0] - b[0]) <= tol && Math.abs(a[1] - b[1]) <= tol && Math.abs(a[2] - b[2]) <= tol;

// How a cropped part's corners are rounded: `{r, n}`, the radius in pixels
// and the curve's exponent. Walks in from each corner along the diagonal
// until the page's colour gives way to the card's (the curve meets the
// diagonal 1 - 2^(-1/n) of r in), then keeps whichever of a circle and a
// continuous corner best fits where the card starts along the rows above.
export function cornerShape(data, w, h) {
  const px = (x, y) => { const i = (y * w + x) * 4; return [data[i], data[i + 1], data[i + 2]]; };
  const found = [];
  for (const [x0, y0, dx, dy] of [[0, 0, 1, 1], [w - 1, 0, -1, 1], [0, h - 1, 1, -1], [w - 1, h - 1, -1, -1]]) {
    const bg = px(x0, y0);
    const lim = Math.floor(Math.min(w, h) / 2);
    let d = 0;
    while (d < lim && near(px(x0 + dx * d, y0 + dy * d), bg, 12)) d++;
    // Where the card starts along a row [y] in from this corner.
    const along = (y) => { let x = 0; while (x < w / 2 && near(px(x0 + dx * x, y0 + dy * y), bg, 12)) x++; return x; };
    found.push({ d, along });
  }
  found.sort((a, b) => a.d - b.d);
  // The middle two: a corner may be cut by the screen's edge, or covered.
  const pick = found[1];
  const d = (found[1].d + found[2].d) / 2;
  if (d < 1) return { r: 0, n: 4 };
  let best = { r: 0, n: 4, err: Infinity };
  for (const n of [2, 4]) {
    const r = Math.min(Math.min(w, h) / 2, d / (1 - Math.pow(2, -1 / n)));
    let err = 0;
    for (const k of [0.12, 0.25, 0.4]) {
      const y = Math.round(k * r);
      const v = (r - y) / r;
      const want = r - r * Math.pow(Math.max(0, 1 - Math.pow(v, n)), 1 / n);
      err += Math.abs(pick.along(y) - want);
    }
    if (err < best.err) best = { r, n, err };
  }
  return { r: best.r, n: best.n };
}

// The card's own colour: the average of a patch just inside a corner's
// curve, where the page no longer shows and content rarely starts.
function faceColour(data, w, h, r) {
  const k = Math.max(2, Math.round(r * 0.55));
  let s = [0, 0, 0], n = 0;
  for (const [cx, cy] of [[k, k], [w - 1 - k, k], [k, h - 1 - k], [w - 1 - k, h - 1 - k]]) {
    for (let y = cy - 1; y <= cy + 1; y++) {
      for (let x = cx - 1; x <= cx + 1; x++) {
        const i = (Math.min(h - 1, Math.max(0, y)) * w + Math.min(w - 1, Math.max(0, x))) * 4;
        s[0] += data[i]; s[1] += data[i + 1]; s[2] += data[i + 2]; n++;
      }
    }
  }
  return s.map((v) => Math.round(v / n));
}

function texture(canvasOrImage, renderer, colour = true) {
  const t = canvasOrImage instanceof HTMLCanvasElement ? new THREE.CanvasTexture(canvasOrImage) : new THREE.Texture(canvasOrImage);
  t.colorSpace = colour ? THREE.SRGBColorSpace : THREE.NoColorSpace;
  t.anisotropy = renderer.capabilities.getMaxAnisotropy();
  t.wrapS = t.wrapT = THREE.ClampToEdgeWrapping;
  t.generateMipmaps = true;
  t.minFilter = THREE.LinearMipmapLinearFilter;
  t.needsUpdate = true;
  return t;
}

// Loads every picture a job names. Each entry of [list] is `{id, url, kind,
// crop}`: a `screen` whole, a `part` cropped to `crop` ([x, y, w, h] in the
// picture's pixels) with its corners filled, a `logo` made into a relief.
export async function loadTextures(list, renderer) {
  const out = {};
  for (const t of list) {
    const img = await image(t.url);
    if (t.kind === 'part') out[t.id] = part(img, t.crop, renderer, t.glass === true);
    else if (t.kind === 'logo') out[t.id] = logo(img, renderer);
    else if (t.holes && t.holes.length) out[t.id] = { map: texture(holed(img, t.holes), renderer), aspect: img.naturalWidth / img.naturalHeight, radius: 0 };
    else out[t.id] = { map: texture(img, renderer), aspect: img.naturalWidth / img.naturalHeight, radius: 0 };
  }
  return out;
}

// A screen with the places its lifted parts left: each [x, y, w, h] box
// filled with the page colour just outside it, a shade deeper, with a soft
// inner edge, the way a layout looks with a card gone from it.
function holed(img, holes) {
  const c = document.createElement('canvas');
  c.width = img.naturalWidth; c.height = img.naturalHeight;
  const ctx = c.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(img, 0, 0);
  for (const [x, y, w, h] of holes) {
    const sx = Math.max(0, x - Math.round(w * 0.03) - 2), sy = Math.min(c.height - 1, y + Math.round(h / 2));
    const [r, g, b] = ctx.getImageData(sx, sy, 1, 1).data;
    const deep = (v) => Math.round(v * 0.94);
    const rad = Math.min(w, h) * 0.11;
    ctx.save();
    ctx.beginPath();
    ctx.roundRect(x, y, w, h, rad);
    ctx.fillStyle = `rgb(${deep(r)},${deep(g)},${deep(b)})`;
    ctx.fill();
    ctx.clip();
    ctx.lineWidth = Math.max(2, w * 0.012);
    ctx.strokeStyle = `rgba(0,0,0,0.10)`;
    ctx.shadowColor = 'rgba(0,0,0,0.18)';
    ctx.shadowBlur = Math.max(6, w * 0.03);
    ctx.stroke();
    ctx.restore();
  }
  return c;
}

function part(img, crop, renderer, glass) {
  const [x, y, w, h] = crop;
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  const ctx = c.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(img, x, y, w, h, 0, 0, w, h);
  const data = ctx.getImageData(0, 0, w, h).data;
  const { r, n } = cornerShape(data, w, h);
  if (r > 0) {
    // Outside the corner curve (a pixel generous, so no page fringe is
    // left), the card's own colour.
    const [cr, cg, cb] = faceColour(data, w, h, r);
    ctx.save();
    ctx.beginPath();
    ctx.rect(0, 0, w, h);
    cornerPath(ctx, w, h, Math.max(0, r - 1.5), n);
    ctx.fillStyle = `rgb(${cr},${cg},${cb})`;
    ctx.fill('evenodd');
    ctx.restore();
  }
  if (glass) {
    // On glass, only the content shows: the card's own ground (and its
    // corners) clears, by how far each pixel is from its colour.
    const face = faceColour(data, w, h, Math.max(r, 4));
    const im = ctx.getImageData(0, 0, w, h), d = im.data;
    for (let i = 0; i < d.length; i += 4) {
      const dist = Math.max(Math.abs(d[i] - face[0]), Math.abs(d[i + 1] - face[1]), Math.abs(d[i + 2] - face[2]));
      const k = Math.min(1, Math.max(0, (dist - 6) / 40));
      d[i + 3] = Math.round(d[i + 3] * k * k * (3 - 2 * k));
    }
    ctx.putImageData(im, 0, 0);
  }
  return { map: texture(c, renderer), aspect: w / h, radius: r / w, corner: n };
}

// The mark as a relief: its shape (where the picture is opaque) raised,
// any second colour in it (an overlap, an inner form) raised further, then
// softened so light rolls over the edges; and the mark's colours for a
// printed face.
function logo(img, renderer) {
  const S = 1024;
  const c = document.createElement('canvas');
  c.width = c.height = S;
  const ctx = c.getContext('2d', { willReadFrequently: true });
  // Logo pictures are drawn at twice the logo's box: the mark fills the
  // middle half. Crop to it, with a little room.
  const iw = img.naturalWidth, ih = img.naturalHeight;
  const box = Math.min(iw, ih) * 0.6;
  ctx.drawImage(img, (iw - box) / 2, (ih - box) / 2, box, box, 0, 0, S, S);
  const src = ctx.getImageData(0, 0, S, S);
  const d = src.data;
  // The darkest opaque colour is the mark's ink; anything else opaque is
  // its second colour.
  let ink = 255;
  for (let i = 0; i < d.length; i += 4) if (d[i + 3] > 200) ink = Math.min(ink, (d[i] + d[i + 1] + d[i + 2]) / 3);
  const h = ctx.createImageData(S, S);
  for (let i = 0; i < d.length; i += 4) {
    const a = d[i + 3] / 255, lum = (d[i] + d[i + 1] + d[i + 2]) / 3;
    const second = a > 0.5 && lum > ink + 60 ? 1 : 0;
    const v = Math.round(255 * Math.min(1, a * 0.72 + second * 0.28));
    h.data[i] = h.data[i + 1] = h.data[i + 2] = v; h.data[i + 3] = 255;
  }
  ctx.putImageData(h, 0, 0);
  const b = document.createElement('canvas');
  b.width = b.height = S;
  const bctx = b.getContext('2d');
  bctx.fillStyle = '#000';
  bctx.fillRect(0, 0, S, S);
  bctx.filter = `blur(${S / 260}px)`;
  bctx.drawImage(c, 0, 0);
  const colours = document.createElement('canvas');
  colours.width = colours.height = S;
  colours.getContext('2d').putImageData(src, 0, 0);
  return { bump: texture(b, renderer, false), map: texture(colours, renderer), aspect: 1, radius: 0 };
}
