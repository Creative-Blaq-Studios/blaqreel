// BlaqReel's hero renderer: a scene of the app's own screens on simple
// objects, drawn offline frame by frame.
//
// Every output frame is the average of `spp` sub-frames, each with its own
// sub-pixel jitter (anti-aliasing), point on the lens (true depth of
// field), point on each light (soft shadows) and moment inside a half-frame
// shutter (motion blur). Time comes from the frame number, never the clock,
// so a frame renders the same every time on one machine.
//
// The page talks to the `blaq_reel hero render` server beside it:
//   GET  job          the scene, resolved: objects, keys, textures, size
//   POST ready        {gpu, software} once the scene is built
//   GET  next         {frame: i} to render, or {done: true}
//   POST frame/<i>    the frame as a PNG, its render time in X-Render-Ms
//   POST error        {message} if anything fails
import * as THREE from 'three';
import { EffectComposer } from 'three/addons/postprocessing/EffectComposer.js';
import { TexturePass } from 'three/addons/postprocessing/TexturePass.js';
import { UnrealBloomPass } from 'three/addons/postprocessing/UnrealBloomPass.js';
import { ShaderPass } from 'three/addons/postprocessing/ShaderPass.js';
import { BUILDERS, lens } from './objects.js';
import { loadTextures } from './textures.js';
import { buildWorld, contactShadows } from './world.js';
import { sample, floatAt } from './motion.js';

const post = (path, body) => fetch(path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
const fail = (e) => post('error', { message: String((e && (e.stack || e.message)) || e) }).catch(() => {});
window.addEventListener('error', (e) => fail(e.error || e.message));
window.addEventListener('unhandledrejection', (e) => fail(e.reason));

const deg = THREE.MathUtils.degToRad;

// A colour by name: `#rrggbb`, a brand colour (`accent`, `ink`, `paper`),
// a shade of one (`accent-deep`, `accent-soft`, `ink-soft`, `paper-deep`),
// a palette role (`base`, `base-deep`, `surface`, `tint`, `glow`,
// `companion`, `companion2`), `white`, `black`, or `mix(a, b, t)`.
export function colours(brand) {
  const base = {
    accent: new THREE.Color(brand.accent || '#FFD97A'),
    ink: new THREE.Color(brand.ink || '#17181A'),
    paper: new THREE.Color(brand.paper || '#F1F1F3'),
    white: new THREE.Color('#ffffff'),
    black: new THREE.Color('#000000'),
  };
  const hsl = {};
  base.accent.getHSL(hsl);
  base['accent-deep'] = new THREE.Color().setHSL((hsl.h - 0.035 + 1) % 1, Math.min(1, hsl.s + 0.1), Math.max(0, hsl.l - 0.1));
  base['accent-soft'] = base.accent.clone().lerp(base.white, 0.45);
  base['ink-soft'] = base.ink.clone().lerp(base.white, 0.1);
  base['paper-deep'] = base.paper.clone().lerp(base.accent, 0.22).multiplyScalar(0.97);
  // The app's palette, when the job has it: its own neutrals and its
  // accent's tints. A world's floor (`paper-deep`) is then the ground the
  // reel's looks stand on.
  for (const k of ['base', 'base-deep', 'surface', 'tint', 'glow', 'companion', 'companion2']) {
    if (brand[k]) base[k] = new THREE.Color(brand[k]);
  }
  if (base['base-deep']) base['paper-deep'] = base['base-deep'].clone();
  const parse = (s) => {
    s = String(s).trim();
    const m = /^mix\((.+),(.+),\s*([0-9.]+)\s*\)$/.exec(s);
    if (m) return parse(m[1]).clone().lerp(parse(m[2]), +m[3]);
    if (base[s]) return base[s].clone();
    return new THREE.Color(s);
  };
  return parse;
}

async function main() {
  const job = await (await fetch('job')).json();
  const [W, H] = job.size;
  const SPP = Math.max(1, job.spp | 0);
  const FPS = job.fps;
  const colour = colours(job.brand || {});
  const transparent = !!job.transparent;

  const renderer = new THREE.WebGLRenderer({ alpha: true, premultipliedAlpha: false, antialias: false, preserveDrawingBuffer: true, powerPreference: 'high-performance' });
  renderer.setPixelRatio(1);
  renderer.setSize(W, H, false);
  renderer.outputColorSpace = THREE.LinearSRGBColorSpace;
  renderer.toneMapping = THREE.NoToneMapping;
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;
  document.body.appendChild(renderer.domElement);
  const gl = renderer.getContext();
  renderer.domElement.addEventListener('webglcontextlost', () => fail('The WebGL context was lost (the GPU reset or ran out of memory).'));
  const ext = gl.getExtension('WEBGL_debug_renderer_info');
  const gpu = ext ? gl.getParameter(ext.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER);
  const software = /swiftshader|llvmpipe|software|softpipe/i.test(gpu);

  const tex = await loadTextures(job.textures || [], renderer);
  const scene = new THREE.Scene();
  const world = buildWorld(job.world || { kind: 'sweep' }, scene, renderer, colour, transparent);

  // ── The objects ─────────────────────────────────────────────────────
  const things = [];
  const built = {};
  for (const [i, o] of (job.objects || []).entries()) {
    const build = BUILDERS[o.kind];
    if (!build) throw new Error(`No object kind "${o.kind}"`);
    let m = o.material || {};
    const face = o.face ? tex[o.face] : null;
    // A card rising out of a phone: as wide as its part is on that phone's
    // screen, thin, and held by the phone, so its keys move it from its slot.
    const host = o.from && o.slot ? built[o.from] : null;
    const sc = host && host.userData.screen;
    let width = o.size;
    if (sc) {
      width = o.slot[2] * sc.sw;
      m = { depth: 0.012, bevel: 0.006, ...m };
    }
    const g = build({ width, height: o.size, size: o.size, face, back: o.back ? tex[o.back] : null, m, colour, device: job.device });
    g.name = o.id;
    if (sc) {
      const lift = (m.depth ?? 0.012) / 2 + (m.bevel ?? 0.006) + 0.002;
      g.userData.slot = [(o.slot[0] - 0.5) * sc.sw, (0.5 - o.slot[1]) * sc.sh, sc.z + lift];
      host.add(g);
    } else {
      scene.add(g);
    }
    built[o.id] = g;
    things.push({ o, g, phase: i * 1.7 });
  }
  const byId = Object.fromEntries(things.map((t) => [t.o.id, t.g]));

  const pose = (t) => {
    for (const { o, g, phase } of things) {
      const keys = o.keys || [];
      const p = sample(keys, t, (k) => k.pos) || [0, 0, 0];
      const r = sample(keys, t, (k) => k.rot) || [0, 0, 0];
      const s = sample(keys, t, (k) => k.scale) ?? 1;
      const f = floatAt(o.float, t, phase);
      const at = g.userData.slot || [0, 0, 0];
      g.position.set(at[0] + p[0], at[1] + p[1] + f.y, at[2] + p[2]);
      g.rotation.set(deg(r[0]) + f.rx, deg(r[1]), deg(r[2]) + f.rz);
      if (Array.isArray(s)) g.scale.set(s[0], s[1], s[2]); else g.scale.setScalar(s);
      g.visible = (sample(keys, t, (k) => k.show) ?? 1) > 0.001;
      if (g.userData.phase) g.userData.phase.value = (o.material?.arcStart ?? 0) + t * (g.userData.arc ?? -0.8);
    }
    scene.updateMatrixWorld(true);
  };

  // ── The camera ──────────────────────────────────────────────────────
  const cam = new THREE.PerspectiveCamera(25, W / H, 0.05, 80);
  const camKeys = (job.camera && job.camera.keys) || [{ at: 0, pos: [0, 0, 6], look: [0, 0, 0], fov: 25 }];
  const design = job.camera?.aspect ?? 16 / 9;
  // Framed for [design]: a frame narrower than that widens the view, by a
  // little less than it would take to keep every side, so the objects stay
  // large; a wider frame keeps the height.
  const fitFov = (fov) => {
    const a = W / H;
    if (a >= design) return fov;
    return THREE.MathUtils.radToDeg(2 * Math.atan(Math.tan(deg(fov) / 2) * Math.pow(design / a, 0.6)));
  };
  const look = new THREE.Vector3();
  const camAt = (t) => {
    const p = sample(camKeys, t, (k) => k.pos);
    const l = sample(camKeys, t, (k) => k.look) || [0, 0, 0];
    cam.fov = fitFov(sample(camKeys, t, (k) => k.fov) ?? 25);
    cam.position.set(p[0], p[1], p[2]);
    cam.up.set(0, 1, 0);
    const roll = sample(camKeys, t, (k) => k.roll) ?? 0;
    look.set(l[0], l[1], l[2]);
    cam.lookAt(look);
    if (roll) cam.rotateZ(deg(roll));
    cam.updateProjectionMatrix();
    cam.updateMatrixWorld();
  };

  // ── Focus ───────────────────────────────────────────────────────────
  const focus = job.focus || {};
  const _fp = new THREE.Vector3(), _fwd = new THREE.Vector3(), _right = new THREE.Vector3(), _up = new THREE.Vector3();
  const focusDistance = () => {
    if (focus.distance) return focus.distance;
    const target = byId[focus.target];
    if (!target) return cam.position.distanceTo(look);
    target.getWorldPosition(_fp);
    cam.getWorldDirection(_fwd);
    return Math.max(0.2, _fp.sub(cam.position).dot(_fwd));
  };
  const APERTURE = focus.aperture ?? 0.08;

  const halton = (i, b) => { let f = 1, r = 0; while (i > 0) { f /= b; r += f * (i % b); i = Math.floor(i / b); } return r; };
  const disk = (u, v) => { const r = Math.sqrt(u), a = 2 * Math.PI * v; return [r * Math.cos(a), r * Math.sin(a)]; };
  // Points on the lens: a sunflower (Vogel) spiral, which covers a disk
  // evenly for any count. Halton pairs fall into rows at a few hundred
  // samples, and a thin thing out of focus showed them as stepped copies.
  const GOLDEN = Math.PI * (3 - Math.sqrt(5));
  const vogel = (i, n, turn = 0) => { const r = Math.sqrt((i + 0.5) / n), a = i * GOLDEN + turn; return [r * Math.cos(a), r * Math.sin(a)]; };

  // The camera at [t], moved to (ax, ay) on the lens and skewed so the
  // focal plane stays put; (jx, jy) moves the image by a fraction of a
  // pixel.
  const setupCamera = (t, jx, jy, ax, ay) => {
    camAt(t);
    const F = focusDistance();
    _right.setFromMatrixColumn(cam.matrixWorld, 0);
    _up.setFromMatrixColumn(cam.matrixWorld, 1);
    cam.position.addScaledVector(_right, ax).addScaledVector(_up, ay);
    cam.updateMatrixWorld();
    const n = cam.near, top = n * Math.tan(deg(cam.fov) / 2);
    const hgt = 2 * top, wid = hgt * cam.aspect;
    const sx = (-ax * n) / F + (jx * wid) / W;
    const sy = (-ay * n) / F + (jy * hgt) / H;
    cam.projectionMatrix.makePerspective(-wid / 2 + sx, wid / 2 + sx, top + sy, -top + sy, n, cam.far);
    cam.projectionMatrixInverse.copy(cam.projectionMatrix).invert();
    lens.F.value = F;
  };
  lens.A.value = APERTURE;
  lens.N.value = SPP;

  // ── Contact shadows ─────────────────────────────────────────────────
  const contact = world.ground ? contactShadows(renderer, world.ground) : null;
  if (contact) scene.add(contact.group);

  // ── Accumulation ────────────────────────────────────────────────────
  // Full floats where they can be blended (most GPUs), so hundreds of
  // samples add up without banding; half floats elsewhere.
  const sumType = renderer.extensions.has('EXT_float_blend') ? THREE.FloatType : THREE.HalfFloatType;
  const rtOpts = { type: sumType, colorSpace: THREE.LinearSRGBColorSpace, depthBuffer: false };
  const sampleRT = new THREE.WebGLRenderTarget(W, H, { ...rtOpts, type: THREE.HalfFloatType, depthBuffer: true });
  const accumRT = new THREE.WebGLRenderTarget(W, H, rtOpts);
  const quadCam = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1);
  const quadMat = new THREE.ShaderMaterial({
    uniforms: { tSample: { value: sampleRT.texture }, weight: { value: 1 } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = vec4(position.xy, 0.0, 1.0); }',
    fragmentShader: 'uniform sampler2D tSample; uniform float weight; varying vec2 vUv; void main(){ vec4 s = texture2D(tSample, vUv); gl_FragColor = vec4(s.rgb * weight, clamp(s.a, 0.0, 1.0) * weight); }',
    blending: THREE.CustomBlending, blendEquation: THREE.AddEquation, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor,
    blendSrcAlpha: THREE.OneFactor, blendDstAlpha: THREE.OneFactor,
    depthTest: false, depthWrite: false, toneMapped: false,
  });
  const quadScene = new THREE.Scene();
  quadScene.add(new THREE.Mesh(new THREE.PlaneGeometry(2, 2), quadMat));

  // The accumulated light → bloom → tone mapping, a vignette and sRGB,
  // onto the canvas. Transparent frames keep the coverage the samples
  // gave, plus whatever the glow lights.
  const composer = new EffectComposer(renderer);
  composer.setPixelRatio(1);
  composer.setSize(W, H);
  const tp = new TexturePass(accumRT.texture);
  tp.material.transparent = false;
  tp.material.blending = THREE.NoBlending;
  composer.addPass(tp);
  const [bs, br, bt] = world.bloom;
  if (bs > 0) composer.addPass(new UnrealBloomPass(new THREE.Vector2(W, H), bs, br, bt));
  const final = new ShaderPass({
    uniforms: { tDiffuse: { value: null }, tAccum: { value: accumRT.texture }, exposure: { value: world.exposure }, vignette: { value: transparent ? 0 : world.vignette }, aspect: { value: W / H }, transparent: { value: transparent ? 1 : 0 } },
    vertexShader: 'varying vec2 vUv; void main(){ vUv = uv; gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0); }',
    fragmentShader: `uniform sampler2D tDiffuse, tAccum; uniform float exposure, vignette, aspect, transparent; varying vec2 vUv;
      vec3 neutral(vec3 color) {
        const float start = 0.76; const float desat = 0.15;
        color *= exposure;
        float x = min(color.r, min(color.g, color.b));
        float offset = x < 0.08 ? x - 6.25 * x * x : 0.04;
        color -= offset;
        float peak = max(color.r, max(color.g, color.b));
        if (peak < start) return color;
        float d = 1.0 - start;
        float np = 1.0 - d * d / (peak + d - start);
        color *= np / peak;
        float g = 1.0 - 1.0 / (desat * (peak - np) + 1.0);
        return mix(color, vec3(np), g);
      }
      vec3 srgb(vec3 c) { c = max(c, 0.0); return mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, step(c, vec3(0.0031308))); }
      void main() {
        vec3 c = texture2D(tDiffuse, vUv).rgb;
        float a = 1.0;
        if (transparent > 0.5) {
          a = clamp(max(texture2D(tAccum, vUv).a, max(c.r, max(c.g, c.b))), 0.0, 1.0);
          c = a > 1e-4 ? c / a : vec3(0.0);
        }
        vec2 q = (vUv - 0.5) * vec2(aspect, 1.0);
        c *= 1.0 - vignette * smoothstep(0.35, 1.1, length(q) / max(aspect, 1.0) * 1.6);
        gl_FragColor = vec4(srgb(neutral(c)), a);
      }`,
  });
  // ShaderPass copies its uniforms and drops render-target textures.
  final.uniforms.tAccum.value = accumRT.texture;
  composer.addPass(final);

  // The shadow camera of each soft light follows the objects' middle.
  const middle = new THREE.Vector3();
  const centreLights = () => {
    middle.set(0, 0, 0);
    for (const { g } of things) middle.add(g.position);
    if (things.length) middle.divideScalar(things.length);
    for (const L of world.lights) L.light.target.position.copy(middle);
  };

  const SHUTTER = 0.5;
  const clear = world.clear || new THREE.Color(0, 0, 0);

  function renderFrame(frame) {
    const t0 = performance.now();
    // The contact shadows for the frame's own moment.
    pose(frame / FPS);
    centreLights();
    if (contact) contact.update(scene);
    renderer.autoClear = false;
    renderer.setRenderTarget(accumRT);
    renderer.setClearColor(0x000000, 0);
    renderer.clear();
    quadMat.uniforms.weight.value = 1 / SPP;
    for (let s = 0; s < SPP; s++) {
      const i = s + 1;
      const t = (frame + SHUTTER * (halton(i, 17) - 0.5)) / FPS;
      pose(t);
      // Spirals walked in scrambled orders (by large primes), so the lens,
      // the lights and the moment do not move in step.
      const [ax, ay] = vogel((s * 7919) % SPP, SPP);
      setupCamera(t, halton(i, 2) - 0.5, halton(i, 3) - 0.5, ax * APERTURE, ay * APERTURE);
      world.lights.forEach((L, j) => {
        const k = (s * (j === 0 ? 104729 : 1299709) + 11) % SPP;
        const [jx, jy] = SPP > 1 ? vogel(k, SPP, 1.3 + j) : disk(halton(i, 11), halton(i, 13));
        _fwd.copy(L.base).sub(L.light.target.position).normalize();
        _right.set(0, 1, 0).cross(_fwd);
        if (_right.lengthSq() < 1e-6) _right.set(1, 0, 0);
        _right.normalize();
        _up.copy(_fwd).cross(_right);
        L.light.position.copy(L.base).addScaledVector(_right, jx * L.radius).addScaledVector(_up, jy * L.radius);
      });
      renderer.setRenderTarget(sampleRT);
      // Clear means no light at all where nothing is: black, coverage 0.
      if (transparent) renderer.setClearColor(0x000000, 0);
      else renderer.setClearColor(clear, 1);
      renderer.clear();
      renderer.render(scene, cam);
      renderer.setRenderTarget(accumRT);
      renderer.render(quadScene, quadCam);
    }
    renderer.setRenderTarget(null);
    renderer.autoClear = true;
    renderer.setClearColor(0x000000, 0);
    composer.render();
    // Wait for the GPU, so the time is honest.
    gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(4));
    return performance.now() - t0;
  }

  if (transparent) scene.background = null;
  window.HERO = { renderFrame, gpu, software };
  await post('ready', { gpu, software, width: W, height: H, spp: SPP });
  for (;;) {
    const next = await (await fetch('next')).json();
    if (next.done) break;
    const ms = renderFrame(next.frame);
    const png = await new Promise((resolve) => renderer.domElement.toBlob(resolve, 'image/png'));
    await fetch(`frame/${next.frame}`, { method: 'POST', headers: { 'Content-Type': 'image/png', 'X-Render-Ms': ms.toFixed(1) }, body: png });
  }
  window.HERO_DONE = true;
}

main().catch(fail);
