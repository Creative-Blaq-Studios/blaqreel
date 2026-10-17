// The things a hero scene is made of: a phone showing a screen, thick
// cards showing a part, coins with the app's mark, frosted glass, and thin
// rings. One unit is 10 cm. Every builder returns a Group whose origin is
// the object's centre.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { cornerPoint } from './textures.js';

// A rounded rectangle whose corners follow a superellipse of exponent [n]
// (the curve textures.js fills a part's corners along).
export function roundedShape(w, h, r, n = 4, seg = 20) {
  const pts = [];
  for (const [cx, cy, a0] of [[w / 2 - r, h / 2 - r, 0], [-w / 2 + r, h / 2 - r, Math.PI / 2], [-w / 2 + r, -h / 2 + r, Math.PI], [w / 2 - r, -h / 2 + r, 1.5 * Math.PI]]) {
    for (let i = 0; i <= seg; i++) {
      const [x, y] = cornerPoint(cx, cy, r, n, a0 + (i / seg) * (Math.PI / 2));
      pts.push(new THREE.Vector2(x, y));
    }
  }
  return new THREE.Shape(pts);
}

function faceUV(geo, w, h) {
  const p = geo.attributes.position, uv = geo.attributes.uv;
  for (let i = 0; i < p.count; i++) uv.setXY(i, (p.getX(i) + w / 2) / w, (p.getY(i) + h / 2) / h);
  uv.needsUpdate = true;
}

function gradient(geo, c0, c1, axis = 'x') {
  geo.computeBoundingBox();
  const bb = geo.boundingBox, p = geo.attributes.position;
  const col = new Float32Array(p.count * 3), c = new THREE.Color();
  for (let i = 0; i < p.count; i++) {
    const k = axis === 'x' ? (p.getX(i) - bb.min.x) / (bb.max.x - bb.min.x) : (p.getY(i) - bb.min.y) / (bb.max.y - bb.min.y);
    const s = k * k * (3 - 2 * k);
    c.copy(c0).lerp(c1, s);
    col.set([c.r, c.g, c.b], i * 3);
  }
  geo.setAttribute('color', new THREE.BufferAttribute(col, 3));
}

const mark = (g, contact = true) => { g.userData.contact = contact; return g; };

// A thick card: the part on its front face, a glossy rim shading from
// `edge[0]` to `edge[1]`, a plain back (or [back] on it). Corners follow
// the part's own, as found in its picture.
export function card({ width, face, back, m, colour }) {
  const w = width, h = w / face.aspect;
  const depth = m.depth ?? 0.05, bevel = m.bevel ?? 0.024;
  const r = m.radius != null ? m.radius * w : Math.max(0.02, (face.radius || 0.07) * w);
  const n = face.corner || 4;
  const shape = roundedShape(w, h, Math.min(r, h / 2 - 1e-4), n);
  const g = new THREE.Group();
  const bodyGeo = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel * 0.85, bevelSegments: 8, curveSegments: 4 });
  bodyGeo.translate(0, 0, -depth / 2);
  gradient(bodyGeo, colour(m.edge?.[0] ?? 'accent'), colour(m.edge?.[1] ?? 'accent-deep'), 'x');
  const edgeMat = new THREE.MeshPhysicalMaterial({ color: 0xffffff, vertexColors: true, roughness: m.roughness ?? 0.22, metalness: m.metalness ?? 0, clearcoat: m.clearcoat ?? 1, clearcoatRoughness: 0.04 });
  const body = new THREE.Mesh(bodyGeo, edgeMat);
  body.castShadow = body.receiveShadow = true;
  g.add(body);
  const z = depth / 2 + bevel + 0.0012;
  const faceGeo = new THREE.ShapeGeometry(shape, 8);
  faceUV(faceGeo, w, h);
  const glow = m.glow ?? 0.14;
  const faceMat = new THREE.MeshPhysicalMaterial({ map: face.map, roughness: m.faceRoughness ?? 0.3, metalness: 0, clearcoat: 1, clearcoatRoughness: 0.05, emissiveMap: face.map, emissive: 0xffffff, emissiveIntensity: glow });
  const front = new THREE.Mesh(faceGeo, faceMat);
  front.position.z = z;
  front.receiveShadow = true;
  g.add(front);
  if (back) {
    const bg = new THREE.ShapeGeometry(shape, 8);
    faceUV(bg, w, h);
    const bm = faceMat.clone();
    bm.map = bm.emissiveMap = back.map;
    const b = new THREE.Mesh(bg, bm);
    b.rotation.y = Math.PI;
    b.position.z = -z;
    g.add(b);
  }
  g.userData.size = [w, h];
  return mark(g);
}

// A phone, [height] tall, showing [face] (a whole screen) behind black
// glass: the reel's own phone, in 3D.
export function phone({ height, face, m, colour, device }) {
  // The same phone the reel draws in 2D: its screen ([device.screen], in
  // the reel's units, corners [device.radius]) inside a [device.bezel]
  // border, so a 3D shot and the stretches around it show one device.
  const dv = device || { screen: [393, 852], radius: 55, bezel: 8.6 };
  const bw = dv.screen[0] + 2 * dv.bezel, bh = dv.screen[1] + 2 * dv.bezel;
  const u = height / bh;
  const H = height, W = bw * u, depth = H * 0.026, bevel = H * 0.012;
  const g = new THREE.Group();
  const shape = roundedShape(W, H, (dv.radius + dv.bezel) * u, 4);
  const bodyGeo = new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 10, curveSegments: 4 });
  bodyGeo.translate(0, 0, -depth / 2);
  // A matte frame, as the reel draws it in 2D: satin, no mirror metal, no
  // clear coat; light rolls softly over its rounded edge.
  const body = new THREE.Mesh(bodyGeo, new THREE.MeshStandardMaterial({ color: colour(m.color ?? 'ink-soft'), metalness: m.metalness ?? 0.12, roughness: m.roughness ?? 0.62 }));
  body.castShadow = body.receiveShadow = true;
  g.add(body);
  const zf = depth / 2 + bevel;
  // The bezel is the frame's own colour, as the reel's 2D phone draws it:
  // a black bezel ran into a dark app's foot and read as a thick chin.
  const front = new THREE.Mesh(new THREE.ShapeGeometry(shape, 8), new THREE.MeshStandardMaterial({ color: colour(m.color ?? 'ink-soft').multiplyScalar(0.82), roughness: 0.5, metalness: 0 }));
  front.position.z = zf + 0.001;
  front.receiveShadow = true;
  g.add(front);
  // The screen, exactly the reel's: the picture's own colours, lit by
  // nothing (a screen gives light, it does not take it), inside the bezel.
  const sw = dv.screen[0] * u, sh = dv.screen[1] * u;
  const sShape = roundedShape(sw, sh, dv.radius * u, 4);
  const sGeo = new THREE.ShapeGeometry(sShape, 8);
  faceUV(sGeo, sw, sh);
  const screen = new THREE.Mesh(sGeo, new THREE.MeshBasicMaterial({ map: face.map, toneMapped: false }));
  screen.position.z = zf + 0.002;
  g.add(screen);
  // The glass over it: only reflections, faint, so the picture stays true.
  const glass = new THREE.Mesh(new THREE.ShapeGeometry(sShape, 8), new THREE.MeshPhysicalMaterial({ color: 0x000000, transparent: true, opacity: m.glass ?? 0.04, roughness: 0.25, metalness: 0 }));
  glass.position.z = zf + 0.003;
  g.add(glass);
  g.userData.size = [W, H];
  // Where the picture sits, for cards that rise out of it.
  g.userData.screen = { sw, sh, z: zf + 0.002 };
  return mark(g);
}

// A coin, [size] across, with the app's mark raised on both faces (its
// [face] a logo relief), or plain.
export function coin({ size, face, m, colour }) {
  const R = size / 2, t = size * 0.117, b = t * 0.42;
  const pts = [new THREE.Vector2(0, -t / 2), new THREE.Vector2(R - b, -t / 2)];
  for (let i = 1; i < 12; i++) {
    const a = -Math.PI / 2 + (i / 12) * Math.PI;
    pts.push(new THREE.Vector2(R - b + b * Math.cos(a), (t / 2) * Math.sin(a)));
  }
  pts.push(new THREE.Vector2(R - b, t / 2), new THREE.Vector2(0, t / 2));
  const geo = new THREE.LatheGeometry(pts, 128);
  geo.rotateX(Math.PI / 2);
  const g = new THREE.Group();
  const mat = new THREE.MeshPhysicalMaterial({ color: colour(m.color ?? 'accent'), metalness: m.metalness ?? 1, roughness: m.roughness ?? 0.28, clearcoat: m.clearcoat ?? 0.3, clearcoatRoughness: 0.2 });
  const body = new THREE.Mesh(geo, mat);
  body.castShadow = body.receiveShadow = true;
  g.add(body);
  const rim = new THREE.Mesh(new THREE.TorusGeometry(R * 0.86, t * 0.07, 12, 128), mat);
  const faceMat = mat.clone();
  if (face && face.bump) { faceMat.bumpMap = face.bump; faceMat.bumpScale = m.relief ?? 3; }
  for (const sgn of [1, -1]) {
    const rr = rim.clone(); rr.position.z = sgn * t / 2; g.add(rr);
    const f = new THREE.Mesh(new THREE.CircleGeometry(R * 0.82, 96), faceMat);
    f.position.z = sgn * (t / 2 + 0.0008);
    if (sgn < 0) f.rotation.y = Math.PI;
    f.receiveShadow = true;
    g.add(f);
  }
  return mark(g);
}

// Frosted glass: a thin panel (a notification on it, its card's ground
// left clear so only the content shows) or a rounded cube.
export function glass({ size, face, m, colour }) {
  const g = new THREE.Group();
  const tint = colour(m.tint ?? '#ffffff');
  const mat = new THREE.MeshPhysicalMaterial({ color: tint, transmission: 1, thickness: m.thickness ?? 0.4, roughness: m.frost ?? 0.32, ior: 1.45, metalness: 0, attenuationColor: colour(m.attenuation ?? m.tint ?? '#ffffff'), attenuationDistance: m.attenuationDistance ?? 2.5, clearcoat: m.shape === 'cube' ? 1 : 0.35, clearcoatRoughness: m.shape === 'cube' ? 0.03 : 0.25, specularIntensity: m.shape === 'cube' ? 1 : 0.6 });
  if (m.shape === 'cube') {
    const cube = new THREE.Mesh(new RoundedBoxGeometry(size, size, size, 8, size * 0.18), mat);
    cube.receiveShadow = true;
    g.add(cube);
    return mark(g);
  }
  const w = size, h = face ? w / face.aspect : w * 0.4;
  const r = Math.max(0.02, (face?.radius ?? 0.06) * w), depth = m.depth ?? 0.03, bevel = 0.012;
  const shape = roundedShape(w, h, Math.min(r, h / 2 - 1e-4), face?.corner ?? 4);
  const slab = new THREE.Mesh(new THREE.ExtrudeGeometry(shape, { depth, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelSegments: 6, curveSegments: 4 }), mat);
  slab.geometry.translate(0, 0, -depth / 2);
  slab.castShadow = true;
  slab.receiveShadow = true;
  g.add(slab);
  if (face) {
    const fg = new THREE.ShapeGeometry(shape, 8);
    faceUV(fg, w, h);
    const fm = new THREE.MeshBasicMaterial({ map: face.map, transparent: true, depthWrite: false, toneMapped: true });
    fm.color.setScalar(m.glow ?? 0.92);
    const f = new THREE.Mesh(fg, fm);
    f.position.z = depth / 2 + bevel + 0.0015;
    g.add(f);
  }
  g.userData.size = [w, h];
  return mark(g);
}

// The lens, for the ring shaders below: the lens radius, the focus
// distance and the samples per frame, set before every sample.
export const lens = { A: { value: 0 }, F: { value: 6 }, N: { value: 128 } };

// A thin ring, [size] in radius: glowing in a colour with a brighter arc
// that travels round it, or chrome.
//
// A thin ring out of focus breaks into separate copies, one per lens
// sample. So each sample draws the tube as wide as the gap between copies
// at its depth (from the lens and the focus) and as much fainter: the
// copies merge into one soft band, as a real lens draws it, and the light
// it gives is the same.
export function ring({ size, m, colour }) {
  const r0 = m.thickness ?? 0.01;
  const geo = new THREE.TorusGeometry(size, r0, 12, 512);
  const g = new THREE.Group();
  const inflate = `
    vec3 hn = normalize(normal);
    vec3 hc = position - hn * uR0;
    vec4 hmv = modelViewMatrix * vec4(hc, 1.0);
    float hd = -hmv.z;
    float hs = length((modelMatrix * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
    float hcoc = uA * abs(uF - hd) / max(uF, 1e-3);
    float hr = uR0 * hs;
    float hre = max(hr, uK * hcoc / sqrt(uN));
    vFade = hr / hre;
    // The gap between copies against a highlight's width (a quarter of
    // the tube): 1 once copies of a highlight would show apart.
    vSmear = clamp(2.0 * hcoc / sqrt(uN) / (0.25 * hr), 0.0, 1.0);
    vec3 transformed = hc + hn * (hre / hs);`;
  // How wide a sample draws the tube against the gap between copies:
  // glow fills the whole tube; chrome's highlights are a thin stripe on
  // it, so chrome widens more.
  const uniforms = { uA: lens.A, uF: lens.F, uN: lens.N, uR0: { value: r0 }, uK: { value: m.glow === false ? 4 : 1.5 } };
  if (m.glow !== false) {
    const c = colour(m.color ?? 'accent');
    const mat = new THREE.ShaderMaterial({
      uniforms: { ...uniforms, uColor: { value: c }, uIntensity: { value: m.intensity ?? 6 }, uPhase: { value: 0 }, uBase: { value: m.base ?? 0.22 } },
      vertexShader: `uniform float uA, uF, uN, uR0, uK; varying float vFade; varying float vSmear; varying float vAng;
        void main() { ${inflate} vAng = atan(position.y, position.x); gl_Position = projectionMatrix * modelViewMatrix * vec4(transformed, 1.0); }`,
      fragmentShader: `uniform vec3 uColor; uniform float uIntensity, uPhase, uBase; varying float vFade; varying float vAng;
        void main() { float k = uBase + (1.0 - uBase) * pow(0.5 + 0.5 * cos(vAng - uPhase), 5.0); gl_FragColor = vec4(uColor * uIntensity * k * vFade, vFade); }`,
      blending: THREE.CustomBlending, blendEquation: THREE.AddEquation, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor,
      blendSrcAlpha: THREE.OneFactor, blendDstAlpha: THREE.OneFactor, depthWrite: false, transparent: true, toneMapped: false, fog: false,
    });
    const mesh = new THREE.Mesh(geo, mat);
    g.add(mesh);
    g.userData.phase = mat.uniforms.uPhase;
    g.userData.arc = m.arc ?? -0.8;
  } else {
    const mat = new THREE.MeshPhysicalMaterial({ color: colour(m.color ?? '#ffffff'), metalness: 1, roughness: m.roughness ?? 0.08, transparent: true, depthWrite: false });
    mat.onBeforeCompile = (s) => {
      Object.assign(s.uniforms, uniforms);
      s.vertexShader = 'uniform float uA, uF, uN, uR0, uK;\nvarying float vFade;\nvarying float vSmear;\n' + s.vertexShader.replace('#include <begin_vertex>', inflate);
      // Chrome's few sharp reflections are thin stripes on the tube; out
      // of focus, the lens samples' copies of each stripe would show as
      // rows. Once they would, the tube's whole width shades as its
      // middle does, and the copies blur into one soft band.
      s.fragmentShader = 'varying float vFade;\nvarying float vSmear;\n' + s.fragmentShader
        .replace('#include <normal_fragment_maps>', '#include <normal_fragment_maps>\n\tnormal = normalize(mix(normal, normalize(vViewPosition), vSmear));')
        .replace('#include <dithering_fragment>', '#include <dithering_fragment>\n\tgl_FragColor.a *= vFade;');
    };
    g.add(new THREE.Mesh(geo, mat));
  }
  return mark(g, false);
}

export const BUILDERS = { card, phone, coin, glass, ring };
